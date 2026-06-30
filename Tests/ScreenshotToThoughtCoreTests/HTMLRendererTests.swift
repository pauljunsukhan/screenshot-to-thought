import Foundation
import XCTest
@testable import ScreenshotToThoughtCore

final class HTMLRendererTests: XCTestCase {
  func testEscapesFeedItemText() {
    let item = FeedItem(
      id: "1",
      capturedAt: Date(timeIntervalSince1970: 0),
      assetLocalIdentifier: nil,
      source: .web,
      url: URL(string: "https://example.com?a=1&b=2"),
      title: "<script>",
      summary: "quoted \"summary\"",
      extractedText: "5 > 3",
      thumbnailFilename: "thumb.jpg",
      thoughtClassification: .completed(
        isScreenshotOfThought: true,
        category: .technical,
        confidence: 0.82,
        reason: "Matched <docs>.",
        profileMatch: "Profile",
        whyNot: nil,
        provider: .codex
      )
    )

    let html = HTMLRenderer.renderPage(items: [item], generatedAt: Date(timeIntervalSince1970: 0))

    XCTAssertTrue(html.contains("Screenshots of Thought"))
    XCTAssertTrue(html.contains("Technical"))
    XCTAssertTrue(html.contains("Matched &lt;docs&gt;."))
    XCTAssertTrue(html.contains("&lt;script&gt;"))
    XCTAssertTrue(html.contains("5 &gt; 3"))
    XCTAssertTrue(html.contains("https://example.com?a=1&amp;b=2"))
    XCTAssertFalse(html.contains("<script>"))
  }

  func testRendersPendingAgentReviewSection() {
    let item = FeedItem(
      id: "1",
      capturedAt: Date(timeIntervalSince1970: 0),
      assetLocalIdentifier: nil,
      source: .web,
      url: nil,
      title: "Pending",
      summary: "Pending",
      extractedText: "",
      thumbnailFilename: nil,
      thoughtClassification: .pending()
    )

    let html = HTMLRenderer.renderPage(items: [item], generatedAt: Date(timeIntervalSince1970: 0))

    XCTAssertTrue(html.contains("Pending Agent Review"))
    XCTAssertTrue(html.contains("Pending agent review"))
  }
}
