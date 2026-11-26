import SwiftUI
import AppKit

/// Semantic colors; the application can inject a different palette without
/// changing the editor, board, or stored note format.
public struct NotePalette {
  public let background: Color
  public let foreground: Color

  public init(background: Color, foreground: Color) {
    self.background = background
    self.foreground = foreground
  }

  public static var system: NotePalette {
    NotePalette(
      background: Color(nsColor: .textBackgroundColor),
      foreground: Color(nsColor: .labelColor)
    )
  }
}
