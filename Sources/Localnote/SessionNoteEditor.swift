import SwiftUI
import NoteCore
import NoteEditor
import NotePalette

/// Both board and floating windows use the same ID-based, store-backed editor.
/// Removing a note removes its editor instead of creating an empty document.
struct SessionNoteEditor: View {
  @ObservedObject var session: NoteSession
  let id: NoteID
  let focusRequest: UUID?

  var body: some View {
    if let note = session.notes.first(where: { $0.id == id }) {
      NoteEditorView(text: Binding(
        get: { session.notes.first(where: { $0.id == id })?.text ?? "" },
        set: { session.updateText(id: id, text: $0) }
      ), focusRequest: focusRequest, textColor: NotePalette.rainbowForeground(note.color))
    }
  }
}
