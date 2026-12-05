import Foundation
import NoteCore

/// All disk access for one store is serialized off the main actor. A quit-time
/// flush waits behind any earlier write so an old snapshot cannot overwrite it.
public final class NoteStoreWorker: Sendable {
  private let store: any NoteStore
  private let queue = DispatchQueue(label: "localnote.persistence", qos: .utility)

  public init(store: any NoteStore) {
    self.store = store
  }

  @MainActor
  public func load() async throws -> [Note] {
    try await withCheckedThrowingContinuation { continuation in
      queue.async { [store] in
        continuation.resume(with: Result { try store.load() })
      }
    }
  }

  // Enqueue before yielding the main actor, so a subsequent flush cannot
  // overtake this snapshot before it reaches the serial queue.
  @MainActor
  public func save(_ notes: [Note]) async throws {
    try await withCheckedThrowingContinuation { continuation in
      queue.async { [store] in
        continuation.resume(with: Result { try store.save(notes) })
      }
    }
  }

  @MainActor
  public func flush(_ notes: [Note]) throws {
    try queue.sync { try store.save(notes) }
  }
}
