import Foundation

/// A transient search result; no search metadata is persisted with notes.
public struct NoteSearchResult: Identifiable, Equatable {
  public struct Segment: Equatable {
    public let text: String
    public let isMatch: Bool
  }

  public let id: NoteID
  public let segments: [Segment]
  public let matchCount: Int
}

public enum NoteSearch {
  /// Literal, case-insensitive, non-overlapping matches in the original text.
  public static func ranges(in text: String, query: String) -> [Range<String.Index>] {
    guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
    var matches: [Range<String.Index>] = []
    var cursor = text.startIndex
    while cursor < text.endIndex,
      let match = text.range(of: query, options: [.caseInsensitive, .literal],
        range: cursor..<text.endIndex), !match.isEmpty {
      matches.append(match)
      cursor = match.upperBound
    }
    return matches
  }

  /// Retain collection order and show context around the first occurrence.
  public static func results(in notes: [Note], query: String) -> [NoteSearchResult] {
    notes.compactMap { note in
      let text = note.text
      let matches = ranges(in: text, query: query)
      guard let first = matches.first else { return nil }
      let start = text.index(first.lowerBound, offsetBy: -24,
        limitedBy: text.startIndex) ?? text.startIndex
      let end = text.index(first.upperBound, offsetBy: 80,
        limitedBy: text.endIndex) ?? text.endIndex
      var segments: [NoteSearchResult.Segment] = []
      func append(_ value: String, match: Bool = false) {
        if !value.isEmpty { segments.append(.init(text: value, isMatch: match)) }
      }
      if start != text.startIndex { append("…") }
      var cursor = start
      for match in matches {
        guard match.lowerBound < end else { break }
        append(String(text[cursor..<match.lowerBound]))
        let upper = min(match.upperBound, end)
        append(String(text[match.lowerBound..<upper]), match: true)
        cursor = upper
      }
      append(String(text[cursor..<end]))
      if end != text.endIndex { append("…") }
      return NoteSearchResult(id: note.id, segments: segments, matchCount: matches.count)
    }
  }
}
