import AppKit
import Foundation
@preconcurrency import Photos

@MainActor
public final class AppModel: ObservableObject {
  @Published public private(set) var items: [FeedItem] = []
  @Published public private(set) var permissions: AppPermissionSnapshot
  @Published public private(set) var scanMessage = "Ready"
  @Published public private(set) var serverMessage = "Timeline offline"
  @Published public private(set) var isScanning = false
  @Published public private(set) var thoughtSettings = ThoughtSettings()
  @Published public private(set) var workerStatus: ThoughtWorkerStatus?
  @Published public private(set) var pendingThoughtJobCount = 0
  @Published public private(set) var downvotedItemIDs: Set<String> = []
  @Published public private(set) var upvotedItemIDs: Set<String> = []

  public let store: FeedStore
  public let feedbackStore: ThoughtFeedbackStore
  public let server: TimelineServer
  public let thoughtQueue: ThoughtClassificationQueue
  private let ingestor: PhotoScreenshotIngestor
  private let maintenance: StorageMaintenance
  private var didStart = false
  private var autoScanTask: Task<Void, Never>?
  private var liveFeedRefreshTask: Task<Void, Never>?
  private var photoChangeObserver: PhotoLibraryChangeObserver?
  private var lastSeenFeedModificationDate: Date?
  private var isReloadingItems = false

  public init(store: FeedStore = FeedStore(), serverPort: UInt16 = 4777) {
    let thoughtQueue = ThoughtClassificationQueue(appSupportDirectory: store.appSupportDirectory)
    self.store = store
    self.feedbackStore = ThoughtFeedbackStore(appSupportDirectory: store.appSupportDirectory)
    self.server = TimelineServer(store: store, port: serverPort)
    self.thoughtQueue = thoughtQueue
    self.ingestor = PhotoScreenshotIngestor(store: store)
    self.maintenance = StorageMaintenance(store: store, queue: thoughtQueue)
    self.permissions = PermissionService.snapshot()
  }

  deinit {
    autoScanTask?.cancel()
    liveFeedRefreshTask?.cancel()
    if let photoChangeObserver {
      PHPhotoLibrary.shared().unregisterChangeObserver(photoChangeObserver)
    }
    server.stop()
  }

  public func start() async {
    guard !didStart else { return }
    didStart = true
    do {
      try server.start()
      serverMessage = server.url.absoluteString
    } catch {
      serverMessage = "Timeline failed: \(error.localizedDescription)"
    }

    loadThoughtSettings()
    await reloadItems()
    refreshWorkerStatus()
    refreshPermissions()
    startAutoScan()
    startLiveFeedRefresh()

    if permissions.photos.state.isReady {
      startPhotoChangeObserver()
      await scanNow()
    }
  }

  public func reloadItems() async {
    guard !isReloadingItems else { return }
    isReloadingItems = true
    defer {
      isReloadingItems = false
      lastSeenFeedModificationDate = feedModificationDate()
    }

    do {
      var loadedItems = try await store.loadItems()
      let latestFeedbackActions = try await feedbackStore.latestActionsByItemID()
      let correctedItems = applyFeedbackCorrections(to: loadedItems, actions: latestFeedbackActions)
      if correctedItems != loadedItems {
        try await store.replaceItems(correctedItems)
        loadedItems = correctedItems
      }
      items = loadedItems
      downvotedItemIDs = Set(latestFeedbackActions
        .filter { $0.value == .thoughtToOther }
        .map(\.key))
      upvotedItemIDs = Set(latestFeedbackActions
        .filter { $0.value == .otherToThought }
        .map(\.key))
      try thoughtQueue.enqueuePendingJobs(for: items, store: store, settings: thoughtSettings)
      try await maintenance.run()
      pendingThoughtJobCount = try thoughtQueue.pendingJobCount()
    } catch {
      scanMessage = "Could not load feed: \(error.localizedDescription)"
    }
  }

  func refreshItemsIfFeedChanged() async {
    refreshWorkerStatus()
    guard let currentModificationDate = feedModificationDate() else {
      lastSeenFeedModificationDate = nil
      return
    }

    guard let lastSeenFeedModificationDate else {
      await reloadItems()
      return
    }

    guard currentModificationDate != lastSeenFeedModificationDate else {
      return
    }
    await reloadItems()
  }

  public func loadThoughtSettings() {
    do {
      thoughtSettings = try thoughtQueue.loadSettings()
      pendingThoughtJobCount = try thoughtQueue.pendingJobCount()
    } catch {
      scanMessage = "Could not load thought settings: \(error.localizedDescription)"
    }
  }

  public func saveThoughtSettings(_ settings: ThoughtSettings) {
    do {
      try thoughtQueue.saveSettings(settings)
      thoughtSettings = try thoughtQueue.loadSettings()
      try thoughtQueue.enqueuePendingJobs(for: items, store: store, settings: thoughtSettings)
      pendingThoughtJobCount = try thoughtQueue.pendingJobCount()
    } catch {
      scanMessage = "Could not save thought settings: \(error.localizedDescription)"
    }
  }

  public func refreshWorkerStatus() {
    do {
      workerStatus = try thoughtQueue.loadStatus()
      pendingThoughtJobCount = try thoughtQueue.pendingJobCount()
    } catch {
      workerStatus = nil
    }
  }

  public func refreshPermissions() {
    permissions = PermissionService.snapshot()
  }

  public func reloadFeedback() async {
    do {
      downvotedItemIDs = try await feedbackStore.thoughtToOtherItemIDs()
      upvotedItemIDs = try await feedbackStore.otherToThoughtItemIDs()
    } catch {
      downvotedItemIDs = []
      upvotedItemIDs = []
    }
  }

  public func isDownvoted(_ item: FeedItem) -> Bool {
    downvotedItemIDs.contains(item.id)
  }

  public func isUpvoted(_ item: FeedItem) -> Bool {
    upvotedItemIDs.contains(item.id)
  }

  public func toggleStar(_ item: FeedItem) async {
    guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
    let previousItems = items
    if items[index].isStarred {
      items[index].isStarred = false
      items[index].starredAt = nil
    } else {
      items[index].isStarred = true
      items[index].starredAt = Date()
    }

    do {
      try await store.replaceItems(items)
    } catch {
      items = previousItems
      scanMessage = "Could not update screenshot: \(error.localizedDescription)"
    }
  }

  public func hide(_ item: FeedItem) async {
    await updateItem(id: item.id) { updated in
      updated.isHidden = true
    }
  }

  public func restoreHiddenItems() async {
    do {
      var updatedItems = try await store.loadItems()
      var didChange = false
      for index in updatedItems.indices where updatedItems[index].isHidden {
        updatedItems[index].isHidden = false
        didChange = true
      }
      guard didChange else {
        scanMessage = "No hidden screenshots to restore."
        return
      }
      try await store.replaceItems(updatedItems)
      await reloadItems()
      scanMessage = "Hidden screenshots restored."
    } catch {
      scanMessage = "Could not restore hidden screenshots: \(error.localizedDescription)"
    }
  }

  public func markThoughtAsOther(_ item: FeedItem) async {
    guard !downvotedItemIDs.contains(item.id) else { return }
    do {
      let event = ThoughtFeedbackEvent(
        itemID: item.id,
        action: .thoughtToOther,
        itemTitle: item.title,
        thumbnailFilename: item.thumbnailFilename,
        classificationSnapshot: item.thoughtClassification
      )
      try await feedbackStore.append(event)
      await reloadItems()
      scanMessage = "Feedback saved: this belongs in Other Screenshots."
    } catch {
      scanMessage = "Could not save feedback: \(error.localizedDescription)"
    }
  }

  private func updateItem(id: String, mutate: (inout FeedItem) -> Void) async {
    do {
      var updatedItems = try await store.loadItems()
      guard let index = updatedItems.firstIndex(where: { $0.id == id }) else { return }
      mutate(&updatedItems[index])
      try await store.replaceItems(updatedItems)
      await reloadItems()
    } catch {
      scanMessage = "Could not update screenshot: \(error.localizedDescription)"
    }
  }

  public func markOtherAsThought(_ item: FeedItem) async {
    guard !upvotedItemIDs.contains(item.id) else { return }
    do {
      let event = ThoughtFeedbackEvent(
        itemID: item.id,
        action: .otherToThought,
        itemTitle: item.title,
        thumbnailFilename: item.thumbnailFilename,
        classificationSnapshot: item.thoughtClassification
      )
      try await feedbackStore.append(event)
      await reloadItems()
      scanMessage = "Feedback saved: this belongs in Screenshots of Thought."
    } catch {
      scanMessage = "Could not save feedback: \(error.localizedDescription)"
    }
  }

  public func requestPhotos() async {
    _ = await PermissionService.requestPhotosAndGuide()
    refreshPermissions()
    if permissions.photos.state.isReady {
      startPhotoChangeObserver()
      await scanNow()
    }
  }

  public func openPhotosSettings() {
    PermissionService.openPhotosSettings()
  }

  public func scanNow() async {
    guard !isScanning else { return }
    refreshPermissions()
    guard permissions.photos.state.isReady else {
      scanMessage = "Photos permission is required."
      return
    }

    isScanning = true
    defer { isScanning = false }

    do {
      let result = try await ingestor.scan()
      scanMessage = result.message
      await reloadItems()
      refreshPermissions()
    } catch {
      scanMessage = "Scan failed: \(error.localizedDescription)"
    }
  }

  public func openTimeline() {
    NSWorkspace.shared.open(server.url)
  }

  public func openInPhotos(_ item: FeedItem) {
    guard let identifier = item.assetLocalIdentifier else {
      scanMessage = "Original Photos item is not available."
      return
    }

    let assets = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil)
    guard let asset = assets.firstObject,
          let assetUUID = Self.photosUUID(from: asset.localIdentifier) else {
      scanMessage = "Original Photos item is not available."
      return
    }

    if let photosURL = URL(string: "photos://asset?identifier=\(assetUUID)"),
       NSWorkspace.shared.open(photosURL) {
      return
    }

    if let photosAppURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Photos") {
      NSWorkspace.shared.open(photosAppURL)
    }
    scanMessage = "Could not reveal the screenshot in Photos."
  }

  public func revealDataFolder() {
    NSWorkspace.shared.activateFileViewerSelecting([store.appSupportDirectory])
  }

  public func thumbnailURL(for item: FeedItem) -> URL? {
    store.thumbnailURL(filename: item.thumbnailFilename)
  }

  private func startAutoScan() {
    guard autoScanTask == nil else { return }
    autoScanTask = Task { @MainActor [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(300))
        await self?.scanNow()
      }
    }
  }

  private func startLiveFeedRefresh() {
    guard liveFeedRefreshTask == nil else { return }
    liveFeedRefreshTask = Task { @MainActor [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(1))
        await self?.refreshItemsIfFeedChanged()
      }
    }
  }

  private func startPhotoChangeObserver() {
    guard photoChangeObserver == nil else { return }
    let observer = PhotoLibraryChangeObserver { [weak self] in
      Task { @MainActor [weak self] in
        await self?.scanNow()
      }
    }
    PHPhotoLibrary.shared().register(observer)
    photoChangeObserver = observer
  }

  private static func photosUUID(from localIdentifier: String?) -> String? {
    localIdentifier?
      .split(separator: "/")
      .first
      .map(String.init)
  }

  private func feedModificationDate() -> Date? {
    let attributes = try? FileManager.default.attributesOfItem(atPath: store.feedFileURL.path)
    return attributes?[.modificationDate] as? Date
  }

  private func applyFeedbackCorrections(
    to items: [FeedItem],
    actions: [String: ThoughtFeedbackAction]
  ) -> [FeedItem] {
    items.map { item in
      guard let action = actions[item.id] else { return item }
      var corrected = item
      switch action {
      case .thoughtToOther:
        guard item.isScreenshotOfThought else { return item }
        corrected.thoughtClassification = ScreenshotThoughtClassification(
          state: .completed,
          isScreenshotOfThought: false,
          category: .notThought,
          confidence: 1,
          reason: "User corrected this into Other Screenshots.",
          whyNot: "User downvoted this item after it was classified as Screenshots of Thought.",
          judgedAt: Date()
        )
      case .otherToThought:
        guard !item.isScreenshotOfThought && !item.isPendingThoughtReview else { return item }
        corrected.thoughtClassification = ScreenshotThoughtClassification(
          state: .completed,
          isScreenshotOfThought: true,
          category: item.thoughtClassification.category == .notThought ? .reference : item.thoughtClassification.category,
          confidence: 1,
          reason: "User corrected this into Screenshots of Thought.",
          profileMatch: "User explicitly marked this screenshot as worth keeping.",
          judgedAt: Date()
        )
      }
      return corrected
    }
  }
}

private final class PhotoLibraryChangeObserver: NSObject, PHPhotoLibraryChangeObserver {
  private let onChange: @Sendable () -> Void

  init(onChange: @escaping @Sendable () -> Void) {
    self.onChange = onChange
  }

  func photoLibraryDidChange(_ changeInstance: PHChange) {
    onChange()
  }
}
