import AppKit
import SwiftUI
import XCTest
@testable import NoteEditor

final class MarkdownListRegressionTests: XCTestCase {
  func testFencedTaskMarkersStayLiteralUntilMatchingClose() {
    let source = "~~~~\n- [ ] literal\n~~~\n- [ ] still literal\n~~~~\n- [ ] task"
    let raw = source as NSString
    for word in ["literal", "still literal"] {
      let position = raw.range(of: word).location
      XCTAssertNil(MarkdownList.toggle(source, at: position, cursor: position, requireMarkerHit: false))
      XCTAssertNil(MarkdownList.newline(source, selection: NSRange(location: position, length: 0)))
    }
    let last = raw.range(of: "task").location
    XCTAssertNotNil(MarkdownList.toggle(source, at: last, cursor: last, requireMarkerHit: false))
  }

  func testNumberOverflowAndPrefixDoNotInterceptNativeEditing() {
    let source = "999999999. max"
    XCTAssertNil(MarkdownList.newline(source, selection: NSRange(location: (source as NSString).length, length: 0)))
    XCTAssertNil(MarkdownList.newline(source, selection: NSRange(location: 4, length: 0)))
  }

  @MainActor
  func testKeyboardToggleOnlyTargetsItsTaskWhenUnicodePrecedesIt() throws {
    _ = NSApplication.shared
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 200),
      styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    let editor = ListTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 200))
    editor.configurePlainTextEditing()
    window.contentView?.addSubview(editor)
    XCTAssertTrue(window.makeFirstResponder(editor))
    let original = "🦄\n- [x] first\n- [ ] second"
    var model = original
    let coordinator = MarkdownTextView.Coordinator(
      MarkdownTextView(text: Binding(get: { model }, set: { model = $0 }),
        focusRequest: nil, colorScheme: .light, textColor: .black))
    editor.string = original
    editor.delegate = coordinator
    coordinator.render(editor)
    editor.setSelectedRange(NSRange(location: (editor.string as NSString).length, length: 0))
    let key = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .control,
      timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: "\r",
      charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
    let undo = try XCTUnwrap(editor.undoManager)
    undo.removeAllActions()
    undo.groupsByEvent = false
    undo.beginUndoGrouping()
    editor.keyDown(with: key)
    undo.endUndoGrouping()
    let expected = "🦄\n- [x] first\n- [x] second"
    XCTAssertEqual(editor.string, expected)
    XCTAssertEqual(model, expected)
    XCTAssertTrue(undo.canUndo)
    undo.undo()
    XCTAssertEqual(editor.string, original)
    XCTAssertEqual(model, original)
    XCTAssertTrue(undo.canRedo)
    undo.redo()
    XCTAssertEqual(editor.string, expected)
    XCTAssertEqual(model, expected)
  }
}
