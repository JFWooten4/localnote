import SwiftUI
import AppKit
import Foundation

/// Semantic colors; the application can inject a different palette without
/// changing the editor, board, or stored note format.
public struct NotePalette {
  public let background: Color
  public let foreground: Color

  public init(background: Color, foreground: Color) {
    self.background = background
    self.foreground = foreground
  }

  // Light, saturated paper colors keep a consistent reading surface in either
  // system appearance. The identity-based fallback needs no storage migration.
  static let rainbowColors: [(Double, Double, Double)] = [
    (1.00, 0.60, 0.64),
    (1.00, 0.74, 0.48),
    (1.00, 0.91, 0.44),
    (0.63, 0.87, 0.52),
    (0.47, 0.88, 0.91),
    (0.56, 0.73, 1.00),
    (0.80, 0.65, 0.98)
  ]

  public static func rainbow(for id: UUID) -> NotePalette {
    let (red, green, blue) = rainbowColors[Int(id.uuid.0) % rainbowColors.count]
    return NotePalette(
      background: Color(nsColor: NSColor(srgbRed: red, green: green, blue: blue, alpha: 1)),
      foreground: Color(nsColor: NSColor(srgbRed: 0.10, green: 0.10, blue: 0.10, alpha: 1))
    )
  }

  public static var system: NotePalette {
    NotePalette(
      background: Color(nsColor: .textBackgroundColor),
      foreground: Color(nsColor: .labelColor)
    )
  }
}
