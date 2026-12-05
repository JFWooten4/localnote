import AppKit
import SwiftUI

@MainActor
public protocol NoteWindowManaging {
  func configure(_ window: NSWindow)
}

@MainActor
public struct StandardNoteWindowManager: NoteWindowManaging {
  public init() {}

  public func configure(_ window: NSWindow) {
    window.contentMinSize = NSSize(width: 480, height: 280)
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.hasShadow = true
  }
}

/// The bridge observes its own hosting window, never a global key window.
public struct NoteWindowAccess: NSViewRepresentable {
  private let manager: any NoteWindowManaging

  public init(manager: any NoteWindowManaging) {
    self.manager = manager
  }

  public func makeNSView(context: Context) -> HostView {
    let view = HostView()
    view.manager = manager
    return view
  }

  public func updateNSView(_ view: HostView, context: Context) {
    view.manager = manager
    if let window = view.window { manager.configure(window) }
  }

  public final class HostView: NSView {
    var manager: (any NoteWindowManaging)?

    public override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      if let window { manager?.configure(window) }
    }
  }
}
