import Foundation

public enum HTMLRenderer {
  public static func renderPage(items: [FeedItem], generatedAt: Date = Date()) -> String {
    let content = renderSections(items: items)
    return """
    <!doctype html>
    <html lang="en">
    <head>
      <meta charset="utf-8">
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <title>Screenshot to Thought</title>
      <style>
        :root {
          color-scheme: light dark;
          --bg: Canvas;
          --text: CanvasText;
          --muted: color-mix(in srgb, CanvasText 58%, Canvas);
          --line: color-mix(in srgb, CanvasText 14%, Canvas);
          --panel: color-mix(in srgb, CanvasText 4%, Canvas);
          --accent: #0f7a6d;
          --accent-2: #9b3a5b;
          --thought: #4c5fd5;
        }
        * { box-sizing: border-box; }
        body {
          margin: 0;
          font: 15px/1.45 -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
          background: var(--bg);
          color: var(--text);
        }
        header {
          position: sticky;
          top: 0;
          z-index: 2;
          display: flex;
          align-items: baseline;
          justify-content: space-between;
          gap: 16px;
          padding: 18px clamp(16px, 4vw, 44px);
          border-bottom: 1px solid var(--line);
          background: color-mix(in srgb, Canvas 88%, transparent);
          backdrop-filter: blur(18px);
        }
        h1 {
          margin: 0;
          font-size: 20px;
          font-weight: 650;
          letter-spacing: 0;
        }
        .stamp {
          color: var(--muted);
          font-size: 13px;
          white-space: nowrap;
        }
        main {
          width: min(980px, 100%);
          margin: 0 auto;
          padding: 22px clamp(16px, 4vw, 44px) 60px;
        }
        .feed-section + .feed-section { margin-top: 36px; }
        .section-heading {
          margin: 0 0 8px;
          color: var(--text);
          font-size: 16px;
          font-weight: 650;
          letter-spacing: 0;
        }
        .empty {
          margin-top: 10px;
          padding: 18px;
          border: 1px solid var(--line);
          border-radius: 8px;
          color: var(--muted);
          background: var(--panel);
        }
        article {
          display: grid;
          grid-template-columns: minmax(150px, 210px) minmax(0, 1fr);
          gap: 18px;
          padding: 18px 0;
          border-bottom: 1px solid var(--line);
        }
        .thumb {
          width: 100%;
          aspect-ratio: 4 / 3;
          object-fit: cover;
          border: 1px solid var(--line);
          border-radius: 8px;
          background: var(--panel);
        }
        .source, .thought-label {
          display: inline-flex;
          align-items: center;
          gap: 7px;
          color: var(--muted);
          font-size: 13px;
        }
        .thought-label {
          margin-top: 8px;
          color: var(--thought);
          font-weight: 600;
        }
        .pending-label {
          margin-top: 8px;
          color: #a16100;
          font-weight: 600;
        }
        .dot {
          width: 8px;
          height: 8px;
          border-radius: 50%;
          background: var(--accent);
        }
        .reddit .dot { background: var(--accent-2); }
        .thought-label .dot { background: var(--thought); }
        .pending-label .dot { background: #a16100; }
        h3 {
          margin: 7px 0 7px;
          font-size: 19px;
          line-height: 1.25;
          letter-spacing: 0;
        }
        p { margin: 0; color: var(--muted); }
        a {
          display: inline-block;
          margin-top: 12px;
          color: var(--accent);
          overflow-wrap: anywhere;
        }
        pre {
          max-height: 170px;
          overflow: auto;
          margin: 14px 0 0;
          padding: 12px;
          border-radius: 8px;
          background: var(--panel);
          color: var(--muted);
          white-space: pre-wrap;
          font: 12px/1.4 ui-monospace, SFMono-Regular, Menlo, monospace;
        }
        @media (max-width: 680px) {
          header { display: block; }
          .stamp { margin-top: 4px; }
          article { grid-template-columns: 1fr; }
          .thumb { aspect-ratio: 16 / 10; }
        }
      </style>
    </head>
    <body>
      <header>
        <h1>Screenshot to Thought</h1>
        <div class="stamp">\(escape(formatDate(generatedAt))) · \(items.count) item\(items.count == 1 ? "" : "s")</div>
      </header>
      <main>
        \(content)
      </main>
    </body>
    </html>
    """
  }

  private static func renderSections(items: [FeedItem]) -> String {
    guard !items.isEmpty else {
      return #"<div class="empty">No screenshots have been imported yet.</div>"#
    }

    let thoughtItems = items.filter(\.isScreenshotOfThought)
    let pendingItems = items.filter(\.isPendingThoughtReview)
    let otherItems = items.filter { !$0.isScreenshotOfThought && !$0.isPendingThoughtReview }
    return [
      renderSection(
        title: "Screenshots of Thought",
        items: thoughtItems,
        emptyMessage: "No screenshots of thought yet."
      ),
      renderSection(
        title: "Pending Agent Review",
        items: pendingItems,
        emptyMessage: "No pending agent reviews."
      ),
      renderSection(
        title: "Other Screenshots",
        items: otherItems,
        emptyMessage: "No other screenshots."
      )
    ].joined(separator: "\n")
  }

  private static func renderSection(title: String, items: [FeedItem], emptyMessage: String) -> String {
    let body = items.isEmpty
      ? #"<div class="empty">\#(escape(emptyMessage))</div>"#
      : items.map(renderCard).joined(separator: "\n")
    return """
    <section class="feed-section">
      <h2 class="section-heading">\(escape(title))</h2>
      \(body)
    </section>
    """
  }

  private static func renderCard(_ item: FeedItem) -> String {
    let source = FeedDisplayPolicy.effectiveSource(for: item)
    let className = source == .reddit ? "reddit" : "web"
    let thumb = item.thumbnailFilename.map { #"<img class="thumb" src="/thumbs/\#(escapeAttribute($0))" alt="">"# }
      ?? #"<div class="thumb"></div>"#
    let link = FeedDisplayPolicy.displayURL(for: item).map { #"<a href="\#(escapeAttribute($0.absoluteString))" rel="noreferrer">Open \#(escape($0.absoluteString))</a>"# }
      ?? ""
    let stateLabel = renderStateLabel(item)
    return """
    <article class="\(className)">
      \(thumb)
      <section>
        <div class="source"><span class="dot"></span><span>\(escape(source.label)) · \(escape(formatDate(item.capturedAt)))</span></div>
        \(stateLabel)
        <h3>\(escape(FeedDisplayPolicy.displayTitle(for: item)))</h3>
        <p>\(escape(item.summary))</p>
        \(link)
        <pre>\(escape(FeedDisplayPolicy.displayBodyText(for: item)))</pre>
      </section>
    </article>
    """
  }

  private static func renderStateLabel(_ item: FeedItem) -> String {
    let classification = item.thoughtClassification
    if item.isPendingThoughtReview {
      return #"<div class="source pending-label"><span class="dot"></span><span>Pending agent review · \#(escape(classification.reason))</span></div>"#
    }
    guard item.isScreenshotOfThought else { return "" }
    let confidence = Int((classification.confidence * 100).rounded())
    return #"<div class="thought-label"><span class="dot"></span><span>\#(escape(classification.category.label)) · \#(confidence)% · \#(escape(classification.reason))</span></div>"#
  }

  private static func formatDate(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.dateStyle = .medium
    formatter.timeStyle = .short
    return formatter.string(from: date)
  }

  private static func escape(_ value: String) -> String {
    value
      .replacingOccurrences(of: "&", with: "&amp;")
      .replacingOccurrences(of: "<", with: "&lt;")
      .replacingOccurrences(of: ">", with: "&gt;")
      .replacingOccurrences(of: "\"", with: "&quot;")
      .replacingOccurrences(of: "'", with: "&#39;")
  }

  private static func escapeAttribute(_ value: String) -> String {
    escape(value)
  }
}
