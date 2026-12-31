import AppKit
import SwiftUI
import XCTest
import NoteCore
import NotePersistence
import NoteWindows
@testable import Localnote

final class WorkspaceIntegrationTests: XCTestCase {
  private enum IntegrationError: Error { case timeout }
  @MainActor
  func testBoardAndNativeFloatingEditorShareOneRecoverableNote() async throws {
    _ = NSApplication.shared
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = JSONNoteStore(fileURL: folder.appendingPathComponent("notes.json"))
    let session = NoteSession(store: store)
    let windows = FloatingNoteWindows()
    let presenter = FloatingNotePresenter(session: session, windows: windows)
    let id = try XCTUnwrap(session.createNote(geometry: NoteGeometry(x: 24, y: 32)))
    let other = try XCTUnwrap(session.createNote())
    session.moveToFront(id: id)
    let geometry = NoteGeometry(x: 80, y: 104, width: 360, height: 240)
    session.updateNote(id: id) { $0.geometry = geometry; $0.color = .cyan }

    let board = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
                         styleMask: [.titled], backing: .buffered, defer: false)
    board.isReleasedWhenClosed = false
    board.contentView = NSHostingView(rootView: SessionNoteEditor(session: session, id: id, focusRequest: UUID()))
    board.orderFront(nil)
    defer { board.close() }
    defer { windows.synchronize([:], makeContent: { _ in NSView() }, onChange: { _, _ in }) }
    let boardEditor = try await waitFor("board editor") { self.editor(in: board.contentView) }
    try await waitFor("board keyboard focus") { board.firstResponder === boardEditor ? true : nil }
    let initial = "# Agenda\n- [ ] First item"
    let boardUndo = try XCTUnwrap(boardEditor.undoManager)
    boardUndo.groupsByEvent = false
    boardUndo.beginUndoGrouping()
    boardEditor.insertText(initial, replacementRange: NSRange(location: 0, length: 0))
    boardEditor.breakUndoCoalescing()
    boardUndo.endUndoGrouping()
    XCTAssertEqual(session.notes.last?.text, initial)
    XCTAssertTrue(boardUndo.canUndo)

    presenter.show(id)
    let floating = try XCTUnwrap(windows.window(for: id))
    let floatingEditor = try await waitFor("floating editor") { self.editor(in: floating.contentView) }
    try await waitFor("floating keyboard focus") { floating.firstResponder === floatingEditor ? true : nil }
    XCTAssertEqual(floatingEditor.string, initial)
    let floatingUndo = try XCTUnwrap(floatingEditor.undoManager)
    XCTAssertFalse(boardUndo === floatingUndo)
    let replacement = "# Agenda\n- [x] First item\n- [ ] Second item"
    floatingUndo.groupsByEvent = false
    floatingUndo.beginUndoGrouping()
    floatingEditor.insertText(replacement, replacementRange: NSRange(location: 0, length: (initial as NSString).length))
    floatingEditor.breakUndoCoalescing()
    floatingUndo.endUndoGrouping()
    XCTAssertEqual(session.notes.last?.text, replacement)
    try await waitFor("board receives floating edit") { boardEditor.string == replacement ? true : nil }
    XCTAssertFalse(boardUndo.canUndo, "Old board ranges must not undo edits from another presentation")
    XCTAssertTrue(floatingUndo.canUndo)
    floatingUndo.undo()
    XCTAssertEqual(session.notes.last?.text, initial)
    floatingUndo.redo()
    XCTAssertEqual(session.notes.last?.text, replacement)

    presenter.toggleAlwaysOnTop(id)
    XCTAssertEqual(floating.level, .floating)
    // Native close must hide rather than delete; restoring must reuse the editor.
    floating.performClose(nil)
    try await waitFor("native close persists hide") {
      session.notes.last?.floatingWindow?.isVisible == false ? true : nil
    }
    XCTAssertEqual(session.notes.map(\.id), [other, id])
    presenter.restoreHidden()
    XCTAssertTrue(windows.window(for: id) === floating)
    XCTAssertTrue(floating.isVisible)
    XCTAssertTrue(self.editor(in: floating.contentView) === floatingEditor)

    let saved = try XCTUnwrap(session.notes.last)
    XCTAssertTrue(session.deleteNote(id: id))
    try await waitFor("deleted native window removed") { windows.window(for: id) == nil ? true : nil }
    XCTAssertEqual(session.recentlyDeleted?.note, saved)
    XCTAssertEqual(session.notes.map(\.id), [other])
    // Stale editor callbacks must not recreate a deleted note.
    session.updateText(id: id, text: "stale")
    XCTAssertEqual(session.recentlyDeleted?.note, saved)
    XCTAssertEqual(session.restoreNote(), id)
    let recovered = try await waitFor("recovered native window") { windows.window(for: id) }
    XCTAssertFalse(recovered === floating)
    XCTAssertEqual(session.notes.last, saved)
    XCTAssertEqual(try store.loadRecoverySnapshot().recentlyDeleted, nil)
    let reopened = NoteSession(store: store)
    XCTAssertEqual(reopened.notes, session.notes)
    XCTAssertEqual(reopened.notes.last?.geometry, geometry)
    XCTAssertEqual(reopened.notes.last?.color, .cyan)
    XCTAssertEqual(reopened.notes.last?.text, replacement)
  }

  @MainActor
  private func editor(in view: NSView?) -> NSTextView? {
    guard let view else { return nil }
    if let textView = view as? NSTextView { return textView }
    for child in view.subviews {
      if let result = editor(in: child) { return result }
    }
    return nil
  }

  @MainActor
  @discardableResult
  private func waitFor<T>(_ description: String, _ condition: () -> T?) async throws -> T {
    for _ in 0..<100 {
      if let result = condition() { return result }
      try await Task.sleep(nanoseconds: 20_000_000)
    }
    XCTFail("Native presentation did not settle: \(description)")
    throw IntegrationError.timeout
  }
}
