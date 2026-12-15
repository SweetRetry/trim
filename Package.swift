// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Trim",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "DisplayDDC", linkerSettings: [.linkedFramework("IOKit")]),
        .target(name: "AudioDSP", linkerSettings: [.linkedFramework("CoreAudio")]),
        .executableTarget(
            name: "Trim",
            dependencies: ["DisplayDDC", "AudioDSP"],
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [
                .linkedFramework("CoreAudio"),
                .linkedFramework("CoreWLAN"),
                .linkedFramework("CoreLocation"),
                .linkedFramework("IOBluetooth"),
                .linkedFramework("IOKit"),
                .linkedFramework("ServiceManagement"),
            ]
        ),
    ]
)
