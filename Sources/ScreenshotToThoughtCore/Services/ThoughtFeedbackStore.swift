import Foundation

public actor ThoughtFeedbackStore {
  public nonisolated let appSupportDirectory: URL
  public nonisolated let eventsURL: URL

  public init(appSupportDirectory: URL? = nil) {
    let baseDirectory = appSupportDirectory ?? FileManager.default
      .urls(for: .applicationSupportDirectory, in: .userDomainMask)
      .first!
      .appendingPathComponent("ScreenshotToThought", isDirectory: true)
    self.appSupportDirectory = baseDirectory
    self.eventsURL = baseDirectory.appendingPathComponent("thought-feedback-events.jsonl")
  }

  public func append(_ event: ThoughtFeedbackEvent) throws {
    try ensureDirectory()
    let data = try encoder().encode(event)
    var line = data
    line.append(0x0A)
    if FileManager.default.fileExists(atPath: eventsURL.path) {
      let handle = try FileHandle(forWritingTo: eventsURL)
      try handle.seekToEnd()
      try handle.write(contentsOf: line)
      try handle.close()
    } else {
      try line.write(to: eventsURL, options: .atomic)
    }
  }

  public func events() throws -> [ThoughtFeedbackEvent] {
    try ensureDirectory()
    guard FileManager.default.fileExists(atPath: eventsURL.path) else {
      return []
    }
    let data = try Data(contentsOf: eventsURL)
    guard let text = String(data: data, encoding: .utf8) else {
      return []
    }
    return text
      .split(separator: "\n")
      .compactMap { line in
        try? decoder().decode(ThoughtFeedbackEvent.self, from: Data(line.utf8))
      }
  }

  public func downvotedItemIDs() throws -> Set<String> {
    try thoughtToOtherItemIDs()
  }

  public func thoughtToOtherItemIDs() throws -> Set<String> {
    Set(try latestActionsByItemID()
      .filter { $0.value == .thoughtToOther }
      .map(\.key))
  }

  public func otherToThoughtItemIDs() throws -> Set<String> {
    Set(try latestActionsByItemID()
      .filter { $0.value == .otherToThought }
      .map(\.key))
  }

  public func latestActionsByItemID() throws -> [String: ThoughtFeedbackAction] {
    var latest: [String: ThoughtFeedbackEvent] = [:]
    for event in try events() {
      guard let existing = latest[event.itemID] else {
        latest[event.itemID] = event
        continue
      }
      if event.createdAt >= existing.createdAt {
        latest[event.itemID] = event
      }
    }
    return latest.mapValues(\.action)
  }

  private func ensureDirectory() throws {
    try FileManager.default.createDirectory(at: appSupportDirectory, withIntermediateDirectories: true)
  }

  private func encoder() -> JSONEncoder {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    encoder.outputFormatting = [.sortedKeys]
    return encoder
  }

  private func decoder() -> JSONDecoder {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return decoder
  }
}
