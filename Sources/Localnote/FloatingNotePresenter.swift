import AppKit
import Combine
import SwiftUI
import NoteCore
import NoteEditor
import NotePalette
import NoteWindows

/// Retained by LocalnoteApp, rather than by one board window. Floating notes keep
/// sharing the same store-backed session even if the board is closed.
@MainActor
final class FloatingNotePresenter: ObservableObject {
  private let session: NoteSession
  private let windows: FloatingNoteWindows
  private let focus = FloatingNoteFocus()
  private var observation: AnyCancellable?

  init(session: NoteSession, windows: FloatingNoteWindows? = nil) {
    self.session = session
    self.windows = windows ?? FloatingNoteWindows()
    // @Published emits before its mutation; defer the reconciliation until the
    // new snapshot is installed, and avoid publishing while SwiftUI renders.
    observation = session.$notes.sink { [weak self] _ in
      DispatchQueue.main.async { self?.synchronize() }
    }
  }

  func show(_ id: NoteID) {
    guard session.notes.contains(where: { $0.id == id }) else { return }
    session.updateNote(id: id) { note in
      var state = note.floatingWindow ?? FloatingNoteWindows.newState()
      state.isVisible = true
      note.floatingWindow = state
    }
    synchronize()
    windows.focus(id)
    focus.requests[id] = UUID()
  }

  func hide(_ id: NoteID) {
    session.updateNote(id: id) { $0.floatingWindow?.isVisible = false }
    synchronize()
  }

  func toggleAlwaysOnTop(_ id: NoteID) {
    session.updateNote(id: id) { note in
      guard var state = note.floatingWindow else { return }
      state.isAlwaysOnTop.toggle()
      note.floatingWindow = state
    }
    synchronize()
  }

  func restoreHidden() {
    for note in session.notes where note.floatingWindow?.isVisible == false {
      session.updateNote(id: note.id) { $0.floatingWindow?.isVisible = true }
    }
    synchronize()
  }

  func hideAll() {
    for note in session.notes where note.floatingWindow?.isVisible == true {
      session.updateNote(id: note.id) { $0.floatingWindow?.isVisible = false }
    }
    synchronize()
  }

  private func synchronize() {
    guard session.isLoaded else { return }
    let states = Dictionary(uniqueKeysWithValues: session.notes.compactMap { note in
      note.floatingWindow.map { (note.id, $0) }
    })
    let liveRequests = focus.requests.filter { states[$0.key] != nil }
    if liveRequests != focus.requests { focus.requests = liveRequests }
    windows.synchronize(states, makeContent: { [weak self] id in
      guard let self else { return NSView() }
      return NSHostingView(rootView: FloatingNoteEditor(
        session: session, id: id, focus: focus,
        toggleAlwaysOnTop: { [weak self] in self?.toggleAlwaysOnTop(id) }
      ))
    }, backgroundColor: { [session = session] id in
      session.notes.first(where: { $0.id == id }).map { NotePalette.rainbowBackground($0.color) }
    }, onChange: { [weak session = session] id, state in
      session?.updateNote(id: id) { $0.floatingWindow = state }
    })
  }
}

@MainActor
private final class FloatingNoteFocus: ObservableObject {
  @Published var requests: [NoteID: UUID] = [:]
}

private struct FloatingNoteEditor: View {
  @ObservedObject var session: NoteSession
  let id: NoteID
  @ObservedObject var focus: FloatingNoteFocus
  var toggleAlwaysOnTop: () -> Void

  var body: some View {
    if let note = session.notes.first(where: { $0.id == id }) {
      let palette = NotePalette.rainbow(note.color)
      VStack(spacing: 0) {
        HStack {
          Spacer()
          Button(action: toggleAlwaysOnTop) {
            Image(systemName: note.floatingWindow?.isAlwaysOnTop == true ? "pin.fill" : "pin")
              .font(.system(size: 11, weight: .medium))
              .frame(width: 24, height: 18)
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityLabel(note.floatingWindow?.isAlwaysOnTop == true ? "Turn off always on top" : "Always on top")
          .help(note.floatingWindow?.isAlwaysOnTop == true ? "Turn off always on top" : "Always on top")
        }
        .padding(.horizontal, 4)
        .contextMenu {
          NoteColorMenu(color: note.color) { color in
            session.updateNote(id: id) { $0.color = color }
          }
        }
        if let problem = session.problem {
          HStack {
            Text(problem).font(.caption)
            Button("Retry") { session.retry() }
          }
          .padding(6)
        }
        SessionNoteEditor(session: session, id: id, focusRequest: focus.requests[id])
      }
      .foregroundColor(palette.foreground)
      .background(palette.background)
    }
  }
}

/// Restore controls remain available from the menu bar when the main board is
/// closed. Menu labels are derived from the actual note text, never stored.
struct FloatingNoteCommands: Commands {
  @ObservedObject var session: NoteSession
  let presenter: FloatingNotePresenter

  var body: some Commands {
    CommandMenu("Floating Notes") {
      Button("Restore Hidden Notes") { presenter.restoreHidden() }
        .disabled(!session.notes.contains { $0.floatingWindow?.isVisible == false })
      Button("Hide All Floating Notes") { presenter.hideAll() }
        .disabled(!session.notes.contains { $0.floatingWindow?.isVisible == true })
      Divider()
      ForEach(Array(session.notes.enumerated()), id: \.element.id) { index, note in
        Button(menuTitle(note, index: index)) { presenter.show(note.id) }
      }
    }
  }

  private func menuTitle(_ note: Note, index: Int) -> String {
    let excerpt = note.text.split(whereSeparator: \.isNewline).first.map { String($0.prefix(40)) }
      ?? "Empty note"
    let action = note.floatingWindow?.isVisible == true ? "Focus" : "Show"
    return "\(action) \(index + 1): \(excerpt)"
  }
}

/// Shared board context actions preserve the existing color menu and leave
/// ordinary native editor selection and clipboard menus intact.
struct FloatingNoteActions: View {
  let note: Note
  let presenter: FloatingNotePresenter

  var body: some View {
    Button(note.floatingWindow?.isVisible == true ? "Focus Floating Note" : "Open Floating Note") {
      presenter.show(note.id)
    }
    if note.floatingWindow?.isVisible == true {
      Button("Hide Floating Note") { presenter.hide(note.id) }
    }
    if let state = note.floatingWindow {
      Button {
        presenter.toggleAlwaysOnTop(note.id)
      } label: {
        if state.isAlwaysOnTop {
          Label("Always on Top", systemImage: "checkmark")
        } else {
          Text("Always on Top")
        }
      }
    }
  }
}
