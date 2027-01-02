# Localnote

A lightweight, native macOS notepad using SwiftUI and AppKit. Notes are plain text with stable UUIDs, without timestamps, mandatory titles, accounts, or cloud services.

## Install

Download the ZIP for your Mac architecture (arm64 for Apple silicon, x86_64 for Intel) from a [release](https://github.com/JFWooten4/localnote/releases) or the `Localnote-macOS` artifact of a successful macOS workflow. The artifact built by CI targets its runner's native architecture; a matching download may not be available for every Mac. Verify the supplied SHA-256 checksum with `shasum -a 256 -c Localnote-macOS-<arch>.zip.sha256` in the download directory, substituting the actual architecture. Extract `Localnote.app`, move it into Applications, and open it in Finder. No Xcode, Swift compiler, package manager, account, or internet connection is needed to use an installed app. The app is ad-hoc signed, not notarized or signed with a Developer ID; macOS may decline to open a downloaded build under Gatekeeper. Only use builds you trust, and follow Apple's normal security guidance rather than disabling Gatekeeper.

## Build and run

Requires macOS 13 or later and the Swift 5.9 or newer toolchain (Xcode 15 or newer). No external Swift packages are required.

```sh
swift test
bash scripts/build-app.sh
bash scripts/archive-app.sh
open dist/Localnote.app
```

The script builds a release executable, assembles the application bundle from a checked-in property list, renders the rainbow sticky-note app icon at every standard macOS resolution, and signs it locally with an ad-hoc signature. It does not require a developer account, signing certificate or network service. The result targets the build machine's architecture. The build is repeatable from source; byte-identical output across SDKs or toolchain versions is not guaranteed. It is not notarized.

The archive script extracts the ZIP into a fresh temporary directory, validates the bundle, icon resolutions, and signature again, and executes its built-in standalone verification mode with network access denied and no development tools on PATH. It exercises note creation, editing, saving, and restoration against a temporary snapshot, not personal notes. The archive and checksum are uploaded by the macOS workflow; when a GitHub release is published, the same verified files are attached to its tag. Use the same Xcode/Swift version locally as CI for comparable builds.

The offline smoke check verifies the installed binary's local storage path through the production session, not interactive GUI behavior or the remaining feature checklist. To manually test the GUI, use a separate test macOS account, open the extracted app while disconnected, create and edit a sample note, quit, relaunch, and confirm the edit remains.

## Create notes

Click Localnote's menu-bar icon, choose File > New Note or press Command-N while Localnote is active. Each action creates a note directly on the board, with the editor focused. The default global shortcut uses Option-Shift-Command and the ANSI N key position, including when another app is active or the board is closed. Use Localnote > Settings to record a different global shortcut, restore the default, or disable it. Global shortcuts use macOS registration rather than monitoring other applications, and require no Accessibility or Input Monitoring permission. If macOS reports a shortcut registration conflict, the previous shortcut is retained. Some system or app shortcuts may not report conflicts, so select a distinct combination. Localnote remains running when the board closes; quit Localnote to release its global shortcut and menu-bar item.

## Find in notes

Choose Note > Find in Notes or press Command-F to search all notes without changing their order. Matching text is highlighted in contextual previews. Select a result (or press Return for the first result) to open and focus its note; Escape closes the search panel.

## Rainbow notes

Use the plus button to add a note, drag its top grip to move it, and drag the lower-right handle to resize it. Enable Keyboard Navigation in macOS if needed, then use Tab and Shift-Tab to focus the controls. A contrasting outline identifies the focused move or resize handle; the arrow keys adjust that handle by 16 points. Use the note’s compact action menu to change its color, float it, or delete it without right-clicking.

New notes cycle through red, orange, yellow, green, cyan, blue, and violet. Use the action menu or right-click a note's drag handle or its inactive preview to select a different color, without changing the creation cycle. The editor and the rest of the card automatically use a contrasting black or white foreground. Colors persist with each note; on startup the creation cycle resumes from the saved note count.

## Floating notes

Right-click a note’s drag handle or inactive preview and choose Open Floating Note to edit it in its own movable, resizable macOS window. Choose Always on Top in the context menu or use the floating window’s pin button. Closing the floating window hides it without deleting the note. Use Floating Notes in the application menu to reopen individual notes, restore hidden notes, or hide all floating windows. The same Markdown text and rainbow color are shared with the board. Window positions, sizes, visibility, and pin states persist independently of the board; a window on a disconnected display is recovered onto an available screen.

## Editing notes

Use the standard macOS Edit commands to cut, copy, paste, select all, undo, and redo. Clipboard text retains the literal Markdown, including list indentation, numbering, and `[ ]` or `[x]` checkbox markers, rather than copying the editor's visual formatting. When another application supplies both styled content and plain text, Localnote prefers the plain text to preserve the original Markdown.

## Local storage

Notes are saved to `~/Library/Application Support/Localnote/notes.json` as an ordered, versioned JSON snapshot. Each note has an immutable ID, text, color, board geometry, and optional floating-window state. The session saves after edits and displays storage failures with a retry action. Loading an invalid or unsupported snapshot blocks editing instead of overwriting the file. Data is not encrypted by the application; make local backups as needed.

## Development

See [module boundaries](docs/architecture.md) for independent development areas and integration contracts.
