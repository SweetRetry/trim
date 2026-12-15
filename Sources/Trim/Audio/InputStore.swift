import CoreAudio
import Foundation

struct InputState: Equatable {
    var devices: [InputDevice] = []
    var currentID: AudioDeviceID?

    var current: InputDevice? { devices.first { $0.id == currentID } }
}

final class InputStore: ObservableObject {
    @Published private(set) var state = InputState()

    private var systemListeners: [PropertyListener] = []
    private var muteListeners: [AudioDeviceID: PropertyListener] = [:]

    init() {
        refresh()
        systemListeners = [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultInputDevice].map { selector in
            PropertyListener(Hardware.system, selector) { [weak self] in
                DispatchQueue.main.async { self?.refresh() }
            }
        }
    }

    func refresh() {
        state.devices = Hardware.list(Hardware.system, kAudioHardwarePropertyDevices, of: AudioDeviceID.self).compactMap(InputDevice.init(id:))
        state.currentID = Hardware.read(Hardware.system, kAudioHardwarePropertyDefaultInputDevice, as: AudioDeviceID.self)
        muteListeners = muteListeners.filter { id, _ in state.devices.contains { $0.id == id } }
        for device in state.devices where device.canMute && muteListeners[device.id] == nil {
            let id = device.id
            muteListeners[id] = PropertyListener(id, kAudioDevicePropertyMute, Hardware.input) { [weak self] in
                DispatchQueue.main.async { self?.reloadMute(id) }
            }
        }
    }

    func select(_ device: InputDevice) {
        Hardware.write(Hardware.system, kAudioHardwarePropertyDefaultInputDevice, Hardware.global, device.id)
    }

    func setMuted(_ isMuted: Bool) {
        guard let device = state.current, device.canMute else { return }
        Hardware.write(device.id, kAudioDevicePropertyMute, Hardware.input, UInt32(isMuted ? 1 : 0))
        reloadMute(device.id)
    }

    private func reloadMute(_ id: AudioDeviceID) {
        guard let index = state.devices.firstIndex(where: { $0.id == id }) else { return }
        state.devices[index].isMuted = InputDevice.readMute(id)
    }
}
