import Foundation
import XCTest
@testable import ScreenshotToThoughtCore

final class FeedStoreTests: XCTestCase {
  func testUpsertKeepsNewestOrderAndReplacesByID() async throws {
    let directory = FileManager.default
      .temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let store = FeedStore(appSupportDirectory: directory)

    let old = FeedItem(
      id: "same",
      capturedAt: Date(timeIntervalSince1970: 1),
      assetLocalIdentifier: "asset",
      source: .web,
      url: nil,
      title: "Old",
      summary: "Old",
      extractedText: "",
      thumbnailFilename: nil
    )
    let replacement = FeedItem(
      id: "same",
      capturedAt: Date(timeIntervalSince1970: 3),
      assetLocalIdentifier: "asset",
      source: .reddit,
      url: nil,
      title: "New",
      summary: "New",
      extractedText: "",
      thumbnailFilename: nil
    )
    let other = FeedItem(
      id: "other",
      capturedAt: Date(timeIntervalSince1970: 2),
      assetLocalIdentifier: "other-asset",
      source: .web,
      url: nil,
      title: "Other",
      summary: "Other",
      extractedText: "",
      thumbnailFilename: nil
    )

    _ = try await store.upsert([old, other])
    let merged = try await store.upsert([replacement])

    XCTAssertEqual(merged.map(\.id), ["same", "other"])
    XCTAssertEqual(merged.first?.title, "New")
  }

  func testLoadResetsLegacyItemsToPendingAgentJudgment() async throws {
    let directory = FileManager.default
      .temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let store = FeedStore(appSupportDirectory: directory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let legacyJSON = """
    {
      "version": 1,
      "generatedAt": "1970-01-01T00:00:00Z",
      "items": [
        {
          "id": "legacy",
          "createdAt": "1970-01-01T00:00:00Z",
          "capturedAt": "1970-01-01T00:00:00Z",
          "assetLocalIdentifier": "asset",
          "source": "web",
          "url": "https://developer.apple.com/documentation/swiftui",
          "title": "SwiftUI docs",
          "summary": "Old row",
          "extractedText": "SwiftUI architecture documentation async",
          "thumbnailFilename": null
        }
      ]
    }
    """
    try Data(legacyJSON.utf8).write(to: store.feedFileURL)

    let items = try await store.loadItems()
    let persisted = try String(contentsOf: store.feedFileURL, encoding: .utf8)

    XCTAssertEqual(items.count, 1)
    XCTAssertFalse(items[0].isScreenshotOfThought)
    XCTAssertTrue(items[0].isPendingThoughtReview)
    XCTAssertEqual(items[0].thoughtClassification.state, .pending)
    XCTAssertTrue(persisted.contains("thoughtClassification"))
  }

  func testUpsertPrunesThumbnailsForDroppedItems() async throws {
    let directory = FileManager.default
      .temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let store = FeedStore(appSupportDirectory: directory)

    try await store.writeThumbnail(Data("keep".utf8), filename: "keep.jpg")
    try await store.writeThumbnail(Data("drop".utf8), filename: "drop.jpg")

    let keep = FeedItem(
      id: "keep",
      capturedAt: Date(timeIntervalSince1970: 2),
      assetLocalIdentifier: "keep-asset",
      source: .web,
      url: nil,
      title: "Keep",
      summary: "Keep",
      extractedText: "",
      thumbnailFilename: "keep.jpg"
    )
    let drop = FeedItem(
      id: "drop",
      capturedAt: Date(timeIntervalSince1970: 1),
      assetLocalIdentifier: "drop-asset",
      source: .web,
      url: nil,
      title: "Drop",
      summary: "Drop",
      extractedText: "",
      thumbnailFilename: "drop.jpg"
    )

    let items = try await store.upsert([keep, drop], limit: 1)

    XCTAssertEqual(items.map(\.id), ["keep"])
    XCTAssertTrue(FileManager.default.fileExists(atPath: store.thumbnailsDirectory.appendingPathComponent("keep.jpg").path))
    XCTAssertFalse(FileManager.default.fileExists(atPath: store.thumbnailsDirectory.appendingPathComponent("drop.jpg").path))
  }
}
