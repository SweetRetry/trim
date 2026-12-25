import SwiftUI

enum PanelPage: String { case main, sound, mixer, awake, settings }

final class PanelNavigation: ObservableObject {
    @Published var page = PanelPage.main
}

struct PanelActions {
    var navigate: (PanelPage) -> Void = { _ in }
    var selectOutput: (OutputDevice) -> Void = { _ in }
    var setVolume: (Float) -> Void = { _ in }
    var setCap: (Float?) -> Void = { _ in }
    var setMuted: (Bool) -> Void = { _ in }
    var selectInput: (InputDevice) -> Void = { _ in }
    var setInputMuted: (Bool) -> Void = { _ in }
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
    var quitRival: () -> Void = {}
    var setAwake: (Bool) -> Void = { _ in }
    var setAwakeMode: (AwakeMode) -> Void = { _ in }
    var setAwakeDuration: (AwakeDuration) -> Void = { _ in }
}

struct PanelContent: View {
    let output: OutputState
    var input = InputState()
    var mixer = MixerState()
    let displays: [Display]
    let status: Status
    var throughput: Throughput?
    var canReadNetworkName = false
    var opensAtLogin = false
    var mediaKeys = MediaKeys.State.off
    var awake = AwakeState()
    var page = PanelPage.main
    var actions = PanelActions()

    var body: some View {
        ZStack(alignment: .top) {
            switch page {
            case .main:
                mainPage.transition(.offset(x: -48).combined(with: .opacity))
            case .sound:
                SoundPage(output: output, input: input, selectOutput: actions.selectOutput, setCap: actions.setCap, selectInput: actions.selectInput) { actions.navigate(.main) }
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            case .mixer:
                MixerPage(state: mixer, setEnabled: actions.setMixerEnabled, setGain: actions.setAppGain, setMuted: actions.setAppMuted, setBand: actions.setBand,
                          applyPreset: actions.applyPreset, setLimiter: actions.setLimiter, quitRival: actions.quitRival) { actions.navigate(.main) }
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            case .awake:
                AwakePage(state: awake, setOn: actions.setAwake, setMode: actions.setAwakeMode, setDuration: actions.setAwakeDuration) { actions.navigate(.main) }
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            case .settings:
                SettingsPage(opensAtLogin: opensAtLogin, mediaKeys: mediaKeys, setOpensAtLogin: actions.setOpensAtLogin, setMediaKeys: actions.setMediaKeys) { actions.navigate(.main) }
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .padding(8)
        .frame(width: 320)
    }

    private var mainPage: some View {
        VStack(spacing: 6) {
            StatusSection(status: status, canReadNetworkName: canReadNetworkName, throughput: throughput, setWiFi: actions.setWiFi, requestNetworkName: actions.requestNetworkName)
            AudioSection(state: output, input: input, mixer: mixer, setVolume: actions.setVolume, setMuted: actions.setMuted,
                         hardwareVolume: speakingDisplay?.volume, setHardwareVolume: { level in speakingDisplay.map { actions.setDisplayVolume($0.id, level) } },
                         toggleHardwareMute: { speakingDisplay.map { actions.toggleDisplayMute($0.id) } },
                         setInputMuted: actions.setInputMuted, openDevices: { actions.navigate(.sound) }, openMixer: { actions.navigate(.mixer) })
            DisplaySection(displays: displays, setBrightness: actions.setBrightness)
            AwakeRow(state: awake, setOn: actions.setAwake) { actions.navigate(.awake) }
            if mediaKeys == .needsPermission {
                HStack(spacing: 4) {
                    Text("媒体键控制外接显示器需要辅助功能权限").foregroundStyle(.secondary)
                    Button("去设置") { SystemSettings.open("com.apple.preference.security?Privacy_Accessibility") }
                        .buttonStyle(.link)
                }
                .font(.trimDetail)
                .padding(.vertical, 2)
            }
            HStack {
                Spacer()
                FooterButton(title: "设置", symbol: "gearshape") { actions.navigate(.settings) }
            }
            .padding(.horizontal, 8)
        }
    }

    private var speakingDisplay: Display? { output.speakingDisplay(in: displays) }

}

extension OutputState {
    func speakingDisplay(in displays: [Display]) -> Display? {
        guard let device = current, device.kind == .display, device.volume == nil else { return nil }
        return displays.named(device.name)
    }
}

struct PanelView: View {
    @ObservedObject var status: StatusStore
    @ObservedObject var output: OutputStore
    @ObservedObject var input: InputStore
    @ObservedObject var mixer: MixerStore
    @ObservedObject var displays: DisplayStore
    @ObservedObject var mediaKeys: MediaKeys
    @ObservedObject var awake: AwakeStore
    @ObservedObject var navigation: PanelNavigation

    var body: some View {
        PanelContent(
            output: output.state,
            input: input.state,
            mixer: mixer.state,
            displays: displays.displays,
            status: status.status,
            throughput: status.throughput.value,
            canReadNetworkName: status.canReadNetworkName,
            opensAtLogin: status.opensAtLogin,
            mediaKeys: mediaKeys.state,
            awake: awake.state,
            page: navigation.page,
            actions: PanelActions(
                navigate: { page in withAnimation(Motion.page) { navigation.page = page } },
                selectOutput: output.select,
                setVolume: output.setVolume,
                setCap: output.setCap,
                setMuted: output.setMuted,
                selectInput: input.select,
                setInputMuted: input.setMuted,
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
                setLimiter: mixer.setLimiter,
                quitRival: mixer.quitRival,
                setAwake: awake.setOn,
                setAwakeMode: awake.setMode,
                setAwakeDuration: awake.setDuration
            )
        )
    }
}
