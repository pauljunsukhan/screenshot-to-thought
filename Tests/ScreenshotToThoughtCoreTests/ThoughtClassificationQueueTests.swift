import Foundation
import XCTest
@testable import ScreenshotToThoughtCore

final class ThoughtClassificationQueueTests: XCTestCase {
  func testEnqueuesPendingImageJobsWithTasteProfile() async throws {
    let directory = FileManager.default
      .temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let store = FeedStore(appSupportDirectory: directory)
    let queue = ThoughtClassificationQueue(appSupportDirectory: directory)
    let settings = ThoughtSettings(
      preferredProvider: .claudeCode,
      tasteProfile: "Personal taste profile"
    )
    try await store.writeThumbnail(Data("image".utf8), filename: "thumb.jpg")

    let item = FeedItem(
      id: "pending",
      capturedAt: Date(timeIntervalSince1970: 0),
      assetLocalIdentifier: "asset",
      source: .web,
      url: nil,
      title: "Pending",
      summary: "Pending",
      extractedText: "",
      thumbnailFilename: "thumb.jpg",
      thoughtClassification: .pending()
    )

    let count = try queue.enqueuePendingJobs(for: [item], store: store, settings: settings)
    let jobs = try queue.pendingJobs()

    XCTAssertEqual(count, 1)
    XCTAssertEqual(jobs.count, 1)
    XCTAssertEqual(jobs[0].preferredProvider, .claudeCode)
    XCTAssertEqual(jobs[0].tasteProfile, "Personal taste profile")
    XCTAssertEqual(jobs[0].itemID, "pending")
  }

  func testPrunesOrphanedPendingJobsAndOldArchiveFiles() async throws {
    let directory = FileManager.default
      .temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let store = FeedStore(appSupportDirectory: directory)
    let queue = ThoughtClassificationQueue(appSupportDirectory: directory)
    let settings = ThoughtSettings()

    try await store.writeThumbnail(Data("keep".utf8), filename: "keep.jpg")
    try await store.writeThumbnail(Data("orphan".utf8), filename: "orphan.jpg")

    let keep = FeedItem(
      id: "keep",
      capturedAt: Date(timeIntervalSince1970: 0),
      assetLocalIdentifier: "keep-asset",
      source: .web,
      url: nil,
      title: "Keep",
      summary: "Keep",
      extractedText: "",
      thumbnailFilename: "keep.jpg",
      thoughtClassification: .pending()
    )
    let orphan = FeedItem(
      id: "orphan",
      capturedAt: Date(timeIntervalSince1970: 0),
      assetLocalIdentifier: "orphan-asset",
      source: .web,
      url: nil,
      title: "Orphan",
      summary: "Orphan",
      extractedText: "",
      thumbnailFilename: "orphan.jpg",
      thoughtClassification: .pending()
    )
    try queue.enqueuePendingJobs(for: [keep, orphan], store: store, settings: settings)

    let completedOld = queue.completedDirectory.appendingPathComponent("old-1.json")
    let completedNewer = queue.completedDirectory.appendingPathComponent("newer-1.json")
    let completedNewest = queue.completedDirectory.appendingPathComponent("newest-1.json")
    let failedOld = queue.failedDirectory.appendingPathComponent("failed-old-1.json")
    let failedNewest = queue.failedDirectory.appendingPathComponent("failed-newest-1.json")
    try FileManager.default.createDirectory(at: queue.completedDirectory, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: queue.failedDirectory, withIntermediateDirectories: true)
    for url in [completedOld, completedNewer, completedNewest, failedOld, failedNewest] {
      try Data("{}".utf8).write(to: url)
    }
    try setModifiedAt(Date(timeIntervalSince1970: 100), url: completedOld)
    try setModifiedAt(Date(timeIntervalSince1970: 900), url: completedNewer)
    try setModifiedAt(Date(timeIntervalSince1970: 1000), url: completedNewest)
    try setModifiedAt(Date(timeIntervalSince1970: 100), url: failedOld)
    try setModifiedAt(Date(timeIntervalSince1970: 1000), url: failedNewest)

    let report = try queue.prune(
      keepingItemIDs: ["keep"],
      now: Date(timeIntervalSince1970: 2000),
      archiveRetention: 1500,
      maximumArchiveFilesPerState: 1
    )

    XCTAssertEqual(report.removedPendingJobs, 1)
    XCTAssertEqual(report.removedCompletedJobs, 2)
    XCTAssertEqual(report.removedFailedJobs, 1)
    XCTAssertTrue(FileManager.default.fileExists(atPath: queue.pendingDirectory.appendingPathComponent("keep.json").path))
    XCTAssertFalse(FileManager.default.fileExists(atPath: queue.pendingDirectory.appendingPathComponent("orphan.json").path))
    XCTAssertFalse(FileManager.default.fileExists(atPath: completedOld.path))
    XCTAssertFalse(FileManager.default.fileExists(atPath: completedNewer.path))
    XCTAssertTrue(FileManager.default.fileExists(atPath: completedNewest.path))
    XCTAssertFalse(FileManager.default.fileExists(atPath: failedOld.path))
    XCTAssertTrue(FileManager.default.fileExists(atPath: failedNewest.path))
  }

  private func setModifiedAt(_ date: Date, url: URL) throws {
    try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
  }
}
