import Foundation
import SwiftUI
import NoteCore

/// Search is mounted only on explicit invocation; all state is window-local.
struct NoteSearchPanel: View {
  let notes: [Note]
  let choose: (NoteID) -> Void
  let dismiss: () -> Void
  @State private var query = ""
  @FocusState private var inputFocused: Bool

  init(notes: [Note], choose: @escaping (NoteID) -> Void, dismiss: @escaping () -> Void) {
    self.notes = notes
    self.choose = choose
    self.dismiss = dismiss
  }

  var body: some View {
    let results = NoteSearch.results(in: notes, query: query)
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        Image(systemName: "magnifyingglass")
          .foregroundStyle(.secondary)
          .accessibilityHidden(true)
        TextField("Find in notes", text: $query)
          .focused($inputFocused)
          .onSubmit { if let first = results.first { choose(first.id) } }
        Button("Done", action: dismiss)
          .keyboardShortcut(.cancelAction)
      }
      if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        if results.isEmpty {
          Text("No matches").foregroundStyle(.secondary).font(.caption)
        } else {
          ScrollView {
            LazyVStack(alignment: .leading, spacing: 4) {
              ForEach(results) { result in
                Button { choose(result.id) } label: {
                  HStack(alignment: .firstTextBaseline) {
                    highlightedPreview(result)
                      .lineLimit(3)
                      .frame(maxWidth: .infinity, alignment: .leading)
                    Text(result.matchCount == 1 ? "1 match" : "\(result.matchCount) matches")
                      .font(.caption)
                      .foregroundStyle(.secondary)
                  }
                  .padding(4)
                  .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
              }
            }
          }
          .frame(maxHeight: 144)
        }
      }
    }
    .padding(8)
    .background(.regularMaterial)
    .onExitCommand(perform: dismiss)
    .task { inputFocused = true }
  }

  private func highlightedPreview(_ result: NoteSearchResult) -> Text {
    var preview = AttributedString()
    for segment in result.segments {
      var part = AttributedString(segment.text.replacingOccurrences(of: "\n", with: " "))
      if segment.isMatch {
        part.backgroundColor = Color.yellow
        part.foregroundColor = Color.black
      }
      preview += part
    }
    return Text(preview)
  }
}

private struct ShowNoteSearchKey: FocusedValueKey {
  typealias Value = () -> Void
}

extension FocusedValues {
  var showNoteSearch: (() -> Void)? {
    get { self[ShowNoteSearchKey.self] }
    set { self[ShowNoteSearchKey.self] = newValue }
  }
}

struct NoteSearchCommands: Commands {
  @FocusedValue(\.showNoteSearch) private var showSearch

  var body: some Commands {
    CommandMenu("Note") {
      Button("Find in Notes") { showSearch?() }
        .keyboardShortcut("f", modifiers: .command)
        .disabled(showSearch == nil)
    }
  }
}
