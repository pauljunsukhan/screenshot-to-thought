import Foundation

public enum LinkExtractor {
  private static let detector: NSDataDetector? = {
    try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
  }()

  private static let fallbackPattern =
    #"(?i)\b((?:https?://)?(?:www\.)?[a-z0-9][a-z0-9-]*(?:\.[a-z0-9][a-z0-9-]*)+\S*)"#

  public static func links(in text: String) -> [DetectedLink] {
    var seen = Set<String>()
    var links: [DetectedLink] = []

    if let detector {
      let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
      for match in detector.matches(in: text, options: [], range: nsRange) {
        guard let rawRange = Range(match.range, in: text) else { continue }
        let raw = String(text[rawRange])
        guard let url = normalize(rawURL: match.url, rawText: raw) else { continue }
        append(url: url, rawText: raw, seen: &seen, links: &links)
      }
    }

    guard let regex = try? NSRegularExpression(pattern: fallbackPattern) else {
      return links
    }
    let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
    for match in regex.matches(in: text, options: [], range: nsRange) {
      guard let rawRange = Range(match.range(at: 1), in: text) else { continue }
      let raw = String(text[rawRange])
      guard let url = normalize(rawURL: nil, rawText: raw) else { continue }
      append(url: url, rawText: raw, seen: &seen, links: &links)
    }

    return links
  }

  public static func source(for text: String, bestLink: DetectedLink?) -> LinkSource {
    if let bestLink {
      return bestLink.source
    }
    let lowercased = text.lowercased()
    if lowercased.contains("reddit") || lowercased.range(of: #"\br/[a-z0-9_]+\b"#, options: .regularExpression) != nil {
      return .reddit
    }
    if lowercased.contains("twitter") || lowercased.contains("x.com") || lowercased.range(of: #"(?m)^@\w+"#, options: .regularExpression) != nil {
      return .x
    }
    return .none
  }

  public static func bestLink(in text: String) -> DetectedLink? {
    let candidates = links(in: text)
    let exactSocialLink = candidates.first { link in
      (link.source == .reddit || link.source == .x) && FeedDisplayPolicy.exactURL(from: link.url) != nil
    }
    return exactSocialLink
      ?? candidates.first(where: { FeedDisplayPolicy.exactURL(from: $0.url) != nil })
      ?? candidates.first
  }

  private static func append(
    url: URL,
    rawText: String,
    seen: inout Set<String>,
    links: inout [DetectedLink]
  ) {
    let key = url.absoluteString.lowercased()
    guard !seen.contains(key) else { return }
    seen.insert(key)
    links.append(DetectedLink(url: url, source: classify(url: url), rawText: rawText))
  }

  private static func normalize(rawURL: URL?, rawText: String) -> URL? {
    let explicitScheme = rawText.range(
      of: #"^[A-Za-z][A-Za-z0-9+.-]*://"#,
      options: .regularExpression
    ) != nil
    var candidate = explicitScheme ? (rawURL?.absoluteString ?? rawText) : rawText
    candidate = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
    candidate = candidate.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:)]}\"'"))
    candidate = candidate.replacingOccurrences(of: "\u{ff0e}", with: ".")

    guard !candidate.isEmpty else { return nil }
    if !candidate.contains("://") {
      candidate = "https://\(candidate)"
    }
    guard var components = URLComponents(string: candidate), let host = components.host else {
      return nil
    }
    components.scheme = components.scheme?.lowercased() ?? "https"
    components.host = host.lowercased()
    guard let url = components.url, FeedDisplayPolicy.isPlausibleURL(url) else {
      return nil
    }
    return url
  }

  private static func classify(url: URL) -> LinkSource {
    FeedDisplayPolicy.source(for: url)
  }
}
