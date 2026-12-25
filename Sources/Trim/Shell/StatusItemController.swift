import AppKit
import Combine
import SwiftUI

private final class PanelWindow: NSPanel {
    override var canBecomeKey: Bool { true }
}

private final class PanelHostingView: NSHostingView<AnyView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private final class Chrome: ObservableObject {
    @Published var height: CGFloat = 0
}

private struct PanelChrome<Content: View>: View {
    @ObservedObject var chrome: Chrome
    let content: Content
    let contentDidResize: (CGSize) -> Void

    static var margin: EdgeInsets { EdgeInsets(top: 0, leading: 20, bottom: 36, trailing: 20) }
    private let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

    var body: some View {
        content
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGSize.self, of: \.size, action: contentDidResize)
            .background(alignment: .top) {
                Color.clear.frame(height: chrome.height).glassEffect(.regular, in: shape)
            }
            .mask(alignment: .top) { shape.frame(height: chrome.height) }
            .compositingGroup()
            .shadow(color: .black.opacity(0.22), radius: 16, y: 8)
            .padding(Self.margin)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

final class StatusItemController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let panel = PanelWindow(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    private let hosting = PanelHostingView(rootView: AnyView(EmptyView()))
    private let chrome = Chrome()
    private let quickMenu: () -> NSMenu
    private let didShow: () -> Void
    private let didHide: () -> Void
    private var subscription: AnyCancellable?
    private var monitors: [Any] = []
    private var isShown = false
    private var contentSize = CGSize.zero
    private var pendingShrink: DispatchWorkItem?

    private static let gap: CGFloat = 6
    private static let screenMargin: CGFloat = 8
    private static let arrivalDrop: CGFloat = 6

    init(status: StatusStore, awake: AwakeStore, panel content: some View, quickMenu: @escaping () -> NSMenu, didShow: @escaping () -> Void, didHide: @escaping () -> Void) {
        self.quickMenu = quickMenu
        self.didShow = didShow
        self.didHide = didHide
        super.init()
        item.autosaveName = "TrimStatus"

        hosting.rootView = AnyView(PanelChrome(chrome: chrome, content: content) { [weak self] size in
            self?.contentDidResize(size)
        })
        panel.contentView = hosting
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovable = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]

        guard let button = item.button else { return }
        button.target = self
        button.action = #selector(clicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.imagePosition = .imageOnly
        subscription = status.$status.combineLatest(status.throughput, awake.$state.map(\.isOn))
            .removeDuplicates { $0.0 == $1.0 && $0.1?.labels == $1.1?.labels && $0.2 == $1.2 }
            .sink { [weak self] in self?.render($0, $1, $2) }
    }

    private func render(_ status: Status, _ throughput: Throughput?, _ awake: Bool) {
        let image = Glyph.menuBarImage(status, throughput: throughput, awake: awake)
        item.button?.image = image
        item.button?.setAccessibilityLabel(image.accessibilityDescription)
    }

    func setShown(_ shown: Bool) {
        if shown != isShown { toggle() }
    }

    @objc private func clicked() {
        NSApp.currentEvent?.type == .rightMouseUp ? showQuickMenu() : toggle()
    }

    private func toggle() {
        isShown ? hide() : show()
    }

    private func showQuickMenu() {
        if isShown { hide() }
        item.menu = quickMenu()
        item.button?.performClick(nil)
        item.menu = nil
    }

    private func show() {
        didShow()
        if contentSize == .zero { contentSize = hosting.fittingSize }
        chrome.height = contentSize.height
        guard let frame = windowFrame(contentHeight: contentSize.height) else { return }
        isShown = true
        panel.setFrame(frame.offsetBy(dx: 0, dy: Self.arrivalDrop), display: false)
        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Motion.duration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
            panel.animator().setFrame(frame, display: true)
        }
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
        isShown = false
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Motion.duration / 2
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            guard let self, !self.isShown else { return }
            self.panel.orderOut(nil)
            self.didHide()
        })
    }

    private func contentDidResize(_ size: CGSize) {
        let grows = size.height > contentSize.height
        contentSize = size
        guard isShown else {
            chrome.height = size.height
            return
        }
        withAnimation(Motion.spring) { chrome.height = size.height }
        pendingShrink?.cancel()
        if grows {
            fitWindow()
        } else {
            let shrink = DispatchWorkItem { [weak self] in self?.fitWindow() }
            pendingShrink = shrink
            DispatchQueue.main.asyncAfter(deadline: .now() + Motion.duration, execute: shrink)
        }
    }

    private func fitWindow() {
        guard isShown, let frame = windowFrame(contentHeight: contentSize.height), frame != panel.frame else { return }
        panel.setFrame(frame, display: true)
    }

    private func windowFrame(contentHeight: CGFloat) -> NSRect? {
        guard let anchorWindow = item.button?.window, let screen = anchorWindow.screen ?? NSScreen.main else { return nil }
        let margin = PanelChrome<EmptyView>.margin
        let width = contentSize.width + margin.leading + margin.trailing
        let height = contentHeight + margin.top + margin.bottom
        let anchor = anchorWindow.frame
        let visible = screen.visibleFrame
        let panelX = min(max(anchor.midX - contentSize.width / 2, visible.minX + Self.screenMargin), visible.maxX - contentSize.width - Self.screenMargin)
        return NSRect(x: panelX - margin.leading, y: anchor.minY - Self.gap - height, width: width, height: height)
    }
}
