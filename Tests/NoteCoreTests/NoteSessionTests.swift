import Foundation
import XCTest
import NoteCore
import NotePersistence
@testable import Localnote

final class NoteSessionTests: XCTestCase {
  @MainActor
  func testLargeNotebookBurstAndFlush() async throws {
    let notes = (0..<500).map { Note(text: "Note \($0) " + String(repeating: "x", count: 4096)) }
    let store = RecordingStore(notes: notes)
    let session = NoteSession(store: store, saveDelayNanoseconds: 60_000_000_000)
    XCTAssertFalse(session.isLoaded)
    await session.reload()
    XCTAssertTrue(session.isLoaded)
    let id = notes[499].id
    for edit in 0..<1000 {
      session.updateText(id: id, text: "Edit \(edit)")
    }
    XCTAssertEqual(session.note(id: id)?.text, "Edit 999")
    XCTAssertEqual(store.writeCount, 0)
    let created = try XCTUnwrap(session.createNote())
    session.updateText(id: created, text: "New")
    session.flush()
    XCTAssertEqual(store.writeCount, 1)
    XCTAssertEqual(try store.load(), session.notes)
    XCTAssertEqual(Array(session.notes.prefix(499)), Array(notes.prefix(499)))
    session.updateText(id: id, text: "Edit 999")
    session.flush()
    XCTAssertEqual(store.writeCount, 1)
  }

  @MainActor
  func testAutomaticSaveAndIdleFlush() async throws {
    let note = Note(text: "Before")
    let store = RecordingStore(notes: [note])
    let saved = expectation(description: "Automatic save")
    store.onWrite = {
      XCTAssertFalse(Thread.isMainThread)
      saved.fulfill()
    }
    let session = NoteSession(store: store, saveDelayNanoseconds: 1_000_000)
    await session.reload()
    session.updateText(id: note.id, text: "After")
    await fulfillment(of: [saved], timeout: 5)
    // The worker notifies before its continuation returns to the main actor.
    for _ in 0..<500 {
      if !session.hasUnsavedChanges { break }
      try await Task.sleep(nanoseconds: 10_000_000)
    }
    XCTAssertFalse(session.hasUnsavedChanges)
    session.flush()
    XCTAssertEqual(try store.load().first?.text, "After")
    XCTAssertEqual(store.writeCount, 1)
  }

  @MainActor
  func testFailedFlushPreservesEditsForRetry() async throws {
    let note = Note()
    let store = RecordingStore(notes: [note])
    let session = NoteSession(store: store, saveDelayNanoseconds: 60_000_000_000)
    await session.reload()
    session.updateText(id: note.id, text: "Unsaved")
    store.failNextWrite = true
    session.flush()
    XCTAssertNotNil(session.problem)
    XCTAssertEqual(session.note(id: note.id)?.text, "Unsaved")
    session.flush()
    XCTAssertNil(session.problem)
    XCTAssertEqual(try store.load().first?.text, "Unsaved")
    XCTAssertEqual(store.writeCount, 1)
  }
}

private final class RecordingStore: NoteStore, @unchecked Sendable {
  private let lock = NSLock()
  private var snapshot: [Note]
  private var writes = 0
  private var failure = false
  private var callback: (() -> Void)?

  init(notes: [Note]) { snapshot = notes }

  var writeCount: Int { lock.withLock { writes } }

  var failNextWrite: Bool {
    get { lock.withLock { failure } }
    set { lock.withLock { failure = newValue } }
  }

  var onWrite: (() -> Void)? {
    get { lock.withLock { callback } }
    set { lock.withLock { callback = newValue } }
  }

  func load() throws -> [Note] {
    lock.withLock { snapshot }
  }

  func save(_ notes: [Note]) throws {
    let notify = try lock.withLock { () throws -> (() -> Void)? in
      if failure {
        failure = false
        throw CocoaError(.fileWriteUnknown)
      }
      snapshot = notes
      writes += 1
      return callback
    }
    notify?()
  }
}
