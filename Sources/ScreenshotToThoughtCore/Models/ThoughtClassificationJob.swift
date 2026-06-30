import Foundation

public struct ThoughtClassificationJob: Codable, Equatable, Identifiable, Sendable {
  public var id: String
  public var itemID: String
  public var imagePath: String
  public var createdAt: Date
  public var preferredProvider: ThoughtAgentProvider
  public var tasteProfile: String
  public var classificationVersion: Int

  public init(
    id: String,
    itemID: String,
    imagePath: String,
    createdAt: Date = Date(),
    preferredProvider: ThoughtAgentProvider,
    tasteProfile: String,
    classificationVersion: Int = ScreenshotThoughtClassification.currentVersion
  ) {
    self.id = id
    self.itemID = itemID
    self.imagePath = imagePath
    self.createdAt = createdAt
    self.preferredProvider = preferredProvider
    self.tasteProfile = tasteProfile
    self.classificationVersion = classificationVersion
  }
}
