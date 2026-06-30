import Foundation

public enum FeedDisplayPolicy {
  public static func displayTitle(for item: FeedItem) -> String {
    let source = effectiveSource(for: item)
    let resolvedTitle = item.sourceResolution.title?.trimmingCharacters(in: .whitespacesAndNewlines)
    let fallbackTitle = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
    let candidate = [resolvedTitle, fallbackTitle]
      .compactMap { $0 }
      .first(where: { !$0.isEmpty && !looksLikeGenericTitle($0, source: source) })
      ?? fallbackTitle
    return prefixedTitle(source: source, title: candidate, capturedAt: item.capturedAt)
  }

  public static func displayURL(for item: FeedItem) -> URL? {
    exactURL(from: item.sourceResolution.url) ?? exactURL(from: item.url)
  }

  public static func hasExactURL(_ item: FeedItem) -> Bool {
    displayURL(for: item) != nil
  }

  public static func effectiveSource(for item: FeedItem) -> LinkSource {
    if let url = item.sourceResolution.url ?? item.url {
      let source = source(for: url)
      if source != .web {
        return source
      }
    }
    if item.source != .none {
      return item.source
    }
    return LinkExtractor.source(
      for: [
        item.sourceResolution.sourceLabel,
        item.sourceResolution.title,
        item.sourceResolution.resolvedText,
        item.sourceResolution.visibleText,
        item.summary,
        item.extractedText
      ]
      .compactMap { $0 }
      .joined(separator: "\n"),
      bestLink: nil
    )
  }

  public static func exactURL(from url: URL?) -> URL? {
    guard let url else { return nil }
    guard isPlausibleURL(url) else { return nil }
    return isGenericSocialURL(url) ? nil : url
  }

  public static func isPlausibleURL(_ url: URL) -> Bool {
    guard let scheme = url.scheme?.lowercased(),
          scheme == "http" || scheme == "https",
          let host = url.host?.lowercased(),
          !host.isEmpty else {
      return false
    }
    if host == "localhost" {
      return true
    }
    if host.range(of: #"^\d{1,3}(?:\.\d{1,3}){3}$"#, options: .regularExpression) != nil {
      return true
    }
    guard !host.contains("*"),
          !host.contains(" "),
          !host.contains("…"),
          !host.contains("..") else {
      return false
    }

    let labels = host.split(separator: ".")
    guard labels.count >= 2, let topLevelDomain = labels.last else {
      return false
    }
    guard topLevelDomain.count >= 2,
          topLevelDomain.allSatisfy({ $0.isLetter }) else {
      return false
    }
    return labels.allSatisfy { label in
      guard let first = label.first, let last = label.last,
            first != "-", last != "-" else {
        return false
      }
      return label.allSatisfy { character in
        character.isLetter || character.isNumber || character == "-"
      }
    }
  }

  public static func isGenericSocialURL(_ url: URL) -> Bool {
    let source = source(for: url)
    guard source == .reddit || source == .x else { return false }
    let components = url.path
      .split(separator: "/")
      .map { String($0).lowercased() }

    switch source {
    case .reddit:
      return isGenericRedditURL(url, pathComponents: components)
    case .x:
      return isGenericXURL(pathComponents: components)
    case .web, .none:
      return false
    }
  }

  public static func source(for url: URL) -> LinkSource {
    guard let host = url.host?.lowercased() else {
      return .web
    }
    if host == "redd.it" || host.hasSuffix(".redd.it") || host == "reddit.com" || host.hasSuffix(".reddit.com") {
      return .reddit
    }
    if host == "x.com" || host.hasSuffix(".x.com") || host == "twitter.com" || host.hasSuffix(".twitter.com") {
      return .x
    }
    return .web
  }

  public static func searchableText(for item: FeedItem) -> String {
    [
      displayTitle(for: item),
      displayURL(for: item)?.absoluteString,
      effectiveSource(for: item).label,
      item.thoughtClassification.category.label,
      resolvedSourceText(for: item),
      item.summary,
      visibleText(for: item)
    ]
    .compactMap { $0 }
    .joined(separator: "\n")
    .lowercased()
  }

  public static func resolvedSourceText(for item: FeedItem) -> String? {
    item.resolvedSourceText
  }

  public static func visibleText(for item: FeedItem) -> String {
    item.visibleText
  }

  public static func displayBodyText(for item: FeedItem) -> String {
    [
      resolvedSourceText(for: item),
      visibleText(for: item),
      item.summary.trimmingCharacters(in: .whitespacesAndNewlines)
    ]
    .compactMap { $0 }
    .first(where: { !$0.isEmpty }) ?? ""
  }

  private static func prefixedTitle(source: LinkSource, title: String, capturedAt: Date) -> String {
    let cleaned = stripRedundantSourceMetadata(cleanTitle(title), source: source)
    let fallback = "Screenshot - \(shortDateTime(capturedAt))"
    let base = cleaned.isEmpty ? fallback : cleaned

    guard source != .none, source != .web else {
      return base
    }
    let prefix = "\(source.label) - "
    let lowercasedBase = base.lowercased()
    if lowercasedBase.hasPrefix(prefix.lowercased()) || lowercasedBase.hasPrefix("\(source.label.lowercased()):") {
      return base
    }
    return "\(prefix)\(base)"
  }

  private static func stripRedundantSourceMetadata(_ title: String, source: LinkSource) -> String {
    var value = cleanTitle(title)
    switch source {
    case .reddit:
      value = value
        .replacingOccurrences(
          of: #"(?i)^reddit\s*[-:]\s*"#,
          with: "",
          options: .regularExpression
        )
        .replacingOccurrences(
          of: #"(?i)^reddit\s+/?r/[a-z0-9_]+\s+post(?:\s+by\s+/?u/[a-z0-9_-]+)?\s*[-:]\s*"#,
          with: "",
          options: .regularExpression
        )
        .replacingOccurrences(
          of: #"(?i)^/?r/[a-z0-9_]+\s+post(?:\s+by\s+/?u/[a-z0-9_-]+)?\s*[-:]\s*"#,
          with: "",
          options: .regularExpression
        )
        .replacingOccurrences(
          of: #"(?i)^/?r/[a-z0-9_]+\s*[-:]\s*"#,
          with: "",
          options: .regularExpression
        )
    case .x:
      value = value
        .replacingOccurrences(
          of: #"(?i)^(?:x|twitter)\s*[-:]\s*"#,
          with: "",
          options: .regularExpression
        )
        .replacingOccurrences(
          of: #"(?i)^(?:x|twitter)\s+post\s+by\s+[^:]+:\s*"#,
          with: "",
          options: .regularExpression
        )
    case .web, .none:
      break
    }
    return cleanTitle(value)
  }

  private static func cleanTitle(_ title: String) -> String {
    title
      .components(separatedBy: .whitespacesAndNewlines)
      .filter { !$0.isEmpty }
      .joined(separator: " ")
      .trimmingCharacters(in: CharacterSet(charactersIn: " -:|"))
  }

  private static func looksLikeGenericTitle(_ title: String, source: LinkSource) -> Bool {
    let lowercased = cleanTitle(title).lowercased()
    guard !lowercased.isEmpty else { return true }
    if lowercased == "screenshot" || lowercased == source.label.lowercased() {
      return true
    }
    if lowercased.range(of: #"^\d{1,2}:\d{2}(?:\s?[ap]m?)?(?:\s+\d+)?$"#, options: .regularExpression) != nil {
      return true
    }
    switch source {
    case .reddit:
      return lowercased.range(of: #"^/?r/[a-z0-9_]+/?$"#, options: .regularExpression) != nil
    case .x:
      return lowercased.hasPrefix("@") || lowercased == "twitter" || lowercased == "x"
    case .web, .none:
      return false
    }
  }

  private static func isGenericRedditURL(_ url: URL, pathComponents: [String]) -> Bool {
    guard !pathComponents.isEmpty else { return true }
    let host = url.host?.lowercased() ?? ""
    if host == "redd.it" || host.hasSuffix(".redd.it") {
      return pathComponents.count != 1 || !isLikelyRedditPostIdentifier(pathComponents[0])
    }
    if pathComponents.count >= 4,
       pathComponents[0] == "r",
       pathComponents[2] == "comments",
       isLikelyRedditPostIdentifier(pathComponents[3]) {
      return false
    }
    if pathComponents.count >= 2,
       pathComponents[0] == "comments",
       isLikelyRedditPostIdentifier(pathComponents[1]) {
      return false
    }
    return true
  }

  private static func isGenericXURL(pathComponents: [String]) -> Bool {
    guard pathComponents.count >= 3 else { return true }
    guard pathComponents[1] == "status" || pathComponents[1] == "statuses" else {
      return true
    }
    return !isLikelyXStatusIdentifier(pathComponents[2])
  }

  private static func isLikelyRedditPostIdentifier(_ value: String) -> Bool {
    value.count >= 5 && value.allSatisfy { character in
      character.isLetter || character.isNumber
    }
  }

  private static func isLikelyXStatusIdentifier(_ value: String) -> Bool {
    !value.isEmpty && value.allSatisfy(\.isNumber)
  }

  private static func shortDateTime(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.dateStyle = .medium
    formatter.timeStyle = .short
    return formatter.string(from: date)
  }
}
