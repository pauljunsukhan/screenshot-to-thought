import AppKit
import SwiftUI

struct WindowChromeDoubleClickRegion: NSViewRepresentable {
  func makeNSView(context: Context) -> DoubleClickTitlebarView {
    DoubleClickTitlebarView()
  }

  func updateNSView(_ nsView: DoubleClickTitlebarView, context: Context) {}
}

final class DoubleClickTitlebarView: NSView {
  private enum Metrics {
    static let excludedLeadingWidth: CGFloat = 112
    static let excludedTrailingWidth: CGFloat = 180
  }

  override var intrinsicContentSize: NSSize {
    NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    guard let event = window?.currentEvent ?? NSApp.currentEvent,
          event.type == .leftMouseDown,
          event.clickCount >= 2,
          bounds.contains(point),
          point.x >= Metrics.excludedLeadingWidth,
          point.x <= bounds.width - Metrics.excludedTrailingWidth else {
      return nil
    }
    return self
  }

  override func mouseDown(with event: NSEvent) {
    guard event.clickCount >= 2, let window else {
      super.mouseDown(with: event)
      return
    }
    switch Self.preferredDoubleClickAction() {
    case .zoom:
      window.performZoom(nil)
    case .minimize:
      window.performMiniaturize(nil)
    case .none:
      break
    }
  }

  private static func preferredDoubleClickAction() -> DoubleClickTitlebarAction {
    let action = UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick")?
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .lowercased()

    guard let action, !action.isEmpty else {
      return .zoom
    }
    if action.contains("mini") {
      return .minimize
    }
    if action == "none" {
      return .none
    }
    return .zoom
  }
}

private enum DoubleClickTitlebarAction {
  case zoom
  case minimize
  case none
}
