import Foundation
import IOBluetooth

struct HeadphoneBattery: Equatable {
    var left: Int?
    var right: Int?
    var caseLevel: Int?

    var lowest: Int? { [left, right].compactMap { $0 }.min() }

    static func read(deviceUID uid: String) -> HeadphoneBattery? {
        guard let address = uid.split(separator: ":").first, let device = IOBluetoothDevice(addressString: String(address)) else { return nil }
        func level(_ key: String) -> Int? {
            guard device.responds(to: Selector((key))), let value = device.value(forKey: key) as? Int, value > 0 else { return nil }
            return value
        }
        let battery = HeadphoneBattery(left: level("batteryPercentLeft") ?? level("batteryPercentSingle"), right: level("batteryPercentRight"), caseLevel: level("batteryPercentCase"))
        return battery == HeadphoneBattery() ? nil : battery
    }
}
