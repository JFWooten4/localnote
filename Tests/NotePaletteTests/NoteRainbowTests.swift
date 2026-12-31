import XCTest
import NoteCore
@testable import NotePalette

final class NoteRainbowTests: XCTestCase {
  func testEveryRainbowColorMeetsNormalTextContrast() {
    for color in NoteColor.allCases {
      let rgb = RainbowRGB(color)
      let contrast = max(rgb.blackContrast, rgb.whiteContrast)
      XCTAssertGreaterThanOrEqual(contrast, 4.5, "\(color)")
      XCTAssertEqual(rgb.foreground, rgb.blackContrast >= rgb.whiteContrast ? .black : .white)
    }
  }

  func testDeepColorsUseWhiteAndBrightColorsUseBlack() {
    XCTAssertEqual(RainbowRGB(.blue).foreground, .white)
    XCTAssertEqual(RainbowRGB(.violet).foreground, .white)
    XCTAssertEqual(RainbowRGB(.yellow).foreground, .black)
    XCTAssertEqual(RainbowRGB(.cyan).foreground, .black)
  }
}
