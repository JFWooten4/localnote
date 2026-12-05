import Foundation
import NoteCore

/// A complete, ordered snapshot. The caller serializes access to a store.
public protocol NoteStore: Sendable {
  func load() throws -> [Note]
  func save(_ notes: [Note]) throws
}

public enum NoteStoreError: Error, Equatable {
  case unsupportedVersion(Int)
}

public struct JSONNoteStore: NoteStore {
  public let fileURL: URL

  public init(fileURL: URL) {
    self.fileURL = fileURL
  }

  private struct Snapshot: Codable {
    let version: Int
    let notes: [Note]

    private enum CodingKeys: String, CodingKey { case version, notes }

    init(version: Int, notes: [Note]) {
      self.version = version
      self.notes = notes
    }

    init(from decoder: Decoder) throws {
      let container = try decoder.container(keyedBy: CodingKeys.self)
      version = try container.decode(Int.self, forKey: .version)
      guard version == 1 else { throw NoteStoreError.unsupportedVersion(version) }
      notes = try container.decode([Note].self, forKey: .notes)
    }
  }

  public func load() throws -> [Note] {
    let data: Data
    do {
      data = try Data(contentsOf: fileURL)
    } catch let error as NSError where
      error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError {
      return []
    }
    let snapshot = try JSONDecoder().decode(Snapshot.self, from: data)
    try NoteCollection.validate(snapshot.notes)
    return snapshot.notes
  }

  public func save(_ notes: [Note]) throws {
    try NoteCollection.validate(notes)
    let encoder = JSONEncoder()
    let data = try encoder.encode(Snapshot(version: 1, notes: notes))
    try FileManager.default.createDirectory(
      at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true
    )
    try data.write(to: fileURL, options: .atomic)
  }
}
