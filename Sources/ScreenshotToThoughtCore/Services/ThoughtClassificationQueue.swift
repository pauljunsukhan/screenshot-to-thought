import Foundation

public struct ThoughtClassificationQueuePruneResult: Equatable, Sendable {
  public var removedPendingJobs: Int
  public var removedCompletedJobs: Int
  public var removedFailedJobs: Int

  public var removedTotal: Int {
    removedPendingJobs + removedCompletedJobs + removedFailedJobs
  }
}

public struct ThoughtClassificationQueue: Sendable {
  public let appSupportDirectory: URL

  public var settingsURL: URL {
    appSupportDirectory.appendingPathComponent("thought-settings.json")
  }

  public var statusURL: URL {
    appSupportDirectory.appendingPathComponent("thought-worker-status.json")
  }

  public var rootDirectory: URL {
    appSupportDirectory.appendingPathComponent("thought-classification", isDirectory: true)
  }

  public var pendingDirectory: URL {
    rootDirectory.appendingPathComponent("pending", isDirectory: true)
  }

  public var completedDirectory: URL {
    rootDirectory.appendingPathComponent("completed", isDirectory: true)
  }

  public var failedDirectory: URL {
    rootDirectory.appendingPathComponent("failed", isDirectory: true)
  }

  public init(appSupportDirectory: URL) {
    self.appSupportDirectory = appSupportDirectory
  }

  public func loadSettings() throws -> ThoughtSettings {
    try ensureDirectories()
    guard FileManager.default.fileExists(atPath: settingsURL.path) else {
      let settings = ThoughtSettings()
      try saveSettings(settings)
      return settings
    }
    let data = try Data(contentsOf: settingsURL)
    return try decoder().decode(ThoughtSettings.self, from: data)
  }

  public func saveSettings(_ settings: ThoughtSettings) throws {
    try ensureDirectories()
    var updated = settings
    updated.updatedAt = Date()
    let data = try encoder().encode(updated)
    try data.write(to: settingsURL, options: .atomic)
    try refreshPendingJobs(with: updated)
  }

  public func loadStatus() throws -> ThoughtWorkerStatus? {
    guard FileManager.default.fileExists(atPath: statusURL.path) else {
      return nil
    }
    let data = try Data(contentsOf: statusURL)
    return try decoder().decode(ThoughtWorkerStatus.self, from: data)
  }

  public func saveStatus(_ status: ThoughtWorkerStatus) throws {
    try ensureDirectories()
    let data = try encoder().encode(status)
    try data.write(to: statusURL, options: .atomic)
  }

  @discardableResult
  public func enqueuePendingJobs(for items: [FeedItem], store: FeedStore, settings: ThoughtSettings) throws -> Int {
    try ensureDirectories()
    var count = 0
    for item in items where item.needsThoughtClassification {
      guard let imageURL = store.thumbnailURL(filename: item.thumbnailFilename) else {
        continue
      }
      guard FileManager.default.fileExists(atPath: imageURL.path) else {
        continue
      }

      let jobURL = pendingDirectory.appendingPathComponent("\(item.id).json")
      if FileManager.default.fileExists(atPath: jobURL.path) {
        continue
      }

      let job = ThoughtClassificationJob(
        id: item.id,
        itemID: item.id,
        imagePath: imageURL.path,
        preferredProvider: settings.preferredProvider,
        tasteProfile: settings.tasteProfile
      )
      let data = try encoder().encode(job)
      try data.write(to: jobURL, options: .atomic)
      count += 1
    }
    return count
  }

  public func pendingJobs(limit: Int? = nil) throws -> [ThoughtClassificationJob] {
    try ensureDirectories()
    let sorted = try pendingJobFileURLs()
    let selected = limit.map { Array(sorted.prefix($0)) } ?? sorted
    var jobs: [ThoughtClassificationJob] = []
    for url in selected {
      guard let data = try? Data(contentsOf: url),
            let job = try? decoder().decode(ThoughtClassificationJob.self, from: data) else {
        continue
      }
      jobs.append(job)
    }
    return jobs
  }

  public func pendingJobCount() throws -> Int {
    try ensureDirectories()
    return try pendingJobFileURLs().count
  }

  public func markCompleted(job: ThoughtClassificationJob) throws {
    try removeArchivedCopies(for: job, in: failedDirectory)
    try move(job: job, to: completedDirectory)
  }

  public func markFailed(job: ThoughtClassificationJob) throws {
    try move(job: job, to: failedDirectory)
  }

  @discardableResult
  public func prune(
    keepingItemIDs itemIDs: Set<String>,
    now: Date = Date(),
    archiveRetention: TimeInterval = 30 * 24 * 60 * 60,
    maximumArchiveFilesPerState: Int = 250
  ) throws -> ThoughtClassificationQueuePruneResult {
    try ensureDirectories()
    let removedPending = try prunePendingJobs(keepingItemIDs: itemIDs)
    let cutoff = now.addingTimeInterval(-archiveRetention)
    let removedCompleted = try pruneArchivedJobs(
      in: completedDirectory,
      olderThan: cutoff,
      maximumCount: maximumArchiveFilesPerState
    )
    let removedFailed = try pruneArchivedJobs(
      in: failedDirectory,
      olderThan: cutoff,
      maximumCount: maximumArchiveFilesPerState
    )
    return ThoughtClassificationQueuePruneResult(
      removedPendingJobs: removedPending,
      removedCompletedJobs: removedCompleted,
      removedFailedJobs: removedFailed
    )
  }

  private func move(job: ThoughtClassificationJob, to directory: URL) throws {
    try ensureDirectories()
    let source = pendingDirectory.appendingPathComponent("\(job.id).json")
    let destination = directory.appendingPathComponent("\(job.id)-\(Int(Date().timeIntervalSince1970)).json")
    guard FileManager.default.fileExists(atPath: source.path) else { return }
    try FileManager.default.moveItem(at: source, to: destination)
  }

  private func removeArchivedCopies(for job: ThoughtClassificationJob, in directory: URL) throws {
    try ensureDirectories()
    let urls = try FileManager.default.contentsOfDirectory(
      at: directory,
      includingPropertiesForKeys: nil,
      options: [.skipsHiddenFiles]
    )
    for url in urls where url.pathExtension == "json" && url.lastPathComponent.hasPrefix("\(job.id)-") {
      try? FileManager.default.removeItem(at: url)
    }
  }

  private func prunePendingJobs(keepingItemIDs itemIDs: Set<String>) throws -> Int {
    var removed = 0
    for url in try pendingJobFileURLs() {
      let id = url.deletingPathExtension().lastPathComponent
      guard !itemIDs.contains(id) else { continue }
      try FileManager.default.removeItem(at: url)
      removed += 1
    }
    return removed
  }

  private func pruneArchivedJobs(in directory: URL, olderThan cutoff: Date, maximumCount: Int) throws -> Int {
    let urls = try FileManager.default.contentsOfDirectory(
      at: directory,
      includingPropertiesForKeys: [.contentModificationDateKey],
      options: [.skipsHiddenFiles]
    )
    let archived = urls
      .filter { $0.pathExtension == "json" }
      .map { ArchivedJobFile(url: $0, modifiedAt: modificationDate(for: $0)) }
      .sorted { $0.modifiedAt > $1.modifiedAt }

    let stale = archived.filter { $0.modifiedAt < cutoff }
    let overflow = maximumCount >= 0 ? archived.dropFirst(maximumCount) : archived[...]
    var removedURLs = Set(stale.map(\.url))
    removedURLs.formUnion(overflow.map(\.url))

    var removed = 0
    for url in removedURLs {
      try? FileManager.default.removeItem(at: url)
      removed += 1
    }
    return removed
  }

  private func modificationDate(for url: URL) -> Date {
    let values = try? url.resourceValues(forKeys: [.contentModificationDateKey])
    return values?.contentModificationDate ?? .distantPast
  }

  private func ensureDirectories() throws {
    try FileManager.default.createDirectory(at: appSupportDirectory, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: pendingDirectory, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: completedDirectory, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: failedDirectory, withIntermediateDirectories: true)
  }

  private func pendingJobFileURLs() throws -> [URL] {
    let urls = try FileManager.default.contentsOfDirectory(
      at: pendingDirectory,
      includingPropertiesForKeys: nil,
      options: [.skipsHiddenFiles]
    )
    return urls
      .filter { $0.pathExtension == "json" }
      .sorted { $0.lastPathComponent < $1.lastPathComponent }
  }

  private func refreshPendingJobs(with settings: ThoughtSettings) throws {
    for url in try pendingJobFileURLs() {
      guard let data = try? Data(contentsOf: url),
            var job = try? decoder().decode(ThoughtClassificationJob.self, from: data) else {
        continue
      }
      job.preferredProvider = settings.preferredProvider
      job.tasteProfile = settings.tasteProfile
      let updated = try encoder().encode(job)
      try updated.write(to: url, options: .atomic)
    }
  }

  private func encoder() -> JSONEncoder {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    encoder.dateEncodingStrategy = .iso8601
    return encoder
  }

  private func decoder() -> JSONDecoder {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return decoder
  }
}

private struct ArchivedJobFile {
  var url: URL
  var modifiedAt: Date
}
