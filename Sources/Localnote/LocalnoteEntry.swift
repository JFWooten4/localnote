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
    let restored = NoteSession(store: store)
    guard session.problem == nil, restored.isLoaded, restored.problem == nil,
          session.notes.count == 1, session.notes.first?.id == id,
          session.notes.first?.text == text, restored.notes == session.notes else {
      throw VerificationError.restore
    }
    print("Localnote standalone create, edit, save, and restore passed.")
  }

  private enum VerificationError: Error {
    case create, restore
  }
}
