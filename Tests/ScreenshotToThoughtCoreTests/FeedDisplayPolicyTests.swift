import Foundation
import XCTest
@testable import ScreenshotToThoughtCore

final class FeedDisplayPolicyTests: XCTestCase {
  func testDoesNotDisplayGenericRedditSubredditAsExactURL() throws {
    let item = FeedItem(
      id: "reddit",
      capturedAt: Date(timeIntervalSince1970: 1),
      assetLocalIdentifier: nil,
      source: .reddit,
      url: try XCTUnwrap(URL(string: "https://www.reddit.com/r/OfferEngineering/")),
      title: "Anthropic Coding Question: Command Shortcut Parser",
      summary: "",
      extractedText: "",
      thumbnailFilename: nil
    )

    XCTAssertNil(FeedDisplayPolicy.displayURL(for: item))
    XCTAssertEqual(
      FeedDisplayPolicy.displayTitle(for: item),
      "Reddit - Anthropic Coding Question: Command Shortcut Parser"
    )
  }

  func testDisplaysExactRedditPostURL() throws {
    let item = FeedItem(
      id: "reddit-post",
      capturedAt: Date(timeIntervalSince1970: 1),
      assetLocalIdentifier: nil,
      source: .reddit,
      url: try XCTUnwrap(URL(string: "https://www.reddit.com/r/swift/comments/abc123/useful_thread/")),
      title: "Useful thread",
      summary: "",
      extractedText: "",
      thumbnailFilename: nil
    )

    XCTAssertEqual(
      FeedDisplayPolicy.displayURL(for: item)?.absoluteString,
      "https://www.reddit.com/r/swift/comments/abc123/useful_thread/"
    )
  }

  func testDoesNotDisplayGenericXProfileAsExactURL() throws {
    let item = FeedItem(
      id: "x-profile",
      capturedAt: Date(timeIntervalSince1970: 1),
      assetLocalIdentifier: nil,
      source: .x,
      url: try XCTUnwrap(URL(string: "https://x.com/sama")),
      title: "Agents are getting better",
      summary: "",
      extractedText: "",
      thumbnailFilename: nil
    )

    XCTAssertNil(FeedDisplayPolicy.displayURL(for: item))
    XCTAssertEqual(FeedDisplayPolicy.displayTitle(for: item), "X - Agents are getting better")
  }

  func testUsesResolvedTextForSourceWhenExactURLIsMissing() {
    let item = FeedItem(
      id: "resolved-source",
      capturedAt: Date(timeIntervalSince1970: 1),
      assetLocalIdentifier: nil,
      source: .none,
      url: nil,
      title: "Anthropic Coding Question",
      summary: "",
      extractedText: "",
      thumbnailFilename: nil,
      sourceResolution: .completed(
        url: nil,
        title: "Reddit r/OfferEngineering post: Anthropic Coding Question",
        cleanText: "Reddit r/OfferEngineering post by u/Aoki_zhang",
        semanticHTML: nil,
        reason: "Exact permalink was not visible.",
        provider: .codex
      )
    )

    XCTAssertEqual(FeedDisplayPolicy.effectiveSource(for: item), .reddit)
    XCTAssertNil(FeedDisplayPolicy.displayURL(for: item))
    XCTAssertEqual(FeedDisplayPolicy.displayTitle(for: item), "Reddit - Anthropic Coding Question")
  }

  func testCleansRedundantRedditPostTitlePrefix() {
    let item = FeedItem(
      id: "reddit-title",
      capturedAt: Date(timeIntervalSince1970: 1),
      assetLocalIdentifier: nil,
      source: .reddit,
      url: nil,
      title: "Reddit r/OfferEngineering post: Anthropic Coding Question: Command Shortcut Parser",
      summary: "",
      extractedText: "",
      thumbnailFilename: nil
    )

    XCTAssertEqual(
      FeedDisplayPolicy.displayTitle(for: item),
      "Reddit - Anthropic Coding Question: Command Shortcut Parser"
    )
  }

  func testCleansRedundantXPostTitlePrefix() {
    let item = FeedItem(
      id: "x-title",
      capturedAt: Date(timeIntervalSince1970: 1),
      assetLocalIdentifier: nil,
      source: .x,
      url: nil,
      title: "X post by Q: Codex makes local apps feel calmer",
      summary: "",
      extractedText: "",
      thumbnailFilename: nil
    )

    XCTAssertEqual(
      FeedDisplayPolicy.displayTitle(for: item),
      "X - Codex makes local apps feel calmer"
    )
  }

  func testDisplaysExactXStatusURL() throws {
    let item = FeedItem(
      id: "x-status",
      capturedAt: Date(timeIntervalSince1970: 1),
      assetLocalIdentifier: nil,
      source: .x,
      url: try XCTUnwrap(URL(string: "https://x.com/sama/status/123")),
      title: "Agents are getting better",
      summary: "",
      extractedText: "",
      thumbnailFilename: nil
    )

    XCTAssertEqual(FeedDisplayPolicy.displayURL(for: item)?.absoluteString, "https://x.com/sama/status/123")
  }

  func testDoesNotDisplayImplausibleOCRURLs() throws {
    let item = FeedItem(
      id: "ocr-junk",
      capturedAt: Date(timeIntervalSince1970: 1),
      assetLocalIdentifier: nil,
      source: .web,
      url: try XCTUnwrap(URL(string: "https://4.9*****")),
      title: "Service listing",
      summary: "",
      extractedText: "",
      thumbnailFilename: nil
    )

    XCTAssertNil(FeedDisplayPolicy.displayURL(for: item))
  }
}
