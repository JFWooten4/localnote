import XCTest
import NoteCore

final class NoteSearchTests: XCTestCase {
  func testSearchRetainsNoteOrderAndHighlightsOriginalCase() {
    let first = Note(text: "🦄 Hello HELLO")
    let other = Note(text: "unrelated")
    let second = Note(text: "hello again")
    let notes = [first, other, second]
    let results = NoteSearch.results(in: notes, query: "hello")
    XCTAssertEqual(results.map(\.id), [first.id, second.id])
    XCTAssertEqual(results.map(\.matchCount), [2, 1])
    XCTAssertEqual(results[0].segments.filter(\.isMatch).map(\.text), ["Hello", "HELLO"])
    XCTAssertEqual(results[0].segments.map(\.text).joined(), first.text)
    XCTAssertEqual(notes, [first, other, second])
  }

  func testEmptyAndLiteralQueries() {
    let notes = [Note(text: "a.b a*b a.b"), Note(text: "")]
    for query in ["", " \n", "missing", "a+b"] {
      XCTAssertTrue(NoteSearch.results(in: notes, query: query).isEmpty)
    }
    XCTAssertEqual(NoteSearch.results(in: notes, query: "a.b").first?.matchCount, 2)
    XCTAssertEqual(NoteSearch.results(in: notes, query: "a*b").first?.matchCount, 1)
  }

  func testDeepMatchAndBoundedPreview() throws {
    let note = Note(text: String(repeating: "🦄", count: 200) + "needle needle" +
      String(repeating: "x", count: 200) + "needle")
    let result = try XCTUnwrap(NoteSearch.results(in: [note], query: "needle").first)
    XCTAssertEqual(result.matchCount, 3)
    XCTAssertEqual(result.segments.filter(\.isMatch).map(\.text), ["needle", "needle"])
    let preview = result.segments.map(\.text).joined()
    XCTAssertTrue(preview.hasPrefix("…"))
    XCTAssertTrue(preview.hasSuffix("…"))
    XCTAssertLessThan(preview.count, note.text.count)
  }

  func testMultilineAndAdjacentMatches() {
    let note = Note(text: "one\ntwo one\ntwo")
    XCTAssertEqual(NoteSearch.results(in: [note], query: "one\ntwo").first?.matchCount, 2)
    XCTAssertEqual(NoteSearch.ranges(in: "aaaa", query: "aa").count, 2)
  }
}
