import Foundation

public enum LinkSource: String, Codable, Equatable, Sendable {
  case reddit
  case x
  case web
  case none

  public var label: String {
    switch self {
    case .reddit:
      return "Reddit"
    case .x:
      return "X"
    case .web:
      return "Web"
    case .none:
      return "No Link"
    }
  }
}

public struct DetectedLink: Codable, Equatable, Sendable, Identifiable {
  public var id: String { url.absoluteString }
  public var url: URL
  public var source: LinkSource
  public var rawText: String

  public init(url: URL, source: LinkSource, rawText: String) {
    self.url = url
    self.source = source
    self.rawText = rawText
  }
}
