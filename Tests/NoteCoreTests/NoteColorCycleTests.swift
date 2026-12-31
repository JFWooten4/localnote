import XCTest
import NoteCore

final class NoteColorCycleTests: XCTestCase {
  func testRainbowCyclesInOrder() {
    var cycle = NoteColorCycle()
    let colors = NoteColor.allCases + NoteColor.allCases
    for color in colors {
      XCTAssertEqual(cycle.next(), color)
    }
  }

  func testRestoredCountResumesRainbow() {
    var cycle = NoteColorCycle(noteCount: 9)
    XCTAssertEqual(cycle.next(), .yellow)
    XCTAssertEqual(cycle.next(), .green)
  }
}
