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
  private var colorCycle = NoteColorCycle()

  init(store: any NoteStore) {
    self.store = store
    reload()
  }

  func reload() {
    guard !isLoaded else { return }
    do {
      notes = try store.load()
      colorCycle = NoteColorCycle(noteCount: notes.count)
      isLoaded = true
      problem = nil
    } catch {
      problem = "Could not open local notes: \(error.localizedDescription)"
    }
  }

  func createNote(geometry: NoteGeometry = NoteGeometry()) -> NoteID? {
    guard isLoaded else { return nil }
    let note = Note(color: colorCycle.next(), geometry: geometry)
    notes.append(note)
    save()
    return note.id
  }

  func updateText(id: NoteID, text: String) {
    updateNote(id: id) { $0.text = text }
  }

  func updateNote(id: NoteID, _ update: (inout Note) -> Void) {
    guard isLoaded, let index = notes.firstIndex(where: { $0.id == id }) else { return }
    let previous = notes[index]
    var updated = previous
    update(&updated)
    guard updated.id == previous.id, updated != previous else { return }
    notes[index] = updated
    save()
  }

  /// The final array element is the frontmost note.
  func moveToFront(id: NoteID) {
    guard isLoaded, let index = notes.firstIndex(where: { $0.id == id }),
      index != notes.count - 1 else { return }
    let note = notes.remove(at: index)
    notes.append(note)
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
