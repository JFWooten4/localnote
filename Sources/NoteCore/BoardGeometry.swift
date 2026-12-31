import Foundation

/// Board uses a scrollable, top-left coordinate space. Geometry changes affect
/// only the manipulated note, never the positions of its neighbors.
public enum BoardGeometry {
  public static let minimumWidth: Double = 150
  public static let minimumHeight: Double = 100

  public static func visible(_ frame: NoteGeometry) -> NoteGeometry {
    NoteGeometry(
      x: max(0, frame.x),
      y: max(0, frame.y),
      width: max(minimumWidth, frame.width),
      height: max(minimumHeight, frame.height)
    )
  }

  public static func move(_ frame: NoteGeometry, dx: Double, dy: Double) -> NoteGeometry {
    var result = visible(frame)
    result.x = max(0, result.x + dx)
    result.y = max(0, result.y + dy)
    return result.isValid ? result : visible(frame)
  }

  public static func resize(_ frame: NoteGeometry, dx: Double, dy: Double) -> NoteGeometry {
    var result = visible(frame)
    result.width = max(minimumWidth, result.width + dx)
    result.height = max(minimumHeight, result.height + dy)
    return result.isValid ? result : visible(frame)
  }

  /// Place a new note near the origin, cascading without rearranging any
  /// saved note. Choose an unoccupied origin even after deletions.
  public static func startingPosition(in notes: [Note]) -> NoteGeometry {
    var candidate = NoteGeometry(x: 24, y: 24)
    while notes.contains(where: { $0.geometry.x == candidate.x && $0.geometry.y == candidate.y }) {
      candidate.x += 24
      candidate.y += 24
    }
    return candidate
  }
}
