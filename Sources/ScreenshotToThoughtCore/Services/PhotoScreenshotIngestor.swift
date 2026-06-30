import AppKit
import Foundation
@preconcurrency import Photos

public actor PhotoScreenshotIngestor {
  private let store: FeedStore
  private let imageManager = PHCachingImageManager()

  public init(store: FeedStore) {
    self.store = store
  }

  public func scan(limit: Int = 80) async throws -> ScanResult {
    guard PermissionService.currentPhotosState().isReady else {
      return ScanResult(
        inspectedCount: 0,
        importedCount: 0,
        skippedExistingCount: 0,
        failedCount: 0,
        message: "Photos permission is required before scanning."
      )
    }

    let existingIdentifiers = try await store.existingAssetIdentifiers()
    let assets = fetchRecentScreenshotAssets(limit: limit)
    var imported: [FeedItem] = []
    var skippedExistingCount = 0
    var failedCount = 0

    for asset in assets {
      if existingIdentifiers.contains(asset.localIdentifier) {
        skippedExistingCount += 1
        continue
      }
      do {
        guard let item = try await buildItem(from: asset) else {
          failedCount += 1
          continue
        }
        imported.append(item)
      } catch {
        failedCount += 1
      }
    }

    if !imported.isEmpty {
      _ = try await store.upsert(imported)
    }

    return ScanResult(
      inspectedCount: assets.count,
      importedCount: imported.count,
      skippedExistingCount: skippedExistingCount,
      failedCount: failedCount,
      message: scanMessage(imported: imported.count, failed: failedCount, inspected: assets.count)
    )
  }

  private func fetchRecentScreenshotAssets(limit: Int) -> [PHAsset] {
    let options = PHFetchOptions()
    options.fetchLimit = limit
    options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
    options.predicate = NSPredicate(
      format: "((mediaSubtype & %d) != 0)",
      PHAssetMediaSubtype.photoScreenshot.rawValue
    )

    let fetchResult = PHAsset.fetchAssets(with: .image, options: options)
    var assets: [PHAsset] = []
    assets.reserveCapacity(fetchResult.count)
    fetchResult.enumerateObjects { asset, _, _ in
      assets.append(asset)
    }
    return assets
  }

  private func buildItem(from asset: PHAsset) async throws -> FeedItem? {
    guard let image = await requestImage(for: asset), let cgImage = image.processingCGImage() else {
      return nil
    }

    let text = (try? OCRService.recognizeText(in: cgImage)) ?? ""
    let links = LinkExtractor.links(in: text)
    let bestLink = links.first
    let source = LinkExtractor.source(for: text, bestLink: bestLink)
    let id = StableID.make(asset.localIdentifier)
    let thumbnailFilename = "\(id).jpg"

    if let data = image.jpegData() {
      try await store.writeThumbnail(data, filename: thumbnailFilename)
    }

    return FeedItem(
      id: id,
      capturedAt: asset.creationDate ?? Date(),
      assetLocalIdentifier: asset.localIdentifier,
      source: source,
      url: bestLink?.url,
      title: SummaryBuilder.title(from: text, link: bestLink),
      summary: SummaryBuilder.summary(from: text, link: bestLink, source: source),
      extractedText: text,
      thumbnailFilename: thumbnailFilename,
      thoughtClassification: .pending()
    )
  }

  private func requestImage(for asset: PHAsset) async -> NSImage? {
    await withCheckedContinuation { continuation in
      let options = PHImageRequestOptions()
      options.deliveryMode = .highQualityFormat
      options.resizeMode = .fast
      options.isNetworkAccessAllowed = true

      let targetSize = CGSize(width: 1400, height: 1400)
      var didResume = false
      imageManager.requestImage(
        for: asset,
        targetSize: targetSize,
        contentMode: .aspectFit,
        options: options
      ) { image, info in
        if let degraded = info?[PHImageResultIsDegradedKey] as? Bool, degraded {
          return
        }
        guard !didResume else { return }
        didResume = true
        continuation.resume(returning: image)
      }
    }
  }

  private func scanMessage(imported: Int, failed: Int, inspected: Int) -> String {
    if imported > 0 {
      return "Imported \(imported) new screenshot\(imported == 1 ? "" : "s")."
    }
    if failed > 0 {
      return "No new screenshots imported; \(failed) of \(inspected) failed OCR or image loading."
    }
    return "No new screenshots found."
  }
}
