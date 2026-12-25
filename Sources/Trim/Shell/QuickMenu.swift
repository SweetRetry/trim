import AppKit

enum QuickMenu {
    static func make(awake: AwakeStore, input: InputStore, openSettings: @escaping () -> Void) -> NSMenu {
        let menu = NSMenu()
        menu.addItem(.sectionHeader(title: "保持唤醒"))
        for duration in AwakeDuration.allCases {
            let isCurrent = awake.state.isOn && awake.state.duration == duration
            menu.addItem(ActionItem(duration.label, isOn: isCurrent) {
                awake.setDuration(duration)
                awake.setOn(true)
            })
        }
        if awake.state.isOn {
            menu.addItem(ActionItem("结束（\(awake.state.summary(at: .now))）") { awake.setOn(false) })
        }
        if let microphone = input.state.current, let isMuted = microphone.isMuted {
            menu.addItem(.separator())
            menu.addItem(ActionItem("麦克风静音", isOn: isMuted) { input.setMuted(!isMuted) })
        }
        menu.addItem(.separator())
        menu.addItem(ActionItem("设置", action: openSettings))
        menu.addItem(ActionItem("退出 Trim") { NSApp.terminate(nil) })
        return menu
    }
}

private final class ActionItem: NSMenuItem {
    private let run: () -> Void

    init(_ title: String, isOn: Bool = false, action run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(choose), keyEquivalent: "")
        target = self
        state = isOn ? .on : .off
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError() }

    @objc private func choose() { run() }
}
