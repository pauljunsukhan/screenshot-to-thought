import XCTest
@testable import ScreenshotToThoughtCore

final class SensitiveTitleFilterTests: XCTestCase {
  func testDetectsInjectedFlaggedTokenHash() {
    let flaggedHash = SensitiveTitleFilter.hash("blocked")

    XCTAssertTrue(SensitiveTitleFilter.containsFlaggedToken(
      in: "A blocked title",
      flaggedHashes: [flaggedHash]
    ))
    XCTAssertFalse(SensitiveTitleFilter.containsFlaggedToken(
      in: "A normal title",
      flaggedHashes: [flaggedHash]
    ))
  }

  func testKeepsNormalTitles() {
    XCTAssertEqual(
      SensitiveTitleFilter.sanitizedTitle("Normal Research Note", context: "technical context"),
      "Normal Research Note"
    )
  }
}
