import SwiftUI

extension Font {
    static let trimTitle = Font.system(size: 13, weight: .semibold)
    static let trimBody = Font.system(size: 12)
    static let trimDetail = Font.system(size: 11)
    static let trimMicro = Font.system(size: 9, weight: .semibold)
    static let trimSymbol = Font.system(size: 12, weight: .semibold)
    static let trimHUDSymbol = Font.system(size: 15, weight: .semibold)
}

enum Motion {
    static let duration = 0.16
    static let spring = Animation.snappy(duration: duration)
    static let page = Animation.snappy(duration: 0.24)
}

enum SystemSettings {
    static func open(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:" + pane) { NSWorkspace.shared.open(url) }
    }
}

struct Card<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct Chevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.trimMicro)
            .foregroundStyle(.secondary)
    }
}

struct ChipButton: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.trimDetail)
                .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(isOn ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary.opacity(0.08)), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct NavigationRow<Leading: View, Trailing: View>: View {
    let title: String
    var font = Font.trimBody
    let action: () -> Void
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                leading
                Text(title).font(font).lineLimit(1)
                Spacer(minLength: 0)
                trailing
                Chevron()
            }
            .hoverHighlight()
        }
        .buttonStyle(.plain)
    }
}

struct ChoiceRow: View {
    let symbol: String
    let title: String
    var detail: String?
    var isSelected = false
    var opensElsewhere = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.trimSymbol)
                    .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                    .frame(width: 24, height: 24)
                    .background(isSelected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary.opacity(0.1)), in: Circle())
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.trimBody).lineLimit(1)
                    if let detail { Text(detail).font(.trimDetail).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 0)
                if isSelected {
                    Image(systemName: "checkmark").font(.trimMicro).foregroundStyle(.tint)
                } else if opensElsewhere {
                    Image(systemName: "arrow.up.forward").font(.trimMicro).foregroundStyle(.tertiary)
                }
            }
            .hoverHighlight()
        }
        .buttonStyle(.plain)
    }
}

struct PageHeader<Trailing: View>: View {
    let title: String
    let back: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack {
            Button(action: back) {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left").font(.trimSymbol)
                    Text(title).font(.trimTitle)
                }
                .hoverHighlight()
            }
            .buttonStyle(.plain)
            Spacer()
            trailing
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }
}

extension PageHeader where Trailing == EmptyView {
    init(title: String, back: @escaping () -> Void) {
        self.init(title: title, back: back) { EmptyView() }
    }
}

struct FooterButton: View {
    let title: String
    var symbol: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if let symbol { Label(title, systemImage: symbol) } else { Text(title) }
            }
            .font(.trimDetail)
            .foregroundStyle(.secondary)
            .hoverHighlight()
        }
        .buttonStyle(.plain)
    }
}

private final class HoverState: ObservableObject {
    @Published var isHovered = false
}

private struct HoverHighlight: ViewModifier {
    @StateObject private var hover = HoverState()

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        content
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(hover.isHovered ? AnyShapeStyle(.primary.opacity(0.07)) : AnyShapeStyle(.clear), in: shape)
            .background(HoverTracker { isHovered in
                if hover.isHovered != isHovered { hover.isHovered = isHovered }
            })
            .contentShape(shape)
            .padding(.horizontal, -6)
    }
}

private struct HoverTracker: NSViewRepresentable {
    let onChange: (Bool) -> Void

    func makeNSView(context: Context) -> TrackingView {
        let view = TrackingView()
        view.onChange = onChange
        return view
    }

    func updateNSView(_ view: TrackingView, context: Context) {
        view.onChange = onChange
    }

    final class TrackingView: NSView {
        var onChange: (Bool) -> Void = { _ in }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        }

        override func mouseEntered(with event: NSEvent) { onChange(true) }
        override func mouseExited(with event: NSEvent) { onChange(containsPointer) }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        private var containsPointer: Bool {
            guard let window else { return false }
            return bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil))
        }
    }
}

extension View {
    func hoverHighlight() -> some View { modifier(HoverHighlight()) }
}

struct IconToggle: View {
    let symbol: String
    var level: Double?
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol, variableValue: level)
                .font(.trimSymbol)
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                .frame(width: 24, height: 24)
                .background(isOn ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary.opacity(0.1)), in: Circle())
        }
        .buttonStyle(.plain)
    }
}

struct LevelSlider: View {
    let value: Double
    var limit: Double?
    let symbol: String
    var height: CGFloat = 24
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
                    .font(.trimSymbol)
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
            .overlay(ScrollAdjuster(value: value) { onChange(min($0, limit ?? 1)) }.allowsHitTesting(false))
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

private struct ScrollAdjuster: NSViewRepresentable {
    let value: Double
    let onChange: (Double) -> Void

    func makeNSView(context: Context) -> ScrollView { ScrollView() }

    func updateNSView(_ view: ScrollView, context: Context) {
        view.value = value
        view.onChange = onChange
    }

    final class ScrollView: NSView {
        var value = 0.0
        var onChange: (Double) -> Void = { _ in }
        private var level = 0.0
        private var lastScroll: TimeInterval = 0
        private var monitor: Any?

        private static let pause: TimeInterval = 0.3
        private static let trackpadTravel = 250.0
        private static let wheelTravel = 25.0

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            monitor.map(NSEvent.removeMonitor)
            monitor = window == nil ? nil : NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                guard let self, event.window === self.window, self.bounds.contains(self.convert(event.locationInWindow, from: nil)) else { return event }
                self.adjust(by: event)
                return nil
            }
        }

        private func adjust(by event: NSEvent) {
            guard event.momentumPhase.isEmpty else { return }
            let towardsTopRight = event.scrollingDeltaY - event.scrollingDeltaX
            let travel = event.hasPreciseScrollingDeltas ? Self.trackpadTravel : Self.wheelTravel
            if event.timestamp - lastScroll > Self.pause { level = value }
            lastScroll = event.timestamp
            level = min(max(level + (event.isDirectionInvertedFromDevice ? -towardsTopRight : towardsTopRight) / travel, 0), 1)
            onChange(level)
        }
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
