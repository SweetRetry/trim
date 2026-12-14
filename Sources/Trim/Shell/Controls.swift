import SwiftUI

enum Motion {
    static let duration = 0.16
    static let spring = Animation.snappy(duration: duration)
}

struct Card<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct IconToggle: View {
    let symbol: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                .frame(width: 26, height: 26)
                .background(isOn ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary.opacity(0.1)), in: Circle())
        }
        .buttonStyle(.plain)
    }
}

struct LevelSlider: View {
    let value: Double
    var limit: Double?
    let symbol: String
    var height: CGFloat = 26
    var isMuted = false
    var toggleMute: (() -> Void)?
    let onChange: (Double) -> Void
    @GestureState private var isDragging = false

    var body: some View {
        GeometryReader { proxy in
            let travel = proxy.size.width - height
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.1))
                if let limit {
                    LimitZone()
                        .frame(width: travel * (1 - limit))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                Capsule()
                    .fill(.white.opacity(isMuted ? 0.4 : 1))
                    .frame(width: height + travel * value)
                    .shadow(color: .black.opacity(0.2), radius: 1.5, y: 0.5)
            }
            .animation(isDragging ? nil : Motion.spring, value: value)
            .animation(Motion.spring, value: limit)
            .clipShape(Capsule())
            .overlay(alignment: .leading) {
                Image(systemName: isMuted ? "speaker.slash.fill" : symbol, variableValue: isMuted ? nil : value)
                    .font(.system(size: 12, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(Color.black.opacity(0.62))
                    .frame(width: height, height: height)
                    .allowsHitTesting(false)
            }
            .contentShape(Capsule())
            .gesture(DragGesture(minimumDistance: 0).updating($isDragging) { _, dragging, _ in dragging = true }.onChanged { drag in
                guard !isMuteTap(drag) else { return }
                onChange(min(max((drag.location.x - height / 2) / travel, 0), limit ?? 1))
            }.onEnded { drag in
                if isMuteTap(drag) { toggleMute?() }
            })
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityValue("\(Int((value * 100).rounded()))%")
        .accessibilityAction(named: isMuted ? "取消静音" : "静音") { toggleMute?() }
        .accessibilityAdjustableAction { direction in
            onChange(min(max(value + (direction == .increment ? 1.0 / 16 : -1.0 / 16), 0), limit ?? 1))
        }
    }
}

extension LevelSlider {
    private func isMuteTap(_ drag: DragGesture.Value) -> Bool {
        toggleMute != nil && drag.startLocation.x < height && abs(drag.translation.width) < 3
    }
}

private struct LimitZone: View {
    var body: some View {
        Canvas { context, size in
            var stripes = Path()
            var x = -size.height
            while x < size.width {
                stripes.move(to: CGPoint(x: x, y: size.height))
                stripes.addLine(to: CGPoint(x: x + size.height, y: 0))
                x += 6
            }
            context.stroke(stripes, with: .color(.primary.opacity(0.28)), lineWidth: 1.5)
        }
    }
}
