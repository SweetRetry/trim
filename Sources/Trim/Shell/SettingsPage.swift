import SwiftUI

struct SettingsPage: View {
    let opensAtLogin: Bool
    let mediaKeys: MediaKeys.State
    let setOpensAtLogin: (Bool) -> Void
    let setMediaKeys: (Bool) -> Void
    let back: () -> Void

    private static let panes = [
        ("声音设置", "speaker.wave.2.fill", "com.apple.Sound-Settings.extension"),
        ("显示器设置", "display", "com.apple.Displays-Settings.extension"),
        ("电池设置", "battery.75percent", "com.apple.Battery-Settings.extension"),
        ("网络设置", "network", "com.apple.wifi-settings-extension"),
    ]

    var body: some View {
        VStack(spacing: 6) {
            PageHeader(title: "设置", back: back)
            Card {
                switchRow("登录时打开", isOn: opensAtLogin, set: setOpensAtLogin)
                switchRow("媒体键控制外接显示器", isOn: mediaKeys != .off, set: setMediaKeys)
                if mediaKeys == .needsPermission {
                    HStack(spacing: 4) {
                        Text("需要辅助功能权限").foregroundStyle(.secondary)
                        Button("去设置") { SystemSettings.open("com.apple.preference.security?Privacy_Accessibility") }.buttonStyle(.link)
                    }
                    .font(.trimDetail)
                }
            }
            Card {
                VStack(spacing: 0) {
                    ForEach(Self.panes, id: \.0) { title, symbol, pane in
                        ChoiceRow(symbol: symbol, title: title, opensElsewhere: true) { SystemSettings.open(pane) }
                    }
                }
            }
            HStack {
                Spacer()
                FooterButton(title: "退出 Trim") { NSApp.terminate(nil) }
            }
            .padding(.horizontal, 8)
        }
    }

    private func switchRow(_ title: String, isOn: Bool, set: @escaping (Bool) -> Void) -> some View {
        Toggle(isOn: Binding(get: { isOn }, set: set)) {
            Text(title).font(.trimBody).frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .controlSize(.mini)
    }
}
