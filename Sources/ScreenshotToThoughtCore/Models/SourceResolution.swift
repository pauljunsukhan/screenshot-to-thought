import Foundation

public enum SourceResolutionState: String, Codable, Equatable, Sendable {
  case pending
  case completed
  case failed
}

public struct SourceResolution: Codable, Equatable, Sendable {
  public static let currentVersion = 5

  public var state: SourceResolutionState
  public var url: URL?
  public var title: String?
  public var visibleText: String?
  public var resolvedText: String?
  public var semanticHTML: String?
  public var sourceLabel: String?
  public var searchQueries: [String]
  public var evidence: String?
  public var reason: String
  public var provider: ThoughtAgentProvider?
  public var resolvedAt: Date?
  public var version: Int

  public var cleanText: String? {
    get { resolvedText }
    set { resolvedText = newValue }
  }

  public init(
    state: SourceResolutionState,
    url: URL? = nil,
    title: String? = nil,
    cleanText: String? = nil,
    visibleText: String? = nil,
    resolvedText: String? = nil,
    semanticHTML: String? = nil,
    sourceLabel: String? = nil,
    searchQueries: [String] = [],
    evidence: String? = nil,
    reason: String,
    provider: ThoughtAgentProvider? = nil,
    resolvedAt: Date? = nil,
    version: Int = SourceResolution.currentVersion
  ) {
    self.state = state
    self.url = url
    self.title = title
    self.visibleText = visibleText
    self.resolvedText = resolvedText ?? cleanText
    self.semanticHTML = semanticHTML
    self.sourceLabel = sourceLabel
    self.searchQueries = searchQueries
    self.evidence = evidence
    self.reason = reason
    self.provider = provider
    self.resolvedAt = resolvedAt
    self.version = version
  }

  public var needsResolution: Bool {
    state == .pending || version < SourceResolution.currentVersion
  }

  public static func pending(reason: String = "Awaiting source lookup.") -> SourceResolution {
    SourceResolution(state: .pending, reason: reason)
  }

  public static func completed(
    url: URL?,
    title: String?,
    cleanText: String?,
    visibleText: String? = nil,
    resolvedText: String? = nil,
    semanticHTML: String?,
    sourceLabel: String? = nil,
    searchQueries: [String] = [],
    evidence: String? = nil,
    reason: String,
    provider: ThoughtAgentProvider
  ) -> SourceResolution {
    SourceResolution(
      state: .completed,
      url: url,
      title: title,
      cleanText: cleanText,
      visibleText: visibleText,
      resolvedText: resolvedText,
      semanticHTML: semanticHTML,
      sourceLabel: sourceLabel,
      searchQueries: searchQueries,
      evidence: evidence,
      reason: reason,
      provider: provider,
      resolvedAt: Date()
    )
  }

  public static func failed(reason: String, provider: ThoughtAgentProvider? = nil) -> SourceResolution {
    SourceResolution(
      state: .failed,
      reason: reason,
      provider: provider,
      resolvedAt: Date()
    )
  }

  private enum CodingKeys: String, CodingKey {
    case state
    case url
    case title
    case cleanText
    case visibleText
    case resolvedText
    case semanticHTML
    case sourceLabel
    case searchQueries
    case evidence
    case reason
    case provider
    case resolvedAt
    case version
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    state = try container.decodeIfPresent(SourceResolutionState.self, forKey: .state) ?? .pending
    url = try container.decodeIfPresent(URL.self, forKey: .url)
    title = try container.decodeIfPresent(String.self, forKey: .title)
    visibleText = try container.decodeIfPresent(String.self, forKey: .visibleText)
    resolvedText = try container.decodeIfPresent(String.self, forKey: .resolvedText)
      ?? container.decodeIfPresent(String.self, forKey: .cleanText)
    semanticHTML = try container.decodeIfPresent(String.self, forKey: .semanticHTML)
    sourceLabel = try container.decodeIfPresent(String.self, forKey: .sourceLabel)
    searchQueries = try container.decodeIfPresent([String].self, forKey: .searchQueries) ?? []
    evidence = try container.decodeIfPresent(String.self, forKey: .evidence)
    reason = try container.decodeIfPresent(String.self, forKey: .reason) ?? "Awaiting source lookup."
    provider = try container.decodeIfPresent(ThoughtAgentProvider.self, forKey: .provider)
    resolvedAt = try container.decodeIfPresent(Date.self, forKey: .resolvedAt)
    version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 0
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(state, forKey: .state)
    try container.encodeIfPresent(url, forKey: .url)
    try container.encodeIfPresent(title, forKey: .title)
    try container.encodeIfPresent(visibleText, forKey: .visibleText)
    try container.encodeIfPresent(resolvedText, forKey: .resolvedText)
    try container.encodeIfPresent(semanticHTML, forKey: .semanticHTML)
    try container.encodeIfPresent(sourceLabel, forKey: .sourceLabel)
    try container.encode(searchQueries, forKey: .searchQueries)
    try container.encodeIfPresent(evidence, forKey: .evidence)
    try container.encode(reason, forKey: .reason)
    try container.encodeIfPresent(provider, forKey: .provider)
    try container.encodeIfPresent(resolvedAt, forKey: .resolvedAt)
    try container.encode(version, forKey: .version)
  }
}
