import NoteCore
import NotePersistence
import XCTest
@testable import Localnote

final class NoteSessionTests: XCTestCase {
  private enum SyntheticError: Error { case write }

  private final class Store: NoteStore {
    var snapshot: NoteRecoverySnapshot
    var fail = false
    init(_ notes: [Note]) { snapshot = NoteRecoverySnapshot(notes: notes) }
    func loadRecoverySnapshot() throws -> NoteRecoverySnapshot { snapshot }
    func saveRecoverySnapshot(_ snapshot: NoteRecoverySnapshot) throws {
      if fail { throw SyntheticError.write }
      self.snapshot = snapshot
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
}
