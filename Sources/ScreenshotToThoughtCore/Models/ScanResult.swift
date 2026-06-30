import Foundation

public struct ScanResult: Codable, Equatable, Sendable {
  public var inspectedCount: Int
  public var importedCount: Int
  public var skippedExistingCount: Int
  public var failedCount: Int
  public var message: String

  public init(
    inspectedCount: Int,
    importedCount: Int,
    skippedExistingCount: Int,
    failedCount: Int,
    message: String
  ) {
    self.inspectedCount = inspectedCount
    self.importedCount = importedCount
    self.skippedExistingCount = skippedExistingCount
    self.failedCount = failedCount
    self.message = message
  }
}
