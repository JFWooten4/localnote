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
        Text(preview(of: note))
          .lineLimit(2)
          .tag(note.id)
      }
      Button(action: createNote) {
        Label("New Note", systemImage: "plus")
      }
      .padding(8)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private func preview(of note: Note) -> String {
    let preview = note.text.trimmingCharacters(in: .whitespacesAndNewlines)
    return preview.isEmpty ? "Empty note" : String(preview.prefix(120))
  }
}
