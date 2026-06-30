import Foundation

public struct ThoughtPromptLearningState: Codable, Equatable, Sendable {
  public var appliedFeedbackEventIDs: Set<String>
  public var revision: Int
  public var updatedAt: Date?
  public var lastRationale: String?

  public init(
    appliedFeedbackEventIDs: Set<String> = [],
    revision: Int = 0,
    updatedAt: Date? = nil,
    lastRationale: String? = nil
  ) {
    self.appliedFeedbackEventIDs = appliedFeedbackEventIDs
    self.revision = revision
    self.updatedAt = updatedAt
    self.lastRationale = lastRationale
  }
}
