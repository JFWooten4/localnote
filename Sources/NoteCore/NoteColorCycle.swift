/// Color assignment is independent of the board's stacking order. Restored
/// snapshots resume the rainbow using the number of previously created notes.
public struct NoteColorCycle {
  private var index: Int

  public init(noteCount: Int = 0) {
    index = max(0, noteCount) % NoteColor.allCases.count
  }

  public mutating func next() -> NoteColor {
    let colors = NoteColor.allCases
    let color = colors[index]
    index = (index + 1) % colors.count
    return color
  }
}
