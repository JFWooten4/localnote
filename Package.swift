// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "Localnote",
  platforms: [.macOS(.v13)],
  products: [
    .library(name: "NoteCore", targets: ["NoteCore"]),
    .library(name: "NotePersistence", targets: ["NotePersistence"]),
    .library(name: "NoteEditor", targets: ["NoteEditor"]),
    .library(name: "NotePalette", targets: ["NotePalette"]),
    .library(name: "NoteWindows", targets: ["NoteWindows"]),
    .library(name: "NoteBoard", targets: ["NoteBoard"]),
    .executable(name: "Localnote", targets: ["Localnote"])
  ],
  targets: [
    .target(name: "NoteCore"),
    .target(name: "NoteCommands"),
    .target(name: "NotePersistence", dependencies: ["NoteCore"]),
    .target(name: "NoteEditor"),
    .target(name: "NotePalette", dependencies: ["NoteCore"]),
    .target(name: "NoteWindows", dependencies: ["NoteCore"]),
    .target(name: "NoteBoard", dependencies: ["NoteCore"]),
    .executableTarget(name: "Localnote", dependencies: [
      "NoteCore", "NotePersistence", "NoteEditor", "NotePalette", "NoteWindows", "NoteBoard", "NoteCommands"
    ]),
    .testTarget(name: "NoteCommandsTests", dependencies: ["NoteCommands"]),
    .testTarget(name: "NoteCoreTests", dependencies: ["NoteCore", "NotePersistence"]),
    .testTarget(name: "NoteEditorTests", dependencies: ["NoteEditor"]),
    .testTarget(name: "NoteSessionTests", dependencies: ["Localnote", "NoteCore", "NotePersistence", "NoteWindows"]),
    .testTarget(name: "NotePaletteTests", dependencies: ["NotePalette", "NoteCore"]),
    .testTarget(name: "NoteWindowsTests", dependencies: ["NoteWindows", "NoteCore"])
  ]
)
