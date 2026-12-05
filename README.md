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

## Appearance and keyboard navigation

Notes use seven rainbow paper colors with dark text in both system appearances.
The initial color is derived from the stable note ID, without changing the stored
format. The native note list remains available without a navigation toolbar;
the editor fills the remaining window. Native window controls are retained.

Use Tab and Shift-Tab to move between the note list, New Note button, and
editor (enable Keyboard Navigation in macOS System Settings if needed).
Use the arrow keys in the list to select a note, and Space to activate the
focused New Note button. A newly created note moves focus to its editor.
On macOS, verify keyboard focus, VoiceOver labels, selection, and paper colors
in both appearances at the minimum window size and after resizing.

## Local storage

Notes are saved to `~/Library/Application Support/Localnote/notes.json` as an ordered, versioned JSON snapshot. Each note has only an immutable ID and text. The session saves after edits and displays storage failures with a retry action. Loading an invalid or unsupported snapshot blocks editing instead of overwriting the file. Data is not encrypted by the application; make local backups as needed.

## Development

See [module boundaries](docs/architecture.md) for independent development areas and integration contracts.
