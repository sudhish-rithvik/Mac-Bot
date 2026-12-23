// swift-tools-version: 6.0
// Mac macOS client. Builds with Command Line Tools only (no Xcode):
//   swift build && swift test
import Foundation
import PackageDescription

let v5: [SwiftSetting] = [.swiftLanguageMode(.v5)]

// With Command Line Tools only, swift-testing's Testing.framework lives outside
// the default search path. Add it only when xcode-select points at Command Line
// Tools and the framework is present (no-op under full Xcode).
let cltFrameworks = "/Library/Developer/CommandLineTools/Library/Developer/Frameworks"
func selectedDeveloperDir() -> String? {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/xcode-select")
    task.arguments = ["-p"]
    let pipe = Pipe()
    task.standardOutput = pipe
    task.standardError = FileHandle.nullDevice
    do {
        try task.run()
    } catch {
        return nil
    }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    task.waitUntilExit()
    guard task.terminationStatus == 0, let path = String(data: data, encoding: .utf8) else { return nil }
    return URL(fileURLWithPath: path.trimmingCharacters(in: .whitespacesAndNewlines)).resolvingSymlinksInPath().path
}
let cltDeveloperDir = URL(fileURLWithPath: "/Library/Developer/CommandLineTools").resolvingSymlinksInPath().path
let hasCLTTesting = selectedDeveloperDir() == cltDeveloperDir
    && FileManager.default.fileExists(atPath: cltFrameworks + "/Testing.framework")
// The CLT copy of _Testing_Foundation ships without a module, so the
// Testing+Foundation cross-import overlay is turned off.
let testSwift: [SwiftSetting] = v5 + (hasCLTTesting
    ? [.unsafeFlags(["-F", cltFrameworks, "-Xfrontend", "-disable-cross-import-overlays"])] : [])
let testLink: [LinkerSetting] = hasCLTTesting ? [.unsafeFlags(["-F", cltFrameworks, "-Xlinker", "-rpath", "-Xlinker", cltFrameworks])] : []

let package = Package(
    name: "Mac",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "MacCore", targets: ["MacCore"]),
        .library(name: "MacClient", targets: ["MacClient"]),
        .executable(name: "MacApp", targets: ["MacApp"]),
        .executable(name: "mac-client", targets: ["mac-client"]),
        .executable(name: "FixtureApp", targets: ["FixtureApp"]),
    ],
    targets: [
        // Pure Foundation: protocol, parser, mapping, event planning, kill switch.
        .target(name: "MacCore", swiftSettings: v5),
        // macOS frameworks: capture, audio, executor, input tap, overlay, session.
        .target(
            name: "MacClient",
            dependencies: ["MacCore"],
            swiftSettings: v5,
            linkerSettings: [
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("ServiceManagement"),
            ]
        ),
        .executableTarget(
            name: "MacApp",
            dependencies: ["MacCore", "MacClient"],
            swiftSettings: v5,
            linkerSettings: [.linkedFramework("Carbon"), .linkedFramework("Security")]
        ),
        .executableTarget(name: "mac-client", dependencies: ["MacCore", "MacClient"], swiftSettings: v5),
        .executableTarget(name: "FixtureApp", swiftSettings: v5),
        .testTarget(name: "MacAppTests", dependencies: ["MacApp"], swiftSettings: testSwift, linkerSettings: testLink),
        .testTarget(name: "MacCoreTests", dependencies: ["MacCore"], swiftSettings: testSwift, linkerSettings: testLink),
        .testTarget(
            name: "MacClientTests", dependencies: ["MacCore", "MacClient"],
            swiftSettings: testSwift, linkerSettings: testLink),
    ]
)
