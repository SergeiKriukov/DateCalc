// swift-tools-version: 5.10
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "DateCalc",
    platforms: [.macOS(.v13), .iOS(.v15), .watchOS(.v8)],
    products: [
        // Products define the executables and libraries a package produces, making them visible to other packages.
        .library(
            name: "DateCalc",
            targets: ["DateCalc"]),
    ],
    targets: [
        .target(name: "DateCalc", resources: [.copy("Resources/RU-FEDERAL")]),
        .testTarget(
            name: "DateCalcTests",
            dependencies: ["DateCalc"]),
    ]
)
