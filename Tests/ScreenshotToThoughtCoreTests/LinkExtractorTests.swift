import XCTest
@testable import ScreenshotToThoughtCore

final class LinkExtractorTests: XCTestCase {
  func testExtractsAndClassifiesRedditLinks() {
    let text = """
    Something worth reading later
    reddit.com/r/MachineLearning/comments/abc123/example_thread
    """

    let links = LinkExtractor.links(in: text)

    XCTAssertEqual(links.first?.url.absoluteString, "https://reddit.com/r/MachineLearning/comments/abc123/example_thread")
    XCTAssertEqual(links.first?.source, .reddit)
  }

  func testExtractsGenericWebLinksAndDeduplicates() {
    let text = "Open https://example.com/path. Also example.com/path"

    let links = LinkExtractor.links(in: text)

    XCTAssertEqual(links.count, 1)
    XCTAssertEqual(links.first?.source, .web)
    XCTAssertEqual(links.first?.url.absoluteString, "https://example.com/path")
  }

  func testDetectsRedditSourceWithoutURL() {
    let source = LinkExtractor.source(for: "r/swift has a useful thread", bestLink: nil)

    XCTAssertEqual(source, .reddit)
  }

  func testExtractsAndClassifiesXLinks() {
    let text = "Saved from https://x.com/sama/status/123"

    let links = LinkExtractor.links(in: text)

    XCTAssertEqual(links.first?.source, .x)
  }

  func testBestLinkPrefersExactSocialPostOverEarlierGenericProfile() {
    let text = """
    @sama
    https://x.com/sama
    Saved post: https://x.com/sama/status/123
    """

    let bestLink = LinkExtractor.bestLink(in: text)

    XCTAssertEqual(bestLink?.url.absoluteString, "https://x.com/sama/status/123")
  }

  func testBestLinkPrefersExactSocialPostOverEarlierWebLink() {
    let text = """
    Article link: https://example.com/reference
    Post permalink: https://x.com/sama/status/123
    """

    let bestLink = LinkExtractor.bestLink(in: text)

    XCTAssertEqual(bestLink?.url.absoluteString, "https://x.com/sama/status/123")
  }

  func testBestLinkFallsBackToGenericSocialURLWhenNoExactPostExists() {
    let text = "Profile visible at https://www.reddit.com/r/swift"

    let bestLink = LinkExtractor.bestLink(in: text)

    XCTAssertEqual(bestLink?.url.absoluteString, "https://www.reddit.com/r/swift")
  }

  func testIgnoresImplausibleOCRURLs() {
    let text = "Rating 4.9***** and comments 5.1K should not become URLs."

    let links = LinkExtractor.links(in: text)

    XCTAssertTrue(links.isEmpty)
  }
}
