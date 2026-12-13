// swift-tools-version: 6.2
import PackageDescription

let examples = [
    "Counter",
    "TemperatureConverter",
    "TodoList",
    "Notepad",
    "Sketchpad",
    "Clock",
    "Gallery",
]

let package = Package(
    name: "swift-tk",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "SwiftTk", targets: ["SwiftTk"])
    ],
    targets: [
        // Finds the installed Tcl/Tk (8.6 or 9.x) through pkg-config.
        .systemLibrary(
            name: "CTclTk",
            pkgConfig: "tk",
            providers: [
                .brew(["tcl-tk"]),
                .apt(["tk-dev"]),
                .yum(["tk-devel"]),
            ]
        ),
        // A C interface to Tcl/Tk that is the same for versions 8.6 and 9.
        .target(name: "CTkBridge", dependencies: ["CTclTk"]),
        // The Swift library.
        .target(name: "SwiftTk", dependencies: ["CTkBridge"]),
        .testTarget(name: "SwiftTkTests", dependencies: ["SwiftTk"]),
    ]
        + examples.map {
            .executableTarget(name: $0, dependencies: ["SwiftTk"], path: "Examples/\($0)")
        },
    swiftLanguageModes: [.v6]
)
