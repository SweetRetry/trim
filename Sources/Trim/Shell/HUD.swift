import AppKit
import SwiftUI

private final class HUDModel: ObservableObject {
    @Published var symbol = ""
    @Published var level: Double?
    @Published var message = ""
}

struct HUDView: View {
    let symbol: String
    let level: Double?
    let message: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol, variableValue: level)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 22)
            if let level {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.primary.opacity(0.15))
                        Capsule().fill(.primary).frame(width: max(proxy.size.height, proxy.size.width * level))
                    }
                }
                .frame(width: 150, height: 6)
            } else {
                Text(message).font(.callout.weight(.medium))
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 40)
        .glassEffect(.regular, in: .capsule)
        .padding(8)
    }
}

private struct HUDHost: View {
    @ObservedObject var model: HUDModel
    var body: some View { HUDView(symbol: model.symbol, level: model.level, message: model.message) }
}

final class HUD {
    private let model = HUDModel()
    private var fade: DispatchWorkItem?
    private lazy var hosting = NSHostingView(rootView: HUDHost(model: model))
    private lazy var panel: NSPanel = {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .screenSaver
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = hosting
        return panel
    }()

    private static let visibleSeconds = 1.3
    private static let inset: CGFloat = 8

    func show(symbol: String, level: Double, on screen: NSScreen?) {
        present(symbol: symbol, level: level, message: "", on: screen, seconds: Self.visibleSeconds)
    }

    func show(symbol: String, message: String) {
        present(symbol: symbol, level: nil, message: message, on: nil, seconds: 4)
    }

    private func present(symbol: String, level: Double?, message: String, on screen: NSScreen?, seconds: Double) {
        model.symbol = symbol
        model.level = level
        model.message = message
        guard let visible = (screen ?? NSScreen.main)?.visibleFrame else { return }
        let size = hosting.fittingSize
        panel.setFrame(NSRect(x: visible.maxX - size.width - Self.inset, y: visible.maxY - size.height - Self.inset, width: size.width, height: size.height), display: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless()

        fade?.cancel()
        let fade = DispatchWorkItem { [panel] in
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.25
                panel.animator().alphaValue = 0
            }, completionHandler: {
                if panel.alphaValue == 0 { panel.orderOut(nil) }
            })
        }
        self.fade = fade
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: fade)
    }
}
