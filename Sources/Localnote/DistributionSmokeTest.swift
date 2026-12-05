import Darwin
import Foundation
import NotePersistence

/// Runs inside the distributed executable, without touching the user's notes.
@MainActor
enum DistributionSmokeTest {
  private enum Failure: Error {
    case invalidBundle
    case couldNotCreateNote
    case couldNotSaveNote
    case couldNotReloadNote
  }

  static func runAndExit() -> Never {
    do {
      try verify()
      print("Offline bundle persistence smoke test passed.")
      exit(EXIT_SUCCESS)
    } catch {
      FileHandle.standardError.write(Data("Offline bundle smoke test failed: \(error)\n".utf8))
      exit(EXIT_FAILURE)
    }
  }

  private static func verify() throws {
    guard Bundle.main.bundleIdentifier == "com.jfwooten4.localnote" else {
      throw Failure.invalidBundle
    }

    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent("Localnote-smoke-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = JSONNoteStore(fileURL: directory.appendingPathComponent("notes.json"))
    let session = NoteSession(store: store)
    guard session.isLoaded, session.notes.isEmpty, let id = session.createNote() else {
      throw Failure.couldNotCreateNote
    }
    let text = "Offline Localnote smoke test"
    session.updateText(id: id, text: text)
    session.save()
    guard session.problem == nil else { throw Failure.couldNotSaveNote }

    let restored = NoteSession(store: store)
    guard restored.isLoaded, restored.problem == nil, restored.notes.count == 1,
      restored.notes.first?.id == id, restored.notes.first?.text == text else {
      throw Failure.couldNotReloadNote
    }
  }
}
