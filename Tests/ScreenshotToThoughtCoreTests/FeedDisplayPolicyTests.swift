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

  func testDoesNotDisplayRedditCommentsPageWithoutPostIDAsExactURL() throws {
    let item = FeedItem(
      id: "reddit-comments-page",
      capturedAt: Date(timeIntervalSince1970: 1),
      assetLocalIdentifier: nil,
      source: .reddit,
      url: try XCTUnwrap(URL(string: "https://www.reddit.com/r/swift/comments")),
      title: "Useful thread",
      summary: "",
      extractedText: "r/swift Useful thread Poster 412 comments",
      thumbnailFilename: nil
    )

    XCTAssertNil(FeedDisplayPolicy.displayURL(for: item))
  }

  func testDoesNotDisplayRedditCommentsSortPageAsExactURL() throws {
    let item = FeedItem(
      id: "reddit-comments-sort",
      capturedAt: Date(timeIntervalSince1970: 1),
      assetLocalIdentifier: nil,
      source: .reddit,
      url: try XCTUnwrap(URL(string: "https://www.reddit.com/r/swift/comments/new")),
      title: "Useful thread",
      summary: "",
      extractedText: "r/swift Useful thread Poster 412 comments",
      thumbnailFilename: nil
    )

    XCTAssertNil(FeedDisplayPolicy.displayURL(for: item))
  }

  func testDisplaysRedditShortlinkAsExactPostURL() throws {
    let item = FeedItem(
      id: "reddit-shortlink",
      capturedAt: Date(timeIntervalSince1970: 1),
      assetLocalIdentifier: nil,
      source: .reddit,
      url: try XCTUnwrap(URL(string: "https://redd.it/abc123")),
      title: "Useful thread",
      summary: "",
      extractedText: "",
      thumbnailFilename: nil
    )

    XCTAssertEqual(FeedDisplayPolicy.displayURL(for: item)?.absoluteString, "https://redd.it/abc123")
  }

  func testDoesNotDisplayRedditUserProfilePageAsExactURL() throws {
    let item = FeedItem(
      id: "reddit-user-profile",
      capturedAt: Date(timeIntervalSince1970: 1),
      assetLocalIdentifier: nil,
      source: .reddit,
      url: try XCTUnwrap(URL(string: "https://www.reddit.com/user/example/comments")),
      title: "Useful thread",
      summary: "",
      extractedText: "u/example Useful thread",
      thumbnailFilename: nil
    )

    XCTAssertNil(FeedDisplayPolicy.displayURL(for: item))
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

  func testDisplayBodyTextPrefersResolvedSourceTextAndFallsBackToVisibleText() {
    let resolvedItem = FeedItem(
      id: "resolved-body",
      capturedAt: Date(timeIntervalSince1970: 1),
      assetLocalIdentifier: nil,
      source: .web,
      url: nil,
      title: "Resolved",
      summary: "Summary text",
      extractedText: "Raw OCR",
      thumbnailFilename: nil,
      sourceResolution: .completed(
        url: nil,
        title: "Resolved",
        cleanText: nil,
        visibleText: "Visible OCR viewport",
        resolvedText: "Full resolved source body",
        semanticHTML: nil,
        reason: "Full source fetched.",
        provider: .codex
      )
    )
    let ocrOnlyItem = FeedItem(
      id: "ocr-body",
      capturedAt: Date(timeIntervalSince1970: 1),
      assetLocalIdentifier: nil,
      source: .web,
      url: nil,
      title: "OCR",
      summary: "Summary text",
      extractedText: "Raw OCR",
      thumbnailFilename: nil
    )

    XCTAssertEqual(FeedDisplayPolicy.displayBodyText(for: resolvedItem), "Full resolved source body")
    XCTAssertEqual(FeedDisplayPolicy.displayBodyText(for: ocrOnlyItem), "Raw OCR")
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

  func testDoesNotDisplayXStatusPathWithoutIDAsExactURL() throws {
    let item = FeedItem(
      id: "x-status-missing-id",
      capturedAt: Date(timeIntervalSince1970: 1),
      assetLocalIdentifier: nil,
      source: .x,
      url: try XCTUnwrap(URL(string: "https://x.com/sama/status")),
      title: "Agents are getting better",
      summary: "",
      extractedText: "@sama Agents are getting better",
      thumbnailFilename: nil
    )

    XCTAssertNil(FeedDisplayPolicy.displayURL(for: item))
  }

  func testDoesNotDisplayXProfileSubpageAsExactURL() throws {
    let item = FeedItem(
      id: "x-profile-subpage",
      capturedAt: Date(timeIntervalSince1970: 1),
      assetLocalIdentifier: nil,
      source: .x,
      url: try XCTUnwrap(URL(string: "https://x.com/sama/with_replies")),
      title: "Agents are getting better",
      summary: "",
      extractedText: "@sama Agents are getting better",
      thumbnailFilename: nil
    )

    XCTAssertNil(FeedDisplayPolicy.displayURL(for: item))
  }

  func testDisplaysTwitterStatusesURLWithID() throws {
    let item = FeedItem(
      id: "twitter-statuses",
      capturedAt: Date(timeIntervalSince1970: 1),
      assetLocalIdentifier: nil,
      source: .x,
      url: try XCTUnwrap(URL(string: "https://twitter.com/sama/statuses/123")),
      title: "Agents are getting better",
      summary: "",
      extractedText: "",
      thumbnailFilename: nil
    )

    XCTAssertEqual(
      FeedDisplayPolicy.displayURL(for: item)?.absoluteString,
      "https://twitter.com/sama/statuses/123"
    )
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
