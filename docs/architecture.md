# Module boundaries

The Swift package is the source of truth for dependencies. Feature targets cannot import the application or each other; the executable composes them.

| Target | Owns | Dependencies |
| --- | --- | --- |
| NoteCore | Note, stable NoteID, collection invariants | Foundation |
| NotePersistence | NoteStore protocol, versioned atomic JSON adapter | NoteCore |
| NoteEditor | Native live Markdown editing through Binding<String> | SwiftUI, AppKit |
| NotePalette | Fixed rainbow colors, contrast selection and color menu | NoteCore, SwiftUI, AppKit |
| NoteWindows | Native window bridge, floating-note window lifecycle and screen geometry | NoteCore, SwiftUI, AppKit |
| NoteBoard | Free-positioned note cards, selection, creation and geometry intents | NoteCore, SwiftUI, AppKit |
| Localnote | Application shell, session, composition, storage location | Feature targets |

## Integration contracts

- Note IDs are generated once and preserved across edits, ordering, encoding and decoding. No title, timestamp, account or synchronization metadata is required or stored.
- The editor receives a text binding; it does not read or write files. The board takes an ordered snapshot, selection binding, creation, activation, raising and geometry callbacks, and a host-supplied editor for the selected card. The array order is back-to-front and drag/resize previews commit geometry only at the end of the gesture. Its preview is derived from note text, never stored as a title.
- The session is the single in-process writer; windows share it, while each window owns its selection. Store methods are synchronous, throwing, and called serially. The JSON adapter validates identity and geometry, stages a complete versioned snapshot next to notes.json, and atomically publishes it with a same-directory rename. Individual note edits are immediately saved to a bounded atomic journal tied to the snapshot fingerprint; structural changes and a single idle checkpoint consolidate the journal into the complete snapshot, including the deletion recovery slot. A valid pending checkpoint is recovered at startup, while an unapplied journal is replayed; corrupt, unmatched, or unsupported data is kept intact and reported instead of being replaced. External edits or multiple independent writing processes are not supported yet.
- The palette owns color presentation and menu choices, not persisted note data. The application supplies card background and foreground colors and menu actions to the board, and passes contrasting text colors to the native editor. Each successful session load starts the new-note cycle at the persisted note count modulo seven; subsequent creations advance it independently of stacking order or manual color changes. The board window manager configures its specific AppKit window. An application-owned floating-window presenter observes the same session and supplies editor content to one native window per floated note. Close hides the note, and the window manager reports geometry and visibility changes without writing storage. Display recovery preserves a window on its existing monitor when possible and otherwise constrains it to an available visible screen.
- No feature target should import another feature target except the documented dependencies. Add new interfaces in the owning target and compose them in the application rather than creating circular dependencies.
- Maintain storage compatibility; bump the snapshot version and implement migration before changing its format. Version 2 preserves a back-to-front array order, stable rainbow color identifiers, board geometry and optional independent floating-window geometry, visibility and on-top state. Version 3 adds the most recently deleted note and its previous position. Version 4 protects journal-aware readers against downgrade to older binaries which would ignore journaled edits. Version 1 notes migrate with deterministic defaults without replacing their original file until a save. A failed load must never be interpreted as an empty notebook.

## Parallel development

Editor behavior, palette design, board layout, window behavior and storage can be developed separately in their owning directories. Keep new tests with the corresponding target; the initial XCTest target covers model and persistence contracts. Coordinate changes to the package manifest, shared model, storage schema and composition root.

This is a foundation, not a full sticky-note product. The selected board card owns the live editor; other cards display simple previews. Editing writes a bounded journal synchronously, followed by a one-shot checkpoint after 750 ms of inactivity or a structural change. Quitting flushes pending checkpoints. The synthetic 500-note benchmark exercises startup, typing writes, recovery, and checkpoint latency without accessing actual notes. Native UI performance and memory behavior should also be exercised on a physical Mac before release.

## Editing lists

Return continues a Markdown bullet, number, or unchecked task at the current indentation. Return on an empty item ends the list. Tab and Shift-Tab nest or unnest the current item. Click a task’s brackets, or press Control-Return while on the task line, to toggle its Markdown checkbox. The document remains plain text; undo and redo use the native editor.

Board and floating editors use the same ID-based session binding and native Markdown editor. Each native editor owns its undo history; replacing its document after a change in another presentation invalidates stale undo ranges without registering a new edit. Focus requests remain pending until a native window can accept them. The workspace integration test exercises the successful lifecycle through a temporary JSON store, hosted native editors, and actual floating-window callbacks without touching a user's notes.
