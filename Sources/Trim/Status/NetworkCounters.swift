import Darwin
import Foundation

struct Throughput: Equatable {
    var down: Double
    var up: Double

    var labels: [String] { [Self.label(up) + "↑", Self.label(down) + "↓"] }

    static func label(_ bytesPerSecond: Double) -> String {
        let kilobytes = bytesPerSecond / 1024
        let (value, unit) = kilobytes < 1000 ? (kilobytes, "K") : (kilobytes / 1024, "M")
        return String(format: value < 10 ? "%.1f" : "%.0f", value) + "\(unit)/s"
    }
}

struct NetworkCounters {
    var received: UInt64
    var sent: UInt64
    var time: TimeInterval

    static func read() -> NetworkCounters {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var length = 0
        var counters = NetworkCounters(received: 0, sent: 0, time: ProcessInfo.processInfo.systemUptime)
        guard sysctl(&mib, 6, nil, &length, nil, 0) == 0 else { return counters }
        var buffer = [UInt8](repeating: 0, count: length)
        guard sysctl(&mib, 6, &buffer, &length, nil, 0) == 0 else { return counters }
        buffer.withUnsafeBytes { raw in
            var offset = 0
            while offset + 4 <= length {
                let messageLength = Int(raw.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
                guard messageLength > 0 else { break }
                if Int32(raw[offset + 3]) == RTM_IFINFO2, messageLength >= MemoryLayout<if_msghdr2>.size {
                    let message = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                    if isPhysical(index: message.ifm_index) {
                        counters.received += message.ifm_data.ifi_ibytes
                        counters.sent += message.ifm_data.ifi_obytes
                    }
                }
                offset += messageLength
            }
        }
        return counters
    }

    private static func isPhysical(index: UInt16) -> Bool {
        var name = [CChar](repeating: 0, count: Int(IFNAMSIZ))
        return if_indextoname(UInt32(index), &name) != nil && String(cString: name).hasPrefix("en")
    }

    func rate(since earlier: NetworkCounters) -> Throughput {
        let seconds = max(time - earlier.time, 0.001)
        return Throughput(
            down: Double(received >= earlier.received ? received - earlier.received : 0) / seconds,
            up: Double(sent >= earlier.sent ? sent - earlier.sent : 0) / seconds
        )
    }
}
