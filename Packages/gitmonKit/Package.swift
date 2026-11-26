// swift-tools-version:6.0
//
// gitmonKit
//
// UI independent building blocks of the GITmon app:
//
//  * GitKit     – a Swift API for the git operations the app needs (clone, add,
//                 commit, pull, push, status, repository info), implemented on
//                 top of libgit2 (`Clibgit2.xcframework`, built by
//                 `Scripts/build-libgit2.sh`).
//  * ContentKit – pure Swift helpers to classify, format and parse file
//                 contents (text/binary detection, hex view, markdown blocks).
//
import PackageDescription

let package = Package(
    name: "gitmonKit",
    platforms: [.iOS(.v18)],
    products: [
        .library(name: "GitKit", targets: ["GitKit"]),
        .library(name: "ContentKit", targets: ["ContentKit"]),
    ],
    targets: [
        // libgit2 + libssh2 + OpenSSL (libcrypto) as one static library.
        .binaryTarget(name: "Clibgit2", path: "Frameworks/Clibgit2.xcframework"),
        .target(name: "GitKit", dependencies: ["Clibgit2"]),
        .target(name: "ContentKit"),
        .testTarget(name: "GitKitTests", dependencies: ["GitKit", "Clibgit2"]),
        .testTarget(name: "ContentKitTests", dependencies: ["ContentKit"]),
    ],
    swiftLanguageModes: [.v6]
)
