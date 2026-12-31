import NoteCore
import SwiftUI

/// A native context menu with a checkmark for the currently selected color.
public struct NoteColorMenu: View {
  private let color: NoteColor
  private let setColor: (NoteColor) -> Void

  public init(color: NoteColor, setColor: @escaping (NoteColor) -> Void) {
    self.color = color
    self.setColor = setColor
  }

  public var body: some View {
    ForEach(NoteColor.allCases, id: \.rawValue) { candidate in
      Button {
        setColor(candidate)
      } label: {
        if candidate == color {
          Label(candidate.rawValue.capitalized, systemImage: "checkmark")
        } else {
          Text(candidate.rawValue.capitalized)
        }
      }
    }
  }
}
