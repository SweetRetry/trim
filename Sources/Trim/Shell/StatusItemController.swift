import AppKit
import Combine
import SwiftUI

private final class PanelWindow: NSPanel {
    override var canBecomeKey: Bool { true }
}

private final class PanelHostingView: NSHostingView<AnyView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class StatusItemController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let panel = PanelWindow(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    private let hosting = PanelHostingView(rootView: AnyView(EmptyView()))
    private let status: StatusStore
    private var subscription: AnyCancellable?
    private var appearanceObservation: NSKeyValueObservation?
    private var monitors: [Any] = []

    private static let gap: CGFloat = 6
    private static let screenMargin: CGFloat = 8

    init(status: StatusStore, panel content: some View) {
        self.status = status
        super.init()
        item.autosaveName = "TrimStatus"

        hosting.rootView = AnyView(content.onGeometryChange(for: CGSize.self, of: \.size) { [weak self] _ in
            self?.place()
        })
        let glass = NSGlassEffectView()
        glass.cornerRadius = 22
        glass.contentView = hosting
        panel.contentView = glass
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovable = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]

        guard let button = item.button else { return }
        button.target = self
        button.action = #selector(toggle)
        button.imagePosition = .imageOnly
        subscription = status.$status.removeDuplicates().sink { [weak self] in self?.render($0) }
        appearanceObservation = button.observe(\.effectiveAppearance) { [weak self] _, _ in
            guard let self else { return }
            self.render(self.status.status)
        }
    }

    private func render(_ status: Status) {
        item.button?.image = Glyph.image(status)
        item.button?.setAccessibilityLabel(status.accessibilityLabel)
    }

    @objc private func toggle() {
        panel.isVisible ? hide() : show()
    }

    private func show() {
        status.refresh()
        place()
        panel.makeKeyAndOrderFront(nil)
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in self?.hide() },
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard event.keyCode == 53 else { return event }
                self?.hide()
                return nil
            },
        ].compactMap { $0 }
    }

    private func hide() {
        panel.orderOut(nil)
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
    }

    private func place() {
        guard let anchorWindow = item.button?.window, let screen = anchorWindow.screen ?? NSScreen.main else { return }
        let size = hosting.fittingSize
        let anchor = anchorWindow.frame
        let visible = screen.visibleFrame
        let x = min(max(anchor.midX - size.width / 2, visible.minX + Self.screenMargin), visible.maxX - size.width - Self.screenMargin)
        panel.setFrame(NSRect(x: x, y: anchor.minY - Self.gap - size.height, width: size.width, height: size.height), display: true)
    }
}
