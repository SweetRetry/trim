import SwiftUI

struct StatusSection: View {
    let status: Status
    let canReadNetworkName: Bool
    let setWiFi: (Bool) -> Void
    let requestNetworkName: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if let power = status.power {
                Card { battery(power).frame(maxHeight: .infinity, alignment: .top) }
            }
            Card { wifi.frame(maxHeight: .infinity, alignment: .top) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func battery(_ power: Power) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: symbol(power))
                    .font(.system(size: 13, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(color(power.tone))
                    .frame(width: 26, height: 26)
                Text("\(power.level)%")
                    .font(.headline)
                    .monospacedDigit()
                    .foregroundStyle(color(power.tone))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(detail(power)).font(.caption).foregroundStyle(.secondary)
                if power.lowPowerMode {
                    Text("低电量模式").font(.caption).foregroundStyle(.yellow)
                }
            }
        }
    }

    private var wifi: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                IconToggle(symbol: status.wifi == .off ? "wifi.slash" : "wifi", isOn: status.wifi != .off) { setWiFi(status.wifi == .off) }
                    .help(status.wifi == .off ? "打开 Wi‑Fi" : "关闭 Wi‑Fi")
                Text(networkName ?? "Wi‑Fi").font(.headline).lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 2) {
                Group {
                    switch status.wifi {
                    case .off:
                        Text("已关闭")
                    case .disconnected:
                        Text("未连接")
                    case .connected(let bars, let ssid):
                        HStack(spacing: 4) {
                            if ssid == nil && !canReadNetworkName {
                                Button("显示网络名称", action: requestNetworkName).buttonStyle(.link).foregroundStyle(.tint)
                                Text("·")
                            }
                            Text("信号" + ["", "弱", "中", "强"][bars]).fixedSize()
                        }
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }

    private var networkName: String? {
        if case .connected(_, let ssid?) = status.wifi { return ssid }
        return nil
    }

    private func symbol(_ power: Power) -> String {
        if power.source == .adapter(charging: true) { return "battery.100percent.bolt" }
        switch power.level {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }

    private func color(_ tone: Power.Tone) -> Color {
        switch tone {
        case .normal: .primary
        case .critical: .red
        case .saving: .yellow
        }
    }

    private func detail(_ power: Power) -> String {
        switch (power.source, power.minutesRemaining) {
        case (.battery, let minutes?): "剩余约 " + duration(minutes)
        case (.battery, nil): "正在估算剩余时间"
        case (.adapter(charging: true), let minutes?): "充满还需 " + duration(minutes)
        case (.adapter(charging: true), nil): "正在充电"
        case (.adapter(charging: false), _): "已接电源"
        }
    }

    private func duration(_ minutes: Int) -> String {
        minutes < 60 ? "\(minutes) 分钟" : "\(minutes / 60) 小时 \(minutes % 60) 分钟"
    }
}
