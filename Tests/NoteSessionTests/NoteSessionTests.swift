import NoteCore
import NotePersistence
import XCTest
@testable import Localnote

final class NoteSessionTests: XCTestCase {
  private enum SyntheticError: Error { case write }

  private final class Store: NoteStore {
    var snapshot: NoteRecoverySnapshot
    var fail = false
    var incremental = false
    var writes = 0
    var edits = 0
    init(_ notes: [Note]) { snapshot = NoteRecoverySnapshot(notes: notes) }
    func loadRecoverySnapshot() throws -> NoteRecoverySnapshot { snapshot }
    func saveRecoverySnapshot(_ snapshot: NoteRecoverySnapshot) throws {
      if fail { throw SyntheticError.write }
      writes += 1
      self.snapshot = snapshot
    }
    func saveChange(_ note: Note, in snapshot: NoteRecoverySnapshot) throws -> Bool {
      if !incremental {
        try saveRecoverySnapshot(snapshot)
        return false
      }
      if fail { throw SyntheticError.write }
      edits += 1
      self.snapshot = snapshot
      return true
    }
  }

  func testFailedDeleteAndRestoreDoNotChangeVisibleState() async {
    await MainActor.run {
      let note = Note(text: "Synthetic")
      let store = Store([note])
      let session = NoteSession(store: store)
      store.fail = true
      XCTAssertFalse(session.deleteNote(id: note.id))
      XCTAssertEqual(session.notes, [note])
      XCTAssertNil(session.recentlyDeleted)
      store.fail = false
      XCTAssertTrue(session.deleteNote(id: note.id))
      XCTAssertTrue(session.notes.isEmpty)
      XCTAssertEqual(session.recentlyDeleted?.note, note)
      session.updateText(id: note.id, text: "Stale editor")
      XCTAssertEqual(session.recentlyDeleted?.note, note)
      store.fail = true
      XCTAssertNil(session.restoreNote())
      XCTAssertTrue(session.notes.isEmpty)
      XCTAssertEqual(session.recentlyDeleted?.note, note)
      store.fail = false
      XCTAssertEqual(session.restoreNote(), note.id)
      XCTAssertEqual(session.notes, [note])
      XCTAssertNil(session.recentlyDeleted)
      XCTAssertNil(session.restoreNote())
    }
  }

  @MainActor
  func testTypingCheckpointsOnceAfterIdle() async throws {
    let note = Note(text: "Synthetic")
    let store = Store([note])
    store.incremental = true
    let session = NoteSession(store: store)
    for index in 0..<100 { session.updateText(id: note.id, text: "Edit \(index)") }
    XCTAssertEqual(store.edits, 100)
    XCTAssertEqual(store.writes, 0)
    XCTAssertEqual(store.snapshot.notes.first?.text, "Edit 99")
    try await Task.sleep(nanoseconds: 1_000_000_000)
    XCTAssertEqual(store.writes, 1)
    try await Task.sleep(nanoseconds: 1_000_000_000)
    XCTAssertEqual(store.writes, 1)
    session.flush()
    XCTAssertEqual(store.writes, 1)
  }

  @MainActor
  func testFailedEditRetryAndQuitFlush() {
    let first = Note(text: "First"), second = Note(text: "Second")
    let store = Store([first, second])
    store.incremental = true
    let session = NoteSession(store: store)
    store.fail = true
    session.updateText(id: first.id, text: "Pending")
    XCTAssertNotNil(session.problem)
    store.fail = false
    session.updateText(id: second.id, text: "Latest")
    XCTAssertEqual(store.writes, 1)
    XCTAssertEqual(store.edits, 0)
    XCTAssertEqual(store.snapshot.notes.map(\.text), ["Pending", "Latest"])
    XCTAssertNil(session.problem)
    session.updateText(id: second.id, text: "Quit")
    session.flush()
    XCTAssertEqual(store.writes, 2)
    XCTAssertEqual(store.snapshot.notes.last?.text, "Quit")
  }
}
