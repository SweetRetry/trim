import AppKit
import AudioDSP
import CoreAudio

@_silgen_name("responsibility_get_pid_responsible_for_pid")
private func responsiblePID(_ pid: pid_t) -> pid_t

struct AudioApp: Identifiable, Equatable {
    let id: String
    let name: String
    let pid: pid_t
    var processes: [AudioObjectID] = []
    var isPlaying = false
    var gain: Float
    var isMuted = false

    var output: Float { isMuted ? 0 : gain }
    var isAttenuated: Bool { isMuted || gain < 0.995 }
}

enum Equalizer {
    static let range: Float = 12
    static let labels = ["31", "62", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]
    static let presets: [(name: String, bands: [Float])] = [
        ("平直", [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
        ("人声清晰", [-2, -2, -1, 0, 1, 3, 4, 3, 1, 0]),
        ("播客", [-4, -3, -1, 0, 2, 3, 3, 2, 0, -1]),
        ("深夜", [-4, -3, -1, 0, 1, 2, 2, 1, -1, -2]),
        ("低音增强", [6, 5, 3, 1, 0, 0, 0, 0, 0, 0]),
    ]
}

struct MixerState: Equatable {
    struct Rival: Equatable {
        let name: String
        let pid: pid_t
    }

    enum Phase: Equatable {
        case off, starting, running
        case yielding(to: Rival)
        case failed(String)

        var rival: Rival? {
            if case .yielding(let rival) = self { rival } else { nil }
        }
    }

    var phase = Phase.off
    var apps: [AudioApp] = []
    var bands = Equalizer.presets[0].bands
    var limiter = false

    var presetName: String { Equalizer.presets.first { $0.bands == bands }?.name ?? "自定义" }
    var visibleApps: [AudioApp] { apps.filter { $0.isPlaying || $0.isAttenuated } }
}

final class MixerStore: ObservableObject {
    @Published private(set) var state = MixerState()
    private(set) var meters = "idle"

    private var engine: MixerEngine?
    private let control = DispatchQueue(label: "trim.mixer")
    private var gains: [String: Float]
    private var muted: Set<String>
    private var tapped: Set<String> = []
    private var isAnythingPlaying = false
    private var vitals = Vitals()
    private var systemListeners: [PropertyListener] = []
    private var clients: [AudioObjectID: Client] = [:]
    private var pulse: Timer?
    private let defaults = UserDefaults.standard

    private enum Client {
        case own, background
        case accessory(MixerState.Rival)
        case app(id: String, name: String, pid: pid_t)
    }

    private struct Vitals {
        var frames: UInt64 = 0
        var stalledBeats = 0
        var idleBeats = 0
        var restarts = 0

        static let stalledBeatsBeforeRestart = 2
        static let idleBeatsBeforeRest = 5
        static let restartsBeforeGivingUp = 2
    }

    private enum Key {
        static let enabled = "mixerEnabled"
        static let gains = "appGains"
        static let muted = "mutedApps"
        static let bands = "equalizerBands"
        static let limiter = "limiterEnabled"
    }

    init() {
        gains = (defaults.dictionary(forKey: Key.gains) as? [String: Double] ?? [:]).mapValues(Float.init)
        muted = Set(defaults.stringArray(forKey: Key.muted) ?? [])
        if let bands = defaults.array(forKey: Key.bands) as? [Double], bands.count == state.bands.count { state.bands = bands.map(Float.init) }
        state.limiter = defaults.bool(forKey: Key.limiter)
        if defaults.bool(forKey: Key.enabled) { start() }
    }

    func setEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: Key.enabled)
        enabled ? start() : stop()
    }

    func setGain(_ appID: String, _ gain: Float) {
        gains[appID] = gain > 0.995 ? nil : gain
        defaults.set(gains.mapValues(Double.init), forKey: Key.gains)
        store(appID, isMuted: false)
        if let index = state.apps.firstIndex(where: { $0.id == appID }) { state.apps[index].gain = gain }
        rebuild()
    }

    func setMuted(_ appID: String, _ isMuted: Bool) {
        store(appID, isMuted: isMuted)
        rebuild()
    }

    private func store(_ appID: String, isMuted: Bool) {
        if isMuted { muted.insert(appID) } else { muted.remove(appID) }
        defaults.set(Array(muted), forKey: Key.muted)
        if let index = state.apps.firstIndex(where: { $0.id == appID }) { state.apps[index].isMuted = isMuted }
    }

    func setBand(_ index: Int, _ decibels: Float) {
        var bands = state.bands
        bands[index] = abs(decibels) < 0.6 ? 0 : decibels
        apply(bands: bands)
    }

    func applyPreset(_ name: String) {
        if let preset = Equalizer.presets.first(where: { $0.name == name }) { apply(bands: preset.bands) }
    }

    func setLimiter(_ enabled: Bool) {
        state.limiter = enabled
        defaults.set(enabled, forKey: Key.limiter)
        control.async { self.engine?.set(limiter: enabled) }
    }

    private func apply(bands: [Float]) {
        state.bands = bands
        defaults.set(bands.map(Double.init), forKey: Key.bands)
        control.async { self.engine?.set(bands: bands) }
    }

    private func start() {
        guard state.phase == .off else { return }
        state.phase = .starting
        vitals = Vitals()
        systemListeners = [kAudioHardwarePropertyProcessObjectList, kAudioHardwarePropertyDefaultOutputDevice].map { selector in
            PropertyListener(Hardware.system, selector) { [weak self] in
                DispatchQueue.main.async { self?.refreshApps() }
            }
        }
        pulse = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.beat() }
        refreshApps()
    }

    func quitRival() {
        state.phase.rival.flatMap { NSRunningApplication(processIdentifier: $0.pid) }?.terminate()
    }

    private func stop() {
        release()
        state.phase = .off
    }

    private func release() {
        systemListeners = []
        clients = [:]
        pulse?.invalidate()
        pulse = nil
        isAnythingPlaying = false
        meters = "idle"
        tapped = []
        state.apps = []
        control.async { self.engine = nil }
    }

    private func refreshApps() {
        guard state.phase == .starting || state.phase == .running || state.phase.rival != nil else { return }
        let objects = Hardware.list(Hardware.system, kAudioHardwarePropertyProcessObjectList, of: AudioObjectID.self)
        clients = clients.filter { objects.contains($0.key) }

        var apps: [String: AudioApp] = [:]
        var isAnythingPlaying = false
        var rival: MixerState.Rival?
        for object in objects.sorted() {
            let client = clients[object] ?? Self.identify(object)
            clients[object] = client
            if case .own = client { continue }
            if case .accessory(let accessory) = client, accessory == state.phase.rival || Self.isReplayingTap(object) { rival = accessory }
            let isPlaying = Hardware.read(object, kAudioProcessPropertyIsRunningOutput, as: UInt32.self) == 1
            isAnythingPlaying = isAnythingPlaying || isPlaying
            guard case .app(let id, let name, let pid) = client else { continue }
            var entry = apps[id] ?? AudioApp(id: id, name: name, pid: pid, gain: gains[id] ?? 1, isMuted: muted.contains(id))
            entry.processes.append(object)
            entry.isPlaying = entry.isPlaying || isPlaying
            apps[id] = entry
        }
        let sorted = apps.values.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
        if sorted != state.apps { state.apps = sorted }
        self.isAnythingPlaying = isAnythingPlaying
        if let rival { return yield(to: rival) }
        if state.phase.rival != nil {
            vitals = Vitals()
            state.phase = .starting
        }
        rebuild()
    }

    private func yield(to rival: MixerState.Rival) {
        guard state.phase.rival != rival else { return }
        state.phase = .yielding(to: rival)
        tapped = []
        control.async { self.engine = nil }
    }

    private static func isReplayingTap(_ object: AudioObjectID) -> Bool {
        Hardware.read(object, kAudioProcessPropertyIsRunningInput, as: UInt32.self) == 1
            && Hardware.read(object, kAudioProcessPropertyIsRunningOutput, as: UInt32.self) == 1
            && Hardware.list(object, kAudioProcessPropertyDevices, Hardware.input, of: AudioObjectID.self).isEmpty
    }

    private static func identify(_ object: AudioObjectID) -> Client {
        guard let pid = Hardware.read(object, kAudioProcessPropertyPID, as: pid_t.self) else { return .background }
        if pid == getpid() { return .own }
        let owner = responsiblePID(pid)
        guard let app = NSRunningApplication(processIdentifier: owner > 0 ? owner : pid), let id = app.bundleIdentifier else { return .background }
        guard app.activationPolicy == .regular else { return .accessory(MixerState.Rival(name: app.localizedName ?? id, pid: app.processIdentifier)) }
        return .app(id: id, name: app.localizedName ?? id, pid: app.processIdentifier)
    }

    private func beat() {
        refreshApps()
        control.async {
            let frames = self.engine?.framesRendered ?? 0
            let meters = self.engine?.meters() ?? "idle"
            DispatchQueue.main.async {
                self.meters = "playing=\(self.isAnythingPlaying) " + meters
                self.watch(frames: frames)
            }
        }
    }

    private func watch(frames: UInt64) {
        guard state.phase == .running else { return }
        let isRendering = frames > vitals.frames
        vitals.frames = frames
        if isRendering { vitals.restarts = 0 }
        vitals.stalledBeats = isAnythingPlaying && !isRendering ? vitals.stalledBeats + 1 : 0
        vitals.idleBeats = isRendering && !isAnythingPlaying ? vitals.idleBeats + 1 : 0

        if vitals.stalledBeats >= Vitals.stalledBeatsBeforeRestart {
            vitals.stalledBeats = 0
            vitals.restarts += 1
            if vitals.restarts > Vitals.restartsBeforeGivingUp {
                release()
                state.phase = .failed("无响应，已停用并恢复原始音频。关闭后重新开启以重试")
            } else {
                restart()
            }
        } else if vitals.idleBeats >= Vitals.idleBeatsBeforeRest {
            vitals.idleBeats = 0
            restart()
        }
    }

    private func restart() {
        tapped = []
        control.async { self.engine = nil }
        rebuild()
    }

    private func rebuild() {
        guard state.phase == .starting || state.phase == .running,
              let outputID = Hardware.read(Hardware.system, kAudioHardwarePropertyDefaultOutputDevice, as: AudioDeviceID.self),
              let outputUID = Hardware.string(outputID, kAudioDevicePropertyDeviceUID)
        else { return }
        let sources = state.apps.filter { $0.isAttenuated || tapped.contains($0.id) }.prefix(Int(TrimMaxSources) - 1)
        let plan = MixerEngine.Plan(outputUID: outputUID, sources: sources.map { MixerEngine.Source(appID: $0.id, processes: $0.processes, gain: $0.output) })
        tapped = Set(plan.sources.map(\.appID))
        let bands = state.bands, limiter = state.limiter

        control.async {
            if let engine = self.engine, engine.plan.sharesTopology(with: plan) { return engine.apply(gains: plan) }
            let phase: MixerState.Phase
            do {
                let successor = try MixerEngine(plan: plan, bands: bands, limiter: limiter)
                self.engine?.stop()
                try successor.start()
                self.engine = successor
                phase = .running
            } catch {
                self.engine = nil
                phase = .failed((error as? MixerEngine.Failure)?.message ?? error.localizedDescription)
            }
            DispatchQueue.main.async {
                if self.state.phase == .starting || self.state.phase == .running { self.state.phase = phase }
            }
        }
    }
}
