import Foundation

enum AwakeMode: String, CaseIterable {
    case system
    case display

    var title: String {
        switch self {
        case .system: "保持运行"
        case .display: "保持运行和亮屏"
        }
    }

    var detail: String {
        switch self {
        case .system: "屏幕照常熄灭，任务不中断"
        case .display: "屏幕不熄灭"
        }
    }

    var symbol: String {
        switch self {
        case .system: "cpu"
        case .display: "sun.max.fill"
        }
    }
}

enum AwakeDuration: Int, CaseIterable {
    case halfHour = 30
    case hour = 60
    case twoHours = 120
    case fourHours = 240
    case unlimited = 0

    var interval: TimeInterval? { self == .unlimited ? nil : TimeInterval(rawValue * 60) }

    var label: String {
        switch self {
        case .halfHour: "30 分钟"
        case .hour: "1 小时"
        case .twoHours: "2 小时"
        case .fourHours: "4 小时"
        case .unlimited: "不限"
        }
    }
}

struct AwakeState: Equatable {
    enum Activity: Equatable {
        case off
        case untilStopped
        case until(Date)
    }

    var mode = AwakeMode.system
    var duration = AwakeDuration.hour
    var activity = Activity.off

    var isOn: Bool { activity != .off }

    var summary: String {
        switch activity {
        case .off: "已关闭"
        case .untilStopped: modeLabel + " · 不限时"
        case .until(let end): modeLabel + " · 到 " + end.formatted(date: .omitted, time: .shortened)
        }
    }

    private var modeLabel: String { mode == .display ? "亮屏" : "允许熄屏" }
}
