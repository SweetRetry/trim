import AppKit
import SwiftUI

enum Snapshot {
    static let glyphStates: [(String, Status)] = [
        ("日常", Status(power: Power(level: 72, source: .battery, lowPowerMode: false), wifi: .connected(bars: 3, ssid: nil))),
        ("低电量", Status(power: Power(level: 12, source: .battery, lowPowerMode: false), wifi: .connected(bars: 3, ssid: nil))),
        ("充电中", Status(power: Power(level: 45, source: .adapter(charging: true), lowPowerMode: false), wifi: .connected(bars: 3, ssid: nil))),
        ("满电接电", Status(power: Power(level: 100, source: .adapter(charging: false), lowPowerMode: false), wifi: .connected(bars: 3, ssid: nil))),
        ("弱信号", Status(power: Power(level: 72, source: .battery, lowPowerMode: false), wifi: .connected(bars: 1, ssid: nil))),
        ("未连接", Status(power: Power(level: 72, source: .battery, lowPowerMode: false), wifi: .disconnected)),
        ("Wi‑Fi 关", Status(power: Power(level: 72, source: .battery, lowPowerMode: false), wifi: .off)),
        ("省电", Status(power: Power(level: 38, source: .battery, lowPowerMode: true), wifi: .connected(bars: 2, ssid: nil))),
    ]

    private static let sampleRates = [0, 820, 35_000, 512_000, 1_843_200, 12_500_000, 125_000_000].map { Throughput(down: Double($0), up: Double($0) / 7) }

    static func writeGlyphs(to path: String, live: Status) {
        let all = glyphStates.map { ($0, $1, false) } + [
            ("保持唤醒", glyphStates[0].1, true),
            ("唤醒且充电", glyphStates[2].1, true),
            ("本机实时", live, false),
        ]
        let cell: CGFloat = 96, band: CGFloat = 150
        let image = canvas(NSSize(width: cell * CGFloat(all.count), height: band * 2)) { size in
            for (row, dark) in [true, false].enumerated() {
                let y = size.height - band * CGFloat(row + 1)
                backdrop(dark).setFill()
                NSRect(x: 0, y: y, width: size.width, height: band).fill()
                NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
                    for (index, (name, status, awake)) in all.enumerated() {
                        let x = CGFloat(index) * cell
                        let bar = Glyph.menuBarImage(status, throughput: sampleRates[index % sampleRates.count], awake: awake)
                        bar.draw(in: NSRect(x: x + (cell - bar.size.width) / 2, y: y + 112, width: bar.size.width, height: bar.size.height))
                        Glyph.image(status, awake: awake, size: 64).draw(in: NSRect(x: x + (cell - 64) / 2, y: y + 36, width: 64, height: 64))
                        label(name, dark: dark, centeredAt: x + cell / 2, y: y + 12)
                    }
                }
            }
        }
        save(image, to: path)
    }

    static func writePanels(to path: String) {
        let speaker = OutputDevice(id: 1, uid: "speaker", name: "MacBook Pro扬声器", kind: .speaker, volume: 0.4)
        let airpods = OutputDevice(id: 2, uid: "airpods", name: "AirPods Pro", kind: .headphones, volume: 0.55, battery: HeadphoneBattery(left: 80, right: 75, caseLevel: 40))
        let monitorAudio = OutputDevice(id: 3, uid: "monitor", name: "Mi Monitor", kind: .display, volume: nil)
        let devices = [speaker, airpods, monitorAudio]
        let laptop = Display(id: 1, name: "内建显示器", control: .builtIn, brightness: 0.8, volume: nil)
        let monitor = Display(id: 5, name: "Mi Monitor", control: .hardware, brightness: 0.7, volume: 0.45)
        let microphones = [InputDevice(id: 11, uid: "mic", name: "MacBook Pro麦克风", isMuted: false), InputDevice(id: 12, uid: "airpods-mic", name: "AirPods Pro", isMuted: true)]
        let live = InputState(devices: microphones, currentID: 11)
        let muted = InputState(devices: microphones, currentID: 12)
        let busy = Throughput(down: 1_843_200, up: 35_840)
        let battery = Status(power: Power(level: 72, source: .battery, lowPowerMode: false, minutesRemaining: 312), wifi: .connected(bars: 3, ssid: "Home"))
        let charging = Status(power: Power(level: 45, source: .adapter(charging: true), lowPowerMode: false, minutesRemaining: 48), wifi: .connected(bars: 2, ssid: nil))

        let mixerBusy = MixerState(phase: .running, apps: busyApps(), bands: [3, 2, 0, -1, 0, 2, 4, 3, 1, -2], limiter: true)
        let scenes: [(String, AnyView)] = [
            ("主页，扬声器", AnyView(PanelContent(output: OutputState(devices: devices, currentID: 1), input: live, mixer: MixerState(phase: .running), displays: [laptop, monitor], status: battery, throughput: busy, canReadNetworkName: true))),
            ("主页，耳机超时，麦克风静音，待授权", AnyView(PanelContent(
                output: OutputState(devices: devices, currentID: 2, caps: ["airpods": 0.6], exposure: Exposure(day: Exposure.today(), loudSeconds: 75 * 60)),
                input: muted, mixer: mixerBusy,
                displays: [laptop, monitor, Display(id: 6, name: "Studio", control: .gamma, brightness: 0.35, volume: nil)],
                status: Status(power: Power(level: 18, source: .battery, lowPowerMode: true, minutesRemaining: 95), wifi: .connected(bars: 2, ssid: "Home")),
                throughput: Throughput(down: 300, up: 120), canReadNetworkName: true, mediaKeys: .needsPermission))),
            ("声音页", AnyView(PanelContent(
                output: OutputState(devices: devices, currentID: 2, caps: ["airpods": 0.6, "speaker": 0.5]), input: muted,
                displays: [laptop, monitor], status: battery, page: .sound))),
            ("应用音量与均衡页", AnyView(PanelContent(output: OutputState(devices: devices, currentID: 1), mixer: mixerBusy, displays: [laptop, monitor], status: battery, page: .mixer))),
            ("主页，保持唤醒", AnyView(PanelContent(output: OutputState(devices: devices, currentID: 1), input: live, mixer: MixerState(phase: .running), displays: [laptop, monitor], status: battery, throughput: busy, canReadNetworkName: true,
                                              awake: AwakeState(mode: .display, duration: .twoHours, activity: .until(Date().addingTimeInterval(7200)))))),
            ("保持唤醒页，关闭", AnyView(PanelContent(output: OutputState(devices: devices, currentID: 1), displays: [laptop, monitor], status: battery, page: .awake))),
            ("保持唤醒页，不限时", AnyView(PanelContent(output: OutputState(devices: devices, currentID: 1), displays: [laptop, monitor], status: battery,
                                               awake: AwakeState(mode: .system, duration: .unlimited, activity: .untilStopped), page: .awake))),
            ("应用音量与均衡页，让给另一个混音器", AnyView(PanelContent(output: OutputState(devices: devices, currentID: 1),
                                                              mixer: MixerState(phase: .yielding(to: MixerState.Rival(name: "FineTune", pid: 0))), displays: [laptop, monitor], status: battery, page: .mixer))),
            ("主页，让给另一个混音器", AnyView(PanelContent(output: OutputState(devices: devices, currentID: 1), input: live,
                                                     mixer: MixerState(phase: .yielding(to: MixerState.Rival(name: "FineTune", pid: 0))), displays: [laptop, monitor], status: battery,
                                                     awake: AwakeState(mode: .system, duration: .fourHours, activity: .until(Date().addingTimeInterval(4 * 3600 - 90)))))),
            ("保持唤醒页，跨天", AnyView(PanelContent(output: OutputState(devices: devices, currentID: 1), displays: [laptop, monitor], status: battery,
                                              awake: AwakeState(mode: .system, duration: .fourHours, activity: .until(Calendar.current.startOfDay(for: Date()).addingTimeInterval(86_400 + 5400))), page: .awake))),
            ("设置页", AnyView(PanelContent(output: OutputState(devices: devices, currentID: 1), displays: [laptop, monitor], status: battery,
                                         opensAtLogin: true, mediaKeys: .needsPermission, page: .settings))),
            ("显示器发声，混音失败，Wi‑Fi 关", AnyView(PanelContent(
                output: OutputState(devices: devices, currentID: 3),
                mixer: MixerState(phase: .failed("接管系统音频失败，错误码 -1")),
                displays: [laptop, monitor], status: Status(power: charging.power, wifi: .off)))),
            ("HUD", AnyView(VStack(spacing: 4) {
                HUDView(symbol: "sun.max.fill", level: 0.6, message: "")
                HUDView(symbol: "speaker.wave.3.fill", level: 0.25, message: "")
                HUDView(symbol: "ear.trianglebadge.exclamationmark", level: nil, message: "今日高音量收听已超过 \(Exposure.dailyLimit / 60) 分钟")
            }.padding(12))),
        ]

        _ = NSApplication.shared
        let rendered = [true, false].map { dark in
            scenes.map { _, view in render(view, dark: dark) }
        }
        let gutter: CGFloat = 24, caption: CGFloat = 28
        let widths = rendered[0].map(\.size.width)
        let rowHeight = (rendered.flatMap { $0 }.map(\.size.height).max() ?? 0) + caption + gutter
        let image = canvas(NSSize(width: widths.reduce(gutter) { $0 + $1 + gutter }, height: rowHeight * 2)) { size in
            for (row, dark) in [true, false].enumerated() {
                let top = size.height - rowHeight * CGFloat(row)
                wallpaper(dark).setFill()
                NSRect(x: 0, y: top - rowHeight, width: size.width, height: rowHeight).fill()
                var x = gutter
                for (index, rep) in rendered[row].enumerated() {
                    label(scenes[index].0, dark: dark, centeredAt: x + rep.size.width / 2, y: top - caption + 6)
                    rep.draw(in: NSRect(x: x, y: top - caption - rep.size.height, width: rep.size.width, height: rep.size.height))
                    x += rep.size.width + gutter
                }
            }
        }
        save(image, to: path)
    }

    private static func busyApps() -> [AudioApp] {
        let gains: [Float] = [1, 0.35, 1, 0.6, 0.2, 1]
        let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.bundleIdentifier != nil }.prefix(gains.count)
        return zip(running, gains).map { app, gain in
            AudioApp(id: app.bundleIdentifier!, name: app.localizedName ?? "", pid: app.processIdentifier, isPlaying: gain > 0.5, gain: gain, isMuted: gain == 0.6)
        }
    }

    private static func render(_ view: AnyView, dark: Bool) -> NSBitmapImageRep {
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)!
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let hosting = NSHostingView(rootView: view.background(Color(nsColor: backdrop(dark)), in: shape).background(Color(nsColor: wallpaper(dark))).environment(\.colorScheme, dark ? .dark : .light))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: hosting.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
        window.appearance = appearance
        window.backgroundColor = .clear
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds)!
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        return rep
    }

    private static func backdrop(_ dark: Bool) -> NSColor {
        dark ? NSColor(red: 0.17, green: 0.21, blue: 0.31, alpha: 1) : NSColor(red: 0.91, green: 0.93, blue: 0.95, alpha: 1)
    }

    private static func wallpaper(_ dark: Bool) -> NSColor {
        dark ? NSColor(red: 0.08, green: 0.1, blue: 0.15, alpha: 1) : NSColor(red: 0.78, green: 0.82, blue: 0.88, alpha: 1)
    }

    private static func label(_ text: String, dark: Bool, centeredAt x: CGFloat, y: CGFloat) {
        let string = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: 11),
            .foregroundColor: (dark ? NSColor.white : NSColor.black).withAlphaComponent(0.7),
        ])
        string.draw(at: NSPoint(x: x - string.size().width / 2, y: y))
    }

    private static func canvas(_ size: NSSize, draw: (NSSize) -> Void) -> NSBitmapImageRep {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        draw(size)
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    private static func save(_ rep: NSBitmapImageRep, to path: String) {
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }
}
