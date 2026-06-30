import Foundation

public struct StorageMaintenancePolicy: Equatable, Sendable {
  public var archivedJobRetention: TimeInterval
  public var maximumArchivedJobsPerState: Int

  public init(
    archivedJobRetention: TimeInterval = 30 * 24 * 60 * 60,
    maximumArchivedJobsPerState: Int = 250
  ) {
    self.archivedJobRetention = archivedJobRetention
    self.maximumArchivedJobsPerState = maximumArchivedJobsPerState
  }
}

public struct StorageMaintenanceReport: Equatable, Sendable {
  public var removedThumbnails: Int
  public var removedQueueJobs: ThoughtClassificationQueuePruneResult

  public var removedTotal: Int {
    removedThumbnails + removedQueueJobs.removedTotal
  }
}

public struct StorageMaintenance: Sendable {
  public var store: FeedStore
  public var queue: ThoughtClassificationQueue
  public var policy: StorageMaintenancePolicy

  public init(
    store: FeedStore,
    queue: ThoughtClassificationQueue,
    policy: StorageMaintenancePolicy = StorageMaintenancePolicy()
  ) {
    self.store = store
    self.queue = queue
    self.policy = policy
  }

  @discardableResult
  public func run(now: Date = Date()) async throws -> StorageMaintenanceReport {
    let items = try await store.loadItems()
    let removedThumbnails = try await store.pruneUnreferencedThumbnails(keeping: items)
    let removedQueueJobs = try queue.prune(
      keepingItemIDs: Set(items.map(\.id)),
      now: now,
      archiveRetention: policy.archivedJobRetention,
      maximumArchiveFilesPerState: policy.maximumArchivedJobsPerState
    )
    return StorageMaintenanceReport(
      removedThumbnails: removedThumbnails,
      removedQueueJobs: removedQueueJobs
    )
  }
}
