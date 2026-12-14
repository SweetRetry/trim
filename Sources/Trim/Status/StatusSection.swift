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
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text("电池").font(.headline)
                Spacer()
                Text("\(power.level)%")
                    .font(.system(size: 17, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(color(power.tone))
            }
            Text(detail(power)).font(.caption).foregroundStyle(.secondary)
            if power.lowPowerMode {
                Text("低电量模式").font(.caption).foregroundStyle(.yellow)
            }
        }
    }

    private var wifi: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text("Wi‑Fi").font(.headline)
                Spacer()
                Toggle("Wi‑Fi", isOn: Binding(get: { status.wifi != .off }, set: setWiFi))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
            }
            Group {
                switch status.wifi {
                case .off:
                    Text("已关闭")
                case .disconnected:
                    Text("未连接")
                case .connected(let bars, let ssid):
                    HStack(spacing: 4) {
                        if let ssid {
                            Text(ssid).lineLimit(1)
                        } else if canReadNetworkName {
                            Text("已连接")
                        } else {
                            Button("显示网络名称", action: requestNetworkName).buttonStyle(.link).foregroundStyle(.tint)
                        }
                        Text("· 信号" + ["", "弱", "中", "强"][bars]).fixedSize()
                    }
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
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
