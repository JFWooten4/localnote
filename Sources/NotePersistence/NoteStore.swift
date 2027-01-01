import Foundation
import CryptoKit
import Darwin
import NoteCore

/// A complete, ordered snapshot. The caller serializes access to a store.
public protocol NoteStore {
  var hasPendingEdits: Bool { get }
  func loadRecoverySnapshot() throws -> NoteRecoverySnapshot
  func saveRecoverySnapshot(_ snapshot: NoteRecoverySnapshot) throws
  /// Persist one note change; membership, order, and recovery slot must remain unchanged.
  /// Return true if a checkpoint is pending.
  func saveChange(_ note: Note, in snapshot: NoteRecoverySnapshot) throws -> Bool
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
  var hasPendingEdits: Bool { false }
  func saveChange(_ note: Note, in snapshot: NoteRecoverySnapshot) throws -> Bool {
    try saveRecoverySnapshot(snapshot)
    return false
  }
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
  case unmatchedJournal
  case unsupportedJournalVersion(Int)
}

/// A single serial writer: incremental updates preserve membership, stacking
/// order and the recovery slot. Structural changes checkpoint the whole snapshot.
public final class JSONNoteStore: NoteStore {
  public let fileURL: URL
  public var pendingURL: URL { fileURL.appendingPathExtension("pending") }
  public var editsURL: URL { fileURL.appendingPathExtension("edits") }

  public init(fileURL: URL) { self.fileURL = fileURL }

  private struct Snapshot: Codable {
    let version: Int
    let notes: [Note]
    let recentlyDeleted: DeletedNote?

    init(_ snapshot: NoteRecoverySnapshot) {
      // Older binaries must refuse rather than silently ignore the journal.
      version = 4
      notes = snapshot.notes
      recentlyDeleted = snapshot.recentlyDeleted
    }

    private enum CodingKeys: CodingKey { case version, notes, recentlyDeleted }

    init(from decoder: Decoder) throws {
      let fields = try decoder.container(keyedBy: CodingKeys.self)
      version = try fields.decode(Int.self, forKey: .version)
      switch version {
      case 1:
        struct LegacyNote: Decodable { let id: NoteID; let text: String }
        let legacy = try fields.decode([LegacyNote].self, forKey: .notes)
        notes = legacy.enumerated().map { index, note in
          let offset = Double(index % 8) * 24
          return Note(id: note.id, text: note.text,
            color: NoteColor.allCases[index % NoteColor.allCases.count],
            geometry: NoteGeometry(x: offset, y: offset))
        }
        recentlyDeleted = nil
      case 2:
        notes = try fields.decode([Note].self, forKey: .notes)
        recentlyDeleted = nil
      case 3, 4:
        notes = try fields.decode([Note].self, forKey: .notes)
        recentlyDeleted = try fields.decodeIfPresent(DeletedNote.self, forKey: .recentlyDeleted)
      default:
        throw NoteStoreError.unsupportedVersion(version)
      }
    }
  }

  private struct Record {
    let snapshot: NoteRecoverySnapshot
    let version: Int
    let digest: String
  }

  private struct Journal: Codable {
    let version: Int
    let baseDigest: String
    var checkpointDigest: String?
    var notes: [Note]
  }

  private struct State {
    let record: Record?
    let hasPending: Bool
    let journal: Journal?
    let staleJournal: Bool
    let snapshot: NoteRecoverySnapshot
  }

  private struct Stamp: Equatable {
    let size: UInt64
    let inode: UInt64
    let modified: Date
  }

  private struct Cache {
    let digest: String
    let ids: [NoteID]
    let slot: DeletedNote?
    let baseStamp: Stamp
    var journal: Journal?
    var journalStamp: Stamp?
  }

  private var cache: Cache?
  public private(set) var hasPendingEdits = false

  private func missing(_ error: NSError) -> Bool {
    error.domain == NSCocoaErrorDomain &&
      (error.code == NSFileReadNoSuchFileError || error.code == NSFileNoSuchFileError)
  }

  private func data(_ url: URL) throws -> Data? {
    do { return try Data(contentsOf: url) }
    catch let error as NSError where missing(error) { return nil }
  }

  private func digest(_ bytes: Data) -> String {
    SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
  }

  private func read(_ url: URL) throws -> Record? {
    guard let bytes = try data(url) else { return nil }
    let decoded = try JSONDecoder().decode(Snapshot.self, from: bytes)
    let snapshot = NoteRecoverySnapshot(notes: decoded.notes, recentlyDeleted: decoded.recentlyDeleted)
    try snapshot.validate()
    return Record(snapshot: snapshot, version: decoded.version, digest: digest(bytes))
  }

  private func state() throws -> State {
    // Validate both snapshots before any recovery writes.
    let committed = try read(fileURL)
    let pending = try read(pendingURL)
    let chosen = pending ?? committed
    var snapshot = chosen?.snapshot ?? NoteRecoverySnapshot(notes: [])
    var active: Journal?
    var stale = false
    if let bytes = try data(editsURL) {
      let journal = try JSONDecoder().decode(Journal.self, from: bytes)
      guard journal.version == 1 else { throw NoteStoreError.unsupportedJournalVersion(journal.version) }
      try NoteCollection.validate(journal.notes)
      guard let chosen, chosen.version == 4 else { throw NoteStoreError.unmatchedJournal }
      if journal.checkpointDigest == chosen.digest {
        stale = true
      } else if journal.baseDigest == chosen.digest {
        var edits = Dictionary(uniqueKeysWithValues: journal.notes.map { ($0.id, $0) })
        for index in snapshot.notes.indices {
          if let note = edits.removeValue(forKey: snapshot.notes[index].id) {
            snapshot.notes[index] = note
          }
        }
        guard edits.isEmpty else { throw NoteStoreError.unmatchedJournal }
        active = journal
      } else { throw NoteStoreError.unmatchedJournal }
    }
    return State(record: chosen, hasPending: pending != nil, journal: active,
      staleJournal: stale, snapshot: snapshot)
  }

  private func encode<T: Encodable>(_ value: T) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    return try encoder.encode(value)
  }

  private func publishPending() throws {
    // Same-directory rename atomically replaces the old snapshot without a second encode/write.
    let status = pendingURL.withUnsafeFileSystemRepresentation { source in
      fileURL.withUnsafeFileSystemRepresentation { destination in
        guard let source, let destination else { return Int32(-1) }
        return Darwin.rename(source, destination)
      }
    }
    guard status == 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
  }

  private func stamp(_ url: URL) throws -> Stamp? {
    do {
      let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
      guard let size = attributes[.size] as? NSNumber,
            let inode = attributes[.systemFileNumber] as? NSNumber,
            let modified = attributes[.modificationDate] as? Date else {
        throw CocoaError(.fileReadUnknown)
      }
      return Stamp(size: size.uint64Value, inode: inode.uint64Value, modified: modified)
    } catch let error as NSError where missing(error) { return nil }
  }

  private func remember(_ record: Record, journal: Journal?) {
    cache = nil
    do {
      guard record.version == 4, let baseStamp = try stamp(fileURL),
            try stamp(pendingURL) == nil else { return }
      let journalStamp = try stamp(editsURL)
      guard (journal == nil) == (journalStamp == nil) else { return }
      cache = Cache(digest: record.digest, ids: record.snapshot.notes.map(\.id),
        slot: record.snapshot.recentlyDeleted, baseStamp: baseStamp, journal: journal,
        journalStamp: journalStamp)
    } catch { return }
  }

  public func loadRecoverySnapshot() throws -> NoteRecoverySnapshot {
    cache = nil
    let current = try state()
    hasPendingEdits = current.journal != nil
    if current.hasPending { try publishPending() }
    if current.staleJournal { try? FileManager.default.removeItem(at: editsURL) }
    if let record = current.record { remember(record, journal: current.journal) }
    return current.snapshot
  }

  public func save(_ notes: [Note]) throws {
    let slot = try state().snapshot.recentlyDeleted
    try saveRecoverySnapshot(NoteRecoverySnapshot(notes: notes, recentlyDeleted: slot))
  }

  public func saveRecoverySnapshot(_ snapshot: NoteRecoverySnapshot) throws {
    cache = nil
    try snapshot.validate()
    let current = try state()
    let bytes = try encode(Snapshot(snapshot))
    let fingerprint = digest(bytes)
    try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
      withIntermediateDirectories: true)
    if var journal = current.journal {
      // Record the checkpoint digest before staging, so either crash order can recover.
      journal.checkpointDigest = fingerprint
      try encode(journal).write(to: editsURL, options: .atomic)
    } else if current.staleJournal {
      try FileManager.default.removeItem(at: editsURL)
    }
    try bytes.write(to: pendingURL, options: .atomic)
    do { try publishPending() } catch { throw PendingNotePublication(underlying: error) }
    if current.journal != nil { try? FileManager.default.removeItem(at: editsURL) }
    hasPendingEdits = false
    remember(Record(snapshot: snapshot, version: 4, digest: fingerprint), journal: nil)
  }

  public func saveChange(_ note: Note, in snapshot: NoteRecoverySnapshot) throws -> Bool {
    try NoteCollection.validate([note])
    guard var known = cache, known.ids == snapshot.notes.map(\.id),
          snapshot.notes.first(where: { $0.id == note.id }) == note,
          known.slot == snapshot.recentlyDeleted,
          try stamp(fileURL) == known.baseStamp, try stamp(pendingURL) == nil,
          try stamp(editsURL) == known.journalStamp else {
      // On changes to files, validate all data rather than trusting cached metadata.
      try saveRecoverySnapshot(snapshot)
      return false
    }
    cache = nil
    var journal = known.journal ?? Journal(version: 1, baseDigest: known.digest,
      checkpointDigest: nil, notes: [])
    journal.checkpointDigest = nil
    if let index = journal.notes.firstIndex(where: { $0.id == note.id }) {
      journal.notes[index] = note
    } else { journal.notes.append(note) }
    let bytes = try encode(journal)
    if journal.notes.count > 32 || bytes.count > 256 * 1024 {
      try saveRecoverySnapshot(snapshot)
      return false
    }
    try bytes.write(to: editsURL, options: .atomic)
    hasPendingEdits = true
    known.journal = journal
    known.journalStamp = try stamp(editsURL)
    if known.journalStamp != nil { cache = known }
    return true
  }
}
