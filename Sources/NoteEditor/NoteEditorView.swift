import SwiftUI

/// An editor operates on text, not on storage or note identity.
public struct NoteEditorView: View {
  @Binding private var text: String

  public init(text: Binding<String>) {
    _text = text
  }

  public var body: some View {
    TextEditor(text: $text)
      .font(.system(.body))
      .scrollContentBackground(.hidden)
      .padding(8)
      .accessibilityLabel("Note text")
  }
}
