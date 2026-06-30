import Foundation
import XCTest
@testable import ScreenshotToThoughtCore

@MainActor
final class AppModelItemStateTests: XCTestCase {
  func testRefreshItemsIfFeedChangedPicksUpWorkerSourceResolution() async throws {
    let directory = FileManager.default
      .temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let store = FeedStore(appSupportDirectory: directory)
    let item = FeedItem(
      id: "x-post",
      capturedAt: Date(timeIntervalSince1970: 1),
      assetLocalIdentifier: "asset",
      source: .x,
      url: nil,
      title: "Show more",
      summary: "OCR fallback summary",
      extractedText: "Show more\nh100envy @h100envy",
      thumbnailFilename: nil,
      thoughtClassification: .completed(
        isScreenshotOfThought: true,
        category: .technical,
        confidence: 0.9,
        reason: "Technical post.",
        profileMatch: nil,
        whyNot: nil,
        provider: .codex
      )
    )
    try await store.replaceItems([item])

    let model = AppModel(store: store)
    await model.reloadItems()
    XCTAssertEqual(model.items.first?.title, "Show more")

    var resolvedItem = item
    resolvedItem.sourceResolution = .completed(
      url: try XCTUnwrap(URL(string: "https://x.com/h100envy/status/2072026253842841692")),
      title: "PyTorch core engineer at Meta turned CUDA kernel writing into a sport in 13 minutes",
      cleanText: nil,
      visibleText: "h100envy @h100envy · 4h",
      resolvedText: """
      PyTorch core engineer at Meta turned CUDA kernel writing into a sport in 13 minutes

      profile the kernel -> find the bottleneck -> rewrite -> benchmark -> merge the winning code into PyTorch.
      """,
      semanticHTML: """
      <article>
        <h1>PyTorch core engineer at Meta turned CUDA kernel writing into a sport in 13 minutes</h1>
        <p>profile the kernel -&gt; find the bottleneck -&gt; rewrite -&gt; benchmark -&gt; merge the winning code into PyTorch.</p>
      </article>
      """,
      sourceLabel: "X",
      reason: "Exact status resolved by worker.",
      provider: .codex
    )
    try await store.replaceItems([resolvedItem])
    try FileManager.default.setAttributes(
      [.modificationDate: Date(timeIntervalSinceNow: 10)],
      ofItemAtPath: store.feedFileURL.path
    )

    await model.refreshItemsIfFeedChanged()

    let refreshedItem = try XCTUnwrap(model.items.first)
    XCTAssertEqual(refreshedItem.sourceResolution.title, resolvedItem.sourceResolution.title)
    XCTAssertEqual(DetailReaderContent(item: refreshedItem).title, resolvedItem.sourceResolution.title)
    XCTAssertEqual(
      DetailReaderContent(item: refreshedItem).bodyText,
      "profile the kernel -> find the bottleneck -> rewrite -> benchmark -> merge the winning code into PyTorch."
    )
  }

  func testStarHideAndRestoreHiddenItemsPersistThroughStore() async throws {
    let directory = FileManager.default
      .temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let store = FeedStore(appSupportDirectory: directory)
    let item = FeedItem(
      id: "thought",
      capturedAt: Date(timeIntervalSince1970: 1),
      assetLocalIdentifier: "asset",
      source: .web,
      url: URL(string: "https://example.com/article"),
      title: "Research note",
      summary: "A useful technical note.",
      extractedText: "A useful technical note.",
      thumbnailFilename: nil,
      thoughtClassification: .completed(
        isScreenshotOfThought: true,
        category: .research,
        confidence: 0.9,
        reason: "Useful research note.",
        profileMatch: nil,
        whyNot: nil,
        provider: .codex
      )
    )
    try await store.replaceItems([item])

    let model = AppModel(store: store)
    await model.reloadItems()
    await model.toggleStar(item)
    let starredItems = try await store.loadItems()
    XCTAssertEqual(starredItems.first?.isStarred, true)
    XCTAssertNotNil(starredItems.first?.starredAt)

    await model.hide(item)
    let hiddenItems = try await store.loadItems()
    XCTAssertEqual(hiddenItems.first?.isHidden, true)

    await model.restoreHiddenItems()
    let restored = try await store.loadItems().first
    XCTAssertEqual(restored?.isStarred, true)
    XCTAssertNotNil(restored?.starredAt)
    XCTAssertEqual(restored?.isHidden, false)
  }
}
