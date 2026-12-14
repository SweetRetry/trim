import AppKit

enum Remote {
    private static let name = Notification.Name("com.sweetretry.trim.command")

    static func send(_ words: [String]) -> Never {
        DistributedNotificationCenter.default().postNotificationName(name, object: nil, userInfo: ["words": words], deliverImmediately: true)
        exit(0)
    }

    static func listen(_ handler: @escaping ([String]) -> Void) {
        DistributedNotificationCenter.default().addObserver(forName: name, object: nil, queue: .main) { handler($0.userInfo?["words"] as? [String] ?? []) }
    }
}

enum StateReport {
    static let file = FileManager.default.temporaryDirectory.appendingPathComponent("trim-state.txt")

    static func printFromRunningApp() -> Never {
        let own = ProcessInfo.processInfo.processIdentifier
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.sweetretry.trim").first(where: { $0.processIdentifier != own }) else {
            print("Trim is not running")
            exit(1)
        }
        try? FileManager.default.removeItem(at: file)
        kill(app.processIdentifier, SIGUSR1)
        for _ in 0..<30 {
            if let report = try? String(contentsOf: file, encoding: .utf8) {
                print("pid \(app.processIdentifier)\n" + report, terminator: "")
                exit(0)
            }
            usleep(100_000)
        }
        print("Trim pid \(app.processIdentifier) did not answer")
        exit(1)
    }
}
