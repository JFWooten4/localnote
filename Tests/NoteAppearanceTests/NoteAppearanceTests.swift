import AppKit
import Foundation
import SwiftUI
import XCTest
@testable import NotePalette
import NoteWindows

final class NoteAppearanceTests: XCTestCase {
  func testRainbowPaperContrastAndStableIdentity() throws {
    var colors = Set<String>()
    for index in 0..<256 {
      let id = UUID(uuid: (UInt8(index), 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
      let paper = NotePalette.rainbow(for: id)
      let background = try XCTUnwrap(NSColor(paper.background).usingColorSpace(.sRGB))
      let foreground = try XCTUnwrap(NSColor(paper.foreground).usingColorSpace(.sRGB))
      let again = try XCTUnwrap(NSColor(NotePalette.rainbow(for: id).background).usingColorSpace(.sRGB))
      XCTAssertEqual(background, again)
      XCTAssertEqual(background.alphaComponent, 1, accuracy: 0.001)
      XCTAssertEqual(foreground.alphaComponent, 1, accuracy: 0.001)
      let ratio = (luminance(background) + 0.05) / (luminance(foreground) + 0.05)
      XCTAssertGreaterThanOrEqual(ratio, 4.5)
      colors.insert("\(background.redComponent),\(background.greenComponent),\(background.blueComponent)")
    }
    XCTAssertEqual(colors.count, 7)
  }

  func testWindowControlsRemainNative() async {
    await MainActor.run {
      _ = NSApplication.shared
      let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 720, height: 440),
        styleMask: [.titled, .closable, .miniaturizable, .resizable],
        backing: .buffered,
        defer: false
      )
      window.isReleasedWhenClosed = false
      StandardNoteWindowManager().configure(window)
      XCTAssertEqual(window.titleVisibility, .hidden)
      XCTAssertTrue(window.titlebarAppearsTransparent)
      XCTAssertTrue(window.hasShadow)
      XCTAssertEqual(window.contentMinSize, NSSize(width: 480, height: 280))
      for control in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
        XCTAssertNotNil(window.standardWindowButton(control))
        XCTAssertFalse(window.standardWindowButton(control)?.isHidden ?? true)
      }
      window.close()
    }
  }

  private func luminance(_ color: NSColor) -> Double {
    func linear(_ channel: CGFloat) -> Double {
      let value = Double(channel)
      return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * linear(color.redComponent)
      + 0.7152 * linear(color.greenComponent)
      + 0.0722 * linear(color.blueComponent)
  }
}
