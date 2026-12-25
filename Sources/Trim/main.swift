import AppKit
import Combine
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let status = StatusStore()
    private let output = OutputStore()
    private let input = InputStore()
    private let mixer = MixerStore()
    private let displays = DisplayStore()
    private let mediaKeys = MediaKeys()
    private let awake = AwakeStore()
    private let navigation = PanelNavigation()
    private let hud = HUD()
    private var controller: StatusItemController?
    private var exposureWatch: AnyCancellable?
    private let stateRequests = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
    private let quitRequests = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)

    func applicationDidFinishLaunching(_ notification: Notification) {
        mediaKeys.handler = { [unowned self] in self.handle($0) }
        signal(SIGUSR1, SIG_IGN)
        stateRequests.setEventHandler { [unowned self] in
            try? self.stateReport().write(to: StateReport.file, atomically: true, encoding: .utf8)
        }
        stateRequests.resume()
        signal(SIGTERM, SIG_IGN)
        quitRequests.setEventHandler { NSApp.terminate(nil) }
        quitRequests.resume()
        Remote.listen { [unowned self] in self.run($0) }
        controller = StatusItemController(
            status: status,
            awake: awake,
            panel: PanelView(status: status, output: output, input: input, mixer: mixer, displays: displays, mediaKeys: mediaKeys, awake: awake, navigation: navigation),
            quickMenu: { [unowned self] in
                QuickMenu.make(awake: awake, input: input) { [unowned self] in
                    navigation.page = .settings
                    controller?.setShown(true)
                }
            },
            didShow: { [unowned self] in
                status.isPanelShown = true
                status.refresh()
                output.refreshBatteries()
            },
            didHide: { [unowned self] in
                status.isPanelShown = false
                navigation.page = .main
            }
        )
        awake.didExpire = { [hud] in hud.show(symbol: "cup.and.heat.waves", message: "保持唤醒已结束") }
        exposureWatch = output.$state.map(\.exposure.isOver).removeDuplicates().dropFirst().filter { $0 }.sink { [hud] _ in
            hud.show(symbol: "ear.trianglebadge.exclamationmark", message: "今日高音量收听已超过 \(Exposure.dailyLimit / 60) 分钟")
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        awake.setOn(false)
    }

    private func handle(_ key: MediaKey) -> Bool {
        switch key {
        case .brightnessUp, .brightnessDown:
            guard let display = displays.display(at: NSEvent.mouseLocation), display.control != .builtIn,
                  let level = displays.stepBrightness(display.id, up: key == .brightnessUp)
            else { return false }
            hud.show(symbol: "sun.max.fill", level: level, on: screen(display.id))
            return true
        case .volumeUp, .volumeDown, .mute:
            guard let display = output.state.speakingDisplay(in: displays.displays),
                  let level = key == .mute ? displays.toggleMute(display.id) : displays.stepVolume(display.id, up: key == .volumeUp)
            else { return false }
            hud.show(symbol: level == 0 ? "speaker.slash.fill" : "speaker.wave.3.fill", level: level, on: screen(display.id))
            return true
        }
    }

    private func run(_ words: [String]) {
        switch (words.first, words.dropFirst().first, words.dropFirst(2).first) {
        case ("mixer", "quit-rival", _): mixer.quitRival()
        case ("mixer", let on?, _): mixer.setEnabled(on == "on")
        case ("gain", let app?, let value?): mixer.setGain(app, Float(value) ?? 1)
        case ("band", let index?, let value?): mixer.setBand(Int(index) ?? 0, Float(value) ?? 0)
        case ("preset", let name?, _): mixer.applyPreset(name)
        case ("limiter", let on?, _): mixer.setLimiter(on == "on")
        case ("panel", let state?, _): controller?.setShown(state == "show")
        case ("page", let name?, _): withAnimation(Motion.page) { navigation.page = PanelPage(rawValue: name) ?? .main }
        case ("brightness", let name?, let value?): displays.displays.first { $0.name == name }.map { displays.setBrightness($0.id, Double(value) ?? 1) }
        case ("awake", "off", _): awake.setOn(false)
        case ("awake", let mode?, let minutes):
            guard let mode = AwakeMode(rawValue: mode) else { break }
            awake.setMode(mode)
            if let duration = minutes.flatMap(Int.init).flatMap(AwakeDuration.init) { awake.setDuration(duration) }
            awake.setOn(true)
        case ("mute", "output", let state?): output.setMuted(state == "on")
        case ("mute", "input", let state?): input.setMuted(state == "on")
        case ("mute", let app?, let state?): mixer.setMuted(app, state == "on")
        default: break
        }
    }

    private func stateReport() -> String {
        let outputs = output.state.devices.map { device in
            let cap = output.state.caps[device.uid].map { " cap=\($0)" } ?? ""
            let battery = device.battery.map { " battery=L\($0.left ?? -1)/R\($0.right ?? -1)/C\($0.caseLevel ?? -1)" } ?? ""
            return "output \(device.id == output.state.currentID ? "*" : " ") \(device.name) uid=\(device.uid) kind=\(device.kind) volume=\(device.volume.map { String($0) } ?? "none") muted=\(device.isMuted)\(cap)\(battery)"
        }
        let inputs = input.state.devices.map { device in
            "input \(device.id == input.state.currentID ? "*" : " ") \(device.name) uid=\(device.uid) muted=\(device.isMuted.map { String($0) } ?? "unsupported")"
        }
        let network = "network " + (status.throughput.value.map { "down=\(Int($0.down))B/s up=\(Int($0.up))B/s" } ?? "warming") + " samples=\(status.samples)"
        let screens = displays.displays.map { display in
            "display \(display.name) control=\(display.control) brightness=\(display.brightness) volume=\(display.volume.map { String($0) } ?? "none")"
        }
        return (outputs + inputs + screens + [network, "wifi \(status.status.wifi) canReadNetworkName=\(status.canReadNetworkName)", "mediaKeys \(mediaKeys.state)", "awake mode=\(awake.state.mode) duration=\(awake.state.duration.rawValue)m activity=\(awake.state.activity)", "exposure \(output.state.exposure.loudSeconds)s", "mixer \(mixer.state.phase) apps=\(mixer.state.visibleApps.map { "\($0.name)\($0.isPlaying ? "▶" : "")\($0.isMuted ? "(muted)" : ""):\($0.gain)" }) \(mixer.meters)"]).joined(separator: "\n") + "\n"
    }

    private func screen(_ id: CGDirectDisplayID) -> NSScreen? {
        NSScreen.screens.first { $0.displayID == id }
    }
}

let arguments = CommandLine.arguments
if let flag = arguments.firstIndex(of: "--snapshot"), arguments.indices.contains(flag + 1) {
    Snapshot.writeGlyphs(to: arguments[flag + 1], live: StatusStore().status)
    exit(0)
}
if let flag = arguments.firstIndex(of: "--snapshot-panel"), arguments.indices.contains(flag + 1) {
    Snapshot.writePanels(to: arguments[flag + 1])
    exit(0)
}

if arguments.contains("--state") {
    StateReport.printFromRunningApp()
}
if let flag = arguments.firstIndex(of: "--do") {
    Remote.send(Array(arguments[(flag + 1)...]))
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
