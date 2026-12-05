import Foundation
import SwiftUI
import NoteCore
import NotePersistence
import NoteEditor
import NotePalette
import NoteWindows
import NoteBoard

@main
@MainActor
struct LocalnoteApp: App {
  @StateObject private var session: NoteSession

  init() {
    let folder = URL.applicationSupportDirectory.appendingPathComponent("Localnote", isDirectory: true)
    _session = StateObject(wrappedValue: NoteSession(
      store: JSONNoteStore(fileURL: folder.appendingPathComponent("notes.json"))
    ))
  }

  var body: some Scene {
    WindowGroup("Localnote") {
      WorkspaceView(session: session)
        .frame(minWidth: 480, minHeight: 280)
        .background(NoteWindowAccess(manager: StandardNoteWindowManager()))
    }
    .defaultSize(width: 720, height: 440)
  }
}

private struct WorkspaceView: View {
  @ObservedObject var session: NoteSession
  @State private var selection: NoteID?
  @FocusState private var editorFocused: Bool
  @State private var focusNewNote: NoteID?

  var body: some View {
    VStack(spacing: 0) {
      if let problem = session.problem {
        HStack {
          Text(problem).font(.callout)
          Spacer()
          Button("Retry") { session.retry() }
        }
        .padding(10)
      }
      if session.isLoaded {
        HStack(spacing: 0) {
          NoteBoardView(notes: session.notes, selection: $selection, colors: { note in
            let paper = NotePalette.rainbow(for: note.id)
            return (paper.background, paper.foreground)
          }) {
            if let id = session.createNote() {
              focusNewNote = id
              selection = id
            }
          }
          .frame(width: 168)
          Divider()
          if let id = selection, session.notes.contains(where: { $0.id == id }) {
            let paper = NotePalette.rainbow(for: id)
            NoteEditorView(text: Binding(
              get: { session.notes.first(where: { $0.id == id })?.text ?? "" },
              set: { session.updateText(id: id, text: $0) }
            ), focus: $editorFocused)
            .id(id)
            .foregroundColor(paper.foreground)
            .tint(paper.foreground)
            .environment(\.colorScheme, .light)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(paper.background)
            .task {
              if focusNewNote == id {
                editorFocused = true
                focusNewNote = nil
              }
            }
          } else {
            Text("Select or create a note")
              .foregroundStyle(.secondary)
              .frame(maxWidth: .infinity, maxHeight: .infinity)
          }
        }
      } else {
        Text("Local notes are unavailable.")
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
  }
}
