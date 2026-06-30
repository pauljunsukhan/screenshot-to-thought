import Foundation

public enum ThoughtFeedbackAction: String, Codable, Equatable, Sendable {
  case thoughtToOther
  case otherToThought

  public init(from decoder: Decoder) throws {
    let container = try decoder.singleValueContainer()
    let rawValue = try container.decode(String.self)
    switch rawValue {
    case "thoughtToOther", "notSuitable":
      self = .thoughtToOther
    case "otherToThought":
      self = .otherToThought
    default:
      throw DecodingError.dataCorruptedError(
        in: container,
        debugDescription: "Unknown feedback action: \(rawValue)"
      )
    }
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }
}

public struct ThoughtFeedbackEvent: Codable, Equatable, Identifiable, Sendable {
  public var id: String
  public var createdAt: Date
  public var itemID: String
  public var action: ThoughtFeedbackAction
  public var itemTitle: String
  public var thumbnailFilename: String?
  public var classificationSnapshot: ScreenshotThoughtClassification

  public init(
    id: String = UUID().uuidString,
    createdAt: Date = Date(),
    itemID: String,
    action: ThoughtFeedbackAction,
    itemTitle: String,
    thumbnailFilename: String?,
    classificationSnapshot: ScreenshotThoughtClassification
  ) {
    self.id = id
    self.createdAt = createdAt
    self.itemID = itemID
    self.action = action
    self.itemTitle = itemTitle
    self.thumbnailFilename = thumbnailFilename
    self.classificationSnapshot = classificationSnapshot
  }
}
