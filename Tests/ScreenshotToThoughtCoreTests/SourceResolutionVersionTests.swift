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
}
