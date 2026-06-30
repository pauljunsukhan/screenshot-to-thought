import AppKit
import ScreenshotToThoughtCore
import SwiftUI

enum SidebarLayoutMetrics {
  static let columnMinWidth: CGFloat = 300
  static let columnIdealWidth: CGFloat = 340
  static let columnMaxWidth: CGFloat = 390

  static let listSectionSpacing: CGFloat = 2
  static let listHorizontalPadding: CGFloat = 10
  static let listBottomPadding: CGFloat = 10

  static let rowHeight: CGFloat = 54
  static let rowHorizontalPadding: CGFloat = 8
  static let rowVerticalPadding: CGFloat = 3
  static let rowCornerRadius: CGFloat = 8
  static let rowContentSpacing: CGFloat = 10
  static let rowTextSpacing: CGFloat = 3

  static let thumbnailSize: CGFloat = 44
  static let thumbnailCornerRadius: CGFloat = 5

  static let sectionHeaderHorizontalPadding: CGFloat = 4
  static let sectionHeaderTopPadding: CGFloat = 12
  static let sectionHeaderBottomPadding: CGFloat = 4

  static let emptyHorizontalPadding: CGFloat = 12
  static let emptyVerticalPadding: CGFloat = 10

  static let searchHorizontalPadding: CGFloat = 12
  static let searchTopPadding: CGFloat = 10
  static let searchBottomPadding: CGFloat = 8
  static let searchFieldSpacing: CGFloat = 7
  static let searchFieldHorizontalPadding: CGFloat = 9
  static let searchFieldVerticalPadding: CGFloat = 6
  static let searchFieldCornerRadius: CGFloat = 7

  static let footerSpacing: CGFloat = 10
  static let footerHorizontalPadding: CGFloat = 14
  static let footerVerticalPadding: CGFloat = 9
  static let footerSettingsButtonSize: CGFloat = 28
  static let footerFilterWidth: CGFloat = 210
}

struct FeedSidebarView: View {
  @Binding var searchText: String
  @Binding var filter: BrowseFilter
  var selectedItemID: String?
  var starredItems: [FeedItem]
  var sections: [FeedDateSection]
  var listAnimation: Animation
  var currentItem: (FeedItem) -> FeedItem
  var thumbnailURL: (FeedItem) -> URL?
  var onSelect: (FeedItem) -> Void
  var onToggleStar: (FeedItem) -> Void
  var onOpenInPhotos: (FeedItem) -> Void
  var onHide: (FeedItem) -> Void
  var onOpenSettings: () -> Void

  var body: some View {
    VStack(spacing: 0) {
      SidebarControls(searchText: $searchText)

      ScrollView(.vertical, showsIndicators: false) {
        LazyVStack(alignment: .leading, spacing: SidebarLayoutMetrics.listSectionSpacing) {
          if !starredItems.isEmpty {
            SidebarSectionHeader(title: "Starred Links")
            ForEach(starredItems) { item in
              sidebarRow(for: item, placement: .starred)
                .id("\(item.id)-starred")
                .transition(.move(edge: .top).combined(with: .opacity))
            }
          }

          if sections.isEmpty && starredItems.isEmpty {
            EmptySidebarPlaceholder(title: "No matches", systemImage: "photo.on.rectangle")
              .padding(.horizontal, SidebarLayoutMetrics.emptyHorizontalPadding)
              .padding(.vertical, SidebarLayoutMetrics.emptyVerticalPadding)
          }

          ForEach(sections) { section in
            SidebarSectionHeader(title: section.title)
            ForEach(section.items) { item in
              sidebarRow(for: item, placement: .chronological)
                .id("\(item.id)-chronological")
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
          }
        }
        .padding(.horizontal, SidebarLayoutMetrics.listHorizontalPadding)
        .padding(.bottom, SidebarLayoutMetrics.listBottomPadding)
      }
      .animation(listAnimation, value: starredItems.count)
      .animation(listAnimation, value: chronologicalItemCount)

      Divider()
      SidebarFooter(filter: $filter, onOpenSettings: onOpenSettings)
    }
  }

  private var chronologicalItemCount: Int {
    sections.reduce(0) { count, section in
      count + section.items.count
    }
  }

  private func sidebarRow(for item: FeedItem, placement: SidebarRowPlacement) -> some View {
    let resolvedItem = currentItem(item)
    let isSelected = selectedItemID == resolvedItem.id && placement.matches(resolvedItem)

    return FeedSidebarRow(
      item: resolvedItem,
      thumbnailURL: thumbnailURL(resolvedItem),
      onSelect: {
        onSelect(resolvedItem)
      },
      onToggleStar: {
        onToggleStar(resolvedItem)
      }
    )
    .padding(.horizontal, SidebarLayoutMetrics.rowHorizontalPadding)
    .padding(.vertical, SidebarLayoutMetrics.rowVerticalPadding)
    .contentShape(Rectangle())
    .background {
      if isSelected {
        RoundedRectangle(cornerRadius: SidebarLayoutMetrics.rowCornerRadius)
          .fill(Color.accentColor.opacity(0.14))
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: SidebarLayoutMetrics.rowCornerRadius))
    .contextMenu {
      Button {
        onToggleStar(resolvedItem)
      } label: {
        Label(
          resolvedItem.isStarred ? "Unstar" : "Star",
          systemImage: resolvedItem.isStarred ? "star.slash" : "star"
        )
      }

      if resolvedItem.assetLocalIdentifier != nil {
        Button {
          onOpenInPhotos(resolvedItem)
        } label: {
          Label("Show in Photos", systemImage: "photo")
        }
      }

      Button(role: .destructive) {
        onHide(resolvedItem)
      } label: {
        Label("Hide", systemImage: "eye.slash")
      }
    }
  }
}

enum BrowseFilter: String, CaseIterable, Identifiable {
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

struct FeedDateSection: Identifiable {
  var id: String
  var title: String
  var items: [FeedItem]
}

enum FeedDateGrouper {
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

private enum SidebarRowPlacement {
  case starred
  case chronological

  func matches(_ item: FeedItem) -> Bool {
    switch self {
    case .starred:
      return item.isStarred
    case .chronological:
      return !item.isStarred
    }
  }
}

private struct SidebarControls: View {
  @Binding var searchText: String

  var body: some View {
    SidebarSearchField(text: $searchText)
      .padding(.horizontal, SidebarLayoutMetrics.searchHorizontalPadding)
      .padding(.top, SidebarLayoutMetrics.searchTopPadding)
      .padding(.bottom, SidebarLayoutMetrics.searchBottomPadding)
  }
}

private struct SidebarSearchField: View {
  @Binding var text: String

  var body: some View {
    HStack(spacing: SidebarLayoutMetrics.searchFieldSpacing) {
      Image(systemName: "magnifyingglass")
        .font(.caption)
        .foregroundStyle(.secondary)

      TextField("Search", text: $text)
        .textFieldStyle(.plain)
        .accessibilityLabel("Search screenshots")
        .help("Search screenshots")

      if !text.isEmpty {
        Button {
          text = ""
        } label: {
          Image(systemName: "xmark.circle.fill")
            .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Clear search")
        .help("Clear search")
      }
    }
    .padding(.horizontal, SidebarLayoutMetrics.searchFieldHorizontalPadding)
    .padding(.vertical, SidebarLayoutMetrics.searchFieldVerticalPadding)
    .background(.quaternary, in: RoundedRectangle(cornerRadius: SidebarLayoutMetrics.searchFieldCornerRadius))
  }
}

private struct SidebarSectionHeader: View {
  var title: String

  var body: some View {
    Text(title)
      .font(.caption.weight(.semibold))
      .foregroundStyle(.secondary)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, SidebarLayoutMetrics.sectionHeaderHorizontalPadding)
      .padding(.top, SidebarLayoutMetrics.sectionHeaderTopPadding)
      .padding(.bottom, SidebarLayoutMetrics.sectionHeaderBottomPadding)
  }
}

private struct SidebarFooter: View {
  @Binding var filter: BrowseFilter
  var onOpenSettings: () -> Void

  var body: some View {
    HStack(spacing: SidebarLayoutMetrics.footerSpacing) {
      Button {
        onOpenSettings()
      } label: {
        Image(systemName: "gearshape")
          .font(.system(size: 14, weight: .medium))
          .frame(
            width: SidebarLayoutMetrics.footerSettingsButtonSize,
            height: SidebarLayoutMetrics.footerSettingsButtonSize
          )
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
      .frame(width: SidebarLayoutMetrics.footerFilterWidth)
      .accessibilityLabel("Browse filter")
      .help("Browse filter")

      Spacer(minLength: 0)
    }
    .padding(.horizontal, SidebarLayoutMetrics.footerHorizontalPadding)
    .padding(.vertical, SidebarLayoutMetrics.footerVerticalPadding)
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

private struct FeedSidebarRow: View {
  var item: FeedItem
  var thumbnailURL: URL?
  var onSelect: () -> Void
  var onToggleStar: () -> Void

  var body: some View {
    HStack(spacing: SidebarLayoutMetrics.rowContentSpacing) {
      SidebarThumbnailView(url: thumbnailURL)

      VStack(alignment: .leading, spacing: SidebarLayoutMetrics.rowTextSpacing) {
        Text(title)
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
    .frame(height: SidebarLayoutMetrics.rowHeight)
    .contentShape(Rectangle())
    .onTapGesture(perform: onSelect)
    .accessibilityAction(named: Text("Open screenshot")) {
      onSelect()
    }
  }

  private var title: String {
    FeedDisplayPolicy.displayTitle(for: item)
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
    .frame(width: SidebarLayoutMetrics.thumbnailSize, height: SidebarLayoutMetrics.thumbnailSize)
    .clipped()
    .clipShape(RoundedRectangle(cornerRadius: SidebarLayoutMetrics.thumbnailCornerRadius))
    .overlay {
      RoundedRectangle(cornerRadius: SidebarLayoutMetrics.thumbnailCornerRadius)
        .stroke(.quaternary)
    }
  }

  private var image: NSImage? {
    CachedImageLoader.image(at: url)
  }
}
