# Localnote

A lightweight, native macOS notepad using SwiftUI and AppKit. Notes are plain text with stable UUIDs, without timestamps, mandatory titles, accounts, or cloud services.

## Build and run

Requires macOS 13 or later and the Swift 5.9 or newer toolchain (Xcode 15 or newer). No external Swift packages are required.

```sh
swift test
bash scripts/build-app.sh
open dist/Localnote.app
```

The script builds a release executable, assembles the application bundle from a checked-in property list and signs it locally with an ad-hoc signature. It does not require a developer account, signing certificate or network service. The result targets the build machine's architecture. The build is repeatable from source; byte-identical output across SDKs or toolchain versions is not guaranteed. It is not notarized.

The macOS workflow runs Swift tests, builds and validates the bundle, and uploads a zipped app. Use the same Xcode/Swift version locally as CI for comparable builds.

## Find in notes

Choose Note > Find in Notes or press Command-F to search all notes without changing their order. Matching text is highlighted in contextual previews. Select a result (or press Return for the first result) to open and focus its note; Escape closes the search panel.

## Local storage

Notes are saved to `~/Library/Application Support/Localnote/notes.json` as an ordered, versioned JSON snapshot. Each note has only an immutable ID and text. The session saves after edits and displays storage failures with a retry action. Loading an invalid or unsupported snapshot blocks editing instead of overwriting the file. Data is not encrypted by the application; make local backups as needed.

## Development

See [module boundaries](docs/architecture.md) for independent development areas and integration contracts.
