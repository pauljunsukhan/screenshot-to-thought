import Foundation

public struct ThoughtPromptLearningStore: Sendable {
  public let appSupportDirectory: URL

  public var stateURL: URL {
    appSupportDirectory.appendingPathComponent("thought-prompt-learning-state.json")
  }

  public init(appSupportDirectory: URL) {
    self.appSupportDirectory = appSupportDirectory
  }

  public func load() throws -> ThoughtPromptLearningState {
    try ensureDirectory()
    guard FileManager.default.fileExists(atPath: stateURL.path) else {
      return ThoughtPromptLearningState()
    }
    let data = try Data(contentsOf: stateURL)
    return try decoder().decode(ThoughtPromptLearningState.self, from: data)
  }

  public func unappliedEvents(from events: [ThoughtFeedbackEvent]) throws -> [ThoughtFeedbackEvent] {
    let applied = try load().appliedFeedbackEventIDs
    return events.filter { !applied.contains($0.id) }
  }

  @discardableResult
  public func markApplied(
    eventIDs: Set<String>,
    rationale: String?,
    now: Date = Date()
  ) throws -> ThoughtPromptLearningState {
    try ensureDirectory()
    var state = try load()
    let before = state.appliedFeedbackEventIDs.count
    state.appliedFeedbackEventIDs.formUnion(eventIDs)
    if state.appliedFeedbackEventIDs.count > before {
      state.revision += 1
      state.updatedAt = now
      state.lastRationale = rationale
    }
    try save(state)
    return state
  }

  public func save(_ state: ThoughtPromptLearningState) throws {
    try ensureDirectory()
    let data = try encoder().encode(state)
    try data.write(to: stateURL, options: .atomic)
  }

  private func ensureDirectory() throws {
    try FileManager.default.createDirectory(at: appSupportDirectory, withIntermediateDirectories: true)
  }

  private func encoder() -> JSONEncoder {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    return encoder
  }

  private func decoder() -> JSONDecoder {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return decoder
  }
}
