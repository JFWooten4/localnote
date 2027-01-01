import Foundation
import NoteCore
import NotePersistence
import XCTest
@testable import Localnote

final class NoteSessionRecoveryTests: XCTestCase {
  private func temporaryStore() throws -> JSONNoteStore {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    addTeardownBlock { try FileManager.default.removeItem(at: directory) }
    return JSONNoteStore(fileURL: directory.appendingPathComponent("notes.json"))
  }

  @MainActor
  func testUnreadableSnapshotBlocksCreationAndReloadsAfterRecovery() throws {
    let store = try temporaryStore()
    let original = Note(text: "Preserved **Markdown**")
    try store.save([original])
    let valid = try Data(contentsOf: store.fileURL)
    let invalid = Data("not JSON".utf8)
    try invalid.write(to: store.fileURL)
    let session = NoteSession(store: store)
    XCTAssertFalse(session.isLoaded)
    XCTAssertNotNil(session.problem)
    XCTAssertNil(session.createNote())
    session.updateText(id: original.id, text: "Must not overwrite")
    XCTAssertEqual(try Data(contentsOf: store.fileURL), invalid)
    try valid.write(to: store.fileURL)
    session.retry()
    XCTAssertTrue(session.isLoaded)
    XCTAssertNil(session.problem)
    XCTAssertEqual(session.notes, [original])
  }

  @MainActor
  func testRestartRecoversPendingDeletionAndRestoresExactSavedNote() throws {
    let store = try temporaryStore()
    let older = Note(text: "- [x] task 🦄", color: .violet,
      geometry: NoteGeometry(x: 80, y: 100, width: 300, height: 200),
      floatingWindow: NoteFloatingWindow(geometry: NoteGeometry(x: -1500, y: 150, width: 340, height: 220),
        isVisible: false, isAlwaysOnTop: true))
    let newer = Note(text: "Other", color: .cyan)
    try store.save([older, newer])
    let staged = JSONNoteStore(fileURL: store.fileURL.deletingLastPathComponent().appendingPathComponent("staged.json"))
    var snapshot = NoteRecoverySnapshot(notes: [older, newer])
    XCTAssertTrue(snapshot.delete(id: older.id))
    try staged.saveRecoverySnapshot(snapshot)
    try Data(contentsOf: staged.fileURL).write(to: store.pendingURL)
    let restarted = NoteSession(store: store)
    XCTAssertTrue(restarted.isLoaded)
    XCTAssertEqual(restarted.notes, [newer])
    XCTAssertEqual(restarted.recentlyDeleted?.note, older)
    XCTAssertFalse(FileManager.default.fileExists(atPath: store.pendingURL.path))
    XCTAssertEqual(restarted.restoreNote(), older.id)
    let afterUndo = NoteSession(store: store)
    XCTAssertEqual(afterUndo.notes, [older, newer])
    XCTAssertNil(afterUndo.recentlyDeleted)
  }

  @MainActor
  func testSessionRecoversJournalAndCheckpointsWithoutManualSave() throws {
    let store = try temporaryStore()
    let a = Note(text: "A", color: .orange), b = Note(text: "B", color: .blue)
    try store.save([a, b])
    let base = try Data(contentsOf: store.fileURL)
    var session: NoteSession? = NoteSession(store: store)
    session?.updateText(id: a.id, text: "- [x] edited")
    session?.updateNote(id: b.id) { $0.geometry.x = 111 }
    let expected = try XCTUnwrap(session?.notes)
    XCTAssertTrue(store.hasPendingEdits)
    XCTAssertEqual(try Data(contentsOf: store.fileURL), base)
    session = nil
    let reopenedStore = JSONNoteStore(fileURL: store.fileURL)
    let reopened = NoteSession(store: reopenedStore)
    XCTAssertTrue(reopenedStore.hasPendingEdits)
    XCTAssertEqual(reopened.notes, expected)
    reopened.flush()
    XCTAssertFalse(reopenedStore.hasPendingEdits)
    XCTAssertFalse(FileManager.default.fileExists(atPath: store.editsURL.path))
    XCTAssertEqual(try JSONNoteStore(fileURL: store.fileURL).load(), expected)
  }

  @MainActor
  func testCorruptJournalBlocksRetryUntilValidBytesRestored() throws {
    let store = try temporaryStore()
    let note = Note(text: "Original")
    try store.save([note])
    let session = NoteSession(store: store)
    session.updateText(id: note.id, text: "Durable first edit")
    let validJournal = try Data(contentsOf: store.editsURL)
    let base = try Data(contentsOf: store.fileURL)
    let invalidJournal = Data("broken journal".utf8)
    try invalidJournal.write(to: store.editsURL, options: .atomic)
    session.updateText(id: note.id, text: "Unsaved latest edit")
    XCTAssertNotNil(session.problem)
    XCTAssertEqual(session.notes[0].text, "Unsaved latest edit")
    session.retry()
    XCTAssertNotNil(session.problem)
    XCTAssertEqual(try Data(contentsOf: store.fileURL), base)
    XCTAssertEqual(try Data(contentsOf: store.editsURL), invalidJournal)
    try validJournal.write(to: store.editsURL, options: .atomic)
    session.retry()
    XCTAssertNil(session.problem)
    XCTAssertEqual(try JSONNoteStore(fileURL: store.fileURL).load(), session.notes)
    XCTAssertFalse(FileManager.default.fileExists(atPath: store.editsURL.path))
  }
}
