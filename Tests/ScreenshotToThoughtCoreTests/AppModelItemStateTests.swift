import Foundation
import XCTest
@testable import ScreenshotToThoughtCore

@MainActor
final class AppModelItemStateTests: XCTestCase {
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
