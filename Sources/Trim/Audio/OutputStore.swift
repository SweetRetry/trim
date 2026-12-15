import CoreAudio
import Foundation
import os

struct Exposure: Equatable {
    static let loudVolume: Float = 0.7
    static let dailyLimit = 60 * 60
    static let sampleInterval = 15

    var day: String
    var loudSeconds: Int

    var isOver: Bool { loudSeconds >= Self.dailyLimit }

    static func today() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }
}

struct OutputState: Equatable {
    var devices: [OutputDevice] = []
    var currentID: AudioDeviceID?
    var caps: [String: Float] = [:]
    var exposure = Exposure(day: Exposure.today(), loudSeconds: 0)

    var current: OutputDevice? { devices.first { $0.id == currentID } }
    var currentCap: Float? { current.flatMap { caps[$0.uid] } }
}

final class OutputStore: ObservableObject {
    @Published private(set) var state = OutputState()

    private var systemListeners: [PropertyListener] = []
    private var deviceListeners: [AudioDeviceID: [PropertyListener]] = [:]
    private let capByDevice = OSAllocatedUnfairLock(initialState: [AudioDeviceID: Float]())
    private var exposureTimer: Timer?
    private let defaults = UserDefaults.standard

    private enum Key {
        static let caps = "volumeCaps"
        static let exposureDay = "exposureDay"
        static let exposureSeconds = "exposureLoudSeconds"
    }

    init() {
        state.caps = (defaults.dictionary(forKey: Key.caps) as? [String: Double] ?? [:]).mapValues(Float.init)
        if defaults.string(forKey: Key.exposureDay) == Exposure.today() {
            state.exposure.loudSeconds = defaults.integer(forKey: Key.exposureSeconds)
        }
        refresh()
        systemListeners = [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultOutputDevice].map { selector in
            PropertyListener(Hardware.system, selector) { [weak self] in
                DispatchQueue.main.async { self?.refresh() }
            }
        }
        exposureTimer = Timer.scheduledTimer(withTimeInterval: TimeInterval(Exposure.sampleInterval), repeats: true) { [weak self] _ in
            self?.sampleExposure()
        }
    }

    func refresh() {
        let devices = Hardware.list(Hardware.system, kAudioHardwarePropertyDevices, of: AudioDeviceID.self).compactMap(OutputDevice.init(id:))
        state.devices = devices
        state.currentID = Hardware.read(Hardware.system, kAudioHardwarePropertyDefaultOutputDevice, as: AudioDeviceID.self)
        observe(devices)
        enforceCaps()
    }

    func refreshBatteries() {
        for index in state.devices.indices where state.devices[index].kind == .headphones {
            state.devices[index].battery = HeadphoneBattery.read(deviceUID: state.devices[index].uid)
        }
    }

    func select(_ device: OutputDevice) {
        Hardware.write(Hardware.system, kAudioHardwarePropertyDefaultOutputDevice, Hardware.global, device.id)
        Hardware.write(Hardware.system, kAudioHardwarePropertyDefaultSystemOutputDevice, Hardware.global, device.id)
    }

    func setVolume(_ volume: Float) {
        guard let device = state.current else { return }
        Hardware.write(device.id, Hardware.virtualMainVolume, Hardware.output, min(volume, state.currentCap ?? 1))
        if device.isMuted { Hardware.write(device.id, kAudioDevicePropertyMute, Hardware.output, UInt32(0)) }
        reloadVolume(device.id)
    }

    func setMuted(_ isMuted: Bool) {
        guard let device = state.current else { return }
        Hardware.write(device.id, kAudioDevicePropertyMute, Hardware.output, UInt32(isMuted ? 1 : 0))
        reloadVolume(device.id)
    }

    func setCap(_ cap: Float?) {
        guard let device = state.current, device.volume != nil else { return }
        state.caps[device.uid] = cap
        defaults.set(state.caps.mapValues(Double.init), forKey: Key.caps)
        enforceCaps()
    }

    private func observe(_ devices: [OutputDevice]) {
        deviceListeners = deviceListeners.filter { id, _ in devices.contains { $0.id == id } }
        for device in devices where deviceListeners[device.id] == nil {
            let id = device.id
            deviceListeners[id] = [
                PropertyListener(id, Hardware.virtualMainVolume, Hardware.output) { [weak self] in
                    self?.enforceCap(id)
                    DispatchQueue.main.async { self?.reloadVolume(id) }
                },
                PropertyListener(id, kAudioDevicePropertyMute, Hardware.output) { [weak self] in
                    DispatchQueue.main.async { self?.reloadVolume(id) }
                },
                PropertyListener(id, kAudioDevicePropertyDataSource, Hardware.output) { [weak self] in
                    DispatchQueue.main.async { self?.refresh() }
                },
            ]
        }
    }

    private func enforceCaps() {
        let caps = Dictionary(uniqueKeysWithValues: state.devices.compactMap { device in state.caps[device.uid].map { (device.id, $0) } })
        capByDevice.withLock { $0 = caps }
        caps.keys.forEach(enforceCap)
        caps.keys.forEach(reloadVolume)
    }

    private func enforceCap(_ id: AudioDeviceID) {
        guard let cap = capByDevice.withLock({ $0[id] }),
              let volume = Hardware.read(id, Hardware.virtualMainVolume, Hardware.output, as: Float32.self),
              volume > cap + 0.004
        else { return }
        Hardware.write(id, Hardware.virtualMainVolume, Hardware.output, cap)
    }

    private func reloadVolume(_ id: AudioDeviceID) {
        guard let index = state.devices.firstIndex(where: { $0.id == id }) else { return }
        state.devices[index].volume = Hardware.read(id, Hardware.virtualMainVolume, Hardware.output, as: Float32.self)
        state.devices[index].isMuted = Hardware.read(id, kAudioDevicePropertyMute, Hardware.output, as: UInt32.self) == 1
    }

    private func sampleExposure() {
        if state.exposure.day != Exposure.today() { state.exposure = Exposure(day: Exposure.today(), loudSeconds: 0) }
        guard let device = state.current, device.kind == .headphones, (device.volume ?? 0) >= Exposure.loudVolume,
              Hardware.read(device.id, kAudioDevicePropertyDeviceIsRunningSomewhere, as: UInt32.self) == 1
        else { return }
        state.exposure.loudSeconds += Exposure.sampleInterval
        defaults.set(state.exposure.day, forKey: Key.exposureDay)
        defaults.set(state.exposure.loudSeconds, forKey: Key.exposureSeconds)
    }
}
