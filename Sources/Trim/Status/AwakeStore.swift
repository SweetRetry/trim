import Foundation
import IOKit.pwr_mgt

final class AwakeStore: ObservableObject {
    @Published private(set) var state: AwakeState

    private let defaults = UserDefaults.standard
    private var held: (mode: AwakeMode, id: IOPMAssertionID)?
    private var expiry: Timer?

    private static let modeKey = "awake.mode"
    private static let durationKey = "awake.duration"

    init() {
        let defaults = UserDefaults.standard
        state = AwakeState(
            mode: defaults.string(forKey: Self.modeKey).flatMap(AwakeMode.init) ?? .system,
            duration: (defaults.object(forKey: Self.durationKey) as? Int).flatMap(AwakeDuration.init) ?? .hour
        )
    }

    func setOn(_ on: Bool) {
        state.activity = on ? Self.activity(lasting: state.duration) : .off
        converge()
    }

    func setMode(_ mode: AwakeMode) {
        state.mode = mode
        defaults.set(mode.rawValue, forKey: Self.modeKey)
        converge()
    }

    func setDuration(_ duration: AwakeDuration) {
        state.duration = duration
        defaults.set(duration.rawValue, forKey: Self.durationKey)
        if state.isOn { state.activity = Self.activity(lasting: duration) }
        converge()
    }

    private static func activity(lasting duration: AwakeDuration) -> AwakeState.Activity {
        duration.interval.map { .until(Date().addingTimeInterval($0)) } ?? .untilStopped
    }

    private func converge() {
        hold(state.isOn ? state.mode : nil)
        if state.isOn && held == nil { state.activity = .off }
        expiry?.invalidate()
        expiry = nil
        guard case .until(let end) = state.activity else { return }
        let timer = Timer(fire: end, interval: 0, repeats: false) { [weak self] _ in self?.setOn(false) }
        RunLoop.main.add(timer, forMode: .common)
        expiry = timer
    }

    private func hold(_ mode: AwakeMode?) {
        guard held?.mode != mode else { return }
        let previous = held
        held = mode.flatMap { mode in
            var id = IOPMAssertionID(0)
            let created = IOPMAssertionCreateWithName(Self.assertionType(mode), IOPMAssertionLevel(kIOPMAssertionLevelOn), "Trim keep awake" as CFString, &id)
            return created == kIOReturnSuccess ? (mode, id) : nil
        }
        if let previous { IOPMAssertionRelease(previous.id) }
    }

    private static func assertionType(_ mode: AwakeMode) -> CFString {
        switch mode {
        case .system: kIOPMAssertPreventUserIdleSystemSleep as CFString
        case .display: kIOPMAssertPreventUserIdleDisplaySleep as CFString
        }
    }
}
