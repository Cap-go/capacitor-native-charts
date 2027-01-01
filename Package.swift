// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CapgoCapacitorNativeCharts",
    platforms: [.iOS(.v16)],
    products: [
        .library(
            name: "CapgoCapacitorNativeCharts",
            targets: ["NativeChartsPlugin"]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/ionic-team/capacitor.git", from: "9.0.0"),
        .package(url: "https://github.com/Cap-go/capacitor-native-surface.git", from: "9.1.1"), // native-surface (configured by sync hook)
    ],
    targets: [
        .target(
            name: "NativeChartsPlugin",
            dependencies: [
                .product(name: "Capacitor", package: "capacitor"),
                .product(name: "CapgoNativeSurfaceCore", package: "capacitor-native-surface"), // native-surface (configured by sync hook)
                .product(name: "CapgoCapacitorNativeSurface", package: "capacitor-native-surface"), // native-surface (configured by sync hook)
            ],
            path: "ios/Sources/NativeChartsPlugin",
            linkerSettings: [
                .linkedFramework("Accelerate"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreText"),
                .linkedFramework("CoreVideo"),
                .linkedFramework("QuartzCore")
            ]
        ),
        .testTarget(
            name: "NativeChartsPluginTests",
            dependencies: [
                "NativeChartsPlugin",
                .product(name: "CapgoNativeSurfaceCore", package: "capacitor-native-surface"), // native-surface (configured by sync hook)
            ],
            path: "ios/Tests/NativeChartsPluginTests"
        )
    ]
)
