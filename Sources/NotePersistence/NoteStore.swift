import Foundation
import NoteCore

/// A complete, ordered snapshot. The caller serializes access to a store.
public protocol NoteStore {
  func loadRecoverySnapshot() throws -> NoteRecoverySnapshot
  func saveRecoverySnapshot(_ snapshot: NoteRecoverySnapshot) throws
}

public struct DeletedNote: Codable, Equatable, Sendable {
  public let note: Note
  public let position: Int
}

public struct NoteRecoverySnapshot: Codable, Equatable, Sendable {
  public var notes: [Note]
  public var recentlyDeleted: DeletedNote?

  public init(notes: [Note], recentlyDeleted: DeletedNote? = nil) {
    self.notes = notes
    self.recentlyDeleted = recentlyDeleted
  }

  public mutating func delete(id: NoteID) -> Bool {
    guard let index = notes.firstIndex(where: { $0.id == id }) else { return false }
    recentlyDeleted = DeletedNote(note: notes.remove(at: index), position: index)
    return true
  }

  public mutating func restore() -> NoteID? {
    guard let deleted = recentlyDeleted, !notes.contains(where: { $0.id == deleted.note.id }) else { return nil }
    notes.insert(deleted.note, at: max(0, min(deleted.position, notes.count)))
    recentlyDeleted = nil
    return deleted.note.id
  }

  fileprivate func validate() throws {
    var contents = notes
    if let deleted = recentlyDeleted {
      guard deleted.position >= 0 else { throw NoteStoreError.invalidRecoveryPosition }
      contents.append(deleted.note)
    }
    try NoteCollection.validate(contents)
  }
}

public extension NoteStore {
  func load() throws -> [Note] { try loadRecoverySnapshot().notes }
  func save(_ notes: [Note]) throws {
    let slot = try loadRecoverySnapshot().recentlyDeleted
    try saveRecoverySnapshot(NoteRecoverySnapshot(notes: notes, recentlyDeleted: slot))
  }
}

/// The new snapshot was durably staged but its final publication failed.
/// A restart will recover that exact snapshot.
public struct PendingNotePublication: Error {
  public let underlying: Error
}

public enum NoteStoreError: Error, Equatable {
  case unsupportedVersion(Int)
  case invalidRecoveryPosition
}

public struct JSONNoteStore: NoteStore {
  public let fileURL: URL

  /// A complete, validated snapshot awaiting publication. A partially written
  /// temporary file created by Foundation's atomic write is never read.
  public var pendingURL: URL {
    fileURL.appendingPathExtension("pending")
  }

  public init(fileURL: URL) {
    self.fileURL = fileURL
  }

  private struct Snapshot: Codable {
    let version: Int
    let notes: [Note]
    let recentlyDeleted: DeletedNote?
  }

  private struct LegacySnapshot: Decodable {
    struct LegacyNote: Decodable {
      let id: NoteID
      let text: String
    }

    let version: Int
    let notes: [LegacyNote]
  }

  private func read(_ url: URL) throws -> NoteRecoverySnapshot? {
    let data: Data
    do {
      data = try Data(contentsOf: url)
    } catch let error as NSError where
      error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError {
      return nil
    }

    let decoder = JSONDecoder()
    struct Header: Decodable { let version: Int }
    let version = try decoder.decode(Header.self, from: data).version
    var recentlyDeleted: DeletedNote? = nil
    let notes: [Note]
    switch version {
    case 1:
      let legacy = try decoder.decode(LegacySnapshot.self, from: data)
      notes = legacy.notes.enumerated().map { index, note in
        // No color or geometry existed in v1. Give migrated notes deterministic
        // defaults while preserving their IDs, text and relative order.
        let offset = Double(index % 8) * 24
        return Note(
          id: note.id,
          text: note.text,
          color: NoteColor.allCases[index % NoteColor.allCases.count],
          geometry: NoteGeometry(x: offset, y: offset)
        )
      }
    case 2:
      notes = try decoder.decode(Snapshot.self, from: data).notes
    case 3:
      let snapshot = try decoder.decode(Snapshot.self, from: data)
      notes = snapshot.notes
      recentlyDeleted = snapshot.recentlyDeleted
    default:
      throw NoteStoreError.unsupportedVersion(version)
    }
    let snapshot = NoteRecoverySnapshot(notes: notes, recentlyDeleted: recentlyDeleted)
    try snapshot.validate()
    return snapshot
  }

  private func write(_ snapshot: NoteRecoverySnapshot, to url: URL) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let data = try encoder.encode(Snapshot(version: 3, notes: snapshot.notes, recentlyDeleted: snapshot.recentlyDeleted))
    try data.write(to: url, options: .atomic)
  }

  private func publish(_ snapshot: NoteRecoverySnapshot) throws {
    try write(snapshot, to: fileURL)
    // If cleanup fails, the pending snapshot still contains the same notes.
    try? FileManager.default.removeItem(at: pendingURL)
  }

  public func loadRecoverySnapshot() throws -> NoteRecoverySnapshot {
    // Never repair or replace unreadable, corrupt or newer snapshots silently.
    // Validate both files before any recovery write.
    let committed = try read(fileURL)
    if let pending = try read(pendingURL) {
      try publish(pending)
      return pending
    }
    return committed ?? NoteRecoverySnapshot(notes: [])
  }

  public func save(_ notes: [Note]) throws {
    try NoteCollection.validate(notes)
    let committed = try read(fileURL)
    let pending = try read(pendingURL)
    try saveRecoverySnapshot(NoteRecoverySnapshot(
      notes: notes, recentlyDeleted: (pending ?? committed)?.recentlyDeleted
    ))
  }

  public func saveRecoverySnapshot(_ snapshot: NoteRecoverySnapshot) throws {
    try snapshot.validate()
    // A direct store caller also must not replace corrupt/newer data, even if
    // they skipped load(). A valid pending snapshot can be superseded only by
    // the single writer's newer complete in-memory snapshot.
    _ = try read(fileURL)
    _ = try read(pendingURL)
    try FileManager.default.createDirectory(
      at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true
    )
    try write(snapshot, to: pendingURL)
    do { try publish(snapshot) } catch { throw PendingNotePublication(underlying: error) }
  }
}
