# Module boundaries

The Swift package is the source of truth for dependencies. Feature targets cannot import the application or each other; the executable composes them.

| Target | Owns | Dependencies |
| --- | --- | --- |
| NoteCore | Note, stable NoteID, collection invariants | Foundation |
| NotePersistence | NoteStore protocol, versioned atomic JSON adapter | NoteCore |
| NoteEditor | Text editing through Binding<String> | SwiftUI |
| NotePalette | Injectable semantic colors | SwiftUI, AppKit |
| NoteWindows | Window configuration protocol and native window bridge | SwiftUI, AppKit |
| NoteBoard | Note previews, selection and creation intent | NoteCore, SwiftUI |
| Localnote | Application shell, session, composition, storage location | Feature targets |

## Integration contracts

- Note IDs are generated once and preserved across edits, ordering, encoding and decoding. No title, timestamp, account or synchronization metadata is required or stored.
- The editor receives a text binding; it does not read or write files. The board takes an ordered snapshot, selection binding and creation callback. Its preview is derived from note text, never stored as a title.
- The session is the single in-process writer; windows share it, while each window owns its selection. Store methods are synchronous and throwing, but a dedicated serial utility queue performs loading and writing away from the main actor. The session indexes note IDs, coalesces edits into 250 ms save bursts, and drains pending writes on normal application termination. The JSON adapter validates identity and replaces the snapshot atomically. External edits or multiple independent writing processes are not supported yet.
- The palette owns presentation defaults, not data. The window manager operates on a specific AppKit window provided by the hosting view.
- No feature target should import another feature target except the documented dependencies. Add new interfaces in the owning target and compose them in the application rather than creating circular dependencies.
- Maintain storage compatibility; bump the snapshot version and implement migration before changing its format. A failed load must never be interpreted as an empty notebook.

## Parallel development

Editor behavior, palette design, board layout, window behavior and storage can be developed separately in their owning directories. Keep new tests with the corresponding target; the initial XCTest target covers model and persistence contracts. Coordinate changes to the package manifest, shared model, storage schema and composition root.

This is a foundation, not a full sticky-note product. Rich text, deletion, board geometry, custom palettes, per-note windows, recovery of unsaved changes after an unexpected process exit are future features. The version-1 format remains a compact, complete JSON snapshot; only one write is in flight and no timer runs while the notebook is clean. An abrupt process exit can lose edits not yet written, and a normal quit performs a final synchronous flush. The UI and build should be exercised on macOS before release.

## Performance verification

The macOS CI suite exercises a 500-note session, burst coalescing, automatic persistence, no-op edits, failed-save retry, and final flush. To profile actual launch time, typing latency, memory, and idle CPU, run the release bundle with a representative notebook in Instruments (App Launch, Time Profiler, and Allocations). CI checks behavior rather than asserting unstable wall-clock or hardware-specific thresholds.
