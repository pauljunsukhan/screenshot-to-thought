import Foundation

public enum SummaryBuilder {
  public static func title(from text: String, link: DetectedLink?) -> String {
    let cleanedLines = text
      .components(separatedBy: .newlines)
      .map { normalizeWhitespace($0) }
      .filter { !$0.isEmpty }

    if let titleLine = cleanedLines.first(where: isLikelyTitleLine) {
      return SensitiveTitleFilter.sanitizedTitle(clamp(titleLine, limit: 96), context: text)
    }

    if let link, let exactURL = FeedDisplayPolicy.exactURL(from: link.url) {
      let source = FeedDisplayPolicy.source(for: exactURL)
      if source != .web {
        return source.label
      }
      if let host = exactURL.host {
        return SensitiveTitleFilter.sanitizedTitle(host, context: text)
      }
    } else if let link, let host = link.url.host, !FeedDisplayPolicy.isGenericSocialURL(link.url) {
      return SensitiveTitleFilter.sanitizedTitle(host, context: text)
    }

    return SensitiveTitleFilter.sanitizedTitle("Screenshot", context: text)
  }

  public static func summary(from text: String, link: DetectedLink?, source: LinkSource) -> String {
    let snippet = firstSnippet(from: text)
    switch source {
    case .reddit:
      if let host = link?.url.host {
        return join(["Reddit screenshot with a link from \(host).", snippet])
      }
      return join(["Reddit screenshot detected from OCR text.", snippet])
    case .x:
      if let host = link?.url.host {
        return join(["X screenshot with a link from \(host).", snippet])
      }
      return join(["X screenshot detected from OCR text.", snippet])
    case .web:
      if let host = link?.url.host {
        return join(["Web screenshot with a link from \(host).", snippet])
      }
      return join(["Web screenshot detected from OCR text.", snippet])
    case .none:
      return join(["No link found yet.", snippet])
    }
  }

  private static func firstSnippet(from text: String) -> String {
    let normalized = normalizeWhitespace(text)
    guard !normalized.isEmpty else { return "" }
    return clamp(normalized, limit: 180)
  }

  private static func join(_ pieces: [String]) -> String {
    pieces.filter { !$0.isEmpty }.joined(separator: " ")
  }

  private static func normalizeWhitespace(_ value: String) -> String {
    value
      .components(separatedBy: .whitespacesAndNewlines)
      .filter { !$0.isEmpty }
      .joined(separator: " ")
  }

  private static func isLikelyTitleLine(_ line: String) -> Bool {
    let lowercased = line.lowercased()
    if lowercased.contains("http") || lowercased.contains("://") {
      return false
    }
    if lowercased.range(of: #"^\d{1,2}:\d{2}(?:\s?[ap]m?)?(?:\s+\d+)?$"#, options: .regularExpression) != nil {
      return false
    }
    if lowercased.range(of: #"^/?(?:r|u|user)/[a-z0-9_-]+/?$"#, options: .regularExpression) != nil {
      return false
    }
    if lowercased.range(of: #"^@\w+$"#, options: .regularExpression) != nil {
      return false
    }
    if ["poster", "promoted", "join the conversation", "comments", "share", "search"].contains(lowercased) {
      return false
    }
    let letters = line.unicodeScalars.filter(CharacterSet.letters.contains).count
    return letters >= 4
  }

  private static func clamp(_ value: String, limit: Int) -> String {
    guard value.count > limit else { return value }
    let index = value.index(value.startIndex, offsetBy: limit)
    return String(value[..<index]).trimmingCharacters(in: .whitespacesAndNewlines) + "..."
  }
}
