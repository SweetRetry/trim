import CoreGraphics
import IOKit.ps
import IOKit.pwr_mgt

enum LidSleep {
    private static let powerManagement = IOPMFindPowerManagement(mach_port_t(MACH_PORT_NULL))

    static func prevent() { setPrevented(true) }

    static func handBackToSystem() { setPrevented(systemKeepsRunningWithLidClosed) }

    private static var systemKeepsRunningWithLidClosed: Bool {
        isOnAdapter && hasExternalDisplay
    }

    private static var isOnAdapter: Bool {
        IOPSGetProvidingPowerSourceType(nil)?.takeUnretainedValue() as String? == kIOPMACPowerKey
    }

    private static var hasExternalDisplay: Bool {
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        CGGetOnlineDisplayList(UInt32(displays.count), &displays, &count)
        return displays.prefix(Int(count)).contains { CGDisplayIsBuiltin($0) == 0 }
    }

    private static func setPrevented(_ prevented: Bool) {
        var input: UInt64 = prevented ? 1 : 0
        IOConnectCallScalarMethod(powerManagement, UInt32(kPMSetClamshellSleepState), &input, 1, nil, nil)
    }
}
