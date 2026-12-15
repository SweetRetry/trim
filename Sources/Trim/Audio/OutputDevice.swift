import CoreAudio
import Foundation

struct OutputDevice: Identifiable, Equatable {
    enum Kind: Equatable { case speaker, headphones, display, other }

    let id: AudioDeviceID
    let uid: String
    let name: String
    let kind: Kind
    var volume: Float?
    var isMuted = false
    var battery: HeadphoneBattery?

    var symbol: String {
        switch kind {
        case .speaker: "laptopcomputer"
        case .headphones: name.localizedCaseInsensitiveContains("airpods") ? "airpods" : "headphones"
        case .display: "display"
        case .other: "hifispeaker.fill"
        }
    }
}

extension OutputDevice {
    private static let headphoneJack: UInt32 = 0x6864_706E

    init?(id: AudioDeviceID) {
        guard !Hardware.list(id, kAudioDevicePropertyStreams, Hardware.output, of: AudioStreamID.self).isEmpty,
              Hardware.read(id, kAudioDevicePropertyDeviceCanBeDefaultDevice, Hardware.output, as: UInt32.self) == 1,
              Hardware.read(id, kAudioDevicePropertyIsHidden, as: UInt32.self) != 1,
              let uid = Hardware.string(id, kAudioDevicePropertyDeviceUID), !uid.hasPrefix(MixerEngine.deviceUIDPrefix),
              let name = Hardware.string(id, kAudioObjectPropertyName)
        else { return nil }

        let kind: Kind
        var battery: HeadphoneBattery?
        switch Hardware.read(id, kAudioDevicePropertyTransportType, as: UInt32.self) {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
            kind = .headphones
            battery = HeadphoneBattery.read(deviceUID: uid)
        case kAudioDeviceTransportTypeDisplayPort, kAudioDeviceTransportTypeHDMI:
            kind = .display
        case kAudioDeviceTransportTypeBuiltIn:
            kind = Hardware.read(id, kAudioDevicePropertyDataSource, Hardware.output, as: UInt32.self) == Self.headphoneJack ? .headphones : .speaker
        default:
            kind = .other
        }
        self.init(id: id, uid: uid, name: name, kind: kind, volume: Hardware.read(id, Hardware.virtualMainVolume, Hardware.output, as: Float32.self),
                  isMuted: Hardware.read(id, kAudioDevicePropertyMute, Hardware.output, as: UInt32.self) == 1, battery: battery)
    }
}
