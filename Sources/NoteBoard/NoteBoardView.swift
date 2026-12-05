import SwiftUI
import AppKit
import NoteCore

/// Board consumes an ordered collection and emits selection/creation intent.
/// The host retains ownership of the notes and their persistence.
public struct NoteBoardView: View {
  private let notes: [Note]
  @Binding private var selection: NoteID?
  private let createNote: () -> Void
  private let colors: (Note) -> (background: Color, foreground: Color)

  public init(
    notes: [Note],
    selection: Binding<NoteID?>,
    colors: @escaping (Note) -> (background: Color, foreground: Color) = { _ in
      (Color(nsColor: .textBackgroundColor), Color(nsColor: .labelColor))
    },
    createNote: @escaping () -> Void
  ) {
    self.notes = notes
    _selection = selection
    self.colors = colors
    self.createNote = createNote
  }

  public var body: some View {
    VStack(spacing: 0) {
      List(notes, selection: $selection) { note in
        let paper = colors(note)
        Text(preview(of: note))
          .font(.system(.body))
          .lineLimit(2)
          .foregroundColor(paper.foreground)
          .padding(8)
          .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
          .background(paper.background, in: RoundedRectangle(cornerRadius: 4))
          .overlay {
            RoundedRectangle(cornerRadius: 4)
              .strokeBorder(paper.foreground.opacity(selection == note.id ? 0.9 : 0), lineWidth: 2)
          }
          .shadow(color: .black.opacity(0.12), radius: 1, x: 0, y: 1)
          .contentShape(Rectangle())
          .tag(note.id)
          .listRowInsets(EdgeInsets(top: 3, leading: 5, bottom: 3, trailing: 5))
          .listRowSeparator(.hidden)
      }
      .listStyle(.plain)
      .accessibilityLabel("Notes")
      Button(action: createNote) {
        Label("New Note", systemImage: "plus")
      }
      .buttonStyle(.borderless)
      .padding(8)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private func preview(of note: Note) -> String {
    let preview = note.text.trimmingCharacters(in: .whitespacesAndNewlines)
    return preview.isEmpty ? "Empty note" : String(preview.prefix(120))
  }
}
