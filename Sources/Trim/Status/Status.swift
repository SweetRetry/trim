import Foundation

enum PowerSource: Equatable {
    case battery
    case adapter(charging: Bool)
}

struct Power: Equatable {
    var level: Int
    var source: PowerSource
    var lowPowerMode: Bool
    var minutesRemaining: Int?

    var onAdapter: Bool {
        if case .adapter = source { return true }
        return false
    }

    var tone: Tone {
        if level <= 20 && !onAdapter { return .critical }
        if lowPowerMode { return .saving }
        return .normal
    }

    enum Tone { case normal, critical, saving }
}

enum WiFi: Equatable {
    case off
    case disconnected
    case connected(bars: Int, ssid: String?)

    var bars: Int {
        if case .connected(let bars, _) = self { return bars }
        return 0
    }

    static func bars(rssi: Int) -> Int {
        switch rssi {
        case (-60)...: return 3
        case (-70)...: return 2
        default: return 1
        }
    }
}

struct Status: Equatable {
    var power: Power?
    var wifi: WiFi

    var accessibilityLabel: String {
        let battery = power.map { "电量 \($0.level)%" + ($0.onAdapter ? "，已接电源" : "") } ?? "无电池"
        let network: String
        switch wifi {
        case .off: network = "Wi‑Fi 已关闭"
        case .disconnected: network = "Wi‑Fi 未连接"
        case .connected(let bars, _): network = "Wi‑Fi 信号" + ["", "弱", "中", "强"][bars]
        }
        return battery + "，" + network
    }
}
