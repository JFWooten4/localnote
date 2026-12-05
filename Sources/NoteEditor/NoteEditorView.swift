import SwiftUI

/// An editor operates on text, not on storage or note identity.
public struct NoteEditorView: View {
  @Binding private var text: String

  @FocusState private var localFocus: Bool
  private let editorFocus: FocusState<Bool>.Binding?

  public init(text: Binding<String>, focus: FocusState<Bool>.Binding? = nil) {
    _text = text
    editorFocus = focus
  }

  public var body: some View {
    TextEditor(text: $text)
      .font(.system(.body))
      .scrollContentBackground(.hidden)
      .padding(6)
      .focused(editorFocus ?? $localFocus)
      .accessibilityLabel("Note text")
  }
}
