import Foundation

public struct DetailReaderContent: Equatable, Sendable {
  public var title: String
  public var titleAliases: [String]
  public var sourceContext: String
  public var dateTimeText: String
  public var url: URL?
  public var bodyHTML: String?
  public var bodyText: String

  public init(
    title: String,
    titleAliases: [String] = [],
    sourceContext: String,
    dateTimeText: String,
    url: URL?,
    bodyHTML: String?,
    bodyText: String
  ) {
    self.title = title
    self.titleAliases = titleAliases
    self.sourceContext = sourceContext
    self.dateTimeText = dateTimeText
    self.url = url
    self.bodyHTML = bodyHTML?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
    self.bodyText = bodyText.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  public init(item: FeedItem) {
    let source = FeedDisplayPolicy.effectiveSource(for: item)
    let displayTitle = FeedDisplayPolicy.displayTitle(for: item)
    let title = Self.readerTitle(from: displayTitle, source: source)
    let titleAliases = [displayTitle].filter { $0 != title }

    self.init(
      title: title,
      titleAliases: titleAliases,
      sourceContext: Self.sourceContext(for: item, source: source),
      dateTimeText: Self.formatDate(item.capturedAt),
      url: FeedDisplayPolicy.displayURL(for: item),
      bodyHTML: item.sourceResolution.state == .completed ? item.sourceResolution.semanticHTML : nil,
      bodyText: Self.bestBodyText(for: item, titleCandidates: [title] + titleAliases)
    )
  }

  public var html: String {
    DetailReaderDocument.render(self)
  }

  public var copyText: String {
    [
      dateTimeText,
      title,
      url?.absoluteString,
      bodyText
    ]
    .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty }
    .joined(separator: "\n\n")
  }

  private static func readerTitle(from displayTitle: String, source: LinkSource) -> String {
    guard source != .web && source != .none else {
      return displayTitle
    }
    let prefixes = [
      "\(source.label) - ",
      "\(source.label):"
    ]
    for prefix in prefixes where displayTitle.range(of: prefix, options: [.anchored, .caseInsensitive]) != nil {
      let title = String(displayTitle.dropFirst(prefix.count))
        .trimmingCharacters(in: .whitespacesAndNewlines)
      return title.isEmpty ? displayTitle : title
    }
    return displayTitle
  }

  private static func sourceContext(for item: FeedItem, source: LinkSource) -> String {
    [
      source.label,
      categoryLabel(for: item)
    ]
    .filter { !$0.isEmpty }
    .joined(separator: " · ")
  }

  private static func categoryLabel(for item: FeedItem) -> String {
    if item.isPendingThoughtReview {
      return "Pending"
    }
    if item.isScreenshotOfThought {
      return item.thoughtClassification.category.label
    }
    return "Other"
  }

  private static func formatDate(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.dateStyle = .medium
    formatter.timeStyle = .short
    return formatter.string(from: date)
  }

  private static func bestBodyText(for item: FeedItem, titleCandidates: [String]) -> String {
    let sourceTextCandidates: [String?]
    if item.sourceResolution.state == .completed {
      sourceTextCandidates = [
        item.sourceResolution.cleanText,
        item.sourceResolution.semanticHTML.map(DetailReaderDocument.plainText)
      ]
    } else {
      sourceTextCandidates = []
    }

    return (sourceTextCandidates + [item.summary, item.extractedText])
      .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty }
      .map { DetailReaderDocument.removingLeadingDuplicateTitle(from: $0, titleCandidates: titleCandidates) }
      .first(where: { !$0.isEmpty }) ?? ""
  }
}

public enum DetailReaderDocument {
  public static func render(_ content: DetailReaderContent) -> String {
    render(
      title: content.title,
      titleAliases: content.titleAliases,
      sourceContext: content.sourceContext,
      dateTimeText: content.dateTimeText,
      url: content.url,
      bodyHTML: content.bodyHTML,
      fallbackText: content.bodyText
    )
  }

  public static func render(
    title: String,
    titleAliases: [String] = [],
    sourceContext: String,
    dateTimeText: String,
    url: URL?,
    bodyHTML html: String?,
    fallbackText: String
  ) -> String {
    let body = sanitizedBody(
      html: html,
      fallbackText: fallbackText,
      titleCandidates: [title] + titleAliases
    )
    let titleHTML: String
    let arrowHTML: String
    if let url {
      let href = escapeAttribute(url.absoluteString)
      titleHTML = #"<a class="title-link" href="\#(href)">\#(escape(title))</a>"#
      arrowHTML = #"<a class="title-arrow" href="\#(href)" aria-label="Open source link">&#8599;</a>"#
    } else {
      titleHTML = #"<span class="title-link">\#(escape(title))</span>"#
      arrowHTML = #"<span class="title-arrow unavailable" aria-hidden="true">&#8599;</span>"#
    }

    return """
    <!doctype html>
    <html>
    <head>
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <style>
        :root {
          color-scheme: light dark;
          --reader-font-family: -apple-system, BlinkMacSystemFont, sans-serif;
          --reader-text-color: -apple-system-label;
          --reader-secondary-color: -apple-system-secondary-label;
          --reader-tertiary-color: -apple-system-tertiary-label;
          --reader-link-color: -apple-system-link;
          --reader-title-color: #000000;
          --reader-body-size: 16px;
          --reader-body-line-height: 1.5;
          --reader-meta-size: 15px;
          --reader-meta-line-height: 1.35;
          --reader-title-size: 24px;
          --reader-title-line-height: 1.2;
          --reader-heading-large-size: 21px;
          --reader-heading-medium-size: 18px;
          --reader-heading-small-size: 17px;
          --reader-title-gap: 26px;
          --reader-meta-gap: 16px;
          --reader-paragraph-gap: 18px;
          --reader-bottom-padding: 32px;
        }
        @media (prefers-color-scheme: dark) {
          :root { --reader-title-color: -apple-system-label; }
        }
        html {
          margin: 0;
          background: transparent;
        }
        body {
          margin: 0;
          padding: 4px 0 var(--reader-bottom-padding);
          background: transparent;
          color: var(--reader-text-color);
          font-family: var(--reader-font-family);
          font-size: var(--reader-body-size);
          line-height: var(--reader-body-line-height);
          overflow-y: auto;
          scrollbar-width: none;
          -webkit-user-select: text;
          user-select: text;
        }
        body::-webkit-scrollbar,
        *::-webkit-scrollbar {
          width: 0;
          height: 0;
          display: none;
          background: transparent;
        }
        .reader-meta {
          margin-bottom: var(--reader-meta-gap);
          color: var(--reader-secondary-color);
          font-size: var(--reader-meta-size);
          line-height: var(--reader-meta-line-height);
          -webkit-user-select: text;
          user-select: text;
        }
        .title-row {
          margin: 0 0 var(--reader-title-gap);
        }
        .title-line {
          display: inline;
          margin: 0;
          font-family: var(--reader-font-family);
          font-size: var(--reader-title-size);
          font-weight: 700;
          line-height: var(--reader-title-line-height);
          letter-spacing: 0;
        }
        .title-link {
          color: var(--reader-title-color);
          cursor: text;
          overflow-wrap: anywhere;
          text-decoration: none;
          -webkit-user-drag: none;
          -webkit-user-select: text;
          user-select: text;
        }
        .title-link:hover {
          text-decoration: none;
        }
        .title-arrow {
          margin-left: 8px;
          color: var(--reader-link-color);
          font-size: 17px;
          line-height: 1;
          text-decoration: none;
          vertical-align: 0.15em;
          -webkit-user-select: none;
          user-select: none;
        }
        .title-arrow.unavailable {
          color: var(--reader-tertiary-color);
        }
        .content {
          font-family: var(--reader-font-family);
          font-size: var(--reader-body-size);
          line-height: var(--reader-body-line-height);
          -webkit-user-select: text;
          user-select: text;
        }
        .content h1,
        .content h2,
        .content h3 {
          letter-spacing: 0;
        }
        .content h1 {
          margin: 26px 0 14px;
          font-size: var(--reader-heading-large-size);
          line-height: 1.25;
        }
        .content h2 {
          margin: 22px 0 12px;
          font-size: var(--reader-heading-medium-size);
          line-height: 1.3;
        }
        .content h3 {
          margin: 18px 0 10px;
          font-size: var(--reader-heading-small-size);
          line-height: 1.35;
        }
        .content h1:first-child,
        .content h2:first-child,
        .content h3:first-child {
          margin-top: 0;
        }
        .content p {
          margin: 0 0 var(--reader-paragraph-gap);
        }
        .content a {
          color: var(--reader-link-color);
        }
        pre,
        code {
          font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
          white-space: pre-wrap;
        }
        img,
        video,
        iframe,
        script,
        style,
        object,
        embed {
          display: none !important;
        }
      </style>
    </head>
    <body>
      <header>
        <div class="reader-meta">\(escape(sourceContext))&nbsp;&nbsp; \(escape(dateTimeText))</div>
        <div class="title-row">
          <h1 class="title-line">\(titleHTML)</h1>\(arrowHTML)
        </div>
      </header>
      <main class="content">\(body)</main>
    </body>
    </html>
    """
  }

  public static func plainText(from html: String) -> String {
    let withoutScripts = removingUnsafeBlocks(from: html)
    let withLineBreaks = withoutScripts
      .replacingOccurrences(of: #"(?i)<br\s*/?>"#, with: "\n", options: .regularExpression)
      .replacingOccurrences(
        of: #"(?i)</?(article|aside|blockquote|div|footer|h[1-6]|header|li|main|ol|p|pre|section|ul)\b[^>]*>"#,
        with: "\n",
        options: .regularExpression
      )
      .replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
    return collapsedLines(decodeHTMLEntities(withLineBreaks))
  }

  public static func removingLeadingDuplicateTitle(
    from text: String,
    titleCandidates: [String]
  ) -> String {
    let titleKeys = Set(titleCandidates.map(normalizedText).filter { !$0.isEmpty })
    guard !titleKeys.isEmpty else {
      return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var lines = text
      .replacingOccurrences(of: "\r\n", with: "\n")
      .replacingOccurrences(of: "\r", with: "\n")
      .components(separatedBy: "\n")

    while let first = lines.first,
          first.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      lines.removeFirst()
    }

    if let first = lines.first,
       titleKeys.contains(normalizedText(first)) {
      lines.removeFirst()
    }

    return lines
      .joined(separator: "\n")
      .trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private static func sanitizedBody(
    html: String?,
    fallbackText: String,
    titleCandidates: [String]
  ) -> String {
    guard let html = html?.trimmingCharacters(in: .whitespacesAndNewlines), !html.isEmpty else {
      return renderPlainText(fallbackText)
    }

    return removeDuplicateTitleHeadings(
      from: removingUnsafeBlocks(from: html),
      titleCandidates: titleCandidates
    )
  }

  private static func renderPlainText(_ text: String) -> String {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return "" }
    let escaped = escape(trimmed).replacingOccurrences(of: "\n", with: "<br>")
    return "<p>\(escaped)</p>"
  }

  private static func removingUnsafeBlocks(from html: String) -> String {
    html
      .replacingOccurrences(of: #"(?is)<script\b.*?</script>"#, with: "", options: .regularExpression)
      .replacingOccurrences(of: #"(?is)<style\b.*?</style>"#, with: "", options: .regularExpression)
  }

  private static func removeDuplicateTitleHeadings(
    from html: String,
    titleCandidates: [String]
  ) -> String {
    let titleKeys = Set(titleCandidates.map(normalizedText).filter { !$0.isEmpty })
    guard !titleKeys.isEmpty,
          let regex = try? NSRegularExpression(pattern: #"(?is)<h[1-3]\b[^>]*>\s*(.*?)\s*</h[1-3]>"#) else {
      return html
    }

    let source = html as NSString
    let mutable = NSMutableString(string: html)
    let fullRange = NSRange(location: 0, length: source.length)
    let matches = regex.matches(in: html, range: fullRange)
    for match in matches.reversed() where match.numberOfRanges > 1 {
      let heading = source.substring(with: match.range(at: 1))
      guard titleKeys.contains(normalizedText(heading)) else { continue }
      mutable.deleteCharacters(in: match.range(at: 0))
    }
    return String(mutable)
  }

  private static func normalizedText(_ value: String) -> String {
    decodeHTMLEntities(
      value.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
    )
    .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    .components(separatedBy: CharacterSet.alphanumerics.inverted)
    .filter { !$0.isEmpty }
    .joined(separator: " ")
  }

  private static func collapsedLines(_ value: String) -> String {
    var result: [String] = []
    var didAppendBlank = false
    let lines = value
      .replacingOccurrences(of: "\r\n", with: "\n")
      .replacingOccurrences(of: "\r", with: "\n")
      .components(separatedBy: "\n")

    for line in lines {
      let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
      if trimmed.isEmpty {
        if !result.isEmpty && !didAppendBlank {
          result.append("")
          didAppendBlank = true
        }
      } else {
        result.append(trimmed)
        didAppendBlank = false
      }
    }
    return result.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private static func decodeHTMLEntities(_ value: String) -> String {
    var result = value
      .replacingOccurrences(of: "&nbsp;", with: " ")
      .replacingOccurrences(of: "&amp;", with: "&")
      .replacingOccurrences(of: "&quot;", with: "\"")
      .replacingOccurrences(of: "&#39;", with: "'")
      .replacingOccurrences(of: "&apos;", with: "'")
      .replacingOccurrences(of: "&lt;", with: "<")
      .replacingOccurrences(of: "&gt;", with: ">")

    guard let regex = try? NSRegularExpression(pattern: #"&#(x?[0-9a-fA-F]+);"#) else {
      return result
    }
    let nsResult = result as NSString
    let fullRange = NSRange(location: 0, length: nsResult.length)
    for match in regex.matches(in: result, range: fullRange).reversed() {
      let rawNumber = nsResult.substring(with: match.range(at: 1))
      let radix = rawNumber.lowercased().hasPrefix("x") ? 16 : 10
      let digits = radix == 16 ? String(rawNumber.dropFirst()) : rawNumber
      guard let scalarValue = UInt32(digits, radix: radix),
            let scalar = UnicodeScalar(scalarValue) else {
        continue
      }
      let range = Range(match.range(at: 0), in: result)!
      result.replaceSubrange(range, with: String(scalar))
    }
    return result
  }

  private static func escape(_ value: String) -> String {
    value
      .replacingOccurrences(of: "&", with: "&amp;")
      .replacingOccurrences(of: "<", with: "&lt;")
      .replacingOccurrences(of: ">", with: "&gt;")
      .replacingOccurrences(of: "\"", with: "&quot;")
  }

  private static func escapeAttribute(_ value: String) -> String {
    escape(value).replacingOccurrences(of: "'", with: "&#39;")
  }
}

private extension String {
  var nilIfEmpty: String? {
    isEmpty ? nil : self
  }
}
