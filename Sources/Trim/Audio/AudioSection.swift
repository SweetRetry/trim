import SwiftUI

struct AudioSection: View {
    let state: OutputState
    let select: (OutputDevice) -> Void
    let setVolume: (Float) -> Void
    let toggleCap: () -> Void
    var hardwareVolume: Double?
    var setHardwareVolume: (Double) -> Void = { _ in }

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
                    Text(state.current?.name ?? "没有输出设备").font(.headline)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                Spacer()
                if let cap = state.currentCap {
                    Text("上限 \(Int((cap * 100).rounded()))%")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }

            if let volume = state.current?.volume {
                HStack(spacing: 8) {
                    LevelSlider(value: Double(volume), limit: state.currentCap.map(Double.init), symbol: "speaker.wave.3.fill") {
                        setVolume(Float($0))
                    }
                    IconToggle(symbol: state.currentCap == nil ? "lock.open.fill" : "lock.fill", isOn: state.currentCap != nil, action: toggleCap)
                        .help(state.currentCap == nil ? "把当前音量设为上限" : "取消音量上限")
                }
            } else if let hardwareVolume {
                LevelSlider(value: hardwareVolume, symbol: "speaker.wave.3.fill", onChange: setHardwareVolume)
            } else if state.current != nil {
                Text("用显示器上的按键调音量").font(.callout).foregroundStyle(.secondary)
            }

            if state.current?.kind == .headphones, state.exposure.loudSeconds > 0 {
                Label("今天高音量已听约 \(state.exposure.loudSeconds / 60) 分钟", systemImage: "ear")
                    .font(.caption)
                    .foregroundStyle(state.exposure.isOver ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
            }
        }
    }
}
