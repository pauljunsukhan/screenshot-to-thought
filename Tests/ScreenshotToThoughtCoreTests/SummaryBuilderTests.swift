import XCTest
@testable import ScreenshotToThoughtCore

final class SummaryBuilderTests: XCTestCase {
  func testBuildsReadableTitleFromOCRText() throws {
    let link = try XCTUnwrap(LinkExtractor.links(in: "Great post\nhttps://example.com").first)

    XCTAssertEqual(SummaryBuilder.title(from: "Great post\nhttps://example.com", link: link), "Great post")
  }

  func testSkipsMobileChromeAndSocialChromeWhenBuildingTitle() {
    let text = """
    4:32 4
    r/OfferEngineering
    u/Aoki_Zhang
    Poster
    Anthropic Coding Question: Command Shortcut Parser
    Problem Summary
    """

    XCTAssertEqual(
      SummaryBuilder.title(from: text, link: nil),
      "Anthropic Coding Question: Command Shortcut Parser"
    )
  }

  func testBuildsRedditSummary() throws {
    let link = try XCTUnwrap(LinkExtractor.links(in: "https://reddit.com/r/swift").first)

    let summary = SummaryBuilder.summary(from: "A thread about Swift", link: link, source: .reddit)

    XCTAssertTrue(summary.contains("Reddit screenshot"))
    XCTAssertTrue(summary.contains("A thread about Swift"))
  }
}
