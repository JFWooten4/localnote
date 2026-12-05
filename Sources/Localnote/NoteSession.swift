import AppKit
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
  private var loading = false
  private var indices: [NoteID: Int] = [:]
  private let worker: NoteStoreWorker
  private let saveDelayNanoseconds: UInt64
  private var revision: UInt64 = 0
  private var savedRevision: UInt64 = 0
  private var pendingSave: Task<Void, Never>?
  private var terminationObserver: NSObjectProtocol?

  init(store: any NoteStore, saveDelayNanoseconds: UInt64 = 250_000_000) {
    worker = NoteStoreWorker(store: store)
    self.saveDelayNanoseconds = saveDelayNanoseconds
    terminationObserver = NotificationCenter.default.addObserver(
      forName: NSApplication.willTerminateNotification, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.flush() }
    }
  }

  deinit {
    pendingSave?.cancel()
    if let terminationObserver {
      NotificationCenter.default.removeObserver(terminationObserver)
    }
  }

  var hasUnsavedChanges: Bool { revision != savedRevision }

  func reload() async {
    guard !isLoaded, !loading else { return }
    loading = true
    defer { loading = false }
    do {
      let loaded = try await worker.load()
      try NoteCollection.validate(loaded)
      indices = Dictionary(uniqueKeysWithValues: loaded.enumerated().map { ($0.element.id, $0.offset) })
      notes = loaded
      isLoaded = true
      problem = nil
    } catch {
      problem = "Could not open local notes: \(error.localizedDescription)"
    }
  }

  func note(id: NoteID) -> Note? {
    guard let index = indices[id] else { return nil }
    return notes[index]
  }

  func createNote() -> NoteID? {
    guard isLoaded else { return nil }
    let note = Note()
    indices[note.id] = notes.count
    notes.append(note)
    changed()
    return note.id
  }

  func updateText(id: NoteID, text: String) {
    guard isLoaded, let index = indices[id], notes[index].text != text else { return }
    notes[index].text = text
    changed()
  }

  private func changed() {
    revision += 1
    scheduleSave()
  }

  /// Start one delay per burst, rather than one timer or snapshot per keystroke.
  /// Continuous typing still saves periodically; only one write can be in flight.
  private func scheduleSave(delay: UInt64? = nil) {
    guard isLoaded, revision != savedRevision, pendingSave == nil else { return }
    let delay = delay ?? saveDelayNanoseconds
    pendingSave = Task { [weak self] in
      do {
        try await Task.sleep(nanoseconds: delay)
      } catch {
        return
      }
      guard let self, !Task.isCancelled else { return }
      await self.savePending()
    }
  }

  private func savePending() async {
    let writingRevision = revision
    do {
      try await worker.save(notes)
      guard !Task.isCancelled else { return }
      savedRevision = writingRevision
      problem = nil
    } catch {
      guard !Task.isCancelled else { return }
      problem = "Changes are in memory but could not be saved: \(error.localizedDescription)"
    }
    pendingSave = nil
    // Never spin on a failed write while idle. Retry on a new edit or explicit retry.
    if revision != writingRevision { scheduleSave() }
  }

  /// Quit must drain earlier writes and persist the newest snapshot before exiting.
  func flush() {
    pendingSave?.cancel()
    pendingSave = nil
    guard isLoaded, revision != savedRevision else { return }
    do {
      try worker.flush(notes)
      savedRevision = revision
      problem = nil
    } catch {
      problem = "Changes are in memory but could not be saved: \(error.localizedDescription)"
    }
  }

  func retry() {
    if isLoaded {
      scheduleSave(delay: 0)
    } else {
      Task { await reload() }
    }
  }
}
