import Foundation
import XCTest
@testable import ScreenshotToThoughtCore

final class DetailReaderDocumentTests: XCTestCase {
  func testContentUsesFullResolvedTextForCopy() throws {
    let item = FeedItem(
      id: "resolved",
      capturedAt: Date(timeIntervalSince1970: 1_701_234_567),
      assetLocalIdentifier: nil,
      source: .web,
      url: try XCTUnwrap(URL(string: "https://example.com/post")),
      title: "Source Article",
      summary: "Screenshot summary",
      extractedText: "OCR text",
      thumbnailFilename: nil,
      sourceResolution: .completed(
        url: try XCTUnwrap(URL(string: "https://example.com/post")),
        title: "Source Article",
        cleanText: "Full source text.",
        semanticHTML: "<article><p>Full source text.</p></article>",
        reason: "Resolved",
        provider: .codex
      )
    )

    let content = DetailReaderContent(item: item)

    XCTAssertEqual(content.title, "Source Article")
    XCTAssertEqual(content.bodyText, "Full source text.")
    XCTAssertEqual(
      content.copyText,
      [
        content.dateTimeText,
        "Source Article",
        "https://example.com/post",
        "Full source text."
      ].joined(separator: "\n\n")
    )
    XCTAssertFalse(content.copyText.contains("Copy text"))
    XCTAssertFalse(content.copyText.contains("Move to"))
  }

  func testContentPrefersResolvedTextOverVisibleScreenshotText() throws {
    let item = FeedItem(
      id: "resolved-over-visible",
      capturedAt: Date(timeIntervalSince1970: 1_701_234_567),
      assetLocalIdentifier: nil,
      source: .reddit,
      url: try XCTUnwrap(URL(string: "https://reddit.com/r/example/comments/abc123/post")),
      title: "Reddit - Resolved Post",
      summary: "Screenshot summary",
      extractedText: "Raw OCR",
      thumbnailFilename: nil,
      sourceResolution: .completed(
        url: try XCTUnwrap(URL(string: "https://reddit.com/r/example/comments/abc123/post")),
        title: "Resolved Post",
        cleanText: nil,
        visibleText: "Only the visible screenshot viewport.",
        resolvedText: "The complete post text from the source page.",
        semanticHTML: nil,
        reason: "Resolved",
        provider: .codex
      )
    )

    let content = DetailReaderContent(item: item)

    XCTAssertEqual(content.title, "Resolved Post")
    XCTAssertEqual(content.bodyText, "The complete post text from the source page.")
    XCTAssertFalse(content.copyText.contains("Only the visible screenshot viewport."))
  }

  func testContentFallsBackToPlainTextFromSemanticHTML() throws {
    let item = FeedItem(
      id: "semantic",
      capturedAt: Date(timeIntervalSince1970: 1),
      assetLocalIdentifier: nil,
      source: .web,
      url: nil,
      title: "Semantic Article",
      summary: "Screenshot summary",
      extractedText: "OCR text",
      thumbnailFilename: nil,
      sourceResolution: .completed(
        url: nil,
        title: "Semantic Article",
        cleanText: nil,
        semanticHTML: "<article><h1>Semantic Article</h1><p>First &amp; second.</p></article>",
        reason: "Resolved",
        provider: .codex
      )
    )

    let content = DetailReaderContent(item: item)

    XCTAssertEqual(content.bodyText, "First & second.")
  }

  func testRenderKeepsSelectableBlackLinkedTitleAndVisibleArrow() throws {
    let html = DetailReaderDocument.render(
      title: "Linked Title",
      sourceContext: "Web · Technical",
      dateTimeText: "Jan 1, 2026 at 10:00 AM",
      url: try XCTUnwrap(URL(string: "https://example.com/article?a=1&b=2")),
      bodyHTML: nil,
      fallbackText: "Body text"
    )

    XCTAssertTrue(html.contains(#"<a class="title-link" href="https://example.com/article?a=1&amp;b=2">Linked Title</a>"#))
    XCTAssertTrue(html.contains(#"<a class="title-arrow" href="https://example.com/article?a=1&amp;b=2" aria-label="Open source link">&#8599;</a>"#))
    XCTAssertTrue(html.contains("--reader-title-color: #000000;"))
    XCTAssertTrue(html.contains("-webkit-user-select: text;"))
    XCTAssertTrue(html.contains("scrollbar-width: none;"))
  }

  func testRenderRemovesDuplicateTitleHeadingsAndUnsafeBlocks() {
    let html = DetailReaderDocument.render(
      title: "Readable Title",
      titleAliases: ["Reddit - Readable Title"],
      sourceContext: "Reddit · Reference",
      dateTimeText: "Jan 1, 2026 at 10:00 AM",
      url: nil,
      bodyHTML: """
      <article>
        <h1>Reddit - Readable Title</h1>
        <script>alert("nope")</script>
        <p>Actual source body.</p>
      </article>
      """,
      fallbackText: "Fallback"
    )

    XCTAssertFalse(html.contains("<h1>Reddit - Readable Title</h1>"))
    XCTAssertFalse(html.contains("alert("))
    XCTAssertTrue(html.contains("<p>Actual source body.</p>"))
  }

  func testRenderEscapesFallbackText() {
    let html = DetailReaderDocument.render(
      title: "Escaped",
      sourceContext: "Web · Other",
      dateTimeText: "Jan 1, 2026 at 10:00 AM",
      url: nil,
      bodyHTML: nil,
      fallbackText: "5 > 3\n<unsafe>"
    )

    XCTAssertTrue(html.contains("<p>5 &gt; 3<br>&lt;unsafe&gt;</p>"))
  }
}
