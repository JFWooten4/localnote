import AppKit
import Combine
import NoteCore

/// Native windows are presentation objects; the session is their only model
/// owner. A close request hides a note, never mutates the note collection.
@MainActor
public final class FloatingNoteWindows: NSObject, ObservableObject, NSWindowDelegate {
  private struct Entry {
    var window: NSWindow
    var state: NoteFloatingWindow
  }

  private var entries: [NoteID: Entry] = [:]
  private var changing = false
  private var onChange: ((NoteID, NoteFloatingWindow) -> Void)?

  public override init() {
    super.init()
    NotificationCenter.default.addObserver(
      self, selector: #selector(displaysChanged(_:)),
      name: NSApplication.didChangeScreenParametersNotification, object: nil
    )
  }

  deinit {
    NotificationCenter.default.removeObserver(self)
  }

  public static func newState() -> NoteFloatingWindow {
    let frame = availableScreens().first.map { FloatingNoteGeometry.centered(in: $0) }
      ?? NoteGeometry(x: 0, y: 0, width: 300, height: 250)
    return NoteFloatingWindow(geometry: frame, isVisible: true)
  }

  /// Reconcile persisted state without replacing live text views on every model
  /// edit. Only notes that have been floated need an independent native window.
  public func synchronize(
    _ states: [NoteID: NoteFloatingWindow],
    makeContent: (NoteID) -> NSView,
    backgroundColor: (NoteID) -> NSColor? = { _ in nil },
    onChange: @escaping (NoteID, NoteFloatingWindow) -> Void
  ) {
    self.onChange = onChange
    guard !changing else { return }
    changing = true
    var recovered: [(NoteID, NoteFloatingWindow)] = []
    for id in Array(entries.keys) where states[id] == nil {
      guard let entry = entries.removeValue(forKey: id) else { continue }
      entry.window.delegate = nil
      entry.window.close()
    }

    for (id, stored) in states {
      if var entry = entries[id] {
        if let color = backgroundColor(id), entry.window.backgroundColor != color {
          entry.window.backgroundColor = color
        }
        // Compare model changes, not editor text updates or transient OS sizes.
        if stored.geometry != entry.state.geometry {
          entry.state.geometry = FloatingNoteGeometry.recover(stored.geometry, screens: Self.availableScreens())
          entry.window.setFrame(Self.rect(entry.state.geometry), display: true)
          if entry.state.geometry != stored.geometry {
            var repaired = stored
            repaired.geometry = entry.state.geometry
            recovered.append((id, repaired))
          }
        }
        if stored.isAlwaysOnTop != entry.state.isAlwaysOnTop {
          entry.window.level = stored.isAlwaysOnTop ? .floating : .normal
        }
        if stored.isVisible != entry.state.isVisible {
          if stored.isVisible { entry.window.orderFront(nil) } else { entry.window.orderOut(nil) }
        }
        entry.state.isVisible = stored.isVisible
        entry.state.isAlwaysOnTop = stored.isAlwaysOnTop
        entries[id] = entry
      } else if stored.isVisible {
        var restored = stored
        restored.geometry = FloatingNoteGeometry.recover(stored.geometry, screens: Self.availableScreens())
        let window = makeWindow(content: makeContent(id), state: restored)
        if let color = backgroundColor(id) { window.backgroundColor = color }
        entries[id] = Entry(window: window, state: restored)
        window.orderFront(nil)
        if restored.geometry != stored.geometry { recovered.append((id, restored)) }
      }
    }
    changing = false
    recovered.forEach { onChange($0.0, $0.1) }
  }

  /// The board may explicitly focus an existing window without creating a
  /// duplicate or changing its persisted stacking level.
  public func focus(_ id: NoteID) {
    guard let entry = entries[id], entry.state.isVisible else { return }
    entry.window.makeKeyAndOrderFront(nil)
  }

  public func windowShouldClose(_ sender: NSWindow) -> Bool {
    guard let id = id(for: sender), var entry = entries[id] else { return true }
    changing = true
    entry.state.geometry = Self.frame(sender.frame)
    entry.state.isVisible = false
    entries[id] = entry
    sender.orderOut(nil)
    changing = false
    onChange?(id, entry.state)
    return false
  }

  public func windowDidMove(_ notification: Notification) { recordFrame(notification) }
  public func windowDidEndLiveResize(_ notification: Notification) { recordFrame(notification) }
  public func windowDidResize(_ notification: Notification) {
    guard let window = notification.object as? NSWindow, !window.inLiveResize else { return }
    recordFrame(notification)
  }

  // Internal access for integration tests, not another model or public API.
  package func window(for id: NoteID) -> NSWindow? { entries[id]?.window }

  private func makeWindow(content: NSView, state: NoteFloatingWindow) -> NSWindow {
    let window = NSWindow(contentRect: .zero,
                          styleMask: [.titled, .closable, .resizable],
                          backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.isRestorable = false
    window.title = "Floating note"
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.isMovable = true
    window.isMovableByWindowBackground = false
    window.level = state.isAlwaysOnTop ? .floating : .normal
    window.minSize = NSSize(width: FloatingNoteGeometry.minimumWidth,
                            height: FloatingNoteGeometry.minimumHeight)
    window.contentView = content
    window.setFrame(Self.rect(state.geometry), display: false)
    window.delegate = self
    return window
  }

  private func id(for window: NSWindow) -> NoteID? {
    entries.first { $0.value.window === window }?.key
  }

  private func recordFrame(_ notification: Notification) {
    guard !changing, let window = notification.object as? NSWindow,
          let id = id(for: window), var entry = entries[id], entry.state.isVisible else { return }
    let frame = Self.frame(window.frame)
    guard frame.isValid, frame != entry.state.geometry else { return }
    entry.state.geometry = frame
    entries[id] = entry
    onChange?(id, entry.state)
  }

  @objc private func displaysChanged(_ notification: Notification) {
    guard !changing else { return }
    changing = true
    let screens = Self.availableScreens()
    var updates: [(NoteID, NoteFloatingWindow)] = []
    for id in Array(entries.keys) {
      guard var entry = entries[id] else { continue }
      let repaired = FloatingNoteGeometry.recover(entry.state.geometry, screens: screens)
      guard repaired != entry.state.geometry else { continue }
      entry.state.geometry = repaired
      entry.window.setFrame(Self.rect(repaired), display: entry.state.isVisible)
      entries[id] = entry
      updates.append((id, entry.state))
    }
    changing = false
    updates.forEach { onChange?($0.0, $0.1) }
  }

  private static func availableScreens() -> [NoteGeometry] {
    let all = NSScreen.screens
    let preferred = all.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main
    return ([preferred].compactMap { $0 } + all.filter { $0 !== preferred }).map { frame($0.visibleFrame) }
  }

  private static func frame(_ rect: NSRect) -> NoteGeometry {
    NoteGeometry(x: Double(rect.origin.x), y: Double(rect.origin.y),
                    width: Double(rect.width), height: Double(rect.height))
  }

  private static func rect(_ frame: NoteGeometry) -> NSRect {
    NSRect(x: frame.x, y: frame.y, width: frame.width, height: frame.height)
  }
}
