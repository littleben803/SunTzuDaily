// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SunTzuDailyCore",
    products: [.library(name: "SunTzuDailyCore", targets: ["SunTzuDailyCore"])],
    targets: [
        .target(name: "SunTzuDailyCore"),
        .testTarget(name: "SunTzuDailyCoreTests", dependencies: ["SunTzuDailyCore"])
    ]
)
