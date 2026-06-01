// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "RatelimitWidget",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(
            name: "RatelimitWidget",
            targets: ["RatelimitWidget"]
        ),
    ],
    dependencies: [],
    targets: [
        .target(
            name: "Shared",
            dependencies: []
        ),
        .executableTarget(
            name: "RatelimitWidget",
            dependencies: ["Shared"],
            linkerSettings: [
                .linkedFramework("WidgetKit"),
            ]
        ),
        .target(
            name: "RatelimitWidgetExtension",
            dependencies: ["Shared"],
            swiftSettings: [
                .define("WIDGET_EXTENSION"),
            ],
            linkerSettings: [
                .linkedFramework("WidgetKit"),
            ]
        ),
        .testTarget(
            name: "SharedTests",
            dependencies: ["Shared"]
        ),
    ]
)
