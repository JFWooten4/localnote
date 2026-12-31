import Foundation
import XCTest
import NoteCore
import NotePersistence

final class NoteTests: XCTestCase {
  func testIdentityAndMinimalEncoding() throws {
    var note = Note()
    let id = note.id
    XCTAssertEqual(note.text, "")
    XCTAssertNotEqual(note.id, Note().id)
    note.text = "Edited"
    XCTAssertEqual(note.id, id)
    let data = try JSONEncoder().encode(note)
    let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    XCTAssertEqual(Set(json.keys), Set(["id", "text", "color", "geometry"]))
    XCTAssertEqual(try JSONDecoder().decode(Note.self, from: data), note)
  }

  func testStoreRoundTripAndOrder() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = JSONNoteStore(fileURL: folder.appendingPathComponent("notes.json"))
    XCTAssertEqual(try store.load(), [])
    let notes = [Note(text: "Second"), Note(), Note(text: "🦄\nFirst")]
    try store.save(notes)
    XCTAssertEqual(try JSONNoteStore(fileURL: store.fileURL).load(), notes)
    XCTAssertThrowsError(try store.save([notes[0], notes[0]]))
    XCTAssertEqual(try store.load(), notes)
    try store.save([])
    XCTAssertEqual(try store.load(), [])
  }

  func testCorruptAndFutureSnapshotsAreNotTreatedAsEmpty() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("notes.json")
    let store = JSONNoteStore(fileURL: url)
    try Data("invalid".utf8).write(to: url)
    XCTAssertThrowsError(try store.load())
    try Data(#"{"version":4,"notes":[]}"#.utf8).write(to: url)
    XCTAssertThrowsError(try store.load()) {
      XCTAssertEqual($0 as? NoteStoreError, .unsupportedVersion(4))
    }
  }
}
