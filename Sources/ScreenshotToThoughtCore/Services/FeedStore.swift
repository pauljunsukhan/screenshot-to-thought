import Darwin
import Foundation

public actor FeedStore {
  public static let defaultItemLimit = 500
  public static let sharedAppSupportDirectory = realHomeDirectory()
    .appendingPathComponent(".screenshot-to-thought", isDirectory: true)
  public static let legacySharedAppSupportDirectory = realHomeDirectory()
    .appendingPathComponent("Library/Application Support/ScreenshotToThought", isDirectory: true)
  public static let legacySandboxAppSupportDirectory = realHomeDirectory()
    .appendingPathComponent("Library/Containers/com.hapticasensorics.ScreenshotToThought.dev/Data/Library/Application Support/ScreenshotToThought", isDirectory: true)

  public nonisolated let appSupportDirectory: URL
  public nonisolated let thumbnailsDirectory: URL
  public nonisolated let feedFileURL: URL
  private let migratesLegacySandboxData: Bool

  public init(appSupportDirectory: URL? = nil, migratesLegacySandboxData: Bool = true) {
    let baseDirectory = appSupportDirectory
      ?? ProcessInfo.processInfo.environment["SCREENSHOT_TO_THOUGHT_APP_SUPPORT"].map(URL.init(fileURLWithPath:))
      ?? FeedStore.sharedAppSupportDirectory
    self.appSupportDirectory = baseDirectory
    self.thumbnailsDirectory = baseDirectory.appendingPathComponent("thumbnails", isDirectory: true)
    self.feedFileURL = baseDirectory.appendingPathComponent("feed.json")
    self.migratesLegacySandboxData = migratesLegacySandboxData
  }

  public func loadItems() throws -> [FeedItem] {
    try ensureDirectories()
    guard FileManager.default.fileExists(atPath: feedFileURL.path) else {
      return []
    }
    let data = try Data(contentsOf: feedFileURL)
    let document = try decoder().decode(FeedDocument.self, from: data)
    let items = normalizeStoredItems(document.items).sorted { $0.capturedAt > $1.capturedAt }
    if items != document.items {
      try writeDocument(items)
    }
    return items
  }

  public func replaceItems(_ items: [FeedItem]) throws {
    try ensureDirectories()
    try writeDocument(items)
  }

  @discardableResult
  public func upsert(_ newItems: [FeedItem], limit: Int = FeedStore.defaultItemLimit) throws -> [FeedItem] {
    var byID = Dictionary(uniqueKeysWithValues: try loadItems().map { ($0.id, $0) })
    for item in newItems {
      byID[item.id] = item
    }
    let merged = Array(byID.values)
      .sorted { $0.capturedAt > $1.capturedAt }
      .prefix(limit)
    let items = Array(merged)
    try replaceItems(items)
    try pruneUnreferencedThumbnails(keeping: items)
    return items
  }

  public func existingAssetIdentifiers() throws -> Set<String> {
    Set(try loadItems().compactMap(\.assetLocalIdentifier))
  }

  public func writeThumbnail(_ data: Data, filename: String) throws {
    try ensureDirectories()
    try data.write(to: thumbnailsDirectory.appendingPathComponent(filename), options: .atomic)
  }

  @discardableResult
  public func pruneUnreferencedThumbnails(keeping items: [FeedItem]) throws -> Int {
    try ensureDirectories()
    let referenced = Set(items.compactMap(\.thumbnailFilename))
    let urls = try FileManager.default.contentsOfDirectory(
      at: thumbnailsDirectory,
      includingPropertiesForKeys: nil,
      options: [.skipsHiddenFiles]
    )

    var removed = 0
    for url in urls where isManagedThumbnail(url) && !referenced.contains(url.lastPathComponent) {
      try FileManager.default.removeItem(at: url)
      removed += 1
    }
    return removed
  }

  public nonisolated func thumbnailURL(filename: String?) -> URL? {
    guard let filename, !filename.isEmpty else { return nil }
    return thumbnailsDirectory.appendingPathComponent(filename)
  }

  private func ensureDirectories() throws {
    try migrateLegacySandboxDataIfNeeded()
    try FileManager.default.createDirectory(at: appSupportDirectory, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: thumbnailsDirectory, withIntermediateDirectories: true)
    chmod(appSupportDirectory.path, 0o700)
    chmod(thumbnailsDirectory.path, 0o700)
  }

  private func migrateLegacySandboxDataIfNeeded() throws {
    guard migratesLegacySandboxData else { return }
    guard appSupportDirectory.path == FeedStore.sharedAppSupportDirectory.path else { return }
    let fileManager = FileManager.default
    guard !fileManager.fileExists(atPath: feedFileURL.path) else {
      return
    }
    let legacyDirectory = [
      FeedStore.legacySandboxAppSupportDirectory,
      FeedStore.legacySharedAppSupportDirectory
    ].first(
      where: { fileManager.fileExists(atPath: $0.appendingPathComponent("feed.json").path) }
    )
    guard let legacyDirectory else { return }
    try fileManager.createDirectory(at: appSupportDirectory, withIntermediateDirectories: true)
    try copyContents(from: legacyDirectory, to: appSupportDirectory)
  }

  private func copyContents(from sourceDirectory: URL, to destinationDirectory: URL) throws {
    let fileManager = FileManager.default
    let urls = try fileManager.contentsOfDirectory(
      at: sourceDirectory,
      includingPropertiesForKeys: nil,
      options: [.skipsHiddenFiles]
    )
    for sourceURL in urls {
      let destinationURL = destinationDirectory.appendingPathComponent(sourceURL.lastPathComponent)
      let isDirectory = (try? sourceURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
      if isDirectory {
        try fileManager.createDirectory(at: destinationURL, withIntermediateDirectories: true)
        try copyContents(from: sourceURL, to: destinationURL)
        continue
      }
      if fileManager.fileExists(atPath: destinationURL.path) {
        continue
      }
      try fileManager.copyItem(at: sourceURL, to: destinationURL)
    }
  }

  private nonisolated func isManagedThumbnail(_ url: URL) -> Bool {
    ["jpg", "jpeg", "png", "heic"].contains(url.pathExtension.lowercased())
  }

  private nonisolated static func realHomeDirectory() -> URL {
    if let pw = getpwuid(getuid()), let home = pw.pointee.pw_dir {
      return URL(fileURLWithPath: String(cString: home), isDirectory: true)
    }
    return FileManager.default.homeDirectoryForCurrentUser
  }

  private func normalizeStoredItems(_ items: [FeedItem]) -> [FeedItem] {
    items.map { item in
      var normalized = item
      let safeTitle = SensitiveTitleFilter.sanitizedTitle(item.title, context: item.extractedText)
      if safeTitle != item.title {
        normalized.title = safeTitle
      }
      if normalized.thoughtClassification.version < ScreenshotThoughtClassification.currentVersion {
        normalized.thoughtClassification = .pending(reason: "Awaiting Codex or Claude Code image judgment.")
      }
      return normalized
    }
  }

  private func writeDocument(_ items: [FeedItem]) throws {
    let sorted = normalizeStoredItems(items).sorted { $0.capturedAt > $1.capturedAt }
    let document = FeedDocument(items: sorted)
    let data = try encoder().encode(document)
    try data.write(to: feedFileURL, options: .atomic)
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
