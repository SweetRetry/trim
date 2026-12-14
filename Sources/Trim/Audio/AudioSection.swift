import SwiftUI

struct AudioSection: View {
    let state: OutputState
    let select: (OutputDevice) -> Void
    let setVolume: (Float) -> Void
    let setCap: (Float?) -> Void
    let setMuted: (Bool) -> Void
    var hardwareVolume: Double?
    var setHardwareVolume: (Double) -> Void = { _ in }
    var toggleHardwareMute: () -> Void = {}

    var body: some View {
        Card {
            HStack(spacing: 8) {
                Image(systemName: state.current?.symbol ?? "speaker.slash.fill")
                    .frame(width: 20)
                Menu {
                    ForEach(state.devices) { device in
                        Button { select(device) } label: {
                            Label(device.name, systemImage: device.id == state.currentID ? "checkmark" : device.symbol)
                        }
                    }
                } label: {
                    Text(state.current?.name ?? "无输出设备").font(.headline)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                Spacer()
                if state.current?.volume != nil { capMenu }
            }

            if let volume = state.current?.volume {
                LevelSlider(value: Double(volume), limit: state.currentCap.map(Double.init), symbol: "speaker.wave.3.fill",
                            isMuted: state.current?.isMuted ?? false, toggleMute: { setMuted(!(state.current?.isMuted ?? false)) }) {
                    setVolume(Float($0))
                }
            } else if let hardwareVolume {
                LevelSlider(value: hardwareVolume, symbol: "speaker.wave.3.fill", isMuted: hardwareVolume == 0, toggleMute: toggleHardwareMute, onChange: setHardwareVolume)
            } else if state.current != nil {
                Text("音量由显示器按键控制").font(.callout).foregroundStyle(.secondary)
            }

            if state.current?.kind == .headphones, state.exposure.loudSeconds > 0 {
                Label("今日高音量收听约 \(state.exposure.loudSeconds / 60) 分钟", systemImage: "ear")
                    .font(.caption)
                    .foregroundStyle(state.exposure.isOver ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
            }
        }
    }

    private static let capChoices: [Float] = [0.5, 0.6, 0.7, 0.8, 0.9]

    private var capMenu: some View {
        Menu {
            Button { setCap(nil) } label: {
                Label("不限制", systemImage: state.currentCap == nil ? "checkmark" : "")
            }
            Divider()
            ForEach(Self.capChoices, id: \.self) { cap in
                Button { setCap(cap) } label: {
                    Label("\(Int(cap * 100))%", systemImage: state.currentCap == cap ? "checkmark" : "")
                }
            }
        } label: {
            Text(state.currentCap.map { "上限 \(Int(($0 * 100).rounded()))%" } ?? "无上限")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("设备最大音量")
    }
}
