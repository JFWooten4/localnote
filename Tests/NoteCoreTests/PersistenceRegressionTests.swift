import Foundation
import XCTest
import NoteCore
import NotePersistence

final class PersistenceRegressionTests: XCTestCase {
  private func withStore(_ body: (JSONNoteStore) throws -> Void) throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    try body(JSONNoteStore(fileURL: folder.appendingPathComponent("notes.json")))
  }

  func testMarkdownSourceSurvivesRepeatedSnapshots() throws {
    try withStore { store in
      var note = Note(text: "# Heading\n\n**bold** _italic_ ~~strike~~ `code`\n[link](https://example.com)\n- [ ] open\n  - nested\n1. first\n🦄\n")
      let other = Note(text: "unchanged")
      try store.save([note, other])
      XCTAssertEqual(try store.load(), [note, other])
      note.text = note.text.replacingOccurrences(of: "[ ]", with: "[x]")
      try store.save([note, other])
      XCTAssertEqual(try JSONNoteStore(fileURL: store.fileURL).load(), [note, other])
    }
  }

  func testRejectedReplacementLeavesCommittedBytesIntact() throws {
    try withStore { store in
      let note = Note(text: "last successful save")
      try store.save([note])
      let committed = try Data(contentsOf: store.fileURL)
      XCTAssertThrowsError(try store.save([note, Note(id: note.id, text: "duplicate")])) {
        XCTAssertEqual($0 as? NoteCollectionError, .duplicateID(note.id))
      }
      XCTAssertEqual(try Data(contentsOf: store.fileURL), committed)
      XCTAssertEqual(try store.load(), [note])
    }
  }

  func testTruncatedSnapshotIsNotSilentlyReplaced() throws {
    try withStore { store in
      let truncated = Data(#"{"version":1,"notes":["#.utf8)
      try truncated.write(to: store.fileURL)
      XCTAssertThrowsError(try store.load())
      XCTAssertEqual(try Data(contentsOf: store.fileURL), truncated)
    }
  }

  func testUncommittedNeighborDoesNotReplaceSnapshot() throws {
    try withStore { store in
      let note = Note(text: "committed")
      try store.save([note])
      // Simulate an abandoned staged write, not an actual process crash.
      let abandoned = store.fileURL.deletingLastPathComponent().appendingPathComponent("notes.json.pending")
      try Data(#"{"version":1,"notes":["#.utf8).write(to: abandoned)
      XCTAssertEqual(try JSONNoteStore(fileURL: store.fileURL).load(), [note])
      let replacement = Note(id: note.id, text: "next successful save")
      try store.save([replacement])
      XCTAssertEqual(try store.load(), [replacement])
    }
  }
}
