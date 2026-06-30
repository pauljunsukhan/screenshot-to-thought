import Foundation
import XCTest
@testable import ScreenshotToThoughtCore

final class SourceResolutionVersionTests: XCTestCase {
  func testCompletedOldSourceResolutionVersionNeedsResolution() {
    let oldResolution = SourceResolution(
      state: .completed,
      url: URL(string: "https://www.reddit.com/r/swift/comments/abc123/useful_thread/"),
      title: "Useful thread",
      cleanText: "Only the visible screenshot text.",
      semanticHTML: "<article><p>Only the visible screenshot text.</p></article>",
      sourceLabel: "Reddit",
      reason: "Older partial source pass.",
      provider: .codex,
      resolvedAt: Date(timeIntervalSince1970: 1),
      version: SourceResolution.currentVersion - 1
    )

    XCTAssertTrue(oldResolution.needsResolution)
  }

  func testCompletedCurrentSourceResolutionVersionDoesNotNeedResolution() {
    let currentResolution = SourceResolution.completed(
      url: URL(string: "https://www.reddit.com/r/swift/comments/abc123/useful_thread/"),
      title: "Useful thread",
      cleanText: "Full primary source text.",
      semanticHTML: "<article><p>Full primary source text.</p></article>",
      sourceLabel: "Reddit",
      reason: "Full linked source fetched.",
      provider: .codex
    )

    XCTAssertFalse(currentResolution.needsResolution)
  }

  func testLegacyCleanTextDecodesAsResolvedSourceText() throws {
    let json = """
    {
      "state": "completed",
      "title": "Useful thread",
      "cleanText": "Legacy full source text.",
      "reason": "Stored before resolvedText existed.",
      "version": \(SourceResolution.currentVersion)
    }
    """

    let resolution = try JSONDecoder().decode(SourceResolution.self, from: Data(json.utf8))

    XCTAssertEqual(resolution.resolvedText, "Legacy full source text.")
    XCTAssertEqual(resolution.cleanText, "Legacy full source text.")
    XCTAssertNil(resolution.visibleText)
    XCTAssertFalse(resolution.needsResolution)
  }

  func testCurrentEncodingStoresVisibleAndResolvedTextSeparately() throws {
    let resolution = SourceResolution.completed(
      url: nil,
      title: "Useful thread",
      cleanText: nil,
      visibleText: "Only the screenshot viewport.",
      resolvedText: "Full source post body.",
      semanticHTML: "<article><p>Full source post body.</p></article>",
      sourceLabel: "Reddit",
      reason: "Full linked source fetched.",
      provider: .codex
    )

    let data = try JSONEncoder().encode(resolution)
    let json = try XCTUnwrap(String(data: data, encoding: .utf8))
    let decoded = try JSONDecoder().decode(SourceResolution.self, from: data)

    XCTAssertTrue(json.contains("\"visibleText\""))
    XCTAssertTrue(json.contains("\"resolvedText\""))
    XCTAssertFalse(json.contains("\"cleanText\""))
    XCTAssertEqual(decoded.visibleText, "Only the screenshot viewport.")
    XCTAssertEqual(decoded.resolvedText, "Full source post body.")
    XCTAssertEqual(decoded.cleanText, "Full source post body.")
    XCTAssertFalse(decoded.needsResolution)
  }
}
