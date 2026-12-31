import Foundation
import NoteCore

/// Screen placement is a pure policy, allowing restoration to be tested without
/// physical displays. Screen frames are ordered with the preferred screen first.
public enum FloatingNoteGeometry {
  public static let minimumWidth = 220.0
  public static let minimumHeight = 160.0

  public static func recover(_ frame: NoteGeometry, screens: [NoteGeometry]) -> NoteGeometry {
    let screens = screens.filter(usable)
    guard let preferred = screens.first else {
      return usable(frame) ? frame : NoteGeometry(x: 0, y: 0, width: 300, height: 250)
    }
    guard usable(frame) else { return centered(in: preferred) }
    let best = screens.max { overlap(frame, $0) < overlap(frame, $1) } ?? preferred
    guard overlap(frame, best) > 0 else { return centered(in: preferred, width: frame.width, height: frame.height) }
    let width = min(best.width, max(minimumWidth, frame.width))
    let height = min(best.height, max(minimumHeight, frame.height))
    return NoteGeometry(
      x: min(max(frame.x, best.x), best.x + best.width - width),
      y: min(max(frame.y, best.y), best.y + best.height - height),
      width: width, height: height
    )
  }

  public static func centered(in screen: NoteGeometry, width: Double = 300,
                              height: Double = 250) -> NoteGeometry {
    let width = min(screen.width, max(minimumWidth, width))
    let height = min(screen.height, max(minimumHeight, height))
    return NoteGeometry(x: screen.x + (screen.width - width) / 2,
                           y: screen.y + (screen.height - height) / 2,
                           width: width, height: height)
  }

  private static func usable(_ frame: NoteGeometry) -> Bool {
    frame.isValid && (frame.x + frame.width).isFinite && (frame.y + frame.height).isFinite
  }

  private static func overlap(_ lhs: NoteGeometry, _ rhs: NoteGeometry) -> Double {
    let width = max(0, min(lhs.x + lhs.width, rhs.x + rhs.width) - max(lhs.x, rhs.x))
    let height = max(0, min(lhs.y + lhs.height, rhs.y + rhs.height) - max(lhs.y, rhs.y))
    return width * height
  }
}
