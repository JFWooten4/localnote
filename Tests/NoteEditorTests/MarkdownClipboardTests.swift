import AppKit
import SwiftUI
import XCTest
@testable import NoteEditor

final class MarkdownClipboardTests: XCTestCase {
  @MainActor
  func testFormattedSelectionExportsRawMarkdown() throws {
    let raw = "# Heading\n- [x] **Done** 🦄\n  12. [ ] next\n"
    let editor = ListTextView()
    editor.configurePlainTextEditing()
    editor.string = raw
    let binding = Binding.constant(raw)
    let coordinator = MarkdownTextView.Coordinator(
      MarkdownTextView(text: binding, focusRequest: nil, colorScheme: .light, textColor: .black))
    editor.delegate = coordinator
    let selection = (raw as NSString).range(of: "- [x] **Done** 🦄\n  12. [ ] next")
    editor.setSelectedRange(selection)
    coordinator.render(editor)
    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    XCTAssertEqual(editor.writablePasteboardTypes, [.string])
    XCTAssertTrue(editor.writeSelection(to: pasteboard, types: editor.writablePasteboardTypes))
    XCTAssertEqual(pasteboard.string(forType: .string), (raw as NSString).substring(with: selection))
    XCTAssertNil(pasteboard.data(forType: .rtf))
    XCTAssertEqual(editor.selectedRange(), selection)
    XCTAssertEqual(editor.string, raw)
    editor.setSelectedRange(NSRange(location: 0, length: 0))
    XCTAssertTrue(editor.writablePasteboardTypes.isEmpty)
  }

  @MainActor
  func testPastePrefersLiteralTextAndNativeUndoRedoRestoreModel() throws {
    _ = NSApplication.shared
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
                          styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    let editor = ListTextView(frame: window.contentView!.bounds)
    editor.configurePlainTextEditing()
    window.contentView?.addSubview(editor)
    XCTAssertTrue(window.makeFirstResponder(editor))
    let original = "prefix 🦄 REPLACE suffix"
    var model = original
    let coordinator = MarkdownTextView.Coordinator(
      MarkdownTextView(text: Binding(get: { model }, set: { model = $0 }),
                       focusRequest: nil, colorScheme: .light, textColor: .white))
    editor.string = original
    editor.delegate = coordinator
    editor.setSelectedRange((original as NSString).range(of: "REPLACE"))
    coordinator.render(editor)

    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    let markdown = "- [ ] **task**\n  1. [x] don't — change\n"
    pasteboard.declareTypes([.rtf, .string], owner: nil)
    XCTAssertTrue(pasteboard.setString(markdown, forType: .string))
    XCTAssertTrue(pasteboard.setData(Data("{\\rtf1 formatted replacement}".utf8), forType: .rtf))
    XCTAssertEqual(editor.preferredPasteboardType(from: [.rtf, .string], restrictedToTypesFrom: nil), .string)

    let undo = try XCTUnwrap(editor.undoManager)
    undo.removeAllActions()
    undo.groupsByEvent = false
    undo.beginUndoGrouping()
    let pasted = editor.readSelection(from: pasteboard)
    editor.breakUndoCoalescing()
    undo.endUndoGrouping()
    XCTAssertTrue(pasted)
    let expected = "prefix 🦄 " + markdown + " suffix"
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
