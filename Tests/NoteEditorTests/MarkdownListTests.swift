import Foundation
import XCTest
@testable import NoteEditor

final class MarkdownListTests: XCTestCase {
  private func apply(_ edit: MarkdownList.Edit?, to source: String,
                     file: StaticString = #filePath, line: UInt = #line) throws -> String {
    let edit = try XCTUnwrap(edit, file: file, line: line)
    return (source as NSString).replacingCharacters(in: edit.range, with: edit.text)
  }

  private func end(_ source: String) -> NSRange {
    NSRange(location: (source as NSString).length, length: 0)
  }

  func testNewlineContinuesBulletsNumbersAndTasks() throws {
    for (source, expected) in [
      ("  + 🐴", "  + 🐴\n  + "),
      ("9) item", "9) item\n10) "),
      ("009. item", "009. item\n010. "),
      ("- [X] done", "- [X] done\n- [ ] "),
      ("- one\r\n- two", "- one\r\n- \r\n- two")
    ] {
      let selection = source.contains("\r") ? NSRange(location: 5, length: 0) : end(source)
      XCTAssertEqual(try apply(MarkdownList.newline(source, selection: selection), to: source), expected)
    }
  }

  func testEmptyContinuationEndsListAndOtherLinesAreUntouched() throws {
    let source = "- previous\n  * [ ]  \nfollowing"
    let offset = ("- previous\n  * [ ]  " as NSString).length
    XCTAssertEqual(try apply(MarkdownList.newline(source, selection: NSRange(location: offset, length: 0)), to: source),
                   "- previous\n\nfollowing")
    for text in ["regular text", "```md\n- example", "~~~~\n~~~\n- example"] {
      XCTAssertNil(MarkdownList.newline(text, selection: end(text)))
    }
    XCTAssertNil(MarkdownList.newline("- item", selection: NSRange(location: 0, length: 2)))
  }

  func testIndentationOnlyEditsLeadingWhitespace() throws {
    let source = "prior\n\t- [x] 🦄"
    let indent = MarkdownList.indentation(source, selection: end(source), outdent: false)
    XCTAssertEqual(try apply(indent, to: source), "prior\n  \t- [x] 🦄")
    XCTAssertEqual(indent?.cursor, (source as NSString).length + 2)
    XCTAssertEqual(try apply(MarkdownList.indentation(source, selection: end(source), outdent: true), to: source),
                   "prior\n- [x] 🦄")
  }

  func testToggleChangesOnlyTheTaskMarker() throws {
    let source = "🦄\n+ [ ] item\n+ [X] second"
    let marker = (source as NSString).range(of: "[ ]")
    XCTAssertEqual(try apply(MarkdownList.toggle(source, at: marker.location, cursor: 0, requireMarkerHit: true), to: source),
                   "🦄\n+ [x] item\n+ [X] second")
    XCTAssertEqual(try apply(MarkdownList.toggle(source, at: end(source).location, cursor: 0, requireMarkerHit: false), to: source),
                   "🦄\n+ [ ] item\n+ [ ] second")
    XCTAssertNil(MarkdownList.toggle(source, at: end(source).location, cursor: 0, requireMarkerHit: true))
  }
}
