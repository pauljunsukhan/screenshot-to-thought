import Foundation
import XCTest
@testable import ScreenshotToThoughtCore

final class ThoughtFeedbackStoreTests: XCTestCase {
  func testAppendsAndReloadsCorrectionEvents() async throws {
    let directory = FileManager.default
      .temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let store = ThoughtFeedbackStore(appSupportDirectory: directory)
    try await store.append(makeEvent(itemID: "thought-1", action: .thoughtToOther, title: "Useful but wrong"))
    try await store.append(makeEvent(itemID: "other-1", action: .otherToThought, title: "Filtered but useful"))

    let reloaded = ThoughtFeedbackStore(appSupportDirectory: directory)
    let events = try await reloaded.events()
    let downvotedIDs = try await reloaded.downvotedItemIDs()
    let upvotedIDs = try await reloaded.otherToThoughtItemIDs()

    XCTAssertEqual(events.map(\.itemID), ["thought-1", "other-1"])
    XCTAssertEqual(downvotedIDs, ["thought-1"])
    XCTAssertEqual(upvotedIDs, ["other-1"])
    XCTAssertTrue(FileManager.default.fileExists(atPath: reloaded.eventsURL.path))
  }

  func testDecodesLegacyNotSuitableAsThoughtToOther() throws {
    let json = """
    {
      "id": "legacy",
      "createdAt": "1970-01-01T00:00:00Z",
      "itemID": "legacy-item",
      "action": "notSuitable",
      "itemTitle": "Legacy",
      "thumbnailFilename": null,
      "classificationSnapshot": {
        "state": "completed",
        "isScreenshotOfThought": true,
        "category": "learning",
        "confidence": 0.9,
        "reason": "Initial agent accepted it.",
        "profileMatch": "Looked useful.",
        "whyNot": null,
        "provider": "codex",
        "model": "test",
        "judgedAt": "1970-01-01T00:00:00Z",
        "version": 2
      }
    }
    """

    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let event = try decoder.decode(ThoughtFeedbackEvent.self, from: Data(json.utf8))

    XCTAssertEqual(event.action, .thoughtToOther)
  }

  private func makeEvent(itemID: String, action: ThoughtFeedbackAction, title: String) -> ThoughtFeedbackEvent {
    ThoughtFeedbackEvent(
      createdAt: Date(timeIntervalSince1970: 100),
      itemID: itemID,
      action: action,
      itemTitle: title,
      thumbnailFilename: "\(itemID).jpg",
      classificationSnapshot: .completed(
        isScreenshotOfThought: true,
        category: .learning,
        confidence: 0.9,
        reason: "Initial agent accepted it.",
        profileMatch: "Looked like learning material.",
        whyNot: nil,
        provider: .codex,
        model: "test"
      )
    )
  }
}
