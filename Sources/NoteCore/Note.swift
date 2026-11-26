import Foundation

public typealias NoteID = UUID

public struct Note: Identifiable, Codable, Equatable, Sendable {
  public let id: NoteID
  public var text: String

  public init(id: NoteID = UUID(), text: String = "") {
    self.id = id
    self.text = text
  }
}

public enum NoteCollectionError: Error, Equatable {
  case duplicateID(NoteID)
}

public enum NoteCollection {
  public static func validate(_ notes: [Note]) throws {
    var ids = Set<NoteID>()
    for note in notes {
      guard ids.insert(note.id).inserted else {
        throw NoteCollectionError.duplicateID(note.id)
      }
    }
  }
}
