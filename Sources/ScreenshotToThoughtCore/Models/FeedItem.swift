import Foundation

public struct FeedItem: Codable, Equatable, Identifiable, Sendable {
  public var id: String
  public var createdAt: Date
  public var capturedAt: Date
  public var assetLocalIdentifier: String?
  public var source: LinkSource
  public var url: URL?
  public var title: String
  public var summary: String
  public var extractedText: String
  public var thumbnailFilename: String?
  public var thoughtClassification: ScreenshotThoughtClassification
  public var sourceResolution: SourceResolution
  public var isStarred: Bool
  public var starredAt: Date?
  public var isHidden: Bool

  public var isScreenshotOfThought: Bool {
    thoughtClassification.state == .completed && thoughtClassification.isScreenshotOfThought
  }

  public var isPendingThoughtReview: Bool {
    thoughtClassification.needsAgentJudgment
  }

  public var needsThoughtClassification: Bool {
    thoughtClassification.needsAgentJudgment
  }

  public var needsSourceResolution: Bool {
    !isHidden && thoughtClassification.state == .completed && sourceResolution.needsResolution
  }

  public var visibleText: String {
    let resolvedVisibleText = sourceResolution.visibleText?.trimmingCharacters(in: .whitespacesAndNewlines)
    if let resolvedVisibleText, !resolvedVisibleText.isEmpty {
      return resolvedVisibleText
    }
    return extractedText
  }

  public var resolvedSourceText: String? {
    let text = sourceResolution.resolvedText?.trimmingCharacters(in: .whitespacesAndNewlines)
    return text?.isEmpty == false ? text : nil
  }

  public init(
    id: String,
    createdAt: Date = Date(),
    capturedAt: Date,
    assetLocalIdentifier: String?,
    source: LinkSource,
    url: URL?,
    title: String,
    summary: String,
    extractedText: String,
    thumbnailFilename: String?,
    thoughtClassification: ScreenshotThoughtClassification = .unevaluated,
    sourceResolution: SourceResolution = .pending(),
    isStarred: Bool = false,
    starredAt: Date? = nil,
    isHidden: Bool = false
  ) {
    self.id = id
    self.createdAt = createdAt
    self.capturedAt = capturedAt
    self.assetLocalIdentifier = assetLocalIdentifier
    self.source = source
    self.url = url
    self.title = title
    self.summary = summary
    self.extractedText = extractedText
    self.thumbnailFilename = thumbnailFilename
    self.thoughtClassification = thoughtClassification
    self.sourceResolution = sourceResolution
    self.isStarred = isStarred
    self.starredAt = starredAt
    self.isHidden = isHidden
  }

  private enum CodingKeys: String, CodingKey {
    case id
    case createdAt
    case capturedAt
    case assetLocalIdentifier
    case source
    case url
    case title
    case summary
    case extractedText
    case thumbnailFilename
    case thoughtClassification
    case sourceResolution
    case isStarred
    case starredAt
    case isHidden
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    id = try container.decode(String.self, forKey: .id)
    createdAt = try container.decode(Date.self, forKey: .createdAt)
    capturedAt = try container.decode(Date.self, forKey: .capturedAt)
    assetLocalIdentifier = try container.decodeIfPresent(String.self, forKey: .assetLocalIdentifier)
    source = try container.decode(LinkSource.self, forKey: .source)
    url = try container.decodeIfPresent(URL.self, forKey: .url)
    title = try container.decode(String.self, forKey: .title)
    summary = try container.decode(String.self, forKey: .summary)
    extractedText = try container.decode(String.self, forKey: .extractedText)
    thumbnailFilename = try container.decodeIfPresent(String.self, forKey: .thumbnailFilename)
    thoughtClassification = try container.decodeIfPresent(
      ScreenshotThoughtClassification.self,
      forKey: .thoughtClassification
    ) ?? .pending(version: 0)
    sourceResolution = try container.decodeIfPresent(
      SourceResolution.self,
      forKey: .sourceResolution
    ) ?? .pending()
    isStarred = try container.decodeIfPresent(Bool.self, forKey: .isStarred) ?? false
    starredAt = try container.decodeIfPresent(Date.self, forKey: .starredAt)
    isHidden = try container.decodeIfPresent(Bool.self, forKey: .isHidden) ?? false
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(id, forKey: .id)
    try container.encode(createdAt, forKey: .createdAt)
    try container.encode(capturedAt, forKey: .capturedAt)
    try container.encodeIfPresent(assetLocalIdentifier, forKey: .assetLocalIdentifier)
    try container.encode(source, forKey: .source)
    try container.encodeIfPresent(url, forKey: .url)
    try container.encode(title, forKey: .title)
    try container.encode(summary, forKey: .summary)
    try container.encode(extractedText, forKey: .extractedText)
    try container.encodeIfPresent(thumbnailFilename, forKey: .thumbnailFilename)
    try container.encode(thoughtClassification, forKey: .thoughtClassification)
    try container.encode(sourceResolution, forKey: .sourceResolution)
    try container.encode(isStarred, forKey: .isStarred)
    try container.encodeIfPresent(starredAt, forKey: .starredAt)
    try container.encode(isHidden, forKey: .isHidden)
  }
}

public struct FeedDocument: Codable, Equatable, Sendable {
  public var version: Int
  public var generatedAt: Date
  public var items: [FeedItem]

  public init(version: Int = 1, generatedAt: Date = Date(), items: [FeedItem]) {
    self.version = version
    self.generatedAt = generatedAt
    self.items = items
  }
}
