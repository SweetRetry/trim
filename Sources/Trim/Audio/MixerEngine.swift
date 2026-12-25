import AudioDSP
import CoreAudio
import Foundation
import os

final class MixerEngine {
    struct Source: Equatable {
        let appID: String
        let processes: [AudioObjectID]
        var gain: Float
    }

    struct Plan: Equatable {
        let outputUID: String
        var sources: [Source]

        func sharesTopology(with other: Plan) -> Bool {
            outputUID == other.outputUID && sources.map(\.processes) == other.sources.map(\.processes)
        }
    }

    struct Failure: Error { let message: String }

    static let deviceUIDPrefix = "com.sweetretry.trim.mixer."

    private(set) var plan: Plan
    private var taps: [AudioObjectID] = []
    private var aggregate = AudioObjectID(kAudioObjectUnknown)
    private var ioProc: AudioDeviceIOProcID?
    private var mixer: OpaquePointer?
    private var overloadListener: PropertyListener?
    private let overloads = OSAllocatedUnfairLock(initialState: 0)

    init(plan: Plan, bands: [Float], limiter: Bool) throws {
        self.plan = plan
        do {
            try build()
            apply(gains: plan)
            set(bands: bands)
            set(limiter: limiter)
        } catch {
            teardown()
            throw error
        }
    }

    deinit { teardown() }

    func start() throws {
        try check(AudioDeviceStart(aggregate, ioProc), "启动音频处理")
    }

    func stop() {
        if let ioProc { AudioDeviceStop(aggregate, ioProc) }
    }

    var framesRendered: UInt64 { mixer.map(TrimMixerFramesRendered) ?? 0 }

    func apply(gains plan: Plan) {
        self.plan = plan
        guard let mixer else { return }
        for (index, source) in plan.sources.enumerated() { TrimMixerSetSourceGain(mixer, UInt32(index + 1), source.gain) }
    }

    func set(bands: [Float]) {
        if let mixer { TrimMixerSetBandGains(mixer, bands) }
    }

    func set(limiter: Bool) {
        if let mixer { TrimMixerSetLimiterEnabled(mixer, limiter) }
    }

    func meters() -> String {
        guard let mixer else { return "idle" }
        let sources = (0..<taps.count).map { UInt32($0) }
        let peaks = sources.map { String(format: "%.3f", TrimMixerTakeSourcePeak(mixer, $0)) }.joined(separator: " ")
        let heard = sources.map { String(TrimMixerSourceHeardFrames(mixer, $0)) }.joined(separator: " ")
        let isRunning = Hardware.read(aggregate, kAudioDevicePropertyDeviceIsRunning, as: UInt32.self) == 1
        return "io=\(isRunning ? "running" : "waiting") frames=\(framesRendered) overloads=\(overloads.withLock { $0 }) heard=[\(heard)] sourcePeaks=[\(peaks)] outputPeak=\(String(format: "%.3f", TrimMixerTakeOutputPeak(mixer))) reduction=\(String(format: "%.1f", TrimMixerGainReduction(mixer)))dB"
    }

    private func build() throws {
        guard let own = Self.processObject(pid: getpid()) else { throw Failure(message: "找不到 Trim 自己的音频进程对象") }
        let global = CATapDescription(stereoGlobalTapButExcludeProcesses: [own] + plan.sources.flatMap(\.processes))
        let descriptions = [global] + plan.sources.map { CATapDescription(stereoMixdownOfProcesses: $0.processes) }
        for description in descriptions {
            description.name = "Trim"
            description.uuid = UUID()
            description.isPrivate = true
            description.muteBehavior = .muted
            var tap = AudioObjectID(kAudioObjectUnknown)
            try check(AudioHardwareCreateProcessTap(description, &tap), "接管系统音频")
            taps.append(tap)
        }
        guard let format = Hardware.read(taps[0], kAudioTapPropertyFormat, as: AudioStreamBasicDescription.self),
              format.mFormatFlags & kAudioFormatFlagIsFloat != 0, format.mBitsPerChannel == 32
        else { throw Failure(message: "接管到的音频格式不是 32 位浮点") }

        let device: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Trim Mixer",
            kAudioAggregateDeviceUIDKey: Self.deviceUIDPrefix + UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: plan.outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: plan.outputUID]],
            kAudioAggregateDeviceTapListKey: descriptions.map { [kAudioSubTapUIDKey: $0.uuid.uuidString, kAudioSubTapDriftCompensationKey: true] },
        ]
        try check(AudioHardwareCreateAggregateDevice(device as CFDictionary, &aggregate), "创建混音设备")
        mixer = TrimMixerCreate(format.mSampleRate, UInt32(taps.count))
        try check(AudioDeviceCreateIOProcID(aggregate, TrimMixerRender, UnsafeMutableRawPointer(mixer), &ioProc), "注册音频回调")
        overloadListener = PropertyListener(aggregate, kAudioDeviceProcessorOverload) { [overloads] in overloads.withLock { $0 += 1 } }
    }

    private func teardown() {
        overloadListener = nil
        stop()
        if let ioProc { AudioDeviceDestroyIOProcID(aggregate, ioProc) }
        ioProc = nil
        if aggregate != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(aggregate) }
        aggregate = AudioObjectID(kAudioObjectUnknown)
        taps.forEach { AudioHardwareDestroyProcessTap($0) }
        taps = []
        if let mixer { TrimMixerDestroy(mixer) }
        mixer = nil
    }

    private func check(_ status: OSStatus, _ step: String) throws {
        if status != noErr { throw Failure(message: "\(step)失败，错误码 \(status)") }
    }

    private static func processObject(pid: pid_t) -> AudioObjectID? {
        var address = Hardware.address(kAudioHardwarePropertyTranslatePIDToProcessObject, Hardware.global)
        var pid = pid
        var object = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(Hardware.system, &address, UInt32(MemoryLayout<pid_t>.size), &pid, &size, &object)
        return status == noErr && object != kAudioObjectUnknown ? object : nil
    }
}
