import AppKit
import DisplayDDC
import os

private final class HardwareLink {
    private let service: CFTypeRef
    private let queue = DispatchQueue(label: "trim.display.ddc")
    private let pending = OSAllocatedUnfairLock(initialState: [UInt8: UInt16]())
    private(set) var maximum: [UInt8: UInt16] = [:]

    init(service: CFTypeRef) { self.service = service }

    func read(_ code: Int) -> Double? {
        var current: UInt16 = 0, maximum: UInt16 = 0
        guard DDCRead(service, UInt8(code), &current, &maximum), maximum > 0 else { return nil }
        self.maximum[UInt8(code)] = maximum
        return Double(current) / Double(maximum)
    }

    func write(_ code: Int, _ level: Double) {
        guard let maximum = maximum[UInt8(code)] else { return }
        let value = UInt16((level * Double(maximum)).rounded())
        let wasIdle = pending.withLock { pending in
            defer { pending[UInt8(code)] = value }
            return pending.isEmpty
        }
        if wasIdle { queue.async { self.drain() } }
    }

    private func drain() {
        while let (code, value) = pending.withLock({ $0.popFirst() }) {
            _ = DDCWrite(service, code, value)
        }
    }
}

final class DisplayStore: ObservableObject {
    @Published private(set) var displays: [Display] = []

    private var links: [CGDirectDisplayID: HardwareLink] = [:]
    private var connecting: Set<CGDirectDisplayID> = []
    private var volumeBeforeMute: [CGDirectDisplayID: Double] = [:]
    private var calibration: [CGDirectDisplayID: GammaTable] = [:]
    private static let step = 1.0 / 16
    private static let hardwareTimeout = 3.0
    private static let darkestGamma = 0.15

    init() {
        refresh()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.refresh()
        }
    }

    func refresh() {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        CGGetOnlineDisplayList(UInt32(ids.count), &ids, &count)
        let online = ids.prefix(Int(count))
        let external = online.filter { CGDisplayIsBuiltin($0) == 0 }

        displays.removeAll { !online.contains($0.id) }
        for id in online where CGDisplayIsBuiltin(id) != 0 && !displays.contains(where: { $0.id == id }) {
            addBuiltIn(id)
        }
        links = links.filter { external.contains($0.key) }
        calibration = calibration.filter { external.contains($0.key) }
        for id in external where links[id] == nil && !connecting.contains(id) {
            connect(id)
        }
        for display in displays where display.control == .gamma { applyGamma(display.id, display.brightness) }
    }

    func setBrightness(_ id: CGDirectDisplayID, _ level: Double) {
        guard let index = displays.firstIndex(where: { $0.id == id }) else { return }
        displays[index].brightness = level
        switch displays[index].control {
        case .builtIn: BuiltInBrightness.write(id, level)
        case .hardware: links[id]?.write(DDCBrightness, level)
        case .gamma: applyGamma(id, level)
        }
    }

    func setVolume(_ id: CGDirectDisplayID, _ level: Double) {
        guard let index = displays.firstIndex(where: { $0.id == id }), displays[index].volume != nil else { return }
        displays[index].volume = level
        links[id]?.write(DDCVolume, level)
    }

    func stepBrightness(_ id: CGDirectDisplayID, up: Bool) -> Double? {
        guard let display = displays.first(where: { $0.id == id }) else { return nil }
        let level = min(max(display.brightness + (up ? Self.step : -Self.step), 0), 1)
        setBrightness(id, level)
        return level
    }

    func stepVolume(_ id: CGDirectDisplayID, up: Bool) -> Double? {
        guard let volume = displays.first(where: { $0.id == id })?.volume else { return nil }
        let level = min(max(volume + (up ? Self.step : -Self.step), 0), 1)
        setVolume(id, level)
        return level
    }

    func toggleMute(_ id: CGDirectDisplayID) -> Double? {
        guard let volume = displays.first(where: { $0.id == id })?.volume else { return nil }
        let level = volume > 0 ? 0 : volumeBeforeMute[id] ?? 0.25
        if volume > 0 { volumeBeforeMute[id] = volume }
        setVolume(id, level)
        return level
    }

    func display(at point: NSPoint) -> Display? {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) else { return nil }
        return displays.first { $0.id == screen.displayID }
    }

    private func addBuiltIn(_ id: CGDirectDisplayID) {
        guard let level = BuiltInBrightness.read(id) else { return }
        displays.insert(Display(id: id, name: "内建显示器", control: .builtIn, brightness: level, volume: nil), at: 0)
        BuiltInBrightness.observe(id) { [weak self] in self?.builtInDidChange(id) }
    }

    private func builtInDidChange(_ id: CGDirectDisplayID) {
        guard let index = displays.firstIndex(where: { $0.id == id }), let level = BuiltInBrightness.read(id) else { return }
        displays[index].brightness = level
    }

    private static func name(of id: CGDirectDisplayID) -> String? {
        NSScreen.screens.first { $0.displayID == id }?.localizedName
    }

    private func connect(_ id: CGDirectDisplayID) {
        connecting.insert(id)
        let name = Self.name(of: id) ?? "外接显示器"
        let softwareDimmed = Display(id: id, name: name, control: .gamma, brightness: 1, volume: nil)

        Thread.detachNewThread {
            let link = DDCServiceCreate(CGDisplayVendorNumber(id), CGDisplayModelNumber(id), CGDisplaySerialNumber(id)).map(HardwareLink.init(service:))
            let brightness = link?.read(DDCBrightness)
            let volume = brightness == nil ? nil : link?.read(DDCVolume)
            DispatchQueue.main.async {
                guard let link, let brightness else { return self.finishConnecting(softwareDimmed, link: nil) }
                self.finishConnecting(Display(id: id, name: name, control: .hardware, brightness: brightness, volume: volume), link: link)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.hardwareTimeout) {
            self.finishConnecting(softwareDimmed, link: nil)
        }
    }

    private func finishConnecting(_ display: Display, link: HardwareLink?) {
        guard connecting.remove(display.id) != nil, CGDisplayIsOnline(display.id) != 0 else { return }
        guard let index = displays.firstIndex(where: { $0.id == display.id }) else {
            links[display.id] = link
            displays.append(display)
            return
        }
        guard let link else { return }
        applyGamma(display.id, 1)
        links[display.id] = link
        displays[index] = display
    }

    private func applyGamma(_ id: CGDirectDisplayID, _ level: Double) {
        guard let table = calibration[id] ?? GammaTable(reading: id) else { return }
        calibration[id] = table
        let scale = CGGammaValue(Self.darkestGamma + (1 - Self.darkestGamma) * level)
        CGSetDisplayTransferByTable(id, UInt32(table.red.count), table.red.map { $0 * scale }, table.green.map { $0 * scale }, table.blue.map { $0 * scale })
    }
}

private struct GammaTable {
    var red: [CGGammaValue], green: [CGGammaValue], blue: [CGGammaValue]

    init?(reading id: CGDirectDisplayID) {
        let capacity = 256
        red = [CGGammaValue](repeating: 0, count: capacity)
        green = red
        blue = red
        var count: UInt32 = 0
        guard CGGetDisplayTransferByTable(id, UInt32(capacity), &red, &green, &blue, &count) == .success, count > 0 else { return nil }
        red.removeLast(capacity - Int(count))
        green.removeLast(capacity - Int(count))
        blue.removeLast(capacity - Int(count))
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}
