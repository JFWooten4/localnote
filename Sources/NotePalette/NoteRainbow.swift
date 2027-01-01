import AppKit
import SwiftUI
import NoteCore

/// Fixed, vivid sRGB colors rather than system colors that vary with the
/// appearance setting. Black or white is chosen by relative luminance.
struct RainbowRGB {
  let red: Double
  let green: Double
  let blue: Double

  init(_ hex: UInt32) {
    red = Double((hex >> 16) & 255) / 255
    green = Double((hex >> 8) & 255) / 255
    blue = Double(hex & 255) / 255
  }

  var color: NSColor {
    NSColor(srgbRed: red, green: green, blue: blue, alpha: 1)
  }

  var luminance: Double {
    func linear(_ channel: Double) -> Double {
      channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
  }

  var blackContrast: Double { (luminance + 0.05) / 0.05 }
  var whiteContrast: Double { 1.05 / (luminance + 0.05) }
  var foreground: NSColor { blackContrast >= whiteContrast ? .black : .white }

  init(_ color: NoteColor) {
    switch color {
    case .red: self.init(0xF04455)
    case .orange: self.init(0xFF882E)
    case .yellow: self.init(0xFFDB42)
    case .green: self.init(0x55D56B)
    case .cyan: self.init(0x28D9ED)
    case .blue: self.init(0x3158D9)
    case .violet: self.init(0x9935C9)
    }
  }
}

public extension NotePalette {
  static func rainbow(_ color: NoteColor) -> NotePalette {
    let rgb = RainbowRGB(color)
    return NotePalette(background: Color(nsColor: rgb.color),
      foreground: Color(nsColor: rgb.foreground))
  }

  static func rainbowBackground(_ color: NoteColor) -> NSColor {
    RainbowRGB(color).color
  }

  static func rainbowForeground(_ color: NoteColor) -> NSColor {
    RainbowRGB(color).foreground
  }
}
