import Foundation

public typealias NoteID = UUID

/// Persisted color names are stable identifiers, independent of presentation.
public enum NoteColor: String, Codable, CaseIterable, Sendable {
  case red, orange, yellow, green, cyan, blue, violet
}

/// Coordinates use the host's point-based coordinate space, not pixels.
public struct NoteGeometry: Codable, Equatable, Sendable {
  public var x: Double
  public var y: Double
  public var width: Double
  public var height: Double

  public init(x: Double = 0, y: Double = 0, width: Double = 240, height: Double = 180) {
    self.x = x
    self.y = y
    self.width = width
    self.height = height
  }

  public var isValid: Bool {
    x.isFinite && y.isFinite && width.isFinite && height.isFinite && width > 0 && height > 0
  }
}

/// Optional window state is independent of the note's board geometry.
public struct NoteFloatingWindow: Codable, Equatable, Sendable {
  public var geometry: NoteGeometry
  public var isVisible: Bool
  public var isAlwaysOnTop: Bool

  public init(
    geometry: NoteGeometry = NoteGeometry(),
    isVisible: Bool = false,
    isAlwaysOnTop: Bool = false
  ) {
    self.geometry = geometry
    self.isVisible = isVisible
    self.isAlwaysOnTop = isAlwaysOnTop
  }
}

public struct Note: Identifiable, Codable, Equatable, Sendable {
  public let id: NoteID
  public var text: String
  public var color: NoteColor
  public var geometry: NoteGeometry
  public var floatingWindow: NoteFloatingWindow?

  public init(
    id: NoteID = UUID(),
    text: String = "",
    color: NoteColor = .red,
    geometry: NoteGeometry = NoteGeometry(),
    floatingWindow: NoteFloatingWindow? = nil
  ) {
    self.id = id
    self.text = text
    self.color = color
    self.geometry = geometry
    self.floatingWindow = floatingWindow
  }
}

public enum NoteCollectionError: Error, Equatable {
  case duplicateID(NoteID)
  case invalidGeometry(NoteID)
}

public enum NoteCollection {
  public static func validate(_ notes: [Note]) throws {
    var ids = Set<NoteID>()
    for note in notes {
      guard ids.insert(note.id).inserted else {
        throw NoteCollectionError.duplicateID(note.id)
      }
      guard note.geometry.isValid, note.floatingWindow?.geometry.isValid ?? true else {
        throw NoteCollectionError.invalidGeometry(note.id)
      }
    }
  }
}
