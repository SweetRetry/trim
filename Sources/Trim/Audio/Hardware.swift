import CoreAudio
import Foundation

enum Hardware {
    static let system = AudioObjectID(kAudioObjectSystemObject)
    static let global = kAudioObjectPropertyScopeGlobal
    static let output = kAudioDevicePropertyScopeOutput
    static let input = kAudioDevicePropertyScopeInput
    static let virtualMainVolume: AudioObjectPropertySelector = 0x766D_7663

    static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func read<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = global, as type: T.Type = T.self) -> T? {
        var address = address(selector, scope)
        guard AudioObjectHasProperty(object, &address) else { return nil }
        var size = UInt32(MemoryLayout<T>.size)
        let value = UnsafeMutablePointer<T>.allocate(capacity: 1)
        defer { value.deallocate() }
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, value) == noErr else { return nil }
        return value.pointee
    }

    static func string(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = global) -> String? {
        read(object, selector, scope, as: Unmanaged<CFString>?.self)??.takeRetainedValue() as String?
    }

    static func list<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = global, of type: T.Type = T.self) -> [T] {
        var address = address(selector, scope)
        var size = UInt32(0)
        guard AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        let count = Int(size) / MemoryLayout<T>.stride
        let values = UnsafeMutablePointer<T>.allocate(capacity: count)
        defer { values.deallocate() }
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, values) == noErr else { return [] }
        return Array(UnsafeBufferPointer(start: values, count: Int(size) / MemoryLayout<T>.stride))
    }

    @discardableResult
    static func write<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = global, _ value: T) -> Bool {
        var address = address(selector, scope)
        var value = value
        return AudioObjectSetPropertyData(object, &address, 0, nil, UInt32(MemoryLayout<T>.size), &value) == noErr
    }
}

final class PropertyListener {
    private let object: AudioObjectID
    private var address: AudioObjectPropertyAddress
    fileprivate let handler: () -> Void

    init(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = Hardware.global, handler: @escaping () -> Void) {
        self.object = object
        self.address = Hardware.address(selector, scope)
        self.handler = handler
        AudioObjectAddPropertyListener(object, &address, propertyChanged, Unmanaged.passUnretained(self).toOpaque())
    }

    deinit {
        AudioObjectRemovePropertyListener(object, &address, propertyChanged, Unmanaged.passUnretained(self).toOpaque())
    }
}

private let propertyChanged: AudioObjectPropertyListenerProc = { _, _, _, context in
    if let context { Unmanaged<PropertyListener>.fromOpaque(context).takeUnretainedValue().handler() }
    return noErr
}
