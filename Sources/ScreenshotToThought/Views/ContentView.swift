import AppKit
import ScreenshotToThoughtCore
import SwiftUI
import UniformTypeIdentifiers
import WebKit

struct ContentView: View {
  @EnvironmentObject private var model: AppModel
  @SceneStorage("selectedItemID") private var selectedItemID: String?
  @State private var isShowingThoughtSettings = false
  @State private var browseFilter = BrowseFilter.thought
  @State private var searchText = ""

  private let listAnimation = Animation.spring(response: 0.18, dampingFraction: 0.9)

  private var selectedItem: FeedItem? {
    if let selectedItemID, let item = browseItems.first(where: { $0.id == selectedItemID }) {
      return item
    }
    return browseItems.first
  }

  private var visibleItems: [FeedItem] {
    model.items.filter { !$0.isHidden }
  }

  private var browseItems: [FeedItem] {
    visibleItems.filter { item in
      browseFilter.includes(item)
        && matchesSearch(item)
    }
  }

  private var browseSections: [FeedDateSection] {
    FeedDateGrouper.sections(for: chronologicalItems)
  }

  private var starredItems: [FeedItem] {
    browseItems
      .filter(\.isStarred)
      .sorted { left, right in
        (left.starredAt ?? .distantPast) > (right.starredAt ?? .distantPast)
      }
  }

  private var chronologicalItems: [FeedItem] {
    browseItems.filter { !$0.isStarred }
  }

  private var hiddenCount: Int {
    model.items.filter(\.isHidden).count
  }

  private func matchesSearch(_ item: FeedItem) -> Bool {
    let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !query.isEmpty else { return true }
    return FeedDisplayPolicy.searchableText(for: item).contains(query)
  }

  var body: some View {
    NavigationSplitView {
      sidebarContent
        .navigationTitle("")
        .navigationSplitViewColumnWidth(min: 300, ideal: 340, max: 390)
    }
    detail: {
      detailContent
    }
    .frame(minWidth: 980, minHeight: 620)
    .background(ScrollbarHider())
    .sheet(isPresented: $isShowingThoughtSettings) {
      ThoughtSettingsView(
        settings: model.thoughtSettings,
        hiddenCount: hiddenCount,
        photosSnapshot: model.permissions.photos,
        workerStatus: model.workerStatus,
        pendingCount: model.pendingThoughtJobCount,
        scanMessage: model.scanMessage,
        onRequestPhotos: {
          Task { await model.requestPhotos() }
        },
        onRestoreHidden: {
          Task { await model.restoreHiddenItems() }
        },
        onRevealDataFolder: {
          model.revealDataFolder()
        }
      ) { settings in
        model.saveThoughtSettings(settings)
      }
    }
  }

  private var sidebarContent: some View {
    VStack(spacing: 0) {
      SidebarControls(searchText: $searchText)

      ScrollView(.vertical, showsIndicators: false) {
        LazyVStack(alignment: .leading, spacing: 2) {
          if !starredItems.isEmpty {
            SidebarSectionHeader(title: "Starred Links")
            ForEach(starredItems) { item in
              sidebarRow(for: item, placement: .starred)
                .id("\(item.id)-starred")
                .transition(.move(edge: .top).combined(with: .opacity))
            }
          }

          if browseSections.isEmpty && starredItems.isEmpty {
            EmptySidebarPlaceholder(title: "No matches", systemImage: "photo.on.rectangle")
              .padding(.horizontal, 12)
              .padding(.vertical, 10)
          }

          ForEach(browseSections) { section in
            SidebarSectionHeader(title: section.title)
            ForEach(section.items) { item in
              sidebarRow(for: item, placement: .chronological)
                .id("\(item.id)-chronological")
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
          }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 10)
      }
      .animation(listAnimation, value: starredItems.count)
      .animation(listAnimation, value: chronologicalItems.count)

      Divider()
      SidebarFooter(filter: $browseFilter) {
        isShowingThoughtSettings = true
      }
    }
  }

  @ViewBuilder
  private var detailContent: some View {
    if let selectedItem {
      FeedDetailView(
        item: selectedItem,
        thumbnailURL: model.thumbnailURL(for: selectedItem),
        isDownvoted: model.isDownvoted(selectedItem),
        isUpvoted: model.isUpvoted(selectedItem),
        onOpenInPhotos: {
          model.openInPhotos(selectedItem)
        },
        onDownvote: {
          moveOutOfCurrentList {
            await model.markThoughtAsOther(selectedItem)
          }
        },
        onUpvote: {
          moveOutOfCurrentList {
            await model.markOtherAsThought(selectedItem)
          }
        }
      )
    } else {
      EmptyFeedView()
    }
  }

  private enum SidebarRowPlacement {
    case starred
    case chronological
  }

  private func sidebarRow(for item: FeedItem, placement: SidebarRowPlacement) -> some View {
    let currentItem = model.items.first(where: { $0.id == item.id }) ?? item
    let isCurrentPlacement = placement == (currentItem.isStarred ? .starred : .chronological)
    let isSelected = selectedItem?.id == currentItem.id && isCurrentPlacement
    return
      FeedSidebarRow(
        item: currentItem,
        thumbnailURL: model.thumbnailURL(for: currentItem),
        onSelect: {
          selectedItemID = currentItem.id
        },
        onToggleStar: {
          toggleStar(currentItem)
        }
      )
      .padding(.horizontal, 8)
      .padding(.vertical, 3)
      .contentShape(Rectangle())
    .background {
      if isSelected {
        RoundedRectangle(cornerRadius: 8)
          .fill(Color.accentColor.opacity(0.14))
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: 8))
    .contextMenu {
      Button {
        toggleStar(currentItem)
      } label: {
        Label(currentItem.isStarred ? "Unstar" : "Star", systemImage: currentItem.isStarred ? "star.slash" : "star")
      }

      if currentItem.assetLocalIdentifier != nil {
        Button {
          model.openInPhotos(currentItem)
        } label: {
          Label("Show in Photos", systemImage: "photo")
        }
      }

      Button(role: .destructive) {
        moveOutOfCurrentList {
          await model.hide(currentItem)
        }
      } label: {
        Label("Hide", systemImage: "eye.slash")
      }
    }
  }

  private func toggleStar(_ item: FeedItem) {
    Task {
      await model.toggleStar(item)
    }
  }

  private func moveOutOfCurrentList(_ action: @escaping @MainActor () async -> Void) {
    withAnimation(listAnimation) {}
    Task {
      await action()
    }
  }
}

private struct ScrollbarHider: NSViewRepresentable {
  func makeNSView(context: Context) -> NSView {
    let view = NSView()
    DispatchQueue.main.async {
      Self.hideScrollbars(around: view)
    }
    return view
  }

  func updateNSView(_ nsView: NSView, context: Context) {
    DispatchQueue.main.async {
      Self.hideScrollbars(around: nsView)
    }
  }

  private static func hideScrollbars(around view: NSView) {
    if let contentView = view.window?.contentView {
      hideScrollbars(in: contentView)
    } else {
      hideScrollbars(in: view)
    }
  }

  private static func hideScrollbars(in view: NSView) {
    if let scrollView = view as? NSScrollView {
      scrollView.hasVerticalScroller = false
      scrollView.hasHorizontalScroller = false
      scrollView.autohidesScrollers = true
      scrollView.scrollerStyle = .overlay
    }
    view.subviews.forEach { hideScrollbars(in: $0) }
  }
}

private struct SidebarSectionHeader: View {
  var title: String

  var body: some View {
    Text(title)
      .font(.caption.weight(.semibold))
      .foregroundStyle(.secondary)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, 4)
      .padding(.top, 12)
      .padding(.bottom, 4)
  }
}

private struct SidebarControls: View {
  @Binding var searchText: String

  var body: some View {
    SidebarSearchField(text: $searchText)
    .padding(.horizontal, 12)
    .padding(.top, 10)
    .padding(.bottom, 8)
  }
}

private struct SidebarSearchField: View {
  @Binding var text: String

  var body: some View {
    HStack(spacing: 7) {
      Image(systemName: "magnifyingglass")
        .font(.caption)
        .foregroundStyle(.secondary)

      TextField("Search", text: $text)
        .textFieldStyle(.plain)

      if !text.isEmpty {
        Button {
          text = ""
        } label: {
          Image(systemName: "xmark.circle.fill")
            .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .help("Clear")
      }
    }
    .padding(.horizontal, 9)
    .padding(.vertical, 6)
    .background(.quaternary, in: RoundedRectangle(cornerRadius: 7))
  }
}

private enum BrowseFilter: String, CaseIterable, Identifiable {
  case thought
  case all
  case other

  var id: String { rawValue }

  var label: String {
    switch self {
    case .thought:
      return "Thought"
    case .all:
      return "All"
    case .other:
      return "Other"
    }
  }

  func includes(_ item: FeedItem) -> Bool {
    switch self {
    case .thought:
      return item.isScreenshotOfThought
    case .all:
      return true
    case .other:
      return !item.isScreenshotOfThought && !item.isPendingThoughtReview
    }
  }
}

private struct FeedDateSection: Identifiable {
  var id: String
  var title: String
  var items: [FeedItem]
}

private enum FeedDateGrouper {
  static func sections(for items: [FeedItem], calendar: Calendar = .current) -> [FeedDateSection] {
    let grouped = Dictionary(grouping: items) { item in
      calendar.startOfDay(for: item.capturedAt)
    }
    return grouped.keys
      .sorted(by: >)
      .map { day in
        FeedDateSection(
          id: String(day.timeIntervalSince1970),
          title: title(for: day, calendar: calendar),
          items: grouped[day, default: []].sorted { $0.capturedAt > $1.capturedAt }
        )
      }
  }

  private static func title(for day: Date, calendar: Calendar) -> String {
    if calendar.isDateInToday(day) {
      return "Today"
    }
    if calendar.isDateInYesterday(day) {
      return "Yesterday"
    }

    let formatter = DateFormatter()
    formatter.calendar = calendar
    formatter.dateStyle = .medium
    formatter.timeStyle = .none
    if calendar.component(.year, from: day) == calendar.component(.year, from: Date()) {
      formatter.setLocalizedDateFormatFromTemplate("EEEE MMM d")
    }
    return formatter.string(from: day)
  }
}

private struct SidebarFooter: View {
  @Binding var filter: BrowseFilter
  var onOpenSettings: () -> Void

  var body: some View {
    HStack(spacing: 10) {
      Button {
        onOpenSettings()
      } label: {
        Image(systemName: "gearshape")
          .font(.system(size: 14, weight: .medium))
          .frame(width: 28, height: 28)
      }
      .buttonStyle(.plain)
      .contentShape(Rectangle())
      .accessibilityLabel("Settings")
      .help("Settings")

      Picker("Filter", selection: $filter) {
        ForEach(BrowseFilter.allCases) { filter in
          Text(filter.label).tag(filter)
        }
      }
      .pickerStyle(.segmented)
      .controlSize(.small)
      .labelsHidden()
      .frame(width: 210)

      Spacer(minLength: 0)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 9)
  }
}

private struct EmptySidebarPlaceholder: View {
  var title: String
  var systemImage: String

  var body: some View {
    Label {
      Text(title)
        .foregroundStyle(.secondary)
    } icon: {
      Image(systemName: systemImage)
        .foregroundStyle(.secondary)
    }
  }
}

private struct PermissionRow: View {
  var snapshot: PermissionItemSnapshot
  var action: () -> Void

  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: iconName)
        .foregroundStyle(iconColor)
        .frame(width: 18)
      VStack(alignment: .leading, spacing: 2) {
        Text(snapshot.title)
          .font(.headline)
        Text(snapshot.state.rawValue.capitalized)
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      Spacer()
      if !snapshot.state.isReady {
        Button {
          action()
        } label: {
          Image(systemName: "gearshape")
        }
        .buttonStyle(.borderless)
        .help(snapshot.detail)
      }
    }
  }

  private var iconName: String {
    snapshot.state.isReady ? "checkmark.circle.fill" : "exclamationmark.circle.fill"
  }

  private var iconColor: Color {
    snapshot.state.isReady ? .green : .orange
  }
}

private struct AgentStatusRow: View {
  var settings: ThoughtSettings
  var status: ThoughtWorkerStatus?
  var pendingCount: Int

  var body: some View {
    Label {
      VStack(alignment: .leading, spacing: 2) {
        Text("Agent")
          .font(.headline)
        Text(subtitle)
          .font(.caption)
          .foregroundStyle(.secondary)
          .lineLimit(2)
      }
    } icon: {
      Image(systemName: iconName)
        .foregroundStyle(iconColor)
    }
  }

  private var subtitle: String {
    if status?.availableProviders.isEmpty == true {
      return "No agent found · \(pendingCount) pending"
    }

    let provider = providerLabel
    if pendingCount > 0 {
      return "\(provider) · \(pendingCount) pending"
    }
    return "Watching · \(provider) ready"
  }

  private var providerLabel: String {
    if let selectedProvider = status?.selectedProvider {
      return selectedProvider.label
    }
    if settings.preferredProvider == .automatic {
      if status?.availableProviders.contains(.codex) == true {
        return ThoughtAgentProvider.codex.label
      }
      if status?.availableProviders.contains(.claudeCode) == true {
        return ThoughtAgentProvider.claudeCode.label
      }
    }
    return settings.preferredProvider.label
  }

  private var iconName: String {
    if status?.availableProviders.isEmpty == true {
      return "exclamationmark.triangle.fill"
    }
    return pendingCount > 0 ? "hourglass.circle.fill" : "checkmark.circle.fill"
  }

  private var iconColor: Color {
    if status?.availableProviders.isEmpty == true {
      return .red
    }
    return pendingCount > 0 ? .orange : .green
  }
}

private struct FeedSidebarRow: View {
  var item: FeedItem
  var thumbnailURL: URL?
  var onSelect: () -> Void
  var onToggleStar: () -> Void

  var body: some View {
    HStack(spacing: 10) {
      SidebarThumbnailView(url: thumbnailURL)

      VStack(alignment: .leading, spacing: 3) {
        Text(FeedDisplayPolicy.displayTitle(for: item))
          .font(.callout)
          .lineLimit(1)
        Text(subtitle)
          .font(.caption)
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }

      Spacer(minLength: 0)

      Button {
        onToggleStar()
      } label: {
        Image(systemName: item.isStarred ? "star.fill" : "star")
          .font(.caption)
          .foregroundColor(item.isStarred ? .yellow : .secondary)
          .scaleEffect(item.isStarred ? 1.12 : 1.0)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(item.isStarred ? "Unstar screenshot" : "Star screenshot")
      .help(item.isStarred ? "Unstar" : "Star")
      .animation(.spring(response: 0.24, dampingFraction: 0.7), value: item.isStarred)
    }
    .frame(height: 54)
    .contentShape(Rectangle())
    .onTapGesture(perform: onSelect)
  }

  private var subtitle: String {
    let pieces = [
      Self.timeFormatter.string(from: item.capturedAt),
      FeedDisplayPolicy.effectiveSource(for: item).label,
      categoryLabel
    ].filter { !$0.isEmpty }
    return pieces.joined(separator: " · ")
  }

  private var categoryLabel: String {
    if item.isPendingThoughtReview {
      return "Pending"
    }
    if item.isScreenshotOfThought {
      return item.thoughtClassification.category.label
    }
    return "Other"
  }

  private static let timeFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.timeStyle = .short
    formatter.dateStyle = .none
    return formatter
  }()
}

private struct SidebarThumbnailView: View {
  var url: URL?
  private let side: CGFloat = 44

  var body: some View {
    Group {
      if let image {
        Image(nsImage: image)
          .resizable()
          .aspectRatio(contentMode: .fill)
      } else {
        Rectangle()
          .fill(.quaternary)
          .overlay {
            Image(systemName: "photo")
              .foregroundStyle(.secondary)
          }
      }
    }
    .frame(width: side, height: side)
    .clipped()
    .clipShape(RoundedRectangle(cornerRadius: 5))
    .overlay {
      RoundedRectangle(cornerRadius: 5)
        .stroke(.quaternary)
    }
  }

  private var image: NSImage? {
    CachedImageLoader.image(at: url)
  }
}

private struct ScreenshotPreviewView: View {
  var item: FeedItem
  var url: URL?
  var onOpenInPhotos: () -> Void
  @State private var imageRevision = 0

  var body: some View {
    ScreenshotFitView(url: url, revision: imageRevision)
    .contentShape(Rectangle())
    .help("Right-click for image actions")
    .contextMenu {
      Button {
        onOpenInPhotos()
      } label: {
        Label("Open in Photos", systemImage: "photo")
      }

      Button {
        copyImage()
      } label: {
        Label("Copy Image", systemImage: "doc.on.doc")
      }
      .disabled(url == nil)

      Button {
        cropImage()
      } label: {
        Label("Crop & Save...", systemImage: "crop")
      }
      .disabled(url == nil)

      Button {
        saveImage()
      } label: {
        Label("Save Image...", systemImage: "square.and.arrow.down")
      }
      .disabled(url == nil)
    }
  }

  private func copyImage() {
    guard let image else { return }
    NSPasteboard.general.clearContents()
    NSPasteboard.general.writeObjects([image])
  }

  private func saveImage() {
    guard let image, let data = Self.pngData(from: image) else { return }
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.png]
    panel.nameFieldStringValue = "\(suggestedFilename).png"
    panel.begin { response in
      guard response == .OK, let destination = panel.url else { return }
      try? data.write(to: destination, options: .atomic)
    }
  }

  private func cropImage() {
    guard let url else { return }
    ImageCropper.present(imageURL: url, suggestedFilename: suggestedFilename) {
      CachedImageLoader.invalidate(url)
      imageRevision += 1
    }
  }

  private var image: NSImage? {
    CachedImageLoader.image(at: url)
  }

  private var suggestedFilename: String {
    let title = FeedDisplayPolicy.displayTitle(for: item)
    let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " -_"))
    let sanitized = title.unicodeScalars
      .map { allowed.contains($0) ? Character($0) : "-" }
    let collapsed = String(sanitized)
      .components(separatedBy: .whitespacesAndNewlines)
      .filter { !$0.isEmpty }
      .joined(separator: " ")
      .trimmingCharacters(in: CharacterSet(charactersIn: " -_"))
    return collapsed.isEmpty ? "screenshot" : String(collapsed.prefix(80))
  }

  private static func pngData(from image: NSImage) -> Data? {
    guard let tiff = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff) else {
      return nil
    }
    return bitmap.representation(using: .png, properties: [:])
  }
}

private struct ScreenshotFitView: View {
  var url: URL?
  var revision: Int

  var body: some View {
    Group {
      if let image {
        GeometryReader { proxy in
          Image(nsImage: image)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(
              width: proxy.size.width,
              height: proxy.size.height,
              alignment: .top
            )
        }
      } else {
        ZStack {
          Rectangle()
            .fill(.quaternary)
          Image(systemName: "photo")
            .font(.system(size: 42))
            .foregroundStyle(.secondary)
        }
      }
    }
    .id("\(url?.absoluteString ?? "missing")-\(revision)")
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .clipped()
  }

  private var image: NSImage? {
    CachedImageLoader.image(at: url)
  }
}

private struct FeedDetailView: View {
  var item: FeedItem
  var thumbnailURL: URL?
  var isDownvoted: Bool
  var isUpvoted: Bool
  var onOpenInPhotos: () -> Void
  var onDownvote: () -> Void
  var onUpvote: () -> Void

  var body: some View {
    GeometryReader { geometry in
      if geometry.size.width < 760 {
        ScrollView {
          VStack(alignment: .leading, spacing: 18) {
            ScreenshotPreviewView(
              item: item,
              url: thumbnailURL,
              onOpenInPhotos: onOpenInPhotos
            )
              .frame(maxWidth: .infinity)
              .frame(height: 360)
            DetailTextColumn(
              item: item,
              isDownvoted: isDownvoted,
              isUpvoted: isUpvoted,
              onDownvote: onDownvote,
              onUpvote: onUpvote
            )
            .frame(minHeight: 320)
          }
          .padding(22)
        }
        .scrollIndicators(.hidden)
      } else {
        HSplitView {
          ScreenshotPreviewView(
            item: item,
            url: thumbnailURL,
            onOpenInPhotos: onOpenInPhotos
          )
            .frame(minWidth: 280, idealWidth: screenshotColumnWidth(for: geometry.size), maxWidth: .infinity)
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, detailActionRowReserve)

          DetailTextColumn(
            item: item,
            isDownvoted: isDownvoted,
            isUpvoted: isUpvoted,
            onDownvote: onDownvote,
            onUpvote: onUpvote
          )
          .frame(minWidth: 560, idealWidth: geometry.size.width * 0.64, maxWidth: .infinity)
          .padding(.bottom, 18)
        }
        .padding(.top, detailTopLift)
        .ignoresSafeArea(.container, edges: .top)
      }
    }
    .ignoresSafeArea(.container, edges: .top)
  }

  private func screenshotColumnWidth(for availableSize: CGSize) -> CGFloat {
    let aspect = min(max(screenshotAspectRatio, 0.36), 0.62)
    let usableImageHeight = max(availableSize.height - detailActionRowReserve - 18, 420)
    let naturalWidth = usableImageHeight * aspect + 32
    let lowerBound = max(availableSize.width * 0.28, 300)
    let textFirstLimit = availableSize.width - max(availableSize.width * 0.62, 560)
    let upperBound = min(min(availableSize.width * 0.36, textFirstLimit), 560)
    return min(max(naturalWidth, lowerBound), max(upperBound, lowerBound))
  }

  private var screenshotAspectRatio: CGFloat {
    guard let image = CachedImageLoader.image(at: thumbnailURL), image.size.height > 0 else {
      return 9 / 19.5
    }
    return image.size.width / image.size.height
  }

  private var detailActionRowReserve: CGFloat {
    40
  }

  private var detailTopLift: CGFloat {
    -24
  }
}

private struct DetailTextColumn: View {
  var item: FeedItem
  var isDownvoted: Bool
  var isUpvoted: Bool
  var onDownvote: () -> Void
  var onUpvote: () -> Void

  var body: some View {
    VStack(alignment: .trailing, spacing: 8) {
      HStack(spacing: 8) {
        CopyTextButton(text: copiedText)

        FeedbackControls(
          item: item,
          isDownvoted: isDownvoted,
          isUpvoted: isUpvoted,
          onDownvote: onDownvote,
          onUpvote: onUpvote
        )
      }
      .fixedSize()
      .frame(maxWidth: .infinity, alignment: .trailing)
      .padding(.trailing, 12)

      DetailReaderView(html: documentHTML)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.leading, 20)
        .padding(.trailing, 24)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  private var documentHTML: String {
    DetailReaderDocument.render(
      title: detailTitle,
      sourceContext: sourceContext,
      dateTimeText: dateTimeText,
      url: FeedDisplayPolicy.displayURL(for: item),
      bodyHTML: item.sourceResolution.state == .completed ? item.sourceResolution.semanticHTML : nil,
      fallbackText: bodyText
    )
  }

  private var copiedText: String {
    var parts = [dateTimeText, detailTitle]
    if let url = FeedDisplayPolicy.displayURL(for: item) {
      parts.append(url.absoluteString)
    }
    let body = bodyText.trimmingCharacters(in: .whitespacesAndNewlines)
    if !body.isEmpty {
      parts.append(body)
    }
    return parts.joined(separator: "\n\n")
  }

  private var bodyText: String {
    [
      item.sourceResolution.cleanText,
      item.summary,
      item.extractedText
    ]
    .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
    .first(where: { !$0.isEmpty }) ?? ""
  }

  private var detailTitle: String {
    let title = FeedDisplayPolicy.displayTitle(for: item)
    let sourcePrefix = "\(FeedDisplayPolicy.effectiveSource(for: item).label) - "
    if title.localizedCaseInsensitiveContains(sourcePrefix),
       title.lowercased().hasPrefix(sourcePrefix.lowercased()) {
      return String(title.dropFirst(sourcePrefix.count))
    }
    return title
  }

  private var sourceContext: String {
    let pieces = [
      FeedDisplayPolicy.effectiveSource(for: item).label,
      categoryLabel
    ].filter { !$0.isEmpty }
    return pieces.joined(separator: " · ")
  }

  private var dateTimeText: String {
    Self.dateFormatter.string(from: item.capturedAt)
  }

  private var categoryLabel: String {
    if item.isPendingThoughtReview {
      return "Pending"
    }
    if item.isScreenshotOfThought {
      return item.thoughtClassification.category.label
    }
    return "Other"
  }

  private static let dateFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateStyle = .medium
    formatter.timeStyle = .short
    return formatter
  }()
}

private struct CopyTextButton: View {
  var text: String

  var body: some View {
    Button {
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(text, forType: .string)
    } label: {
      Image(systemName: "doc.on.doc")
    }
    .buttonStyle(.bordered)
    .accessibilityLabel("Copy text")
    .help("Copy date, title, link, and text")
  }
}

private struct FeedbackControls: View {
  var item: FeedItem
  var isDownvoted: Bool
  var isUpvoted: Bool
  var onDownvote: () -> Void
  var onUpvote: () -> Void

  var body: some View {
    HStack(spacing: 8) {
      if item.isScreenshotOfThought {
        Button {
          onDownvote()
        } label: {
          Image(systemName: isDownvoted ? "hand.thumbsdown.fill" : "hand.thumbsdown")
        }
        .buttonStyle(.bordered)
        .disabled(isDownvoted)
        .accessibilityLabel(isDownvoted ? "Moved to Other" : "Move to Other")
        .help(isDownvoted ? "Moved to Other" : "Move to Other")
      } else if !item.isPendingThoughtReview {
        Button {
          onUpvote()
        } label: {
          Image(systemName: isUpvoted ? "hand.thumbsup.fill" : "hand.thumbsup")
        }
        .buttonStyle(.bordered)
        .disabled(isUpvoted)
        .accessibilityLabel(isUpvoted ? "Moved to Thought" : "Move to Thought")
        .help(isUpvoted ? "Moved to Thought" : "Move to Thought")
      }
    }
  }
}

private struct DetailReaderView: NSViewRepresentable {
  var html: String

  func makeCoordinator() -> Coordinator {
    Coordinator()
  }

  func makeNSView(context: Context) -> WKWebView {
    let view = WKWebView()
    view.navigationDelegate = context.coordinator
    view.setValue(false, forKey: "drawsBackground")
    Self.hideScrollers(in: view)
    DispatchQueue.main.async {
      Self.hideScrollers(in: view)
    }
    return view
  }

  func updateNSView(_ nsView: WKWebView, context: Context) {
    guard context.coordinator.loadedHTML != html else {
      Self.hideScrollers(in: nsView)
      return
    }
    context.coordinator.loadedHTML = html
    nsView.loadHTMLString(html, baseURL: nil)
    DispatchQueue.main.async {
      Self.hideScrollers(in: nsView)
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

  private static func hideScrollers(in view: NSView) {
    if let scrollView = view as? NSScrollView {
      scrollView.drawsBackground = false
      scrollView.hasVerticalScroller = false
      scrollView.hasHorizontalScroller = false
      scrollView.autohidesScrollers = true
      scrollView.scrollerStyle = .overlay
    }
    view.subviews.forEach { hideScrollers(in: $0) }
  }
}

private enum DetailReaderDocument {
  static func render(
    title: String,
    sourceContext: String,
    dateTimeText: String,
    url: URL?,
    bodyHTML html: String?,
    fallbackText: String
  ) -> String {
    let body = sanitizedBody(html: html, fallbackText: fallbackText, title: title)
    let titleHTML: String
    let linkMarkHTML: String
    if let url {
      let href = escapeAttribute(url.absoluteString)
      linkMarkHTML = #"<a class="link-mark" href="\#(href)" aria-label="Open source link">↗</a>"#
      titleHTML = #"<a class="title" href="\#(href)">\#(escape(title))</a>"#
    } else {
      linkMarkHTML = #"<span class="link-mark unavailable" aria-hidden="true">↗</span>"#
      titleHTML = #"<div class="title">\#(escape(title))</div>"#
    }
    return """
    <!doctype html>
    <html>
    <head>
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <style>
        html { margin: 0; background: transparent; }
        body {
          font: -apple-system-body;
          color: -apple-system-label;
          line-height: 1.5;
          margin: 0;
          padding: 4px 0 32px 0;
          background: transparent;
          overflow-y: auto;
          -webkit-user-select: text;
          user-select: text;
        }
        ::-webkit-scrollbar { width: 0; height: 0; display: none; background: transparent; }
        .meta {
          color: -apple-system-secondary-label;
          font-size: 15px;
          line-height: 1.35;
          margin-bottom: 18px;
          user-select: text;
        }
        .title-row {
          display: grid;
          grid-template-columns: 18px minmax(0, 1fr);
          column-gap: 8px;
          align-items: start;
          margin-bottom: 28px;
        }
        .link-mark {
          color: -apple-system-link;
          font-size: 16px;
          line-height: 1.1;
          padding-top: 4px;
          text-decoration: none;
          -webkit-user-select: none;
          user-select: none;
        }
        .link-mark.unavailable {
          color: -apple-system-tertiary-label;
        }
        .title {
          display: block;
          color: -apple-system-label;
          font: 700 24px/1.2 -apple-system, BlinkMacSystemFont, sans-serif;
          letter-spacing: 0;
          overflow-wrap: anywhere;
          text-decoration: none;
          cursor: text;
          -webkit-user-drag: none;
          -webkit-user-select: text;
          user-select: text;
        }
        .title:hover {
          text-decoration: none;
        }
        .content {
          font: -apple-system-body;
          line-height: 1.5;
          -webkit-user-select: text;
          user-select: text;
        }
        .content h1 {
          font: 700 24px/1.25 -apple-system, BlinkMacSystemFont, sans-serif;
          margin: 26px 0 14px;
        }
        .content h2 {
          font: 700 20px/1.3 -apple-system, BlinkMacSystemFont, sans-serif;
          margin: 22px 0 12px;
        }
        .content h3 {
          font: 650 17px/1.35 -apple-system, BlinkMacSystemFont, sans-serif;
          margin: 18px 0 10px;
        }
        .content h1:first-child,
        .content h2:first-child,
        .content h3:first-child {
          margin-top: 0;
        }
        .content p { margin: 0 0 18px; }
        a { color: -apple-system-link; }
        pre, code { white-space: pre-wrap; font-family: ui-monospace, SFMono-Regular, Menlo, monospace; }
        img, video, iframe, script, style, object, embed { display: none !important; }
      </style>
    </head>
    <body>
      <div class="meta">\(escape(sourceContext))&nbsp;&nbsp; \(escape(dateTimeText))</div>
      <div class="title-row">
        \(linkMarkHTML)
        \(titleHTML)
      </div>
      <main class="content">\(body)</main>
    </body>
    </html>
    """
  }

  private static func sanitizedBody(html: String?, fallbackText: String, title: String) -> String {
    let body = html?.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let body, !body.isEmpty else {
      return "<p>\(escape(fallbackText))</p>"
    }
    return removeDuplicateTitleHeadings(from: body, title: title)
      .replacingOccurrences(of: #"(?is)<script.*?</script>"#, with: "", options: .regularExpression)
      .replacingOccurrences(of: #"(?is)<style.*?</style>"#, with: "", options: .regularExpression)
  }

  private static func removeDuplicateTitleHeadings(from html: String, title: String) -> String {
    let pattern = #"(?is)<h[1-3]\b[^>]*>\s*(.*?)\s*</h[1-3]>"#
    guard let regex = try? NSRegularExpression(pattern: pattern) else {
      return html
    }

    let titleKey = normalizedText(title)
    guard !titleKey.isEmpty else { return html }

    let fullRange = NSRange(html.startIndex..<html.endIndex, in: html)
    let matches = regex.matches(in: html, range: fullRange)
    var result = html
    for match in matches.reversed() {
      guard match.numberOfRanges > 1,
            let innerRange = Range(match.range(at: 1), in: html),
            let fullMatchRange = Range(match.range(at: 0), in: result) else {
        continue
      }

      let headingKey = normalizedText(String(html[innerRange]))
      guard headingKey == titleKey else { continue }
      result.removeSubrange(fullMatchRange)
    }
    return result
  }

  private static func normalizedText(_ value: String) -> String {
    value
      .replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
      .replacingOccurrences(of: "&nbsp;", with: " ")
      .replacingOccurrences(of: "&amp;", with: "&")
      .replacingOccurrences(of: "&quot;", with: "\"")
      .replacingOccurrences(of: "&#39;", with: "'")
      .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
      .components(separatedBy: CharacterSet.alphanumerics.inverted)
      .filter { !$0.isEmpty }
      .joined(separator: " ")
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

private struct ThoughtSettingsView: View {
  @Environment(\.dismiss) private var dismiss
  @State private var draft: ThoughtSettings
  @State private var isDiagnosticsExpanded = false
  var hiddenCount: Int
  var photosSnapshot: PermissionItemSnapshot
  var workerStatus: ThoughtWorkerStatus?
  var pendingCount: Int
  var scanMessage: String
  var onRequestPhotos: () -> Void
  var onRestoreHidden: () -> Void
  var onRevealDataFolder: () -> Void
  var onSave: (ThoughtSettings) -> Void

  init(
    settings: ThoughtSettings,
    hiddenCount: Int,
    photosSnapshot: PermissionItemSnapshot,
    workerStatus: ThoughtWorkerStatus?,
    pendingCount: Int,
    scanMessage: String,
    onRequestPhotos: @escaping () -> Void,
    onRestoreHidden: @escaping () -> Void,
    onRevealDataFolder: @escaping () -> Void,
    onSave: @escaping (ThoughtSettings) -> Void
  ) {
    _draft = State(initialValue: settings)
    self.hiddenCount = hiddenCount
    self.photosSnapshot = photosSnapshot
    self.workerStatus = workerStatus
    self.pendingCount = pendingCount
    self.scanMessage = scanMessage
    self.onRequestPhotos = onRequestPhotos
    self.onRestoreHidden = onRestoreHidden
    self.onRevealDataFolder = onRevealDataFolder
    self.onSave = onSave
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Text("Settings")
          .font(.title2.weight(.semibold))
        Spacer()
        Button("Cancel") {
          dismiss()
        }
        Button("Save") {
          onSave(draft)
          dismiss()
        }
        .buttonStyle(.borderedProminent)
      }

      Picker("Agent", selection: $draft.preferredProvider) {
        ForEach(ThoughtAgentProvider.allCases) { provider in
          Text(provider.label).tag(provider)
        }
      }
      .pickerStyle(.segmented)

      Text("Taste Profile")
        .font(.headline)

      HStack {
        Label("\(hiddenCount) hidden", systemImage: "eye.slash")
          .foregroundStyle(.secondary)
        Spacer()
        Button {
          onRestoreHidden()
          dismiss()
        } label: {
          Label("Restore Hidden", systemImage: "arrow.uturn.backward")
        }
        .disabled(hiddenCount == 0)
      }

      TextEditor(text: $draft.tasteProfile)
        .font(.system(.body, design: .monospaced))
        .frame(minHeight: 360)
        .overlay {
          RoundedRectangle(cornerRadius: 8)
            .stroke(.quaternary)
        }

      DisclosureGroup("Diagnostics", isExpanded: $isDiagnosticsExpanded) {
        VStack(alignment: .leading, spacing: 12) {
          PermissionRow(snapshot: photosSnapshot, action: onRequestPhotos)
          AgentStatusRow(
            settings: draft,
            status: workerStatus,
            pendingCount: pendingCount
          )
          Text(scanMessage)
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(3)
            .textSelection(.enabled)
          Button {
            onRevealDataFolder()
          } label: {
            Label("Show Data Folder", systemImage: "folder")
          }
        }
        .padding(.top, 8)
      }
    }
    .padding(20)
    .frame(width: 720, height: 600)
  }
}

private struct ThumbnailView: View {
  var url: URL?

  var body: some View {
    Group {
      if let image {
        GeometryReader { proxy in
          Image(nsImage: image)
            .resizable()
            .scaledToFit()
            .frame(
              width: proxy.size.width,
              height: proxy.size.height,
              alignment: .top
            )
        }
      } else {
        ZStack {
          Rectangle()
            .fill(.quaternary)
          Image(systemName: "photo")
            .font(.system(size: 42))
            .foregroundStyle(.secondary)
        }
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: 8))
    .overlay {
      RoundedRectangle(cornerRadius: 8)
        .stroke(.quaternary)
    }
  }

  private var image: NSImage? {
    CachedImageLoader.image(at: url)
  }
}

private enum ImageCropper {
  private static var activeControllers: [CropWindowController] = []

  static func present(imageURL: URL, suggestedFilename: String, onSaved: @escaping () -> Void) {
    guard let image = NSImage(contentsOf: imageURL) else {
      return
    }
    let controller = CropWindowController(
      image: image,
      imageURL: imageURL,
      suggestedFilename: suggestedFilename,
      onSaved: onSaved
    )
    controller.onClose = {
      activeControllers.removeAll { $0 === controller }
    }
    activeControllers.append(controller)
    controller.showWindow(nil)
    NSApp.activate(ignoringOtherApps: true)
  }
}

private final class CropWindowController: NSWindowController, NSWindowDelegate {
  var onClose: () -> Void = {}

  private let cropView: CropSelectionView
  private let imageURL: URL
  private let onSaved: () -> Void
  private let saveButton = NSButton(title: "Crop & Save", target: nil, action: nil)

  init(image: NSImage, imageURL: URL, suggestedFilename: String, onSaved: @escaping () -> Void) {
    self.cropView = CropSelectionView(image: image)
    self.imageURL = imageURL
    self.onSaved = onSaved

    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 920, height: 680),
      styleMask: [.titled, .closable, .miniaturizable, .resizable],
      backing: .buffered,
      defer: false
    )
    window.title = "Crop \(suggestedFilename)"
    window.center()

    super.init(window: window)
    window.delegate = self
    buildContent()
  }

  required init?(coder: NSCoder) {
    nil
  }

  func windowWillClose(_ notification: Notification) {
    onClose()
  }

  @objc private func cancel() {
    close()
  }

  @objc private func saveCrop() {
    do {
      try ImageCropWriter.cropAndOverwrite(imageURL: imageURL, cropView: cropView)
      CachedImageLoader.invalidate(imageURL)
      onSaved()
      close()
    } catch {
      NSSound.beep()
    }
  }

  private func buildContent() {
    guard let window else { return }

    let root = NSView()
    root.translatesAutoresizingMaskIntoConstraints = false

    let label = NSTextField(labelWithString: "Drag over the screenshot to choose the area to keep.")
    label.textColor = .secondaryLabelColor
    label.translatesAutoresizingMaskIntoConstraints = false

    cropView.translatesAutoresizingMaskIntoConstraints = false
    cropView.onSelectionChanged = { [weak self] hasSelection in
      self?.saveButton.isEnabled = hasSelection
    }

    let cancelButton = NSButton(title: "Cancel", target: self, action: #selector(cancel))
    cancelButton.translatesAutoresizingMaskIntoConstraints = false

    saveButton.target = self
    saveButton.action = #selector(saveCrop)
    saveButton.bezelStyle = .rounded
    saveButton.keyEquivalent = "\r"
    saveButton.isEnabled = false
    saveButton.translatesAutoresizingMaskIntoConstraints = false

    let buttonRow = NSStackView(views: [cancelButton, saveButton])
    buttonRow.orientation = .horizontal
    buttonRow.spacing = 10
    buttonRow.alignment = .centerY
    buttonRow.translatesAutoresizingMaskIntoConstraints = false

    root.addSubview(label)
    root.addSubview(cropView)
    root.addSubview(buttonRow)
    window.contentView = root

    NSLayoutConstraint.activate([
      label.topAnchor.constraint(equalTo: root.topAnchor, constant: 16),
      label.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
      label.trailingAnchor.constraint(lessThanOrEqualTo: buttonRow.leadingAnchor, constant: -18),

      buttonRow.topAnchor.constraint(equalTo: root.topAnchor, constant: 12),
      buttonRow.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),

      cropView.topAnchor.constraint(equalTo: label.bottomAnchor, constant: 14),
      cropView.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
      cropView.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),
      cropView.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -18)
    ])
  }
}

private final class CropSelectionView: NSView {
  var onSelectionChanged: ((Bool) -> Void)?

  private let image: NSImage
  private var dragStart: NSPoint?
  private var selectionRect: NSRect? {
    didSet {
      onSelectionChanged?(usableSelectionRect != nil)
    }
  }

  init(image: NSImage) {
    self.image = image
    super.init(frame: .zero)
    wantsLayer = true
    layer?.cornerRadius = 8
    layer?.masksToBounds = true
  }

  required init?(coder: NSCoder) {
    nil
  }

  override var acceptsFirstResponder: Bool {
    true
  }

  override func draw(_ dirtyRect: NSRect) {
    NSColor.controlBackgroundColor.setFill()
    bounds.fill()

    let rect = imageRect
    image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)

    guard let selection = usableSelectionRect else { return }
    NSColor.black.withAlphaComponent(0.12).setFill()
    selection.fill()
    NSColor.controlAccentColor.setStroke()
    let path = NSBezierPath(rect: selection)
    path.lineWidth = 2
    path.stroke()
  }

  override func mouseDown(with event: NSEvent) {
    let point = clampedPoint(convert(event.locationInWindow, from: nil))
    guard imageRect.contains(point) else {
      selectionRect = nil
      needsDisplay = true
      return
    }
    dragStart = point
    selectionRect = NSRect(origin: point, size: .zero)
    needsDisplay = true
  }

  override func mouseDragged(with event: NSEvent) {
    guard let dragStart else { return }
    let point = clampedPoint(convert(event.locationInWindow, from: nil))
    selectionRect = Self.normalizedRect(from: dragStart, to: point)
    needsDisplay = true
  }

  override func mouseUp(with event: NSEvent) {
    dragStart = nil
    if usableSelectionRect == nil {
      selectionRect = nil
      needsDisplay = true
    }
  }

  func selectedImageRect(for cgImage: CGImage) -> CGRect? {
    guard let selection = usableSelectionRect else { return nil }
    let rect = imageRect
    guard rect.width > 0, rect.height > 0 else { return nil }

    let scaleX = CGFloat(cgImage.width) / rect.width
    let scaleY = CGFloat(cgImage.height) / rect.height
    let x = (selection.minX - rect.minX) * scaleX
    let y = (rect.maxY - selection.maxY) * scaleY
    let width = selection.width * scaleX
    let height = selection.height * scaleY
    return CGRect(x: x, y: y, width: width, height: height).integral
  }

  private var usableSelectionRect: NSRect? {
    guard let selectionRect else { return nil }
    let selection = selectionRect.intersection(imageRect)
    guard selection.width >= 8, selection.height >= 8 else { return nil }
    return selection
  }

  private var imageRect: NSRect {
    let imageSize = normalized(image.size)
    let available = bounds.insetBy(dx: 16, dy: 16)
    guard available.width > 0, available.height > 0 else { return .zero }

    let scale = min(available.width / imageSize.width, available.height / imageSize.height)
    let size = NSSize(width: imageSize.width * scale, height: imageSize.height * scale)
    return NSRect(
      x: available.midX - size.width / 2,
      y: available.midY - size.height / 2,
      width: size.width,
      height: size.height
    )
  }

  private func clampedPoint(_ point: NSPoint) -> NSPoint {
    let rect = imageRect
    return NSPoint(
      x: min(max(point.x, rect.minX), rect.maxX),
      y: min(max(point.y, rect.minY), rect.maxY)
    )
  }

  private func normalized(_ size: NSSize) -> NSSize {
    NSSize(width: max(size.width, 1), height: max(size.height, 1))
  }

  private static func normalizedRect(from start: NSPoint, to end: NSPoint) -> NSRect {
    NSRect(
      x: min(start.x, end.x),
      y: min(start.y, end.y),
      width: abs(end.x - start.x),
      height: abs(end.y - start.y)
    )
  }
}

private enum ImageCropWriter {
  static func cropAndOverwrite(imageURL: URL, cropView: CropSelectionView) throws {
    guard let image = NSImage(contentsOf: imageURL),
          let cgImage = image.cgImageValue,
          let cropRect = cropView.selectedImageRect(for: cgImage),
          let cropped = cgImage.cropping(to: cropRect) else {
      throw CocoaError(.fileReadCorruptFile)
    }

    let bitmap = NSBitmapImageRep(cgImage: cropped)
    let fileType = fileType(for: imageURL)
    let properties: [NSBitmapImageRep.PropertyKey: Any] =
      fileType == .jpeg ? [.compressionFactor: 0.94] : [:]

    guard let data = bitmap.representation(using: fileType, properties: properties) else {
      throw CocoaError(.fileWriteUnknown)
    }
    try data.write(to: imageURL, options: .atomic)
  }

  private static func fileType(for url: URL) -> NSBitmapImageRep.FileType {
    switch url.pathExtension.lowercased() {
    case "jpg", "jpeg":
      return .jpeg
    case "tif", "tiff":
      return .tiff
    case "gif":
      return .gif
    default:
      return .png
    }
  }
}

private extension NSImage {
  var cgImageValue: CGImage? {
    var rect = NSRect(origin: .zero, size: size)
    return cgImage(forProposedRect: &rect, context: nil, hints: nil)
  }
}

private enum CachedImageLoader {
  private static let cache = NSCache<NSURL, NSImage>()

  static func image(at url: URL?) -> NSImage? {
    guard let url else { return nil }
    let key = url as NSURL
    if let cached = cache.object(forKey: key) {
      return cached
    }
    guard let image = NSImage(contentsOf: url) else {
      return nil
    }
    cache.setObject(image, forKey: key)
    return image
  }

  static func invalidate(_ url: URL?) {
    guard let url else { return }
    cache.removeObject(forKey: url as NSURL)
  }
}

private struct EmptyFeedView: View {
  var body: some View {
    ContentUnavailableView(
      "No Screenshots",
      systemImage: "photo.on.rectangle",
      description: Text("Waiting for imported screenshots.")
    )
  }
}
