// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "Localnote",
  platforms: [.macOS(.v13)],
  products: [
    .library(name: "NoteCore", targets: ["NoteCore"]),
    .library(name: "NotePersistence", targets: ["NotePersistence"])
  ],
  targets: [
    .target(name: "NoteCore"),
    .target(name: "NotePersistence", dependencies: ["NoteCore"]),
    .testTarget(name: "NoteCoreTests", dependencies: ["NoteCore", "NotePersistence"])
  ]
)
