import Foundation
import SwiftUI
import NoteCore
import NotePersistence
import NoteEditor
import NotePalette
import NoteWindows
import NoteBoard

@MainActor
struct LocalnoteApp: App {
  @StateObject private var session: NoteSession
  @StateObject private var floatingNotes: FloatingNotePresenter

  init() {
    let folder = URL.applicationSupportDirectory.appendingPathComponent("Localnote", isDirectory: true)
    let session = NoteSession(
      store: JSONNoteStore(fileURL: folder.appendingPathComponent("notes.json"))
    )
    _session = StateObject(wrappedValue: session)
    _floatingNotes = StateObject(wrappedValue: FloatingNotePresenter(session: session))
  }

  var body: some Scene {
    WindowGroup("Localnote") {
      WorkspaceView(session: session, floatingNotes: floatingNotes)
        .frame(minWidth: 480, minHeight: 280)
        .background(NoteWindowAccess(manager: StandardNoteWindowManager()))
    }
    .defaultSize(width: 720, height: 440)
    .commands {
      NoteSearchCommands()
      FloatingNoteCommands(session: session, presenter: floatingNotes)
    }
  }
}

private struct WorkspaceView: View {
  @ObservedObject var session: NoteSession
  let floatingNotes: FloatingNotePresenter
  @State private var selection: NoteID?
  @State private var showingSearch = false
  @State private var searchFocusRequest: UUID?
  @State private var revealRequest: UUID?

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
        if showingSearch {
          NoteSearchPanel(notes: session.notes, choose: selectSearchResult) {
            showingSearch = false
          }
          Divider()
        }
        if session.recentlyDeleted != nil {
          HStack {
            Text("Latest note deleted").foregroundStyle(.secondary)
            Spacer()
            Button("Undo Delete") {
              if let id = session.restoreNote() {
                selection = id
                searchFocusRequest = UUID()
                revealRequest = UUID()
              }
            }
            .help("Restore the last deleted note. Deleting another note replaces this recovery.")
          }
          .padding(8)
        }
        NoteBoardView(
          notes: session.notes,
          selection: $selection,
          revealRequest: revealRequest,
          createNote: createNote,
          selectNote: activateNote,
          raiseNote: { session.moveToFront(id: $0) },
          updateGeometry: { id, geometry in
            session.updateNote(id: id) { $0.geometry = geometry }
          },
          background: { NotePalette.rainbow($0.color).background },
          foreground: { NotePalette.rainbow($0.color).foreground },
          contextActions: { note in
            NoteColorMenu(color: note.color) { color in
              session.updateNote(id: note.id) { $0.color = color }
            }
            Divider()
            FloatingNoteActions(note: note, presenter: floatingNotes)
            Divider()
            Button(session.recentlyDeleted == nil ? "Delete Note" : "Delete Note (Replace Recovery)", role: .destructive) {
              if session.deleteNote(id: note.id), selection == note.id { selection = nil }
            }
          }
        ) { note in
          NoteEditorView(text: Binding(
            get: { session.notes.first(where: { $0.id == note.id })?.text ?? "" },
            set: { session.updateText(id: note.id, text: $0) }
          ), focusRequest: searchFocusRequest, textColor: NotePalette.rainbowForeground(note.color))
          .id(note.id)
        }
      } else {
        Text("Local notes are unavailable.")
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
    .onChange(of: session.notes.map(\.id)) { ids in
      if let selected = selection, !ids.contains(selected) { selection = nil }
    }
    .focusedSceneValue(\.showNoteSearch, {
      guard session.isLoaded else { return }
      searchFocusRequest = nil
      showingSearch = true
    })
  }

  private func createNote() {
    let geometry = BoardGeometry.startingPosition(in: session.notes)
    guard let id = session.createNote(geometry: geometry) else { return }
    showingSearch = false
    activateNote(id)
    revealRequest = UUID()
  }

  private func activateNote(_ id: NoteID) {
    guard session.notes.contains(where: { $0.id == id }) else { return }
    session.moveToFront(id: id)
    selection = id
    searchFocusRequest = UUID()
  }

  private func selectSearchResult(_ id: NoteID) {
    guard session.notes.contains(where: { $0.id == id }) else { return }
    showingSearch = false
    activateNote(id)
    revealRequest = UUID()
  }
}
