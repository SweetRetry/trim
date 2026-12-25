import AppKit
import Combine
import CoreLocation
import CoreWLAN
import IOKit.ps
import ServiceManagement

final class StatusStore: NSObject, ObservableObject, CWEventDelegate, CLLocationManagerDelegate {
    @Published private(set) var status: Status
    @Published private(set) var canReadNetworkName: Bool
    @Published private(set) var opensAtLogin = SMAppService.mainApp.status == .enabled
    let throughput = CurrentValueSubject<Throughput?, Never>(nil)
    var isPanelShown = false

    private let wifiClient = CWWiFiClient.shared()
    private let location = CLLocationManager()
    private var timer: Timer?
    private var sampler: Timer?
    private var lastCounters: NetworkCounters?
    private(set) var samples = 0

    override init() {
        status = Status(power: Self.readPower(), wifi: Self.readWiFi(CWWiFiClient.shared()))
        canReadNetworkName = Self.isAuthorized(CLLocationManager().authorizationStatus)
        super.init()
        location.delegate = self
        observePower()
        observeWiFi()
        startSampling()
        timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in self?.refresh() }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.refresh() }
    }

    func refresh() {
        let current = Status(power: Self.readPower(), wifi: Self.readWiFi(wifiClient))
        if current != status { status = current }
    }

    private func startSampling() {
        lastCounters = NetworkCounters.read()
        let sampler = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.sampleThroughput() }
        RunLoop.main.add(sampler, forMode: .common)
        self.sampler = sampler
    }

    private func sampleThroughput() {
        let now = NetworkCounters.read()
        if isPanelShown { objectWillChange.send() }
        if let lastCounters { throughput.value = now.rate(since: lastCounters) }
        lastCounters = now
        samples += 1
    }

    func setWiFi(on: Bool) {
        try? wifiClient.interface()?.setPower(on)
        refresh()
    }

    func setOpensAtLogin(_ enabled: Bool) {
        if enabled { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }

    func requestNetworkName() {
        let status = location.authorizationStatus
        DispatchQueue.global().async {
            let isAskable = status == .notDetermined && CLLocationManager.locationServicesEnabled()
            DispatchQueue.main.async {
                if isAskable {
                    self.location.requestWhenInUseAuthorization()
                } else if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
    }

    // MARK: Power

    private func observePower() {
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            Unmanaged<StatusStore>.fromOpaque(context).takeUnretainedValue().refresh()
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
        }
        NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main
        ) { [weak self] _ in self?.refresh() }
    }

    static func readPower() -> Power? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }

        for source in sources {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType
            else { continue }

            let current = d[kIOPSCurrentCapacityKey] as? Int ?? 0
            let capacity = max(d[kIOPSMaxCapacityKey] as? Int ?? 100, 1)
            let charging = d[kIOPSIsChargingKey] as? Bool ?? false
            let onAdapter = d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            let minutes = charging ? d[kIOPSTimeToFullChargeKey] as? Int
                : onAdapter ? nil : d[kIOPSTimeToEmptyKey] as? Int

            return Power(
                level: Int((Double(current) / Double(capacity) * 100).rounded()),
                source: onAdapter ? .adapter(charging: charging) : .battery,
                lowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled,
                minutesRemaining: minutes.flatMap { $0 > 0 ? $0 : nil }
            )
        }
        return nil
    }

    // MARK: Wi‑Fi

    private func observeWiFi() {
        wifiClient.delegate = self
        for event: CWEventType in [.powerDidChange, .linkDidChange, .linkQualityDidChange, .ssidDidChange] {
            try? wifiClient.startMonitoringEvent(with: event)
        }
    }

    static func readWiFi(_ client: CWWiFiClient) -> WiFi {
        guard let interface = client.interface(), interface.powerOn() else { return .off }
        guard interface.wlanChannel() != nil else { return .disconnected }
        return .connected(bars: WiFi.bars(rssi: interface.rssiValue()), ssid: interface.ssid())
    }

    func powerStateDidChangeForWiFiInterface(withName interfaceName: String) { refreshOnMain() }
    func linkDidChangeForWiFiInterface(withName interfaceName: String) { refreshOnMain() }
    func ssidDidChangeForWiFiInterface(withName interfaceName: String) { refreshOnMain() }
    func linkQualityDidChangeForWiFiInterface(withName interfaceName: String, rssi: Int, transmitRate: Double) {
        refreshOnMain()
    }

    private func refreshOnMain() {
        DispatchQueue.main.async { [weak self] in self?.refresh() }
    }

    // MARK: Location (needed only for the network name)

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        canReadNetworkName = Self.isAuthorized(manager.authorizationStatus)
        refresh()
    }

    private static func isAuthorized(_ status: CLAuthorizationStatus) -> Bool {
        status == .authorizedAlways
    }
}
