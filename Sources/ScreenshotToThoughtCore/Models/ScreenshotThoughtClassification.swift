import Foundation

public enum ScreenshotThoughtCategory: String, Codable, Equatable, Sendable {
  case technical
  case professional
  case learning
  case research
  case creative
  case reference
  case notThought

  public var label: String {
    switch self {
    case .technical:
      return "Technical"
    case .professional:
      return "Professional"
    case .learning:
      return "Learning"
    case .research:
      return "Research"
    case .creative:
      return "Creative"
    case .reference:
      return "Reference"
    case .notThought:
      return "Other"
    }
  }
}

public enum ThoughtClassificationState: String, Codable, Equatable, Sendable {
  case pending
  case completed
  case failed
  case excluded
}

public struct ScreenshotThoughtClassification: Codable, Equatable, Sendable {
  public static let currentVersion = 2

  public var state: ThoughtClassificationState
  public var isScreenshotOfThought: Bool
  public var category: ScreenshotThoughtCategory
  public var confidence: Double
  public var reason: String
  public var profileMatch: String?
  public var whyNot: String?
  public var provider: ThoughtAgentProvider?
  public var model: String?
  public var judgedAt: Date?
  public var version: Int

  public init(
    state: ThoughtClassificationState,
    isScreenshotOfThought: Bool,
    category: ScreenshotThoughtCategory,
    confidence: Double,
    reason: String,
    profileMatch: String? = nil,
    whyNot: String? = nil,
    provider: ThoughtAgentProvider? = nil,
    model: String? = nil,
    judgedAt: Date? = nil,
    version: Int = ScreenshotThoughtClassification.currentVersion
  ) {
    self.state = state
    self.isScreenshotOfThought = isScreenshotOfThought
    self.category = category
    self.confidence = min(max(confidence, 0), 1)
    self.reason = reason
    self.profileMatch = profileMatch
    self.whyNot = whyNot
    self.provider = provider
    self.model = model
    self.judgedAt = judgedAt
    self.version = version
  }

  public var needsAgentJudgment: Bool {
    version < ScreenshotThoughtClassification.currentVersion || state == .pending
  }

  public static func pending(
    reason: String = "Awaiting Codex or Claude Code image judgment.",
    version: Int = ScreenshotThoughtClassification.currentVersion
  ) -> ScreenshotThoughtClassification {
    ScreenshotThoughtClassification(
      state: .pending,
      isScreenshotOfThought: false,
      category: .notThought,
      confidence: 0,
      reason: reason,
      version: version
    )
  }

  public static let unevaluated = ScreenshotThoughtClassification.pending(reason: "Awaiting image judgment.")

  public static func completed(
    isScreenshotOfThought: Bool,
    category: ScreenshotThoughtCategory,
    confidence: Double,
    reason: String,
    profileMatch: String?,
    whyNot: String?,
    provider: ThoughtAgentProvider,
    model: String? = nil
  ) -> ScreenshotThoughtClassification {
    ScreenshotThoughtClassification(
      state: .completed,
      isScreenshotOfThought: isScreenshotOfThought,
      category: isScreenshotOfThought ? category : .notThought,
      confidence: confidence,
      reason: reason,
      profileMatch: profileMatch,
      whyNot: whyNot,
      provider: provider,
      model: model,
      judgedAt: Date()
    )
  }

  public static func failed(reason: String, provider: ThoughtAgentProvider? = nil) -> ScreenshotThoughtClassification {
    ScreenshotThoughtClassification(
      state: .failed,
      isScreenshotOfThought: false,
      category: .notThought,
      confidence: 0,
      reason: reason,
      provider: provider,
      judgedAt: Date()
    )
  }

  private enum CodingKeys: String, CodingKey {
    case state
    case isScreenshotOfThought
    case category
    case confidence
    case reason
    case profileMatch
    case whyNot
    case provider
    case model
    case judgedAt
    case version
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let decodedVersion = try container.decodeIfPresent(Int.self, forKey: .version) ?? 0
    state = try container.decodeIfPresent(ThoughtClassificationState.self, forKey: .state) ?? .completed
    isScreenshotOfThought = try container.decodeIfPresent(Bool.self, forKey: .isScreenshotOfThought) ?? false
    category = try container.decodeIfPresent(ScreenshotThoughtCategory.self, forKey: .category) ?? .notThought
    confidence = try container.decodeIfPresent(Double.self, forKey: .confidence) ?? 0
    reason = try container.decodeIfPresent(String.self, forKey: .reason) ?? "Awaiting image judgment."
    profileMatch = try container.decodeIfPresent(String.self, forKey: .profileMatch)
    whyNot = try container.decodeIfPresent(String.self, forKey: .whyNot)
    provider = try container.decodeIfPresent(ThoughtAgentProvider.self, forKey: .provider)
    model = try container.decodeIfPresent(String.self, forKey: .model)
    judgedAt = try container.decodeIfPresent(Date.self, forKey: .judgedAt)
    version = decodedVersion
  }
}
