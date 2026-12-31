import AppKit
import XCTest
import SwiftUI
@testable import NoteEditor

final class MarkdownPresentationTests: XCTestCase {
  private func formatted(_ text: String, selection: [NSRange] = []) -> NSAttributedString {
    MarkdownPresentation.attributes(for: text, selection: selection, color: .labelColor)
  }

  private func font(_ text: NSAttributedString, at fragment: String) -> NSFont {
    let range = (text.string as NSString).range(of: fragment)
    return text.attribute(.font, at: range.location, effectiveRange: nil) as! NSFont
  }

  func testHeadingsAndInlineStylesRetainMarkdown() {
    let raw = "# Heading\n**bold** *italic* ~~strike~~ `code` [link](https://example.com)"
    let result = formatted(raw)
    XCTAssertEqual(result.string, raw)
    XCTAssertGreaterThan(font(result, at: "Heading").pointSize, NSFont.systemFontSize)
    XCTAssertTrue(NSFontManager.shared.traits(of: font(result, at: "bold")).contains(.boldFontMask))
    XCTAssertTrue(NSFontManager.shared.traits(of: font(result, at: "italic")).contains(.italicFontMask))
    XCTAssertTrue(font(result, at: "code").isFixedPitch)
    let strike = (raw as NSString).range(of: "strike").location
    let link = (raw as NSString).range(of: "link").location
    XCTAssertEqual(result.attribute(.strikethroughStyle, at: strike, effectiveRange: nil) as? Int,
                   NSUnderlineStyle.single.rawValue)
    XCTAssertEqual(result.attribute(.underlineStyle, at: link, effectiveRange: nil) as? Int,
                   NSUnderlineStyle.single.rawValue)
    XCTAssertEqual(result.attribute(.foregroundColor, at: link, effectiveRange: nil) as? NSColor, .linkColor)
  }

  func testSyntaxRevealsOnActiveLinesAndForSelections() {
    let raw = "🦄 **bold**\n*italic*"
    let first = (raw as NSString).range(of: "**")
    let second = (raw as NSString).range(of: "*italic*")
    let inactive = formatted(raw)
    XCTAssertLessThan(font(inactive, at: "**").pointSize, 1)
    let active = formatted(raw, selection: [NSRange(location: first.location + 2, length: 0)])
    XCTAssertEqual(active.string, raw)
    XCTAssertEqual(font(active, at: "**").pointSize, NSFont.systemFontSize)
    XCTAssertLessThan(font(active, at: "*italic*").pointSize, 1)
    let selected = formatted(raw, selection: [NSRange(location: first.location,
      length: NSMaxRange(second) - first.location)])
    XCTAssertEqual(font(selected, at: "**").pointSize, NSFont.systemFontSize)
    XCTAssertEqual(font(selected, at: "*italic*").pointSize, NSFont.systemFontSize)
  }

  func testLiteralCodeAndEscapedSyntaxAreNotEmphasized() {
    let raw = "`**literal**`\n\\*escaped*\n```swift\n# not-heading\n```\nword_with_underscores"
    let result = formatted(raw)
    XCTAssertEqual(result.string, raw)
    XCTAssertTrue(font(result, at: "literal").isFixedPitch)
    XCTAssertFalse(NSFontManager.shared.traits(of: font(result, at: "literal")).contains(.boldFontMask))
    XCTAssertTrue(font(result, at: "not-heading").isFixedPitch)
    XCTAssertEqual(font(result, at: "not-heading").pointSize, NSFont.systemFontSize)
    XCTAssertFalse(NSFontManager.shared.traits(of: font(result, at: "escaped")).contains(.italicFontMask))
    XCTAssertFalse(NSFontManager.shared.traits(of: font(result, at: "with")).contains(.italicFontMask))
  }

  func testNestedStylesAndIncompleteMarkdown() {
    let raw = "# **title**\n***both***\n**unfinished\n[]("
    let result = formatted(raw)
    XCTAssertGreaterThan(font(result, at: "title").pointSize, NSFont.systemFontSize)
    let traits = NSFontManager.shared.traits(of: font(result, at: "both"))
    XCTAssertTrue(traits.contains(.boldFontMask))
    XCTAssertTrue(traits.contains(.italicFontMask))
    XCTAssertEqual(font(result, at: "unfinished").pointSize, NSFont.systemFontSize)
    XCTAssertEqual(result.string, raw)
  }

  @MainActor
  func testExplicitContrastColorsReachNativeEditorAndMarkdown() {
    var model = "**text** [link](https://example.com)"
    let binding = Binding(get: { model }, set: { model = $0 })
    let coordinator = MarkdownTextView.Coordinator(
      MarkdownTextView(text: binding, focusRequest: nil, colorScheme: .light, textColor: .white))
    let editor = NSTextView()
    editor.string = model
    editor.setSelectedRange(NSRange(location: 2, length: 0))
    for foreground in [NSColor.white, NSColor.black] {
      coordinator.parent.textColor = foreground
      coordinator.render(editor)
      XCTAssertEqual(editor.insertionPointColor, foreground)
      for fragment in ["**", "text", "link"] {
        let position = (model as NSString).range(of: fragment).location
        XCTAssertEqual(editor.textStorage?.attribute(.foregroundColor, at: position,
          effectiveRange: nil) as? NSColor, foreground)
      }
      let link = (model as NSString).range(of: "link").location
      XCTAssertEqual(editor.textStorage?.attribute(.underlineStyle, at: link,
        effectiveRange: nil) as? Int, NSUnderlineStyle.single.rawValue)
      XCTAssertEqual(editor.typingAttributes[.foregroundColor] as? NSColor, foreground)
      XCTAssertEqual(editor.string, model)
    }
  }

  @MainActor
  func testNativeStorageSelectionAndBindingUseOriginalMarkdown() {
    var model = "**Hello** 🦄"
    let binding = Binding(get: { model }, set: { model = $0 })
    let coordinator = MarkdownTextView.Coordinator(
      MarkdownTextView(text: binding, focusRequest: nil, colorScheme: .light))
    let editor = NSTextView()
    editor.allowsUndo = true
    editor.isRichText = false
    editor.string = model
    editor.delegate = coordinator
    let selection = NSRange(location: 2, length: 5)
    editor.setSelectedRange(selection)
    coordinator.render(editor)
    XCTAssertEqual(editor.string, model)
    XCTAssertEqual(editor.selectedRange(), selection)
    editor.string = "# Updated\n**text**"
    coordinator.textDidChange(Notification(name: NSText.didChangeNotification, object: editor))
    XCTAssertEqual(model, "# Updated\n**text**")
    XCTAssertEqual(editor.string, model)
    XCTAssertGreaterThan((editor.textStorage!.attribute(.font, at: 2, effectiveRange: nil) as! NSFont).pointSize,
                         NSFont.systemFontSize)
  }
}
