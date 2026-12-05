# Localnote

A lightweight, native macOS notepad using SwiftUI and AppKit. Notes are plain text with stable UUIDs, without timestamps, mandatory titles, accounts, or cloud services.

## Install

1. Download the ZIP for your Mac from [Releases](https://github.com/jfwooten4/localnote/releases), or download the `Localnote-macOS` artifact from a successful [macOS workflow run](https://github.com/jfwooten4/localnote/actions). Workflow artifacts contain the distribution ZIP.
2. Verify the accompanying SHA-256 checksum with `shasum -a 256 -c Localnote-macOS-<architecture>.zip.sha256` (replace `<architecture>` with the downloaded filename's architecture).
3. Extract the ZIP, move `Localnote.app` to Applications, and open it from Finder. The app requires macOS 13 or later, and an architecture matching the archive (`arm64` for Apple Silicon, `x86_64` for Intel). No Swift, Xcode, development checkout, account, or network connection is required to run it.

These builds are ad-hoc signed, not Developer ID signed or notarized. Gatekeeper may block a downloaded build. Only after verifying the provenance and checksum, use System Settings > Privacy & Security > Open Anyway if macOS offers that option, or build from trusted source locally. Do not disable Gatekeeper globally.

To uninstall, quit Localnote and remove the app from Applications. Your local notes remain in Application Support; back them up before intentionally deleting that directory.

## Build and run

Requires macOS 13 or later and the Swift 5.9 or newer toolchain (Xcode 15 or newer). No external Swift packages are required.

```sh
swift test
bash scripts/build-app.sh
open dist/Localnote.app
```

The script builds a release executable, assembles the application bundle from a checked-in property list and signs it locally with an ad-hoc signature. It does not require a developer account, signing certificate or network service. The result targets the build machine's architecture. The build is repeatable from source; byte-identical output across SDKs or toolchain versions is not guaranteed. It is not notarized.

The macOS workflow runs Swift tests, builds and validates the bundle, checks an extracted copy with networking denied, and uploads the distribution ZIP and SHA-256 checksum. Use the same Xcode/Swift version locally as CI for comparable builds.

To create and validate the same distribution files locally:

```sh
bash scripts/package-app.sh
```

The smoke test extracts the ZIP into a temporary directory outside the checkout, verifies its signature and metadata, and runs the packaged executable with an empty environment and a network-denying macOS sandbox. It exercises note creation, editing, persistence, and reload in isolated temporary storage; it does not automate GUI interactions. For a manual GUI check, disconnect from the network, open the extracted app from Finder, create and edit a note, quit, reopen, and confirm the text is preserved.

## Releases

CI produces an architecture-qualified ZIP and checksum on each successful build. To publish those files, update `CFBundleShortVersionString` and `CFBundleVersion` in `packaging/Info.plist`, commit the change, and push a matching version tag (for example, `v0.1.0`). The tag build must pass the same tests and packaging checks before the release job publishes its assets. Ordinary branch and pull-request runs never publish releases. The workflow currently distributes the architecture of its macOS runner; for another architecture, build and package on a matching Mac.


## Local storage

Notes are saved to `~/Library/Application Support/Localnote/notes.json` as an ordered, versioned JSON snapshot. Each note has only an immutable ID and text. The session saves after edits and displays storage failures with a retry action. Loading an invalid or unsupported snapshot blocks editing instead of overwriting the file. Data is not encrypted by the application; make local backups as needed.

## Development

See [module boundaries](docs/architecture.md) for independent development areas and integration contracts.
