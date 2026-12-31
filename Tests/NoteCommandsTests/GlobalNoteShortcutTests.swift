import AppKit
import Carbon
import XCTest
@testable import NoteCommands

final class GlobalNoteShortcutTests: XCTestCase {
  func testRejectsUnmodifiedKeysAndCommandOnly() {
    for modifiers in [UInt32(0), UInt32(shiftKey), UInt32(cmdKey), UInt32(optionKey), UInt32(controlKey), UInt32(optionKey | shiftKey)] {
      XCTAssertNil(GlobalNoteShortcut(keyCode: UInt32(kVK_ANSI_N), modifiers: modifiers, keyLabel: "N"))
    }
    XCTAssertNil(GlobalNoteShortcut(keyCode: UInt32(kVK_Escape),
      modifiers: UInt32(controlKey | optionKey), keyLabel: "Escape"))
  }

  func testShortcutRoundTripsWithDisplayLabel() throws {
    let shortcut = GlobalNoteShortcut.standard
    XCTAssertEqual(shortcut.displayName, "⌥⇧⌘N")
    XCTAssertEqual(try JSONDecoder().decode(GlobalNoteShortcut.self,
      from: JSONEncoder().encode(shortcut)), shortcut)
  }

  func testRecorderPreservesPhysicalKeyAndLayoutLabel() throws {
    let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
      modifierFlags: [.control, .shift], timestamp: 0, windowNumber: 0, context: nil,
      characters: "A", charactersIgnoringModifiers: "A", isARepeat: false,
      keyCode: UInt16(kVK_ANSI_B)))
    let shortcut = try XCTUnwrap(GlobalNoteShortcut(event: event))
    XCTAssertEqual(shortcut.keyCode, UInt32(kVK_ANSI_B))
    XCTAssertEqual(shortcut.displayName, "⌃⇧A")
  }

  func testInvalidStoredShortcutCannotInterceptUnmodifiedTyping() {
    let json = Data(#"{"keyCode":45,"modifiers":0,"keyLabel":"N"}"#.utf8)
    XCTAssertThrowsError(try JSONDecoder().decode(GlobalNoteShortcut.self, from: json))
  }

  func testRequestsSurviveReopeningWithoutDuplicateCreations() {
    var queue = NewNoteRequests()
    XCTAssertEqual(queue.drain(), 0)
    queue.enqueue()
    queue.enqueue()
    XCTAssertEqual(queue.revision, 2)
    XCTAssertEqual(queue.drain(), 2)
    XCTAssertEqual(queue.drain(), 0)
    queue.enqueue()
    XCTAssertEqual(queue.drain(), 1)
    XCTAssertEqual(queue.revision, 3)
  }
}
