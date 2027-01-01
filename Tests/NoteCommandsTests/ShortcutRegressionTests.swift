import AppKit
import Carbon
import XCTest
@testable import NoteCommands

final class ShortcutRegressionTests: XCTestCase {
  func testComposedOrNonprintingKeysNeverBecomeGlobalShortcut() throws {
    for label in ["", "ab", "\r", "🦄"] {
      let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
        modifierFlags: [.control, .option], timestamp: 0, windowNumber: 0, context: nil,
        characters: label, charactersIgnoringModifiers: label, isARepeat: false,
        keyCode: UInt16(kVK_ANSI_N)))
      XCTAssertNil(GlobalNoteShortcut(event: event))
    }
  }

  func testPersistedShortcutRejectsUnknownCarbonFlagsAndInvalidKeyRange() {
    XCTAssertNil(GlobalNoteShortcut(keyCode: 128, modifiers: UInt32(cmdKey | optionKey), keyLabel: "N"))
    XCTAssertNil(GlobalNoteShortcut(keyCode: UInt32(kVK_ANSI_N),
      modifiers: UInt32(cmdKey | optionKey) | (1 << 31), keyLabel: "N"))
  }
}
