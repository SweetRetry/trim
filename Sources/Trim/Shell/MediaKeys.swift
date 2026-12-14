import AppKit
import ApplicationServices

enum MediaKey: Int {
    case volumeUp = 0, volumeDown = 1, brightnessUp = 2, brightnessDown = 3, mute = 7
}

final class MediaKeys: ObservableObject {
    enum State: Equatable { case off, needsPermission, active }

    @Published private(set) var state = State.off
    var handler: (MediaKey) -> Bool = { _ in false }

    private var tap: CFMachPort?
    private var permissionPoll: Timer?
    private var consumed: Set<Int> = []
    private static let enabledKey = "mediaKeysEnabled"
    private static let systemDefined = CGEventType(rawValue: 14)!
    private static let mediaSubtype = 8
    private static let keyDown = 0x0A

    init() {
        if UserDefaults.standard.bool(forKey: Self.enabledKey) { start(prompting: false) }
    }

    func setEnabled(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: Self.enabledKey)
        enabled ? start(prompting: true) : stop()
    }

    private func start(prompting: Bool) {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompting] as CFDictionary
        if AXIsProcessTrustedWithOptions(options) {
            install()
        } else {
            state = .needsPermission
            permissionPoll?.invalidate()
            permissionPoll = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                if AXIsProcessTrusted() { self?.install() }
            }
        }
    }

    private func stop() {
        permissionPoll?.invalidate()
        permissionPoll = nil
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        tap = nil
        state = .off
    }

    private func install() {
        permissionPoll?.invalidate()
        permissionPoll = nil
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: CGEventMask(1) << Self.systemDefined.rawValue,
            callback: mediaKeyEvent, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            state = .needsPermission
            return
        }
        self.tap = tap
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        state = .active
    }

    fileprivate func consumes(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        guard type == Self.systemDefined, let event = NSEvent(cgEvent: event), Int(event.subtype.rawValue) == Self.mediaSubtype else { return false }
        let code = (event.data1 & 0xFFFF_0000) >> 16
        guard let key = MediaKey(rawValue: code) else { return false }
        if (event.data1 & 0xFF00) >> 8 == Self.keyDown {
            if handler(key) { consumed.insert(code) } else { consumed.remove(code) }
            return consumed.contains(code)
        }
        return consumed.remove(code) != nil
    }
}

private let mediaKeyEvent: CGEventTapCallBack = { _, type, event, context in
    guard let context else { return Unmanaged.passUnretained(event) }
    return Unmanaged<MediaKeys>.fromOpaque(context).takeUnretainedValue().consumes(type, event) ? nil : Unmanaged.passUnretained(event)
}
