import AppKit
import Carbon
import SwiftUI
import NoteCommands

@MainActor
final class NoteCreationCommands: NSObject, NSApplicationDelegate, ObservableObject {
  @Published private(set) var revision: UInt64 = 0
  @Published private(set) var shortcut: GlobalNoteShortcut?
  @Published private(set) var registrationError: String?
  private var requests = NewNoteRequests()
  private var statusItem: NSStatusItem?
  private let defaults = UserDefaults.standard
  private let preference = "globalNewNoteShortcut"
  private let disabledPreference = "globalNewNoteShortcutDisabled"
  private lazy var registration = NativeGlobalShortcut { [weak self] in
    guard let self, self.recordingWindow !== NSApp.keyWindow || self.recordingWindow == nil else { return }
    self.newNote()
  }
  weak var recordingWindow: NSWindow?
  var openBoard: (() -> Void)?
  var flushNotes: (() -> Void)?

  func applicationDidFinishLaunching(_ notification: Notification) {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = NSImage(systemSymbolName: "square.and.pencil", accessibilityDescription: "New Localnote")
    item.button?.toolTip = "Create a Localnote"
    item.button?.target = self
    item.button?.action = #selector(newNote)
    statusItem = item
    guard !defaults.bool(forKey: disabledPreference) else { return }
    let saved = defaults.data(forKey: preference).flatMap {
      try? JSONDecoder().decode(GlobalNoteShortcut.self, from: $0)
    } ?? .standard
    setShortcut(saved)
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

  func applicationWillTerminate(_ notification: Notification) {
    flushNotes?()
    registration.stop()
    if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
    statusItem = nil
  }

  @objc func newNote() {
    requests.enqueue()
    NSApp.activate(ignoringOtherApps: true)
    openBoard?()
    revision = requests.revision
  }

  func drain() -> Int { requests.drain() }

  func setShortcut(_ value: GlobalNoteShortcut) {
    let status = registration.register(value)
    guard status == noErr else {
      registrationError = "Could not register \(value.displayName). It may already be used by another app or macOS (error \(status))."
      return
    }
    shortcut = value
    registrationError = nil
    defaults.set(try? JSONEncoder().encode(value), forKey: preference)
    defaults.set(false, forKey: disabledPreference)
  }

  func disableShortcut() {
    registration.stop()
    shortcut = nil
    registrationError = nil
    defaults.set(true, forKey: disabledPreference)
  }
}

struct NewNoteMenuCommands: Commands {
  @ObservedObject var commands: NoteCreationCommands

  var body: some Commands {
    CommandGroup(replacing: .newItem) {
      Button("New Note") { commands.newNote() }
        .keyboardShortcut("n", modifiers: .command)
    }
  }
}

struct NewNoteShortcutSettings: View {
  @ObservedObject var commands: NoteCreationCommands
  @State private var monitor: Any?
  @State private var recordingError: String?

  var body: some View {
    Form {
      LabeledContent("New note (global)") {
        Text(commands.shortcut?.displayName ?? "Off")
      }
      HStack {
        Button(monitor == nil ? "Record Shortcut" : "Cancel Recording") {
          if monitor == nil { beginRecording() } else { stopRecording() }
        }
        Button("Restore Default") {
          stopRecording()
          commands.setShortcut(.standard)
        }
        Button("Disable") {
          stopRecording()
          commands.disableShortcut()
        }
      }
      if monitor != nil {
        Text("Press a modified letter, number, or punctuation key; Escape cancels.")
          .foregroundStyle(.secondary)
      }
      if let error = recordingError ?? commands.registrationError {
        Text(error).foregroundStyle(.red).accessibilityLabel(error)
      }
      Text("The menu-bar button and Command-N also create notes. The global shortcut works while Localnote is running, including when another app is active.")
        .foregroundStyle(.secondary)
    }
    .padding()
    .frame(width: 440)
    .onDisappear { stopRecording() }
  }

  private func beginRecording() {
    recordingError = nil
    // Only the focused settings window receives this local recording monitor.
    let window = NSApp.keyWindow
    commands.recordingWindow = window
    monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
      guard event.window === window else { return event }
      let keyCode = event.keyCode
      let shortcut = GlobalNoteShortcut(event: event)
      // Keep the NSEvent local to AppKit's monitor callback.
      MainActor.assumeIsolated {
        if keyCode == UInt16(kVK_Escape) {
          stopRecording()
        } else if let shortcut {
          stopRecording()
          commands.setShortcut(shortcut)
        } else {
          recordingError = "Choose a key with Control or Command and at least one other modifier."
        }
      }
      return nil
    }
  }

  private func stopRecording() {
    if let monitor { NSEvent.removeMonitor(monitor) }
    monitor = nil
    commands.recordingWindow = nil
    recordingError = nil
  }
}
