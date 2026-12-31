import Foundation
import NoteCore

/// A complete, ordered snapshot. The caller serializes access to a store.
public protocol NoteStore {
  func load() throws -> [Note]
  func save(_ notes: [Note]) throws
}

public enum NoteStoreError: Error, Equatable {
  case unsupportedVersion(Int)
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
  }

  private struct LegacySnapshot: Decodable {
    struct LegacyNote: Decodable {
      let id: NoteID
      let text: String
    }

    let version: Int
    let notes: [LegacyNote]
  }

  private func read(_ url: URL) throws -> [Note]? {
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
    default:
      throw NoteStoreError.unsupportedVersion(version)
    }
    try NoteCollection.validate(notes)
    return notes
  }

  private func write(_ notes: [Note], to url: URL) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let data = try encoder.encode(Snapshot(version: 2, notes: notes))
    try data.write(to: url, options: .atomic)
  }

  private func publish(_ notes: [Note]) throws {
    try write(notes, to: fileURL)
    // If cleanup fails, the pending snapshot still contains the same notes.
    try? FileManager.default.removeItem(at: pendingURL)
  }

  public func load() throws -> [Note] {
    // Never repair or replace unreadable, corrupt or newer snapshots silently.
    // Validate both files before any recovery write.
    let committed = try read(fileURL)
    if let pending = try read(pendingURL) {
      try publish(pending)
      return pending
    }
    return committed ?? []
  }

  public func save(_ notes: [Note]) throws {
    try NoteCollection.validate(notes)
    // A direct store caller also must not replace corrupt/newer data, even if
    // they skipped load(). A valid pending snapshot can be superseded only by
    // the single writer's newer complete in-memory snapshot.
    _ = try read(fileURL)
    _ = try read(pendingURL)
    try FileManager.default.createDirectory(
      at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true
    )
    try write(notes, to: pendingURL)
    try publish(notes)
  }
}
