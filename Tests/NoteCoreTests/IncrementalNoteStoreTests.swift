import CryptoKit
import Foundation
import NoteCore
import NotePersistence
import XCTest

final class IncrementalNoteStoreTests: XCTestCase {
  private func withStore(_ body: (JSONNoteStore) throws -> Void) throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    try body(JSONNoteStore(fileURL: folder.appendingPathComponent("notes.json")))
  }

  func testIncrementalRecoveryPreservesDeletionOrderAndGeometry() throws {
    try withStore { store in
      let deleted = Note(text: "Deleted")
      var snapshot = NoteRecoverySnapshot(notes: [Note(text: "First"), deleted, Note(text: "Last")])
      XCTAssertTrue(snapshot.delete(id: deleted.id))
      try store.saveRecoverySnapshot(snapshot)
      let original = try Data(contentsOf: store.fileURL)
      snapshot.notes[1].text = "Edited"
      XCTAssertTrue(try store.saveChange(snapshot.notes[1], in: snapshot))
      snapshot.notes[0].geometry.x = 42
      XCTAssertTrue(try store.saveChange(snapshot.notes[0], in: snapshot))
      XCTAssertEqual(try Data(contentsOf: store.fileURL), original)
      let reopened = JSONNoteStore(fileURL: store.fileURL)
      var recovered = try reopened.loadRecoverySnapshot()
      XCTAssertTrue(reopened.hasPendingEdits)
      XCTAssertEqual(recovered, snapshot)
      XCTAssertEqual(recovered.restore(), deleted.id)
      try store.saveRecoverySnapshot(recovered)
      XCTAssertEqual(try JSONNoteStore(fileURL: store.fileURL).loadRecoverySnapshot(), recovered)
      XCTAssertFalse(FileManager.default.fileExists(atPath: store.editsURL.path))
      XCTAssertFalse(store.hasPendingEdits)
    }
  }

  func testInterruptedCheckpointNeverResurrectsDeletedNotes() throws {
    try withStore { store in
      var snapshot = NoteRecoverySnapshot(notes: [Note(text: "Keep"), Note(text: "Delete")])
      try store.saveRecoverySnapshot(snapshot)
      snapshot.notes[1].text = "Edited"
      XCTAssertTrue(try store.saveChange(snapshot.notes[1], in: snapshot))
      XCTAssertTrue(snapshot.delete(id: snapshot.notes[1].id))
      try JSONNoteStore(fileURL: store.pendingURL).saveRecoverySnapshot(snapshot)
      let pending = try Data(contentsOf: store.pendingURL)
      var journal = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: store.editsURL)) as? [String: Any])
      journal["checkpointDigest"] = SHA256.hash(data: pending).map { String(format: "%02x", $0) }.joined()
      let leftover = try JSONSerialization.data(withJSONObject: journal)
      try leftover.write(to: store.editsURL)
      XCTAssertEqual(try JSONNoteStore(fileURL: store.fileURL).loadRecoverySnapshot(), snapshot)
      try leftover.write(to: store.editsURL)
      XCTAssertEqual(try JSONNoteStore(fileURL: store.fileURL).loadRecoverySnapshot(), snapshot)
      XCTAssertFalse(FileManager.default.fileExists(atPath: store.editsURL.path))
    }
  }

  func testFailedOrCorruptJournalCannotEraseCommittedData() throws {
    try withStore { store in
      var snapshot = NoteRecoverySnapshot(notes: [Note(text: "Original")])
      try store.saveRecoverySnapshot(snapshot)
      snapshot.notes[0].text = "Edited"
      XCTAssertTrue(try store.saveChange(snapshot.notes[0], in: snapshot))
      let original = try Data(contentsOf: store.fileURL)
      var journal = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: store.editsURL)) as? [String: Any])
      journal["checkpointDigest"] = String(repeating: "0", count: 64)
      try JSONSerialization.data(withJSONObject: journal).write(to: store.editsURL, options: .atomic)
      XCTAssertEqual(try JSONNoteStore(fileURL: store.fileURL).loadRecoverySnapshot(), snapshot)
      let corrupt = Data("broken".utf8)
      try corrupt.write(to: store.editsURL, options: .atomic)
      snapshot.notes[0].text = "Newer"
      XCTAssertThrowsError(try store.saveChange(snapshot.notes[0], in: snapshot))
      XCTAssertThrowsError(try store.loadRecoverySnapshot())
      XCTAssertEqual(try Data(contentsOf: store.fileURL), original)
      XCTAssertEqual(try Data(contentsOf: store.editsURL), corrupt)
    }
  }

  func testSameCountStructuralEditsCheckpointInsteadOfDroppingChanges() throws {
    try withStore { store in
      var snapshot = NoteRecoverySnapshot(notes: [Note(text: "A"), Note(text: "B")])
      try store.saveRecoverySnapshot(snapshot)
      snapshot.notes[0].text = "Edited"
      XCTAssertTrue(try store.saveChange(snapshot.notes[0], in: snapshot))
      snapshot.notes.reverse()
      XCTAssertFalse(try store.saveChange(snapshot.notes[1], in: snapshot))
      XCTAssertEqual(try JSONNoteStore(fileURL: store.fileURL).loadRecoverySnapshot(), snapshot)
      snapshot.notes[0] = Note(text: "Replacement")
      XCTAssertFalse(try store.saveChange(snapshot.notes[1], in: snapshot))
      XCTAssertEqual(try JSONNoteStore(fileURL: store.fileURL).loadRecoverySnapshot(), snapshot)
    }
  }

  func testSynthetic500NoteBenchmark() throws {
    try withStore { store in
      let initial = NoteRecoverySnapshot(notes: (0..<500).map {
        Note(text: String(repeating: "Synthetic note \($0) ", count: 64))
      })
      var snapshot = initial
      try store.saveRecoverySnapshot(snapshot)
      let bytes = try Data(contentsOf: store.fileURL)
      let start = ProcessInfo.processInfo.systemUptime
      XCTAssertEqual(try store.loadRecoverySnapshot(), initial)
      let startup = ProcessInfo.processInfo.systemUptime - start
      let fullStart = ProcessInfo.processInfo.systemUptime
      for index in 0..<100 {
        snapshot.notes[0].text = initial.notes[0].text + " \(index)"
        try store.saveRecoverySnapshot(snapshot)
      }
      let full = ProcessInfo.processInfo.systemUptime - fullStart
      try store.saveRecoverySnapshot(initial)
      snapshot = initial
      let editStart = ProcessInfo.processInfo.systemUptime
      for index in 0..<100 {
        snapshot.notes[0].text = initial.notes[0].text + " \(index)"
        XCTAssertTrue(try store.saveChange(snapshot.notes[0], in: snapshot))
      }
      let edit = ProcessInfo.processInfo.systemUptime - editStart
      XCTAssertEqual(try Data(contentsOf: store.fileURL), bytes)
      let journal = try Data(contentsOf: store.editsURL)
      XCTAssertLessThan(journal.count * 10, bytes.count)
      let recoveryStart = ProcessInfo.processInfo.systemUptime
      XCTAssertEqual(try JSONNoteStore(fileURL: store.fileURL).loadRecoverySnapshot(), snapshot)
      let recovery = ProcessInfo.processInfo.systemUptime - recoveryStart
      let checkpointStart = ProcessInfo.processInfo.systemUptime
      try store.saveRecoverySnapshot(snapshot)
      let checkpoint = ProcessInfo.processInfo.systemUptime - checkpointStart
      XCTAssertFalse(FileManager.default.fileExists(atPath: store.editsURL.path))
      print(String(format: "Localnote 500-note benchmark: snapshot %d bytes; journal %d bytes; startup %.2fms; 100 full saves %.2fms; 100 incremental saves %.2fms; recovery %.2fms; checkpoint %.2fms",
        bytes.count, journal.count, startup * 1000, full * 1000, edit * 1000, recovery * 1000, checkpoint * 1000))
    }
  }
}
