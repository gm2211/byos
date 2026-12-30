// swift-tools-version: 5.9
import PackageDescription
import class Foundation.ProcessInfo

// Off Apple's platforms (Android, and Linux where the tests also run) CryptoKit is missing, so its
// open-source version, swift-crypto, stands in. Apple builds never see that package: a Mac host
// adds it only when it cross-compiles, with SWIFT_OFF_APPLE=1.
#if os(macOS)
let offApple = ProcessInfo.processInfo.environment["SWIFT_OFF_APPLE"] == "1"
#else
let offApple = true
#endif

// ByosCore: the Swift side of @byos/core for iOS and macOS apps. Same credential-mode API and the
// same conformance vectors (../conformance) as the TypeScript package.
let package = Package(
    name: "ByosCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "ByosCore", targets: ["ByosCore"]),
    ],
    dependencies: offApple
        ? [.package(url: "https://github.com/apple/swift-crypto.git", from: "4.0.0")]
        : [],
    targets: [
        .target(
            name: "ByosCore",
            dependencies: offApple ? [.product(name: "Crypto", package: "swift-crypto")] : []),
        .testTarget(name: "ByosCoreTests", dependencies: ["ByosCore"]),
    ]
)
