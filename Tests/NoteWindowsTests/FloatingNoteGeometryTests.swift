import AppKit
import XCTest
import NoteCore
@testable import NoteWindows

final class FloatingNoteGeometryTests: XCTestCase {
  private let primary = NoteGeometry(x: 0, y: 24, width: 1440, height: 850)
  private let secondary = NoteGeometry(x: -1920, y: -120, width: 1920, height: 1000)

  func testRestoresOnSecondaryMonitorWithNegativeCoordinates() {
    let frame = NoteGeometry(x: -1500, y: 110, width: 320, height: 220)
    XCTAssertEqual(FloatingNoteGeometry.recover(frame, screens: [primary, secondary]), frame)
  }

  func testRecoversDisconnectedMonitorToPreferredScreen() {
    let frame = NoteGeometry(x: -1500, y: 110, width: 320, height: 220)
    let repaired = FloatingNoteGeometry.recover(frame, screens: [primary])
    XCTAssertEqual(repaired, NoteGeometry(x: 560, y: 339, width: 320, height: 220))
  }

  func testClampsPartiallyOffscreenAndOversizedWindows() {
    let partlyOffscreen = NoteGeometry(x: 1300, y: 800, width: 350, height: 250)
    XCTAssertEqual(FloatingNoteGeometry.recover(partlyOffscreen, screens: [primary]),
                   NoteGeometry(x: 1090, y: 624, width: 350, height: 250))
    let huge = NoteGeometry(x: -100, y: 0, width: 5000, height: 5000)
    XCTAssertEqual(FloatingNoteGeometry.recover(huge, screens: [primary]), primary)
  }

  func testInvalidFrameAndMinimumSize() {
    let invalid = NoteGeometry(x: .nan, y: 42, width: 120, height: 80)
    XCTAssertEqual(FloatingNoteGeometry.recover(invalid, screens: [primary]),
                   NoteGeometry(x: 570, y: 324, width: 300, height: 250))
    let small = NoteGeometry(x: 50, y: 50, width: 10, height: 10)
    XCTAssertEqual(FloatingNoteGeometry.recover(small, screens: [primary]),
                   NoteGeometry(x: 50, y: 50, width: 220, height: 160))
  }

  @MainActor
  func testNativeWindowsReuseContentHideRestoreAndRemove() throws {
    _ = NSApplication.shared
    let manager = FloatingNoteWindows()
    let id = NoteID()
    var state = FloatingNoteWindows.newState()
    var nativeChanges: [NoteFloatingWindow] = []
    var created = 0
    var background = NSColor(srgbRed: 1, green: 0.5, blue: 0.1, alpha: 1)
    func sync(_ states: [NoteID: NoteFloatingWindow]) {
      manager.synchronize(states, makeContent: { _ in
        created += 1
        return NSView()
      }, backgroundColor: { _ in background }, onChange: { changedID, update in
        XCTAssertEqual(changedID, id)
        nativeChanges.append(update)
      })
    }
    sync([id: state])
    defer { sync([:]) }
    let original = try XCTUnwrap(manager.window(for: id))
    XCTAssertEqual(original.level, .normal)
    XCTAssertEqual(created, 1)
    XCTAssertEqual(original.backgroundColor, background)
    let changesBeforeRecolor = nativeChanges.count
    background = NSColor(srgbRed: 0.1, green: 0.8, blue: 0.9, alpha: 1)
    sync([id: state])
    XCTAssertEqual(original.backgroundColor, background)
    XCTAssertEqual(nativeChanges.count, changesBeforeRecolor)
    XCTAssertTrue(manager.window(for: id) === original)
    XCTAssertEqual(created, 1)

    // A close is handled as a hide request. The state remains available and
    // the existing native text view can be restored without reopening a note.
    XCTAssertFalse(manager.windowShouldClose(original))
    state = try XCTUnwrap(nativeChanges.last)
    XCTAssertFalse(state.isVisible)
    XCTAssertFalse(original.isVisible)
    sync([id: state])
    state.isVisible = true
    state.isAlwaysOnTop = true
    sync([id: state])
    XCTAssertTrue(manager.window(for: id) === original)
    XCTAssertEqual(original.level, .floating)
    XCTAssertEqual(created, 1)
    state.isAlwaysOnTop = false
    sync([id: state])
    XCTAssertEqual(original.level, .normal)

    // Model removal releases the presentation window. It doesn't cause a
    // second mutation or recreate note state.
    let count = nativeChanges.count
    sync([:])
    XCTAssertNil(manager.window(for: id))
    XCTAssertEqual(nativeChanges.count, count)
  }
}
