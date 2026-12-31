import Foundation

enum MarkdownList {
  struct Edit {
    let range: NSRange
    let text: String
    let cursor: Int
  }

  private static let pattern = try! NSRegularExpression(pattern: #"^([ \t]*)([-+*]|[0-9]{1,9}[.)])([ \t]+)(?:\[([ xX])\][ \t]+)?"#)
  private static let fencePattern = try! NSRegularExpression(pattern: #"^[ \t]*(`{3,}|~{3,})(.*)$"#)

  private struct Item {
    let line: NSRange
    let prefix: NSRange
    let indent: String
    let marker: String
    let spacing: String
    let checkbox: NSRange?
  }

  private static func item(_ text: NSString, at location: Int) -> Item? {
    guard location >= 0, location <= text.length else { return nil }
    var start = 0, end = 0, contentsEnd = 0
    text.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: location, length: 0))
    let line = NSRange(location: start, length: contentsEnd - start)
    let raw = text.substring(with: line) as NSString
    guard let match = pattern.firstMatch(in: raw as String, range: NSRange(location: 0, length: raw.length)) else { return nil }
    // Fence markers in code samples must not activate list editing.
    var fence: String?
    var offset = 0
    while offset < start {
      var next = 0, content = 0
      text.getLineStart(nil, end: &next, contentsEnd: &content, for: NSRange(location: offset, length: 0))
      let prior = text.substring(with: NSRange(location: offset, length: content - offset)) as NSString
      if let match = fencePattern.firstMatch(in: prior as String, range: NSRange(location: 0, length: prior.length)) {
        let marker = prior.substring(with: match.range(at: 1))
        if let opener = fence {
          if marker.first == opener.first, marker.count >= opener.count,
             prior.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespaces).isEmpty { fence = nil }
        } else { fence = marker }
      }
      guard next > offset else { break }
      offset = next
    }
    guard fence == nil else { return nil }
    let state = match.range(at: 4)
    return Item(line: line, prefix: NSRange(location: start, length: match.range.length),
      indent: raw.substring(with: match.range(at: 1)), marker: raw.substring(with: match.range(at: 2)),
      spacing: raw.substring(with: match.range(at: 3)),
      checkbox: state.location == NSNotFound ? nil : NSRange(location: start + state.location, length: 1))
  }

  static func newline(_ source: String, selection: NSRange) -> Edit? {
    let text = source as NSString
    guard selection.length == 0, let item = item(text, at: selection.location),
          selection.location >= NSMaxRange(item.prefix),
          selection.location <= NSMaxRange(item.line) else { return nil }
    let body = NSRange(location: NSMaxRange(item.prefix), length: NSMaxRange(item.line) - NSMaxRange(item.prefix))
    if text.substring(with: body).trimmingCharacters(in: .whitespaces).isEmpty {
      return Edit(range: item.line, text: "", cursor: item.line.location)
    }
    var marker = item.marker
    if let number = Int(marker.dropLast()), let punctuation = marker.last {
      guard number < 999_999_999 else { return nil }
      let next = String(number + 1)
      marker = String(repeating: "0", count: max(0, marker.count - 1 - next.count)) + next + String(punctuation)
    }
    let lineBreak = NSMaxRange(item.line) + 1 < text.length
      && text.character(at: NSMaxRange(item.line)) == 13
      && text.character(at: NSMaxRange(item.line) + 1) == 10 ? "\r\n" : "\n"
    let insertion = lineBreak + item.indent + marker + item.spacing + (item.checkbox == nil ? "" : "[ ] ")
    return Edit(range: selection, text: insertion, cursor: selection.location + (insertion as NSString).length)
  }

  static func indentation(_ source: String, selection: NSRange, outdent: Bool) -> Edit? {
    guard selection.length == 0, let item = item(source as NSString, at: selection.location) else { return nil }
    let start = item.line.location
    let width = item.indent.last == "\t" ? 1 : item.indent.reversed().prefix(while: { $0 == " " }).prefix(2).count
    if outdent {
      guard width > 0 else { return nil }
      let removal = start + item.indent.utf16.count - width
      return Edit(range: NSRange(location: removal, length: width), text: "", cursor: max(removal, selection.location - width))
    }
    return Edit(range: NSRange(location: start, length: 0), text: "  ", cursor: selection.location + 2)
  }

  static func toggle(_ source: String, at location: Int, cursor: Int, requireMarkerHit: Bool) -> Edit? {
    let text = source as NSString
    guard let item = item(text, at: location), let state = item.checkbox,
          !requireMarkerHit || (state.location - 1...state.location + 1).contains(location) else { return nil }
    return Edit(range: state, text: text.substring(with: state) == " " ? "x" : " ", cursor: cursor)
  }
}
