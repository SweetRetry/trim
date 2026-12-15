import SwiftUI

struct StatusSection: View {
    let status: Status
    let canReadNetworkName: Bool
    var throughput: Throughput?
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
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Image(systemName: symbol(power))
                    .font(.trimTitle)
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(color(power.tone))
                    .frame(width: 24, height: 24)
                Text("\(power.level)%")
                    .font(.trimTitle)
                    .monospacedDigit()
                    .foregroundStyle(color(power.tone))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(detail(power)).font(.trimDetail).foregroundStyle(.secondary)
                if power.lowPowerMode {
                    Text("低电量模式").font(.trimDetail).foregroundStyle(.yellow)
                }
            }
        }
    }

    private var wifi: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                IconToggle(symbol: status.wifi == .off ? "wifi.slash" : "wifi", level: status.wifi == .off ? nil : Double(status.wifi.bars) / 3, isOn: status.wifi != .off) { setWiFi(status.wifi == .off) }
                    .help(status.wifi == .off ? "打开 Wi‑Fi" : "关闭 Wi‑Fi")
                    .accessibilityValue(signalDescription)
                Text(networkName ?? "Wi‑Fi").font(.trimTitle).lineLimit(1)
            }
            Group {
                switch status.wifi {
                case .off:
                    Text("已关闭")
                case .disconnected:
                    Text("未连接")
                case .connected(_, let ssid) where ssid == nil && !canReadNetworkName:
                    Button("显示网络名称", action: requestNetworkName).buttonStyle(.link).foregroundStyle(.tint)
                case .connected:
                    if let throughput {
                        HStack(spacing: 8) {
                            Label(Throughput.label(throughput.down), systemImage: "arrow.down")
                            Label(Throughput.label(throughput.up), systemImage: "arrow.up")
                        }
                        .labelStyle(RateLabelStyle())
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                    }
                }
            }
            .font(.trimDetail)
            .foregroundStyle(.secondary)
        }
    }

    private var signalDescription: String {
        status.wifi == .off ? "已关闭" : "信号" + ["无", "弱", "中", "强"][status.wifi.bars]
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

private struct RateLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 2) {
            configuration.icon.font(.trimMicro)
            configuration.title
        }
    }
}
