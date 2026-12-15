import CoreAudio

struct InputDevice: Identifiable, Equatable {
    let id: AudioDeviceID
    let uid: String
    let name: String
    var isMuted: Bool?

    var canMute: Bool { isMuted != nil }
}

extension InputDevice {
    init?(id: AudioDeviceID) {
        guard !Hardware.list(id, kAudioDevicePropertyStreams, Hardware.input, of: AudioStreamID.self).isEmpty,
              Hardware.read(id, kAudioDevicePropertyDeviceCanBeDefaultDevice, Hardware.input, as: UInt32.self) == 1,
              Hardware.read(id, kAudioDevicePropertyIsHidden, as: UInt32.self) != 1,
              let uid = Hardware.string(id, kAudioDevicePropertyDeviceUID), !uid.hasPrefix(MixerEngine.deviceUIDPrefix),
              let name = Hardware.string(id, kAudioObjectPropertyName)
        else { return nil }
        self.init(id: id, uid: uid, name: name, isMuted: Self.readMute(id))
    }

    static func readMute(_ id: AudioDeviceID) -> Bool? {
        Hardware.read(id, kAudioDevicePropertyMute, Hardware.input, as: UInt32.self).map { $0 == 1 }
    }
}
