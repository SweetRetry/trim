import SwiftUI

struct AudioSection: View {
    let state: OutputState
    var input = InputState()
    var mixer = MixerState()
    let setVolume: (Float) -> Void
    let setMuted: (Bool) -> Void
    var hardwareVolume: Double?
    var setHardwareVolume: (Double) -> Void = { _ in }
    var toggleHardwareMute: () -> Void = {}
    var setInputMuted: (Bool) -> Void = { _ in }
    var openDevices: () -> Void = {}
    var openMixer: () -> Void = {}

    var body: some View {
        Card {
            NavigationRow(title: state.current?.name ?? "无输出设备", font: .trimTitle, action: openDevices) {
                Image(systemName: state.current?.symbol ?? "speaker.slash.fill").font(.trimSymbol).frame(width: 20)
            } trailing: {
                EmptyView()
            }
            .help("切换输出设备与最大音量")

            if let volume = state.current?.volume {
                LevelSlider(value: Double(volume), limit: state.currentCap.map(Double.init), symbol: "speaker.wave.3.fill",
                            isMuted: state.current?.isMuted ?? false, toggleMute: { setMuted(!(state.current?.isMuted ?? false)) }) {
                    setVolume(Float($0))
                }
            } else if let hardwareVolume {
                LevelSlider(value: hardwareVolume, symbol: "speaker.wave.3.fill", isMuted: hardwareVolume == 0, toggleMute: toggleHardwareMute, onChange: setHardwareVolume)
            } else if state.current != nil {
                Text("音量由显示器按键控制").font(.trimDetail).foregroundStyle(.secondary)
            }

            if state.current?.kind == .headphones, let battery = state.current?.battery {
                Label(Self.summary(battery), systemImage: "battery.75percent")
                    .font(.trimDetail).monospacedDigit()
                    .foregroundStyle((battery.lowest ?? 100) <= 20 ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
            }

            if state.current?.kind == .headphones, state.exposure.loudSeconds > 0 {
                Label("今日高音量收听约 \(state.exposure.loudSeconds / 60) 分钟", systemImage: "ear")
                    .font(.trimDetail)
                    .foregroundStyle(state.exposure.isOver ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
            }

            Divider()
            VStack(spacing: 0) {
                if let microphone = input.current { microphoneRow(microphone) }
                NavigationRow(title: "应用音量与均衡", action: openMixer) {
                    Image(systemName: "slider.horizontal.3").font(.trimSymbol).frame(width: 20)
                } trailing: {
                    Text(mixerSummary).font(.trimDetail).foregroundStyle(mixerNeedsAttention ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                }
            }
        }
    }

    private func microphoneRow(_ microphone: InputDevice) -> some View {
        let isMuted = microphone.isMuted == true
        return HStack(spacing: 8) {
            Button { setInputMuted(!isMuted) } label: {
                Image(systemName: isMuted ? "mic.slash.fill" : "mic.fill")
                    .font(.trimSymbol)
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(isMuted ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!microphone.canMute)
            .help(isMuted ? "取消麦克风静音" : "麦克风静音")
            NavigationRow(title: microphone.name, action: openDevices) {
                EmptyView()
            } trailing: {
                if isMuted {
                    Text("已静音").font(.trimDetail).foregroundStyle(.red).transition(.opacity)
                }
            }
            .help("切换输入设备")
        }
        .animation(Motion.spring, value: isMuted)
    }

    private var mixerNeedsAttention: Bool {
        switch mixer.phase {
        case .failed, .yielding: true
        case .off, .starting, .running: false
        }
    }

    private var mixerSummary: String {
        switch mixer.phase {
        case .off: return "已关闭"
        case .starting: return "正在启动"
        case .failed: return "启动失败"
        case .yielding(let rival): return "已让给 \(rival.name)"
        case .running:
            let playing = mixer.visibleApps.filter(\.isPlaying).count
            return mixer.presetName + (playing > 0 ? " · \(playing) 个应用" : "")
        }
    }

    private static func summary(_ battery: HeadphoneBattery) -> String {
        [battery.left.map { "左 \($0)%" }, battery.right.map { "右 \($0)%" }, battery.caseLevel.map { "充电盒 \($0)%" }]
            .compactMap { $0 }
            .joined(separator: " · ")
    }
}
