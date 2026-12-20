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
    .commands { NoteSearchCommands() }
  }
}

private struct WorkspaceView: View {
  @ObservedObject var session: NoteSession
  @State private var selection: NoteID?
  @State private var showingSearch = false
  @State private var searchFocusRequest: UUID?
  private let palette = NotePalette.system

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
        NavigationSplitView {
          NoteBoardView(notes: session.notes, selection: $selection) {
            selection = session.createNote()
          }
          .navigationSplitViewColumnWidth(min: 140, ideal: 200)
        } detail: {
          if let id = selection, session.notes.contains(where: { $0.id == id }) {
            NoteEditorView(text: Binding(
              get: { session.notes.first(where: { $0.id == id })?.text ?? "" },
              set: { session.updateText(id: id, text: $0) }
            ), focusRequest: searchFocusRequest)
            .id(id)
            .foregroundColor(palette.foreground)
            .background(palette.background)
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
    .focusedSceneValue(\.showNoteSearch, {
      guard session.isLoaded else { return }
      searchFocusRequest = nil
      showingSearch = true
    })
  }

  private func selectSearchResult(_ id: NoteID) {
    guard session.notes.contains(where: { $0.id == id }) else { return }
    selection = id
    showingSearch = false
    searchFocusRequest = UUID()
  }
}
