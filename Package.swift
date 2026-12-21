// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "WiFiPriority",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "WiFiPriority",
            path: "Sources/WiFiPriority",
            linkerSettings: [
                .linkedFramework("CoreWLAN"),
                .linkedFramework("CoreLocation"),
                .linkedFramework("ServiceManagement"),
            ]
        ),
    ]
)
