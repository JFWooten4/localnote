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
  @NSApplicationDelegateAdaptor(NoteCreationCommands.self) private var noteCommands

  init() {
    let folder = URL.applicationSupportDirectory.appendingPathComponent("Localnote", isDirectory: true)
    _session = StateObject(wrappedValue: NoteSession(
      store: JSONNoteStore(fileURL: folder.appendingPathComponent("notes.json"))
    ))
  }

  var body: some Scene {
    Window("Localnote", id: "board") {
      WorkspaceView(session: session, noteCommands: noteCommands)
        .frame(minWidth: 480, minHeight: 280)
        .background(NoteWindowAccess(manager: StandardNoteWindowManager()))
    }
    .defaultSize(width: 720, height: 440)
    .commands {
      NewNoteMenuCommands(commands: noteCommands)
      NoteSearchCommands()
    }

    Settings {
      NewNoteShortcutSettings(commands: noteCommands)
    }
  }
}

private struct WorkspaceView: View {
  @ObservedObject var session: NoteSession
  @ObservedObject var noteCommands: NoteCreationCommands
  @Environment(\.openWindow) private var openWindow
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
    .onAppear {
      let open = openWindow
      noteCommands.openBoard = { open(id: "board") }
      processNewNoteRequests()
    }
    .onChange(of: noteCommands.revision) { _ in processNewNoteRequests() }
    .focusedSceneValue(\.showNoteSearch, {
      guard session.isLoaded else { return }
      searchFocusRequest = nil
      showingSearch = true
    })
  }

  private func processNewNoteRequests() {
    let count = noteCommands.drain()
    guard session.isLoaded else { return }
    for _ in 0..<count { createNote() }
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
