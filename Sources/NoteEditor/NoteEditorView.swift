import SwiftUI

/// An editor operates on text, not on storage or note identity.
public struct NoteEditorView: View {
  @Binding private var text: String
  @FocusState private var focused: Bool
  private let focusRequest: UUID?

  public init(text: Binding<String>, focusRequest: UUID? = nil) {
    _text = text
    self.focusRequest = focusRequest
  }

  public var body: some View {
    TextEditor(text: $text)
      .font(.system(.body))
      .scrollContentBackground(.hidden)
      .padding(8)
      .accessibilityLabel("Note text")
      .focused($focused)
      .task(id: focusRequest) {
        if focusRequest != nil { focused = true }
      }
  }
}
