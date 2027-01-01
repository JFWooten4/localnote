import Foundation
import SwiftUI
import NoteCore
import NotePersistence

@main
@MainActor
enum LocalnoteEntry {
  static func main() throws {
    if CommandLine.arguments.dropFirst().elementsEqual(["--verify-offline"]) {
      try verifyOffline()
    } else {
      LocalnoteApp.main()
    }
  }

  /// Exercise the production session and store without opening any user notes.
  private static func verifyOffline() throws {
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent("localnote-offline-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = JSONNoteStore(fileURL: directory.appendingPathComponent("notes.json"))
    let session = NoteSession(store: store)
    guard session.isLoaded, session.notes.isEmpty, let id = session.createNote() else {
      throw VerificationError.create
    }
    let text = "Localnote standalone verification"
    session.updateText(id: id, text: text)
    let restored = NoteSession(store: JSONNoteStore(fileURL: store.fileURL))
    guard session.problem == nil, restored.isLoaded, restored.problem == nil,
          session.notes.count == 1, session.notes.first?.id == id,
          session.notes.first?.text == text, restored.notes == session.notes else {
      throw VerificationError.restore
    }
    guard FileManager.default.fileExists(atPath: store.editsURL.path) else {
      throw VerificationError.restore
    }
    session.flush()
    guard !FileManager.default.fileExists(atPath: store.editsURL.path) else {
      throw VerificationError.restore
    }
    // Exercise the production create and recolor paths with a reordered board.
    for color in NoteColor.allCases.dropFirst() {
      guard let created = restored.createNote(),
            restored.notes.last?.id == created,
            restored.notes.last?.color == color else {
        throw VerificationError.color
      }
    }
    restored.moveToFront(id: id)
    restored.updateNote(id: id) { $0.color = .cyan }
    guard let wrapped = restored.createNote(), restored.notes.last?.id == wrapped,
          restored.notes.last?.color == .red,
          NoteSession(store: store).notes == restored.notes,
          restored.notes.first(where: { $0.id == id })?.color == .cyan else {
      throw VerificationError.color
    }
    let resumed = NoteSession(store: store)
    guard let next = resumed.createNote(),
          resumed.notes.last?.id == next, resumed.notes.last?.color == .orange else {
      throw VerificationError.color
    }
    print("Localnote standalone create, edit, save, restore, and rainbow color cycle passed.")
  }

  private enum VerificationError: Error {
    case create, restore, color
  }
}
