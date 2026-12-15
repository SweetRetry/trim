import CoreGraphics
import Foundation

enum BuiltInBrightness {
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias Register = @convention(c) (CGDirectDisplayID, UnsafeRawPointer?, CFNotificationCallback) -> Int32

    private static let framework = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)
    private static let get = unsafeBitCast(dlsym(framework, "DisplayServicesGetBrightness"), to: Get.self)
    private static let set = unsafeBitCast(dlsym(framework, "DisplayServicesSetBrightness"), to: Set.self)
    private static let register = unsafeBitCast(dlsym(framework, "DisplayServicesRegisterForBrightnessChangeNotifications"), to: Register.self)
    fileprivate nonisolated(unsafe) static var observers: [CGDirectDisplayID: () -> Void] = [:]

    static func read(_ id: CGDirectDisplayID) -> Double? {
        var level: Float = 0
        return get(id, &level) == 0 ? Double(level) : nil
    }

    static func write(_ id: CGDirectDisplayID, _ level: Double) {
        _ = set(id, Float(level))
    }

    static func observe(_ id: CGDirectDisplayID, _ onChange: @escaping () -> Void) {
        guard observers.updateValue(onChange, forKey: id) == nil else { return }
        _ = register(id, UnsafeRawPointer(bitPattern: UInt(id)), brightnessChanged)
    }
}

private let brightnessChanged: CFNotificationCallback = { _, observer, _, _, _ in
    let id = CGDirectDisplayID(UInt(bitPattern: observer))
    DispatchQueue.main.async { BuiltInBrightness.observers[id]?() }
}
