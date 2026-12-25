import SwiftUI

struct MixerPage: View {
    let state: MixerState
    let setEnabled: (Bool) -> Void
    let setGain: (String, Float) -> Void
    let setMuted: (String, Bool) -> Void
    let setBand: (Int, Float) -> Void
    let applyPreset: (String) -> Void
    let setLimiter: (Bool) -> Void
    let quitRival: () -> Void
    let back: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            PageHeader(title: "应用音量与均衡", back: back) {
                Toggle("应用音量与均衡", isOn: Binding(get: { state.phase != .off }, set: setEnabled))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
            }
            switch state.phase {
            case .off:
                Card { Text("开启后可按应用调节音量，并使用均衡与突发响度保护。").font(.trimDetail).foregroundStyle(.secondary) }
            case .starting:
                Card { Text("正在启动").font(.trimDetail).foregroundStyle(.secondary) }
            case .yielding(let rival):
                Card {
                    Text("\(rival.name) 也在调节声音，同时处理会重叠。Trim 已暂停混音，退出 \(rival.name) 后自动恢复。")
                        .font(.trimDetail)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ChipButton(title: "退出 \(rival.name)", isOn: true, action: quitRival)
                }
            case .failed(let message):
                Card { Text(message).font(.trimDetail).foregroundStyle(.orange) }
            case .running:
                Card {
                    if state.visibleApps.isEmpty {
                        AppRowPlaceholder().transition(.opacity)
                    }
                    ForEach(state.visibleApps) { app in
                        HStack(spacing: 8) {
                            AppIcon(pid: app.pid).frame(width: 20, height: 20).opacity(app.isPlaying ? 1 : 0.45).help(app.name)
                            LevelSlider(value: Double(app.gain), symbol: "speaker.wave.3.fill", height: 20, isMuted: app.isMuted, toggleMute: { setMuted(app.id, !app.isMuted) }) { setGain(app.id, Float($0)) }
                        }
                        .accessibilityLabel(app.name)
                        .transition(.opacity)
                    }
                }
                Card {
                    HStack(spacing: 6) {
                        Text("均衡").font(.trimTitle)
                        Text(state.presetName).font(.trimDetail).foregroundStyle(.secondary)
                    }
                    PresetChips(current: state.presetName, apply: applyPreset)
                    BandEditor(bands: state.bands, onChange: setBand)
                    Divider()
                    Toggle(isOn: Binding(get: { state.limiter }, set: setLimiter)) {
                        Text("突发响度保护").font(.trimBody).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .help("广告、视频切换或会议接入时的突发响度会被压低至此前水平")
                }
            }
        }
        .animation(Motion.spring, value: state.visibleApps.map(\.id))
        .animation(Motion.spring, value: state.phase)
    }
}

private struct AppRowPlaceholder: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "app.dashed")
                .font(.trimTitle)
                .foregroundStyle(.tertiary)
                .frame(width: 20, height: 20)
            Text("暂无播放中的应用")
                .font(.trimDetail)
                .foregroundStyle(.tertiary)
                .padding(.leading, 10)
                .frame(maxWidth: .infinity, minHeight: 20, alignment: .leading)
                .background(.primary.opacity(0.05), in: Capsule())
        }
        .accessibilityElement(children: .combine)
    }
}

private struct AppIcon: View {
    let pid: pid_t

    var body: some View {
        if let icon = NSRunningApplication(processIdentifier: pid)?.icon {
            Image(nsImage: icon).resizable()
        } else {
            Image(systemName: "app.fill").resizable().foregroundStyle(.secondary)
        }
    }
}

private struct PresetChips: View {
    let current: String
    let apply: (String) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Equalizer.presets, id: \.name) { preset in
                ChipButton(title: preset.name, isOn: preset.name == current) { apply(preset.name) }
            }
        }
    }
}

private struct BandEditor: View {
    let bands: [Float]
    let onChange: (Int, Float) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(bands.indices, id: \.self) { index in
                VStack(spacing: 4) {
                    BandHandle(position: Double(bands[index] / (2 * Equalizer.range)) + 0.5) {
                        onChange(index, Float($0 - 0.5) * 2 * Equalizer.range)
                    }
                    Text(Equalizer.labels[index]).font(.trimMicro).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

private struct BandHandle: View {
    let position: Double
    let onChange: (Double) -> Void
    @GestureState private var isDragging = false

    private let knob: CGFloat = 12

    var body: some View {
        GeometryReader { proxy in
            let travel = proxy.size.height - knob
            ZStack {
                Capsule().fill(.primary.opacity(0.12)).frame(width: 4)
                Capsule().fill(.primary.opacity(0.3)).frame(width: 10, height: 1.5)
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.25), radius: 1.5, y: 0.5)
                    .frame(width: knob, height: knob)
                    .position(x: proxy.size.width / 2, y: knob / 2 + travel * (1 - position))
                    .animation(isDragging ? nil : Motion.spring, value: position)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).updating($isDragging) { _, dragging, _ in dragging = true }.onChanged { drag in
                onChange(1 - min(max((drag.location.y - knob / 2) / travel, 0), 1))
            })
        }
        .frame(height: 52)
    }
}
