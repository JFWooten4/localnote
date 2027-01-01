import AppKit
import SwiftUI
import NoteCore

/// The host owns persistence and supplies the existing editor for the selected
/// note. The board renders its ordered snapshot without arranging other notes.
public struct NoteBoardView<Editor: View, ContextActions: View>: View {
  private let notes: [Note]
  @Binding private var selection: NoteID?
  private let revealRequest: UUID?
  private let createNote: () -> Void
  private let selectNote: (NoteID) -> Void
  private let raiseNote: (NoteID) -> Void
  private let updateGeometry: (NoteID, NoteGeometry) -> Void
  private let background: (Note) -> Color
  private let foreground: (Note) -> Color
  private let contextActions: (Note) -> ContextActions
  private let editor: (Note) -> Editor

  public init(
    notes: [Note],
    selection: Binding<NoteID?>,
    revealRequest: UUID?,
    createNote: @escaping () -> Void,
    selectNote: @escaping (NoteID) -> Void,
    raiseNote: @escaping (NoteID) -> Void,
    updateGeometry: @escaping (NoteID, NoteGeometry) -> Void,
    background: @escaping (Note) -> Color,
    foreground: @escaping (Note) -> Color,
    @ViewBuilder contextActions: @escaping (Note) -> ContextActions,
    @ViewBuilder editor: @escaping (Note) -> Editor
  ) {
    self.notes = notes
    _selection = selection
    self.revealRequest = revealRequest
    self.createNote = createNote
    self.selectNote = selectNote
    self.raiseNote = raiseNote
    self.updateGeometry = updateGeometry
    self.background = background
    self.foreground = foreground
    self.contextActions = contextActions
    self.editor = editor
  }

  public var body: some View {
    VStack(spacing: 0) {
      HStack {
        Spacer()
        Button(action: createNote) {
          Image(systemName: "plus")
            .font(.system(size: 19, weight: .medium))
            .frame(width: 30, height: 28)
        }
        .buttonStyle(.bordered)
        .accessibilityLabel("New note")
        .help("Create a note")
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 4)
      GeometryReader { viewport in
        ScrollViewReader { reader in
          ScrollView([.horizontal, .vertical]) {
            ZStack(alignment: .topLeading) {
              ForEach(Array(notes.enumerated()), id: \.element.id) { index, note in
                BoardCard(
                  note: note,
                  selected: selection == note.id,
                  activate: { selectNote(note.id) },
                  raise: { raiseNote(note.id) },
                  updateGeometry: { updateGeometry(note.id, $0) },
                  background: background(note),
                  foreground: foreground(note),
                  contextActions: { contextActions(note) },
                  editor: { editor(note) }
                )
                .zIndex(Double(index))
              }
            }
            .frame(
              width: max(viewport.size.width, extent.width),
              height: max(viewport.size.height, extent.height),
              alignment: .topLeading
            )
            .coordinateSpace(name: "noteBoard")
          }
          .onChange(of: revealRequest) { _ in
            if let selection { reader.scrollTo(selection, anchor: .center) }
          }
        }
      }
    }
    .background(Color(nsColor: .windowBackgroundColor))
  }

  private var extent: CGSize {
    var width: Double = 0
    var height: Double = 0
    for note in notes {
      let frame = BoardGeometry.visible(note.geometry)
      width = max(width, frame.x + frame.width + 64)
      height = max(height, frame.y + frame.height + 64)
    }
    return CGSize(width: CGFloat(width), height: CGFloat(height))
  }
}

private struct BoardCard<Editor: View, ContextActions: View>: View {
  let note: Note
  let selected: Bool
  let activate: () -> Void
  let raise: () -> Void
  let updateGeometry: (NoteGeometry) -> Void
  let background: Color
  let foreground: Color
  @ViewBuilder let contextActions: () -> ContextActions
  @ViewBuilder let editor: () -> Editor
  @GestureState private var moveTranslation: CGSize = .zero
  @GestureState private var resizeTranslation: CGSize = .zero
  private enum Handle: Hashable { case move, resize }
  @FocusState private var focusedHandle: Handle?

  private var geometry: NoteGeometry {
    let moved = BoardGeometry.move(note.geometry, dx: Double(moveTranslation.width), dy: Double(moveTranslation.height))
    return BoardGeometry.resize(moved, dx: Double(resizeTranslation.width), dy: Double(resizeTranslation.height))
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 0) {
        HStack {
          Spacer()
          Capsule()
            .fill(foreground)
            .frame(width: 22, height: 2)
          Spacer()
        }
        .frame(height: 18)
        .contentShape(Rectangle())
        .gesture(moveGesture)
        .onTapGesture(perform: activate)
        .help("Drag or use arrow keys to move")
        .focusable()
        .focused($focusedHandle, equals: .move)
        .overlay { handleFocusRing(.move) }
        .onMoveCommand { direction in adjust(direction, action: move) }
        .accessibilityLabel("Move note")
        .accessibilityHint("Use arrow keys to move the note")
        .accessibilityAction { activate() }
        .accessibilityAction(named: Text("Move left")) { move(dx: -16, dy: 0) }
        .accessibilityAction(named: Text("Move right")) { move(dx: 16, dy: 0) }
        .accessibilityAction(named: Text("Move up")) { move(dx: 0, dy: -16) }
        .accessibilityAction(named: Text("Move down")) { move(dx: 0, dy: 16) }
        Menu {
          contextActions()
        } label: {
          Image(systemName: "ellipsis")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(foreground)
            .frame(width: 24, height: 18)
            .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Note actions")
        .help("Note actions")
      }
      .padding(.horizontal, 4)
      .contextMenu { contextActions() }
      Group {
        if selected {
          editor()
        } else {
          Button(action: activate) {
            Text(note.text.isEmpty ? "Empty note" : note.text)
              .font(.system(size: NSFont.systemFontSize))
              .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
              .padding(12)
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityHint("Edit this note")
          .contextMenu { contextActions() }
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .clipped()
      HStack {
        Spacer()
        Image(systemName: "arrow.up.left.and.arrow.down.right")
          .font(.system(size: 10, weight: .medium))
          .frame(width: 24, height: 16)
          .contentShape(Rectangle())
          .gesture(resizeGesture)
          .help("Drag or use arrow keys to resize")
          .focusable()
          .focused($focusedHandle, equals: .resize)
          .overlay { handleFocusRing(.resize) }
          .onMoveCommand { direction in adjust(direction, action: resize) }
          .accessibilityLabel("Resize note")
          .accessibilityHint("Use arrow keys to resize the note")
          .accessibilityAction(named: Text("Grow wider")) { resize(dx: 16, dy: 0) }
          .accessibilityAction(named: Text("Shrink width")) { resize(dx: -16, dy: 0) }
          .accessibilityAction(named: Text("Grow taller")) { resize(dx: 0, dy: 16) }
          .accessibilityAction(named: Text("Shrink height")) { resize(dx: 0, dy: -16) }
      }
    }
    .frame(width: CGFloat(geometry.width), height: CGFloat(geometry.height))
    .background(background)
    .foregroundStyle(foreground)
    .clipShape(RoundedRectangle(cornerRadius: 5))
    .overlay {
      RoundedRectangle(cornerRadius: 5)
        .strokeBorder(foreground.opacity(selected || focusedHandle != nil ? 0.70 : 0.12),
          lineWidth: selected || focusedHandle != nil ? 1.5 : 0.5)
        .allowsHitTesting(false)
    }
    .shadow(color: .black.opacity(selected ? 0.19 : 0.12), radius: selected ? 5 : 3, y: 2)
    .id(note.id)
    .padding(.leading, CGFloat(geometry.x))
    .padding(.top, CGFloat(geometry.y))
  }

  private var moveGesture: some Gesture {
    DragGesture(coordinateSpace: .named("noteBoard"))
      .updating($moveTranslation) { value, state, _ in state = value.translation }
      .onChanged { _ in raise() }
      .onEnded { value in move(dx: Double(value.translation.width), dy: Double(value.translation.height)) }
  }

  private var resizeGesture: some Gesture {
    DragGesture(coordinateSpace: .named("noteBoard"))
      .updating($resizeTranslation) { value, state, _ in state = value.translation }
      .onChanged { _ in raise() }
      .onEnded { value in resize(dx: Double(value.translation.width), dy: Double(value.translation.height)) }
  }

  private func handleFocusRing(_ handle: Handle) -> some View {
    RoundedRectangle(cornerRadius: 3)
      .strokeBorder(foreground, lineWidth: focusedHandle == handle ? 1 : 0)
      .allowsHitTesting(false)
  }

  private func adjust(_ direction: MoveCommandDirection, action: (Double, Double) -> Void) {
    switch direction {
    case .left: action(-16, 0)
    case .right: action(16, 0)
    case .up: action(0, -16)
    case .down: action(0, 16)
    @unknown default: break
    }
  }

  private func move(dx: Double, dy: Double) {
    raise()
    updateGeometry(BoardGeometry.move(note.geometry, dx: dx, dy: dy))
  }

  private func resize(dx: Double, dy: Double) {
    raise()
    updateGeometry(BoardGeometry.resize(note.geometry, dx: dx, dy: dy))
  }
}
