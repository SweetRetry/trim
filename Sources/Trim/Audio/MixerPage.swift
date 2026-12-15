import SwiftUI

struct MixerSection: View {
    let state: MixerState
    let setEnabled: (Bool) -> Void
    let setGain: (String, Float) -> Void
    let setMuted: (String, Bool) -> Void
    let setBand: (Int, Float) -> Void
    let applyPreset: (String) -> Void
    let setLimiter: (Bool) -> Void
    static let expandedKey = "equalizerExpanded"
    @AppStorage(MixerSection.expandedKey) private var showsBands = false

    var body: some View {
        Card {
            HStack(spacing: 8) {
                Image(systemName: "slider.horizontal.3").frame(width: 20)
                Text("应用音量与均衡").font(.headline)
                Spacer()
                Toggle("应用音量与均衡", isOn: Binding(get: { state.phase != .off }, set: setEnabled))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }

            switch state.phase {
            case .off:
                EmptyView()
            case .starting:
                Text("正在启动").font(.callout).foregroundStyle(.secondary)
            case .failed(let message):
                Text(message).font(.callout).foregroundStyle(.orange)
            case .running:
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
                Divider()
                HStack {
                    Button { withAnimation(Motion.spring) { showsBands.toggle() } } label: {
                        HStack(spacing: 4) {
                            Text("均衡").font(.callout.weight(.medium))
                            Text(state.presetName).font(.callout).foregroundStyle(.secondary)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.secondary)
                                .rotationEffect(.degrees(showsBands ? 90 : 0))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Toggle("突发响度保护", isOn: Binding(get: { state.limiter }, set: setLimiter))
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .help("广告、视频切换或会议接入时的突发响度会被压低至此前水平")
                }
                if showsBands {
                    PresetChips(current: state.presetName, apply: applyPreset)
                    BandEditor(bands: state.bands, onChange: setBand)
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
                .font(.system(size: 17))
                .foregroundStyle(.tertiary)
                .frame(width: 20, height: 20)
            Text("暂无播放中的应用")
                .font(.caption)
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
                let isCurrent = preset.name == current
                Button { apply(preset.name) } label: {
                    Text(preset.name)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(isCurrent ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                        .padding(.horizontal, 8)
                        .frame(height: 22)
                        .background(isCurrent ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary.opacity(0.08)), in: Capsule())
                }
                .buttonStyle(.plain)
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
                    Text(Equalizer.labels[index]).font(.system(size: 8, weight: .medium)).foregroundStyle(.secondary)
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
        .frame(height: 60)
    }
}
