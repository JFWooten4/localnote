import XCTest
import NoteCore

final class BoardGeometryTests: XCTestCase {
  func testMovingKeepsDimensionsAndRespectsBoardOrigin() {
    let frame = NoteGeometry(x: 24, y: 48, width: 240, height: 180)
    XCTAssertEqual(BoardGeometry.move(frame, dx: 37, dy: -100),
      NoteGeometry(x: 61, y: 0, width: 240, height: 180))
  }

  func testResizeKeepsOriginAndEnforcesMinimum() {
    let frame = NoteGeometry(x: 24, y: 48, width: 240, height: 180)
    XCTAssertEqual(BoardGeometry.resize(frame, dx: -500, dy: 50),
      NoteGeometry(x: 24, y: 48, width: 150, height: 230))
    XCTAssertEqual(BoardGeometry.resize(frame, dx: 0, dy: -500).height, 100)
  }

  func testStartingPositionDoesNotMoveExistingNotes() {
    let notes = [
      Note(geometry: NoteGeometry(x: 24, y: 24)),
      Note(geometry: NoteGeometry(x: 72, y: 72))
    ]
    XCTAssertEqual(BoardGeometry.startingPosition(in: notes),
      NoteGeometry(x: 48, y: 48))
    XCTAssertEqual(notes[0].geometry.x, 24)
    XCTAssertEqual(notes[1].geometry.x, 72)
  }
}
