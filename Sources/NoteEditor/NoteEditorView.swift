import AppKit
import SwiftUI

/// An editor operates on Markdown text, not on storage or note identity.
public struct NoteEditorView: View {
  @Binding private var text: String
  @Environment(\.colorScheme) private var colorScheme
  private let focusRequest: UUID?
  private let textColor: NSColor?

  public init(text: Binding<String>, focusRequest: UUID? = nil, textColor: NSColor? = nil) {
    _text = text
    self.focusRequest = focusRequest
    self.textColor = textColor
  }

  public var body: some View {
    MarkdownTextView(text: $text, focusRequest: focusRequest, colorScheme: colorScheme, textColor: textColor)
      .padding(8)
  }
}

/// The raw string is always the NSTextView's actual document. Formatting is
/// derived from that string and never inserted into the model or undo history.
struct MarkdownTextView: NSViewRepresentable {
  @Binding var text: String
  let focusRequest: UUID?
  let colorScheme: ColorScheme
  var textColor: NSColor? = nil

  func makeCoordinator() -> Coordinator { Coordinator(self) }

  func makeNSView(context: Context) -> NSScrollView {
    let scroll = NSScrollView()
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true

    let editor = ListTextView(frame: NSRect(origin: .zero, size: scroll.contentSize))
    editor.configurePlainTextEditing()
    editor.drawsBackground = false
    editor.isVerticallyResizable = true
    editor.isHorizontallyResizable = false
    editor.autoresizingMask = [.width]
    editor.minSize = NSSize(width: 0, height: scroll.contentSize.height)
    editor.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
    editor.textContainer?.widthTracksTextView = true
    editor.textContainer?.containerSize = NSSize(width: scroll.contentSize.width, height: CGFloat.greatestFiniteMagnitude)
    editor.textContainerInset = NSSize(width: 4, height: 4)
    editor.setAccessibilityLabel("Note text")
    editor.string = text
    editor.delegate = context.coordinator
    editor.onWindowAttached = { [weak coordinator = context.coordinator, weak editor] in
      guard let coordinator, let editor else { return }
      coordinator.requestFocus(editor)
    }
    scroll.documentView = editor
    context.coordinator.render(editor)
    return scroll
  }

  func updateNSView(_ scroll: NSScrollView, context: Context) {
    guard let editor = scroll.documentView as? NSTextView else { return }
    let coordinator = context.coordinator
    let appearanceChanged = coordinator.parent.colorScheme != colorScheme || coordinator.parent.textColor != textColor
    coordinator.parent = self
    if editor.string != text && !editor.hasMarkedText() {
      coordinator.replaceFromModel(editor)
    } else if appearanceChanged {
      coordinator.render(editor)
    }

    coordinator.requestFocus(editor)
  }

  final class Coordinator: NSObject, NSTextViewDelegate {
    var parent: MarkdownTextView
    var updating = false
    var lastFocusRequest: UUID?
    private let editorUndo = UndoManager()

    // A board window can host different note IDs over its lifetime. Never
    // register their edits on a shared window-level undo stack.
    func undoManager(for view: NSTextView) -> UndoManager? { editorUndo }

    func replaceFromModel(_ editor: NSTextView) {
      let selections = editor.selectedRanges
      updating = true
      editor.breakUndoCoalescing()
      editorUndo.removeAllActions()
      editorUndo.disableUndoRegistration()
      editor.string = parent.text
      let length = (parent.text as NSString).length
      editor.selectedRanges = selections.map {
        let range = $0.rangeValue
        let start = min(range.location, length)
        return NSValue(range: NSRange(location: start, length: min(range.length, length - start)))
      }
      editorUndo.enableUndoRegistration()
      updating = false
      render(editor)
    }

    func requestFocus(_ editor: NSTextView) {
      guard let request = parent.focusRequest else {
        lastFocusRequest = nil
        return
      }
      guard request != lastFocusRequest, editor.window != nil else { return }
      DispatchQueue.main.async { [weak editor, weak self] in
        guard let editor, let self, self.parent.focusRequest == request,
              self.lastFocusRequest != request, let window = editor.window else { return }
        // Only consume the request once AppKit can actually focus the editor.
        if window.makeFirstResponder(editor) { self.lastFocusRequest = request }
      }
    }

    init(_ parent: MarkdownTextView) {
      self.parent = parent
    }

    func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
      guard let editor = textView as? ListTextView, !editor.hasMarkedText(),
            editor.selectedRanges.count == 1 else { return false }
      let selection = editor.selectedRange()
      let edit: MarkdownList.Edit?
      switch selector {
      case #selector(NSResponder.insertNewline(_:)):
        edit = MarkdownList.newline(editor.string, selection: selection)
      case #selector(NSResponder.insertTab(_:)):
        edit = MarkdownList.indentation(editor.string, selection: selection, outdent: false)
      case #selector(NSResponder.insertBacktab(_:)):
        edit = MarkdownList.indentation(editor.string, selection: selection, outdent: true)
      default: return false
      }
      guard let edit else { return false }
      editor.apply(edit)
      return true
    }

    func textDidChange(_ notification: Notification) {
      guard !updating, let editor = notification.object as? NSTextView else { return }
      if parent.text != editor.string { parent.text = editor.string }
      render(editor)
    }

    func textViewDidChangeSelection(_ notification: Notification) {
      guard !updating, let editor = notification.object as? NSTextView else { return }
      render(editor)
    }

    func render(_ editor: NSTextView) {
      guard !updating, !editor.hasMarkedText(), let storage = editor.textStorage else { return }
      updating = true
      defer { updating = false }
      let color = parent.textColor ?? NSColor.labelColor
      editor.insertionPointColor = color
      let formatted = MarkdownPresentation.attributes(for: editor.string,
        selection: editor.selectedRanges.map(\.rangeValue), color: color, highContrast: parent.textColor != nil)
      // Attribute-only updates do not discard native undo/redo or selection.
      // Explicitly disable registration during them, not during text edits.
      let undo = editor.undoManager
      undo?.disableUndoRegistration()
      defer { undo?.enableUndoRegistration() }
      storage.beginEditing()
      formatted.enumerateAttributes(in: NSRange(location: 0, length: formatted.length)) { attributes, range, _ in
        storage.setAttributes(attributes, range: range)
      }
      storage.endEditing()
      editor.typingAttributes = MarkdownPresentation.baseAttributes(color: color)
    }
  }
}

final class ListTextView: NSTextView {
  var onWindowAttached: (() -> Void)?
  func configurePlainTextEditing() {
    isEditable = true
    isSelectable = true
    isRichText = false
    importsGraphics = false
    allowsUndo = true
    isAutomaticQuoteSubstitutionEnabled = false
    isAutomaticDashSubstitutionEnabled = false
    isAutomaticLinkDetectionEnabled = false
    isAutomaticTextReplacementEnabled = false
    smartInsertDeleteEnabled = false
  }

  /// Clipboard exports use the raw document, not its transient presentation attributes.
  override var writablePasteboardTypes: [NSPasteboard.PasteboardType] {
    selectedRanges.contains { $0.rangeValue.length > 0 } ? [.string] : []
  }

  override func writeSelection(to pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
    guard type == .string else { return false }
    let source = string as NSString
    let parts = selectedRanges.map(\.rangeValue).filter { $0.length > 0 }.map {
      source.substring(with: $0)
    }
    guard !parts.isEmpty else { return false }
    return pboard.setString(parts.joined(separator: "\n"), forType: .string)
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window != nil { onWindowAttached?() }
    let center = NotificationCenter.default
    for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
      center.removeObserver(self, name: name, object: nil)
      if window != nil {
        center.addObserver(self, selector: #selector(undoOrRedoDidChange(_:)), name: name, object: nil)
      }
    }
  }

  @objc private func undoOrRedoDidChange(_ notification: Notification) {
    guard let manager = notification.object as? UndoManager, manager === undoManager else { return }
    // AppKit can restore the native string without calling textDidChange on undo.
    // Reconcile the production binding after the operation, without replacing text.
    delegate?.textDidChange?(Notification(name: NSText.didChangeNotification, object: self))
  }

  /// Prefer literal Markdown when another application supplies both raw text and styled text.
  override func preferredPasteboardType(
    from availableTypes: [NSPasteboard.PasteboardType],
    restrictedToTypesFrom allowedTypes: [NSPasteboard.PasteboardType]?
  ) -> NSPasteboard.PasteboardType? {
    if availableTypes.contains(.string), allowedTypes?.contains(.string) != false {
      return .string
    }
    return super.preferredPasteboardType(from: availableTypes, restrictedToTypesFrom: allowedTypes)
  }

  func apply(_ edit: MarkdownList.Edit) {
    let original = string
    // Route every replacement through native text input for delegate, undo, and redo.
    breakUndoCoalescing()
    insertText(edit.text, replacementRange: edit.range)
    if string != original { setSelectedRange(NSRange(location: edit.cursor, length: 0)) }
    breakUndoCoalescing()
  }

  override func keyDown(with event: NSEvent) {
    let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
      .intersection([.control, .shift, .option, .command])
    if modifiers == .control, event.keyCode == 36, !hasMarkedText(), selectedRanges.count == 1,
       selectedRange().length == 0,
       let edit = MarkdownList.toggle(string, at: selectedRange().location,
         cursor: selectedRange().location, requireMarkerHit: false) {
      apply(edit)
    } else {
      super.keyDown(with: event)
    }
  }

  override func mouseDown(with event: NSEvent) {
    if event.clickCount == 1, !hasMarkedText(),
       event.modifierFlags.intersection([.command, .option, .shift, .control]).isEmpty,
       let layoutManager, let textContainer {
      let point = convert(event.locationInWindow, from: nil)
      let origin = textContainerOrigin
      let local = NSPoint(x: point.x - origin.x, y: point.y - origin.y)
      let glyph = layoutManager.glyphIndex(for: local, in: textContainer)
      if glyph < layoutManager.numberOfGlyphs,
         layoutManager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: textContainer).contains(local) {
        let character = layoutManager.characterIndexForGlyph(at: glyph)
        if let edit = MarkdownList.toggle(string, at: character,
             cursor: selectedRange().location, requireMarkerHit: true) {
          window?.makeFirstResponder(self)
          apply(edit)
          return
        }
      }
    }
    super.mouseDown(with: event)
  }
}
