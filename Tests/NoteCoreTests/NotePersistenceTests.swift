import Foundation
import NoteCore
import NotePersistence
import XCTest

final class NotePersistenceTests: XCTestCase {
  private func withStore(_ body: (JSONNoteStore) throws -> Void) throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    try body(JSONNoteStore(fileURL: folder.appendingPathComponent("notes.json")))
  }

  func testLegacySnapshotMigratesWithoutChangingIdentityTextOrOrder() throws {
    try withStore { store in
      let first = UUID(), second = UUID()
      let legacy = Data("""
      {"version":1,"notes":[{"id":"\(first.uuidString)","text":"# A"},
      {"id":"\(second.uuidString)","text":"- [x] B"}]}
      """.utf8)
      try legacy.write(to: store.fileURL)
      let notes = try store.load()
      XCTAssertEqual(notes.map(\.id), [first, second])
      XCTAssertEqual(notes.map(\.text), ["# A", "- [x] B"])
      XCTAssertEqual(notes.map(\.color), [.red, .orange])
      XCTAssertEqual(notes.map(\.geometry), [
        NoteGeometry(), NoteGeometry(x: 24, y: 24)
      ])
      XCTAssertTrue(notes.allSatisfy { $0.floatingWindow == nil })
      XCTAssertEqual(try store.load(), notes)
      XCTAssertEqual(try Data(contentsOf: store.fileURL), legacy)
      try store.save(notes)
      let snapshot = try XCTUnwrap(
        JSONSerialization.jsonObject(with: Data(contentsOf: store.fileURL)) as? [String: Any]
      )
      XCTAssertEqual(snapshot["version"] as? Int, 2)
      XCTAssertEqual(try store.load(), notes)
    }
  }

  func testAllPersistedFieldsRoundTripInBackToFrontOrder() throws {
    try withStore { store in
      let first = Note(
        text: "A 🦄\n- [ ] B",
        color: .cyan,
        geometry: NoteGeometry(x: 125.5, y: 208.25, width: 321, height: 185),
        floatingWindow: NoteFloatingWindow(
          geometry: NoteGeometry(x: -1400, y: 495, width: 310, height: 200),
          isVisible: true,
          isAlwaysOnTop: true
        )
      )
      let second = Note(
        text: "Other",
        color: .violet,
        geometry: NoteGeometry(x: 25, y: 14, width: 180, height: 220),
        floatingWindow: NoteFloatingWindow(isVisible: false, isAlwaysOnTop: true)
      )
      let notes = [second, first]
      try store.save(notes)
      XCTAssertEqual(try JSONNoteStore(fileURL: store.fileURL).load(), notes)
      XCTAssertFalse(FileManager.default.fileExists(atPath: store.pendingURL.path))
      let snapshot = try XCTUnwrap(
        JSONSerialization.jsonObject(with: Data(contentsOf: store.fileURL)) as? [String: Any]
      )
      let rows = try XCTUnwrap(snapshot["notes"] as? [[String: Any]])
      XCTAssertEqual(Set(snapshot.keys), ["version", "notes"])
      XCTAssertEqual(Set(rows[0].keys), ["id", "text", "color", "geometry", "floatingWindow"])
      XCTAssertEqual(rows[0]["color"] as? String, "violet")
    }
  }

  func testInterruptedPublicationRecoversStagedSnapshot() throws {
    try withStore { store in
      let original = Note(text: "Original")
      var edited = original
      edited.text = "Latest"
      edited.geometry.x = 45
      try store.save([original])
      let staging = JSONNoteStore(fileURL: store.pendingURL)
      try staging.save([edited])
      XCTAssertEqual(try store.load(), [edited])
      XCTAssertFalse(FileManager.default.fileExists(atPath: store.pendingURL.path))
      XCTAssertEqual(try JSONNoteStore(fileURL: store.fileURL).load(), [edited])
    }
  }

  func testInterruptedFirstSaveRecoversWithoutCommittedSnapshot() throws {
    try withStore { store in
      let notes = [Note(text: "New", color: .green)]
      try JSONNoteStore(fileURL: store.pendingURL).save(notes)
      XCTAssertEqual(try store.load(), notes)
      XCTAssertTrue(FileManager.default.fileExists(atPath: store.fileURL.path))
      XCTAssertFalse(FileManager.default.fileExists(atPath: store.pendingURL.path))
    }
  }

  func testCorruptOrFutureCommittedSnapshotCannotBeOverwrittenByRecoveryOrSave() throws {
    try withStore { store in
      let replacement = [Note(text: "Replacement")]
      try JSONNoteStore(fileURL: store.pendingURL).save(replacement)
      let pending = try Data(contentsOf: store.pendingURL)
      for invalid in ["broken json", #"{"version":99,"notes":[]}"#] {
        let bytes = Data(invalid.utf8)
        try bytes.write(to: store.fileURL)
        XCTAssertThrowsError(try store.load())
        XCTAssertThrowsError(try store.save(replacement))
        XCTAssertEqual(try Data(contentsOf: store.fileURL), bytes)
        XCTAssertEqual(try Data(contentsOf: store.pendingURL), pending)
      }
    }
  }

  func testMalformedPendingSnapshotCannotOverwriteCommittedNotes() throws {
    try withStore { store in
      try store.save([Note(text: "Committed")])
      let original = try Data(contentsOf: store.fileURL)
      let broken = Data("unfinished".utf8)
      try broken.write(to: store.pendingURL)
      XCTAssertThrowsError(try store.load())
      XCTAssertThrowsError(try store.save([Note(text: "Not safe to overwrite")]))
      XCTAssertEqual(try Data(contentsOf: store.fileURL), original)
      XCTAssertEqual(try Data(contentsOf: store.pendingURL), broken)
    }
  }

  func testInvalidGeometryNeverReplacesAnExistingSnapshot() throws {
    try withStore { store in
      let notes = [Note(text: "Valid")]
      try store.save(notes)
      var invalid = notes[0]
      invalid.geometry.width = 0
      XCTAssertThrowsError(try store.save([invalid])) {
        XCTAssertEqual($0 as? NoteCollectionError, .invalidGeometry(invalid.id))
      }
      invalid.geometry = NoteGeometry()
      invalid.floatingWindow = NoteFloatingWindow(geometry: NoteGeometry(height: -.infinity))
      XCTAssertThrowsError(try store.save([invalid]))
      XCTAssertEqual(try store.load(), notes)
    }
  }
}
