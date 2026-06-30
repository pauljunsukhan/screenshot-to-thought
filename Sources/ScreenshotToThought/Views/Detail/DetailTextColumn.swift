import AppKit
import ScreenshotToThoughtCore
import SwiftUI
import WebKit

struct DetailTextColumn: View {
  var item: FeedItem
  var isDownvoted: Bool
  var isUpvoted: Bool
  var onDownvote: () -> Void
  var onUpvote: () -> Void

  private var content: DetailReaderContent {
    DetailReaderContent(item: item)
  }

  var body: some View {
    ZStack(alignment: .topTrailing) {
      DetailReaderView(html: content.html)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.top, DetailTextMetrics.readerTopInset)
        .padding(.leading, DetailTextMetrics.readerLeadingInset)
        .padding(.trailing, DetailTextMetrics.readerTrailingInset)

      DetailActionBar(
        copyText: content.copyText,
        item: item,
        isDownvoted: isDownvoted,
        isUpvoted: isUpvoted,
        onDownvote: onDownvote,
        onUpvote: onUpvote
      )
      .padding(.top, DetailTextMetrics.actionTopInset)
      .padding(.trailing, DetailTextMetrics.actionTrailingInset)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}

private enum DetailTextMetrics {
  static let actionSpacing: CGFloat = 10
  static let actionTopInset: CGFloat = 18
  static let actionTrailingInset: CGFloat = 28
  static let actionButtonWidth: CGFloat = 40
  static let actionButtonHeight: CGFloat = 28
  static let actionButtonCornerRadius: CGFloat = 8
  static let actionIconSize: CGFloat = 15
  static let readerTopInset: CGFloat = 36
  static let readerLeadingInset: CGFloat = 20
  static let readerTrailingInset: CGFloat = 24
}

private struct DetailActionBar: View {
  var copyText: String
  var item: FeedItem
  var isDownvoted: Bool
  var isUpvoted: Bool
  var onDownvote: () -> Void
  var onUpvote: () -> Void

  var body: some View {
    HStack(spacing: DetailTextMetrics.actionSpacing) {
      CopyTextButton(text: copyText)

      FeedbackControls(
        item: item,
        isDownvoted: isDownvoted,
        isUpvoted: isUpvoted,
        onDownvote: onDownvote,
        onUpvote: onUpvote
      )
    }
    .fixedSize()
  }
}

private struct CopyTextButton: View {
  var text: String

  var body: some View {
    Button(action: copyText) {
      Image(systemName: "doc.on.doc")
    }
    .buttonStyle(DetailChromeIconButtonStyle())
    .accessibilityLabel("Copy text")
    .help("Copy date, title, link, and text")
  }

  private func copyText() {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
  }
}

private struct FeedbackControls: View {
  var item: FeedItem
  var isDownvoted: Bool
  var isUpvoted: Bool
  var onDownvote: () -> Void
  var onUpvote: () -> Void

  var body: some View {
    HStack(spacing: DetailTextMetrics.actionSpacing) {
      if item.isScreenshotOfThought {
        Button(action: onDownvote) {
          Image(systemName: isDownvoted ? "hand.thumbsdown.fill" : "hand.thumbsdown")
        }
        .buttonStyle(DetailChromeIconButtonStyle())
        .disabled(isDownvoted)
        .accessibilityLabel(isDownvoted ? "Moved to Other" : "Move to Other")
        .help(isDownvoted ? "Moved to Other" : "Move to Other")
      } else if !item.isPendingThoughtReview {
        Button(action: onUpvote) {
          Image(systemName: isUpvoted ? "hand.thumbsup.fill" : "hand.thumbsup")
        }
        .buttonStyle(DetailChromeIconButtonStyle())
        .disabled(isUpvoted)
        .accessibilityLabel(isUpvoted ? "Moved to Thought" : "Move to Thought")
        .help(isUpvoted ? "Moved to Thought" : "Move to Thought")
      }
    }
  }
}

private struct DetailChromeIconButtonStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: DetailTextMetrics.actionIconSize, weight: .regular))
      .symbolRenderingMode(.hierarchical)
      .foregroundStyle(isEnabled ? Color.primary : Color.secondary)
      .frame(
        width: DetailTextMetrics.actionButtonWidth,
        height: DetailTextMetrics.actionButtonHeight
      )
      .background(.quaternary, in: RoundedRectangle(cornerRadius: DetailTextMetrics.actionButtonCornerRadius))
      .overlay {
        if configuration.isPressed {
          RoundedRectangle(cornerRadius: DetailTextMetrics.actionButtonCornerRadius)
            .fill(Color.primary.opacity(0.06))
        }
      }
      .opacity(isEnabled ? 1 : 0.55)
      .contentShape(RoundedRectangle(cornerRadius: DetailTextMetrics.actionButtonCornerRadius))
  }
}

private struct DetailReaderView: NSViewRepresentable {
  var html: String

  func makeCoordinator() -> Coordinator {
    Coordinator()
  }

  func makeNSView(context: Context) -> WKWebView {
    let configuration = WKWebViewConfiguration()
    configuration.defaultWebpagePreferences.allowsContentJavaScript = false

    let view = WKWebView(frame: .zero, configuration: configuration)
    view.navigationDelegate = context.coordinator
    view.setValue(false, forKey: "drawsBackground")
    Self.configureScrollers(in: view)
    DispatchQueue.main.async {
      Self.configureScrollers(in: view)
    }
    return view
  }

  func updateNSView(_ nsView: WKWebView, context: Context) {
    Self.configureScrollers(in: nsView)
    guard context.coordinator.loadedHTML != html else { return }
    context.coordinator.loadedHTML = html
    nsView.loadHTMLString(html, baseURL: nil)
    DispatchQueue.main.async {
      Self.configureScrollers(in: nsView)
    }
  }

  final class Coordinator: NSObject, WKNavigationDelegate {
    var loadedHTML: String?

    func webView(
      _ webView: WKWebView,
      decidePolicyFor navigationAction: WKNavigationAction,
      decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
      guard navigationAction.navigationType == .linkActivated,
            let url = navigationAction.request.url else {
        decisionHandler(.allow)
        return
      }

      NSWorkspace.shared.open(url)
      decisionHandler(.cancel)
    }
  }

  private static func configureScrollers(in view: NSView) {
    if let scrollView = view as? NSScrollView {
      scrollView.drawsBackground = false
      scrollView.hasVerticalScroller = false
      scrollView.hasHorizontalScroller = false
      scrollView.autohidesScrollers = true
      scrollView.scrollerStyle = .overlay
    }
    view.subviews.forEach { configureScrollers(in: $0) }
  }
}
