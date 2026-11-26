import Foundation
import SwiftUI
import NoteCore
import NotePersistence

/// One session owns the writable snapshot for every window in the process.
@MainActor
final class NoteSession: ObservableObject {
  @Published private(set) var notes: [Note] = []
  @Published private(set) var problem: String?
  @Published private(set) var isLoaded = false
  private let store: any NoteStore

  init(store: any NoteStore) {
    self.store = store
    reload()
  }

  func reload() {
    guard !isLoaded else { return }
    do {
      notes = try store.load()
      isLoaded = true
      problem = nil
    } catch {
      problem = "Could not open local notes: \(error.localizedDescription)"
    }
  }

  func createNote() -> NoteID? {
    guard isLoaded else { return nil }
    let note = Note()
    notes.append(note)
    save()
    return note.id
  }

  func updateText(id: NoteID, text: String) {
    guard isLoaded, let index = notes.firstIndex(where: { $0.id == id }),
      notes[index].text != text else { return }
    notes[index].text = text
    save()
  }

  func save() {
    guard isLoaded else { return }
    do {
      try store.save(notes)
      problem = nil
    } catch {
      problem = "Changes are in memory but could not be saved: \(error.localizedDescription)"
    }
  }

  func retry() {
    if isLoaded { save() } else { reload() }
  }
}
