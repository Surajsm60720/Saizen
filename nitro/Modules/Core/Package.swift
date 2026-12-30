// swift-tools-version: 6.4

import Foundation
import PackageDescription

let name = "Core"
let generated = "nitrogen/generated"
let nitroDependencies: [Target.Dependency] = [
  .product(name: "NitroModules", package: "nitro-core")
]
let cxxSettings: [CXXSetting] = [
  .define("DEBUG", .when(configuration: .debug)),
  .define("NDEBUG", .when(configuration: .release)),
  .disableWarning("nullability-extension"),
]
let swiftSources = ["ios", "\(generated)/apple/swift"]
let bridgeSources = ["c++", "Core-Swift-Cxx-Bridge.cpp", "CoreAutolinking.cpp"]
// Handwritten C++ in cpp/ is shared with Android and compiles with the generated shared C++.
let userCxxSources = ["cpp"].filter(exists)
let cxxSources = ["\(generated)/shared/c++"] + userCxxSources
func userHeaderSearchPaths(relativeTo targetPath: String) -> [CXXSetting] {
  let packageDirectory = URL(fileURLWithPath: Context.packageDirectory)
  let targetComponents = packageDirectory.appendingPathComponent(targetPath).standardizedFileURL.pathComponents
  return userCxxSources.map { source in
    let sourceURL = packageDirectory.appendingPathComponent(source)
    var isDirectory: ObjCBool = false
    FileManager.default.fileExists(atPath: sourceURL.path, isDirectory: &isDirectory)
    let directory = isDirectory.boolValue ? sourceURL : sourceURL.deletingLastPathComponent()
    let headerComponents = directory.standardizedFileURL.pathComponents
    let commonCount = zip(targetComponents, headerComponents).prefix { $0.0 == $0.1 }.count
    let relativeComponents =
      Array(repeating: "..", count: targetComponents.count - commonCount)
      + headerComponents.dropFirst(commonCount)
    return .headerSearchPath(relativeComponents.isEmpty ? "." : relativeComponents.joined(separator: "/"))
  }
}

// The NitroUI wrapper evaluates this manifest from `.nitro/native/app-core`.
let packageDirectory = URL(fileURLWithPath: Context.packageDirectory)
let vendorDirectory = resolveVendorDirectory(from: packageDirectory)
let vlcFramework = vendorDirectory?.appendingPathComponent("MobileVLCKit.xcframework")
let libtorrentRoot = vendorDirectory?.appendingPathComponent("libtorrent-ios")
let hasVLC = vlcFramework.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
let hasLibtorrentLibs =
  (libtorrentRoot.map {
    FileManager.default.fileExists(atPath: $0.appendingPathComponent("lib/libtorrent.a").path)
      && FileManager.default.fileExists(atPath: $0.appendingPathComponent("lib/libtry_signal.a").path)
      && FileManager.default.fileExists(atPath: $0.appendingPathComponent("include").path)
  } ?? false)
// Compile the real bridge whenever the vendor headers exist. The .cpp file
// itself stubs out on the simulator via TARGET_OS_SIMULATOR, because SwiftPM
// evaluates this manifest without a reliable SDK destination.
let enableLibtorrent = hasLibtorrentLibs

var engineDependencies: [Target.Dependency] = [
  .target(name: "SaizenLibtorrent")
]
var packageDependencies: [Package.Dependency] = [
  .package(path: "../nitro-core")
]
var packageProducts: [Product] = [
  .library(name: name, targets: ["\(name)Cxx", name, "\(name)SwiftBridge", "SaizenEngine"]),
  .library(name: "SaizenEngine", targets: ["SaizenEngine"]),
]
var packageTargets: [Target] = []

if hasVLC, let vlcFramework {
  let relative = relativePath(from: packageDirectory, to: vlcFramework)
  packageTargets.append(.binaryTarget(name: "MobileVLCKit", path: relative))
  engineDependencies.append(.target(name: "MobileVLCKit"))
}

var libtorrentCxxSettings: [CXXSetting] = [
  .define("DEBUG", .when(configuration: .debug)),
  .define("NDEBUG", .when(configuration: .release)),
]
var libtorrentLinkerSettings: [LinkerSetting] = [
  .linkedLibrary("c++")
]
if enableLibtorrent, let libtorrentRoot {
  libtorrentCxxSettings.append(.define("SAIZEN_HAS_LIBTORRENT", to: "1"))
  libtorrentCxxSettings.append(.define("TORRENT_NO_DEPRECATE"))
  libtorrentCxxSettings.append(
    .unsafeFlags(["-I", libtorrentRoot.appendingPathComponent("include").path])
  )
}

var engineLinkerSettings: [LinkerSetting] = [
  .linkedLibrary("c++"),
  .linkedLibrary("z"),
  .linkedLibrary("bz2"),
  .linkedLibrary("iconv"),
  .linkedLibrary("xml2"),
  .linkedFramework("AVFoundation"),
  .linkedFramework("AudioToolbox"),
  .linkedFramework("CFNetwork"),
  .linkedFramework("CoreGraphics"),
  .linkedFramework("CoreMedia"),
  .linkedFramework("CoreText"),
  .linkedFramework("OpenGLES"),
  .linkedFramework("QuartzCore"),
  .linkedFramework("Security"),
  .linkedFramework("VideoToolbox"),
  .linkedFramework("SystemConfiguration"),
]

// Bare-host integration. Nitrogen generates the bindings; this manifest owns the targets.
packageTargets.append(contentsOf: [
  .target(
    name: "\(name)Cxx",
    dependencies: nitroDependencies,
    path: ".",
    exclude: excludes(in: ".", keeping: cxxSources),
    sources: cxxSources,
    publicHeadersPath: "\(generated)/shared/c++/include",
    cxxSettings: cxxSettings + userHeaderSearchPaths(relativeTo: ".")
  ),
  .target(
    name: "\(name)AppleCxx",
    dependencies: [.target(name: "\(name)Cxx")] + nitroDependencies,
    path: "\(generated)/apple/\(name)AppleCxx",
    cxxSettings: cxxSettings
  ),
  .target(
    name: "SaizenLibtorrent",
    path: "engine/SaizenCore/Torrent",
    exclude: [
      "LibtorrentEngine.swift",
      "PieceStore.swift",
      "TorrentEngine.swift",
    ],
    sources: ["LibtorrentBridge.cpp"],
    publicHeadersPath: ".",
    cxxSettings: libtorrentCxxSettings,
    linkerSettings: libtorrentLinkerSettings
  ),
  .target(
    name: "SaizenEngine",
    dependencies: engineDependencies,
    path: "engine",
    exclude: [
      "SaizenCore/Torrent/LibtorrentBridge.cpp",
      "SaizenCore/Torrent/LibtorrentBridge.h",
      "SaizenCore/Torrent/module.modulemap",
    ],
    swiftSettings: [
      .swiftLanguageMode(.v5),
    ],
    linkerSettings: engineLinkerSettings
  ),
  .target(
    name: name,
    dependencies: [.target(name: "\(name)AppleCxx"), .target(name: "SaizenEngine")] + nitroDependencies,
    path: ".",
    exclude: excludes(in: ".", keeping: swiftSources),
    sources: swiftSources,
    cxxSettings: cxxSettings,
    swiftSettings: [
      // UIKit implementations run synchronously on the host's main thread.
      .swiftLanguageMode(.v5),
      .unsafeFlags(["-strict-concurrency=minimal"]),
      .enableUpcomingFeature("InternalImportsByDefault"),
      .enableUpcomingFeature("MemberImportVisibility"),
      .interoperabilityMode(.Cxx),
      .unsafeFlags(["-Xfrontend", "-clang-header-expose-decls=has-expose-attr-or-stdlib"]),
      .unsafeFlags([
        "-Xfrontend", "-clang-header-expose-module",
        "-Xfrontend", "NitroModules=NitroModules-Swift.h",
      ]),
    ]
  ),
  .target(
    name: "\(name)SwiftBridge",
    dependencies: [.target(name: name), .target(name: "\(name)AppleCxx")] + nitroDependencies,
    path: "\(generated)/apple",
    exclude: excludes(in: "\(generated)/apple", keeping: bridgeSources) + ["c++/include"],
    sources: bridgeSources,
    publicHeadersPath: "c++/include",
    cxxSettings: cxxSettings + userHeaderSearchPaths(relativeTo: "\(generated)/apple") + [
      .unsafeFlags(["-I${GENERATED_MODULEMAP_DIR}", "-fno-modules"])
    ]
  ),
])

let package = Package(
  name: name,
  platforms: [.iOS(.v16), .macOS(.v13)],
  products: packageProducts,
  dependencies: packageDependencies,
  targets: packageTargets,
  cxxLanguageStandard: .cxx20
)

func exists(_ path: String) -> Bool {
  FileManager.default.fileExists(
    atPath: URL(fileURLWithPath: Context.packageDirectory).appendingPathComponent(path).path
  )
}

func excludes(in path: String, keeping sources: [String]) -> [String] {
  var parents: Set<String> = [""]
  for source in sources {
    var components = source.split(separator: "/").dropLast()
    while !components.isEmpty {
      parents.insert(components.joined(separator: "/"))
      components = components.dropLast()
    }
  }
  let root = URL(fileURLWithPath: Context.packageDirectory).appendingPathComponent(path)
  return parents.sorted().flatMap { parent in
    let entries =
      (try? FileManager.default.contentsOfDirectory(
        atPath: root.appendingPathComponent(parent).path)) ?? []
    return entries.sorted().compactMap { entry in
      let entryPath = parent.isEmpty ? entry : "\(parent)/\(entry)"
      return entry.hasPrefix(".") || sources.contains(entryPath) || parents.contains(entryPath)
        ? nil : entryPath
    }
  }
}

func resolveVendorDirectory(from packageDirectory: URL) -> URL? {
  let candidates = [
    packageDirectory.appendingPathComponent("../../../vendor"),
    packageDirectory.appendingPathComponent("../../vendor"),
    packageDirectory.appendingPathComponent("vendor"),
  ]
  for candidate in candidates {
    var isDirectory: ObjCBool = false
    if FileManager.default.fileExists(atPath: candidate.path, isDirectory: &isDirectory),
       isDirectory.boolValue
    {
      return candidate.standardizedFileURL
    }
  }
  return nil
}

func relativePath(from base: URL, to target: URL) -> String {
  let baseComponents = base.standardizedFileURL.pathComponents
  let targetComponents = target.standardizedFileURL.pathComponents
  let common = zip(baseComponents, targetComponents).prefix { $0.0 == $0.1 }.count
  let ups = Array(repeating: "..", count: baseComponents.count - common)
  let rest = Array(targetComponents.dropFirst(common))
  let parts = ups + rest
  return parts.isEmpty ? "." : parts.joined(separator: "/")
}
