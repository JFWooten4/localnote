import SwiftUI
import NoteCore

/// Board consumes an ordered collection and emits selection/creation intent.
/// The host retains ownership of the notes and their persistence.
public struct NoteBoardView: View {
  private let notes: [Note]
  @Binding private var selection: NoteID?
  private let createNote: () -> Void

  public init(notes: [Note], selection: Binding<NoteID?>, createNote: @escaping () -> Void) {
    self.notes = notes
    _selection = selection
    self.createNote = createNote
  }

  public var body: some View {
    VStack(spacing: 0) {
      List(notes, selection: $selection) { note in
        NotePreviewRow(note: note)
          .equatable()
          .tag(note.id)
      }
      Button(action: createNote) {
        Label("New Note", systemImage: "plus")
      }
      .padding(8)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

}

private struct NotePreviewRow: View, Equatable {
  let note: Note

  var body: some View {
    Text(preview)
      .lineLimit(2)
  }

  private var preview: String {
    let text = note.text.drop(while: { $0.isWhitespace })
    let prefix = text.prefix(120)
    // Do not trim or allocate the entire note just to render a short preview.
    let value = prefix.endIndex == text.endIndex
      ? String(prefix).trimmingCharacters(in: .whitespacesAndNewlines)
      : String(prefix)
    return value.isEmpty ? "Empty note" : value
  }
}
