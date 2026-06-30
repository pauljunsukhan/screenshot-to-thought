import AppKit
import SwiftUI

struct SplitViewAutosave: NSViewRepresentable {
  var name: NSSplitView.AutosaveName

  func makeNSView(context: Context) -> SplitViewAutosaveProbe {
    SplitViewAutosaveProbe(name: name)
  }

  func updateNSView(_ nsView: SplitViewAutosaveProbe, context: Context) {
    nsView.name = name
    nsView.configureSplitViewSoon()
  }
}

final class SplitViewAutosaveProbe: NSView {
  private weak var observedSplitView: NSSplitView?
  private var resizeObserver: NSObjectProtocol?
  private var didApplySavedBalance = false
  private var isApplyingProgrammaticBalance = false

  var name: NSSplitView.AutosaveName {
    didSet {
      configureSplitViewSoon()
    }
  }

  init(name: NSSplitView.AutosaveName) {
    self.name = name
    super.init(frame: .zero)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  deinit {
    removeResizeObserver()
  }

  override var intrinsicContentSize: NSSize {
    NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
  }

  override func viewDidMoveToSuperview() {
    super.viewDidMoveToSuperview()
    configureSplitViewSoon()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    configureSplitViewSoon()
  }

  func configureSplitViewSoon() {
    DispatchQueue.main.async { [weak self] in
      self?.configureSplitView()
    }
  }

  private func configureSplitView() {
    guard let splitView = nearestSplitView() else { return }
    if observedSplitView !== splitView {
      observe(splitView)
      didApplySavedBalance = false
    }
    if splitView.autosaveName != name {
      isApplyingProgrammaticBalance = true
      defer { isApplyingProgrammaticBalance = false }
      splitView.autosaveName = name
    }
    applySavedBalanceIfPossible(to: splitView)
  }

  private func nearestSplitView() -> NSSplitView? {
    var view = superview
    while let current = view {
      if let splitView = current as? NSSplitView {
        return splitView
      }
      view = current.superview
    }
    return nil
  }

  private func observe(_ splitView: NSSplitView) {
    removeResizeObserver()
    observedSplitView = splitView
    resizeObserver = NotificationCenter.default.addObserver(
      forName: NSSplitView.didResizeSubviewsNotification,
      object: splitView,
      queue: .main
    ) { [weak self, weak splitView] _ in
      guard let self, let splitView else { return }
      guard !self.isApplyingProgrammaticBalance else { return }
      if !self.didApplySavedBalance,
         UserDefaults.standard.object(forKey: self.balanceDefaultsKey) != nil {
        self.applySavedBalanceIfPossible(to: splitView)
        if self.didApplySavedBalance {
          return
        }
      }
      self.storeBalance(from: splitView)
    }
  }

  private func removeResizeObserver() {
    if let resizeObserver {
      NotificationCenter.default.removeObserver(resizeObserver)
    }
    resizeObserver = nil
  }

  private func applySavedBalanceIfPossible(to splitView: NSSplitView) {
    guard !didApplySavedBalance,
          !isApplyingProgrammaticBalance,
          splitView.subviews.count >= 2,
          splitView.bounds.width > 0,
          let savedBalance = UserDefaults.standard.object(forKey: balanceDefaultsKey) as? Double else {
      return
    }

    let availableWidth = max(splitView.bounds.width - splitView.dividerThickness, 1)
    let balance = min(max(savedBalance, 0.18), 0.82)
    didApplySavedBalance = true
    isApplyingProgrammaticBalance = true
    defer { isApplyingProgrammaticBalance = false }
    splitView.setPosition(availableWidth * balance, ofDividerAt: 0)
  }

  private func storeBalance(from splitView: NSSplitView) {
    guard splitView.subviews.count >= 2,
          splitView.bounds.width > 0 else {
      return
    }

    let availableWidth = max(splitView.bounds.width - splitView.dividerThickness, 1)
    let balance = splitView.subviews[0].frame.width / availableWidth
    guard balance.isFinite else { return }
    UserDefaults.standard.set(min(max(balance, 0.18), 0.82), forKey: balanceDefaultsKey)
  }

  private var balanceDefaultsKey: String {
    "SplitViewBalance.\(name)"
  }
}
