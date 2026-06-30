import Foundation
import XCTest
@testable import ScreenshotToThoughtCore

final class ThoughtPromptLearningStoreTests: XCTestCase {
  func testTracksUnappliedFeedbackEventsAndMarksThemApplied() throws {
    let directory = FileManager.default
      .temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let store = ThoughtPromptLearningStore(appSupportDirectory: directory)
    let event = ThoughtFeedbackEvent(
      id: "feedback-1",
      createdAt: Date(timeIntervalSince1970: 1),
      itemID: "item-1",
      action: .thoughtToOther,
      itemTitle: "Item",
      thumbnailFilename: "item.jpg",
      classificationSnapshot: .completed(
        isScreenshotOfThought: true,
        category: .technical,
        confidence: 0.8,
        reason: "Old reason",
        profileMatch: "Old match",
        whyNot: nil,
        provider: .codex
      )
    )

    XCTAssertEqual(try store.unappliedEvents(from: [event]).map(\.id), ["feedback-1"])

    let updated = try store.markApplied(
      eventIDs: ["feedback-1"],
      rationale: "Learned a stricter rule.",
      now: Date(timeIntervalSince1970: 2)
    )

    XCTAssertEqual(updated.appliedFeedbackEventIDs, ["feedback-1"])
    XCTAssertEqual(updated.revision, 1)
    XCTAssertEqual(updated.lastRationale, "Learned a stricter rule.")
    XCTAssertTrue(try store.unappliedEvents(from: [event]).isEmpty)
  }
}
