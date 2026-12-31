import AppKit
import Foundation

/// All ranges refer to the original UTF-16 Markdown. Presentation never replaces
/// characters: the text storage, selection, undo history and binding share one
/// coordinate system.
struct MarkdownPresentation {
  struct Style: OptionSet {
    let rawValue: Int

    static let bold = Style(rawValue: 1 << 0)
    static let italic = Style(rawValue: 1 << 1)
    static let strike = Style(rawValue: 1 << 2)
    static let code = Style(rawValue: 1 << 3)
    static let link = Style(rawValue: 1 << 4)
  }

  private struct Span {
    var content: NSRange
    var syntax: [NSRange]
    var style: Style
    var heading: Int = 0
  }

  private static let heading = try! NSRegularExpression(pattern: #"^ {0,3}(#{1,6})[ \t]+(.+)$"#)
  private static let fence = try! NSRegularExpression(pattern: #"^ {0,3}(`{3,}|~{3,})(.*)$"#)
  private static let code = try! NSRegularExpression(pattern: #"(?<![\\`])(`+)(?!`)(.+?)(?<!`)\1(?!`)"#)
  private static let link = try! NSRegularExpression(pattern: #"(?<![\\!])\[([^\[\]\n]+)\]\(([^\s()]+)\)"#)
  private static let emphasis: [(NSRegularExpression, Style)] = [
    (try! NSRegularExpression(pattern: #"(?<![\\*])\*\*\*(?!\*)(\S(?:.*?\S)?)\*\*\*(?!\*)"#), [.bold, .italic]),
    (try! NSRegularExpression(pattern: #"(?<![\\_])___(?!_)(\S(?:.*?\S)?)___(?!_)"#), [.bold, .italic]),
    (try! NSRegularExpression(pattern: #"(?<![\\*])\*\*(?!\*)(\S(?:.*?\S)?)\*\*(?!\*)"#), .bold),
    (try! NSRegularExpression(pattern: #"(?<![\\\w_])__(?!_)(\S(?:.*?\S)?)__(?![\w_])"#), .bold),
    (try! NSRegularExpression(pattern: #"(?<![\\*])\*(?!\*)(\S(?:[^*]*?\S)?)\*(?!\*)"#), .italic),
    (try! NSRegularExpression(pattern: #"(?<![\\\w_])_(?!_)(\S(?:[^_]*?\S)?)_(?![\w_])"#), .italic),
    (try! NSRegularExpression(pattern: #"(?<![\\~])~~(?!~)(\S(?:.*?\S)?)~~(?!~)"#), .strike)
  ]

  static func baseAttributes(color: NSColor) -> [NSAttributedString.Key: Any] {
    [.font: NSFont.systemFont(ofSize: NSFont.systemFontSize),
     .foregroundColor: color]
  }

  /// Only a line containing an insertion point or selected characters reveals
  /// its delimiters. An inactive line keeps the exact characters, compacting
  /// their glyphs rather than substituting or deleting the Markdown.
  static func attributes(for markdown: String, selection: [NSRange], color: NSColor, highContrast: Bool = false) -> NSAttributedString {
    let source = markdown as NSString
    let output = NSMutableAttributedString(string: markdown, attributes: baseAttributes(color: color))
    let whole = NSRange(location: 0, length: source.length)
    guard whole.length > 0 else { return output }
    var cursor = 0
    var openFence: String?

    while cursor < source.length {
      var start = 0
      var end = 0
      var contentsEnd = 0
      source.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: cursor, length: 0))
      let line = NSRange(location: start, length: contentsEnd - start)
      let lineText = source.substring(with: line)
      cursor = end

      if let match = fence.firstMatch(in: lineText, range: NSRange(location: 0, length: line.length)) {
        let marker = (lineText as NSString).substring(with: match.range(at: 1))
        let suffix = (lineText as NSString).substring(with: match.range(at: 2))
        if let current = openFence {
          if marker.first == current.first && marker.count >= current.count && suffix.trimmingCharacters(in: .whitespaces).isEmpty {
            openFence = nil
          }
        } else {
          openFence = marker
        }
        output.addAttribute(.font, value: NSFont.monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular), range: line)
        continue
      }
      if openFence != nil {
        output.addAttribute(.font, value: NSFont.monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular), range: line)
        continue
      }

      let spans = spans(in: lineText)
      let active = selection.contains { selected in
        if selected.length == 0 {
          return selected.location >= start && selected.location <= contentsEnd
        }
        return NSIntersectionRange(selected, NSRange(location: start, length: end - start)).length > 0
      }
      for span in spans {
        let content = NSRange(location: start + span.content.location, length: span.content.length)
        // Apply traits to the existing font so overlapping heading/emphasis
        // spans compose instead of overwriting each other.
        output.enumerateAttribute(.font, in: content) { value, range, _ in
          var font = value as? NSFont ?? NSFont.systemFont(ofSize: NSFont.systemFontSize)
          if span.heading > 0 {
            let size = NSFont.systemFontSize + CGFloat(7 - span.heading) * 1.5
            font = NSFont.systemFont(ofSize: size, weight: .semibold)
          }
          if span.style.contains(.code) {
            font = NSFont.monospacedSystemFont(ofSize: font.pointSize, weight: .regular)
          }
          if span.style.contains(.bold) {
            font = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
          }
          if span.style.contains(.italic) {
            font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
          }
          output.addAttribute(.font, value: font, range: range)
        }
        if span.style.contains(.strike) {
          output.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: content)
        }
        if span.style.contains(.link) {
          output.addAttributes([.foregroundColor: highContrast ? color : NSColor.linkColor,
                                .underlineStyle: NSUnderlineStyle.single.rawValue], range: content)
        }
      }
      // Syntax must win over enclosing emphasis or heading styles.
      for span in spans {
        for marker in span.syntax {
          let range = NSRange(location: start + marker.location, length: marker.length)
          output.setAttributes([
            .font: NSFont.systemFont(ofSize: active ? NSFont.systemFontSize : 0.1),
            .foregroundColor: active ? (highContrast ? color : color.withAlphaComponent(0.65)) : NSColor.clear
          ], range: range)
        }
      }
    }
    return output
  }

  private static func spans(in line: String) -> [Span] {
    let text = line as NSString
    let whole = NSRange(location: 0, length: text.length)
    var spans: [Span] = []
    var protected: [NSRange] = []
    var syntax: [NSRange] = []
    func intersects(_ range: NSRange, _ others: [NSRange]) -> Bool {
      others.contains { NSIntersectionRange(range, $0).length > 0 }
    }
    func append(_ span: Span) {
      spans.append(span)
      syntax.append(contentsOf: span.syntax)
    }
    func delimiters(_ outer: NSRange, _ inner: NSRange) -> [NSRange] {
      [NSRange(location: outer.location, length: inner.location - outer.location),
       NSRange(location: NSMaxRange(inner), length: NSMaxRange(outer) - NSMaxRange(inner))]
    }
    if let match = heading.firstMatch(in: line, range: whole) {
      let content = match.range(at: 2)
      append(Span(content: content, syntax: [NSRange(location: 0, length: content.location)],
                  style: [], heading: match.range(at: 1).length))
    }
    for match in code.matches(in: line, range: whole) {
      let content = match.range(at: 2)
      append(Span(content: content, syntax: delimiters(match.range, content), style: .code))
      protected.append(match.range)
    }
    for match in link.matches(in: line, range: whole) where !intersects(match.range, protected) {
      let content = match.range(at: 1)
      let markers = delimiters(match.range, content)
      append(Span(content: content, syntax: markers, style: .link))
      protected.append(contentsOf: markers)
    }
    for (regex, style) in emphasis {
      for match in regex.matches(in: line, range: whole) {
        let content = match.range(at: 1)
        let markers = delimiters(match.range, content)
        // Delimiters nested in code or link destinations are literal. An outer
        // emphasis span can still contain a formatted code fragment or link.
        guard !markers.contains(where: { intersects($0, protected) || intersects($0, syntax) }) else { continue }
        append(Span(content: content, syntax: markers, style: style))
      }
    }
    return spans
  }
}
