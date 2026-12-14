import SwiftUI

struct PanelActions {
    var selectOutput: (OutputDevice) -> Void = { _ in }
    var setVolume: (Float) -> Void = { _ in }
    var setCap: (Float?) -> Void = { _ in }
    var setMuted: (Bool) -> Void = { _ in }
    var toggleDisplayMute: (CGDirectDisplayID) -> Void = { _ in }
    var setAppMuted: (String, Bool) -> Void = { _, _ in }
    var setBrightness: (CGDirectDisplayID, Double) -> Void = { _, _ in }
    var setDisplayVolume: (CGDirectDisplayID, Double) -> Void = { _, _ in }
    var setWiFi: (Bool) -> Void = { _ in }
    var requestNetworkName: () -> Void = {}
    var setOpensAtLogin: (Bool) -> Void = { _ in }
    var setMediaKeys: (Bool) -> Void = { _ in }
    var setMixerEnabled: (Bool) -> Void = { _ in }
    var setAppGain: (String, Float) -> Void = { _, _ in }
    var setBand: (Int, Float) -> Void = { _, _ in }
    var applyPreset: (String) -> Void = { _ in }
    var setLimiter: (Bool) -> Void = { _ in }
}

struct PanelContent: View {
    let output: OutputState
    var mixer = MixerState()
    let displays: [ExternalDisplay]
    let status: Status
    var canReadNetworkName = false
    var opensAtLogin = false
    var mediaKeys = MediaKeys.State.off
    var actions = PanelActions()

    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                StatusSection(status: status, canReadNetworkName: canReadNetworkName, setWiFi: actions.setWiFi, requestNetworkName: actions.requestNetworkName)
                settingsMenu
            }
            .fixedSize(horizontal: false, vertical: true)
            AudioSection(state: output, select: actions.selectOutput, setVolume: actions.setVolume, setCap: actions.setCap, setMuted: actions.setMuted,
                         hardwareVolume: speakingDisplay?.volume, setHardwareVolume: { level in speakingDisplay.map { actions.setDisplayVolume($0.id, level) } },
                         toggleHardwareMute: { speakingDisplay.map { actions.toggleDisplayMute($0.id) } })
            MixerSection(state: mixer, setEnabled: actions.setMixerEnabled, setGain: actions.setAppGain, setMuted: actions.setAppMuted, setBand: actions.setBand, applyPreset: actions.applyPreset, setLimiter: actions.setLimiter)
            DisplaySection(displays: displays, setBrightness: actions.setBrightness)
            if mediaKeys == .needsPermission {
                HStack(spacing: 4) {
                    Text("媒体键控制外接显示器需要辅助功能权限").foregroundStyle(.secondary)
                    Button("去设置") { openSettings("com.apple.preference.security?Privacy_Accessibility") }
                        .buttonStyle(.link)
                }
                .font(.caption)
                .padding(.vertical, 2)
            }
        }
        .padding(10)
        .frame(width: 320)
    }

    private var speakingDisplay: ExternalDisplay? { output.speakingDisplay(in: displays) }

    private var settingsMenu: some View {
        Menu {
            Toggle("登录时打开", isOn: Binding(get: { opensAtLogin }, set: actions.setOpensAtLogin))
            Toggle("媒体键控制外接显示器", isOn: Binding(get: { mediaKeys != .off }, set: actions.setMediaKeys))
            Divider()
            Button("声音设置…") { openSettings("com.apple.Sound-Settings.extension") }
            Button("显示器设置…") { openSettings("com.apple.Displays-Settings.extension") }
            Button("电池设置…") { openSettings("com.apple.Battery-Settings.extension") }
            Button("网络设置…") { openSettings("com.apple.wifi-settings-extension") }
            Divider()
            Button("退出 Trim") { NSApp.terminate(nil) }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 26)
                .frame(maxHeight: .infinity)
                .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .help("更多")
    }

    private func openSettings(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:" + pane) { NSWorkspace.shared.open(url) }
    }
}

extension OutputState {
    func speakingDisplay(in displays: [ExternalDisplay]) -> ExternalDisplay? {
        guard let device = current, device.kind == .display, device.volume == nil else { return nil }
        return displays.named(device.name)
    }
}

struct PanelView: View {
    @ObservedObject var status: StatusStore
    @ObservedObject var output: OutputStore
    @ObservedObject var mixer: MixerStore
    @ObservedObject var displays: DisplayStore
    @ObservedObject var mediaKeys: MediaKeys

    var body: some View {
        PanelContent(
            output: output.state,
            mixer: mixer.state,
            displays: displays.displays,
            status: status.status,
            canReadNetworkName: status.canReadNetworkName,
            opensAtLogin: status.opensAtLogin,
            mediaKeys: mediaKeys.state,
            actions: PanelActions(
                selectOutput: output.select,
                setVolume: output.setVolume,
                setCap: output.setCap,
                setMuted: output.setMuted,
                toggleDisplayMute: { _ = displays.toggleMute($0) },
                setAppMuted: mixer.setMuted,
                setBrightness: displays.setBrightness,
                setDisplayVolume: displays.setVolume,
                setWiFi: status.setWiFi(on:),
                requestNetworkName: status.requestNetworkName,
                setOpensAtLogin: status.setOpensAtLogin,
                setMediaKeys: mediaKeys.setEnabled,
                setMixerEnabled: mixer.setEnabled,
                setAppGain: mixer.setGain,
                setBand: mixer.setBand,
                applyPreset: mixer.applyPreset,
                setLimiter: mixer.setLimiter
            )
        )
    }
}
