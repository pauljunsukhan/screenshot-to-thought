import Foundation

public enum CodexAppServerTransport {
  public static var isEnabled: Bool {
    let value = environmentValue("SCREENSHOT_TO_THOUGHT_CODEX_TRANSPORT")?.lowercased()
    return value != "exec" && value != "cli"
  }

  public static var allowsExecFallback: Bool {
    let value = environmentValue("SCREENSHOT_TO_THOUGHT_CODEX_APP_SERVER_FALLBACK")?.lowercased()
    return value != "0" && value != "false" && value != "no"
  }

  public static var model: String {
    environmentValue("SCREENSHOT_TO_THOUGHT_CODEX_MODEL") ?? "gpt-5.5"
  }

  public static var effort: String {
    environmentValue("SCREENSHOT_TO_THOUGHT_CODEX_EFFORT") ?? "medium"
  }

  public static var poolSize: Int {
    let configured = Int(environmentValue("SCREENSHOT_TO_THOUGHT_CODEX_APP_SERVER_POOL") ?? "") ?? 4
    return min(max(configured, 1), 10)
  }

  public static var turnTimeoutSeconds: TimeInterval {
    TimeInterval(environmentValue("SCREENSHOT_TO_THOUGHT_CODEX_TURN_TIMEOUT_SECONDS") ?? "") ?? 180
  }

  public static var summary: String {
    isEnabled
      ? "codex-app-server model=\(model) effort=\(effort) pool=\(poolSize)"
      : "codex-exec model=\(model) effort=\(effort)"
  }

  public static func run(
    executable: URL,
    prompt: String,
    imagePaths: [String],
    cwd: String = FileManager.default.currentDirectoryPath,
    networkAccess: Bool = false,
    fullAccess: Bool = false
  ) throws -> String {
    try CodexAppServerPool.shared.run(
      executable: executable,
      prompt: prompt,
      imagePaths: imagePaths,
      cwd: cwd,
      model: model,
      effort: effort,
      networkAccess: networkAccess,
      fullAccess: fullAccess,
      timeoutSeconds: turnTimeoutSeconds
    )
  }

  private static func environmentValue(_ key: String) -> String? {
    guard let value = ProcessInfo.processInfo.environment[key],
          !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      return nil
    }
    return value
  }
}

public enum CodexAppServerTransportError: LocalizedError {
  case processExited(String)
  case timeout(String)
  case protocolError(String)
  case responseError(String)
  case missingResponse(String)

  public var errorDescription: String? {
    switch self {
    case .processExited(let details):
      return "Codex app-server exited before completing the turn: \(details)"
    case .timeout(let details):
      return "Codex app-server timed out: \(details)"
    case .protocolError(let details):
      return "Codex app-server protocol error: \(details)"
    case .responseError(let details):
      return "Codex app-server returned an error: \(details)"
    case .missingResponse(let details):
      return "Codex app-server response was missing expected data: \(details)"
    }
  }
}

private final class CodexAppServerPool: @unchecked Sendable {
  static let shared = CodexAppServerPool()

  private let condition = NSCondition()
  private var runners: [CodexAppServerRunner] = []
  private var available: [CodexAppServerRunner] = []

  func run(
    executable: URL,
    prompt: String,
    imagePaths: [String],
    cwd: String,
    model: String,
    effort: String,
    networkAccess: Bool,
    fullAccess: Bool,
    timeoutSeconds: TimeInterval
  ) throws -> String {
    let runner = acquireRunner(executable: executable)
    defer { releaseRunner(runner) }

    do {
      return try runner.run(
        prompt: prompt,
        imagePaths: imagePaths,
        cwd: cwd,
        model: model,
        effort: effort,
        networkAccess: networkAccess,
        fullAccess: fullAccess,
        timeoutSeconds: timeoutSeconds
      )
    } catch {
      runner.reset()
      throw error
    }
  }

  private func acquireRunner(executable: URL) -> CodexAppServerRunner {
    condition.lock()
    defer { condition.unlock() }

    while true {
      if let index = available.lastIndex(where: { $0.executable == executable }) {
        return available.remove(at: index)
      }

      if runners.filter({ $0.executable == executable }).count < CodexAppServerTransport.poolSize {
        let runner = CodexAppServerRunner(executable: executable)
        runners.append(runner)
        return runner
      }

      condition.wait()
    }
  }

  private func releaseRunner(_ runner: CodexAppServerRunner) {
    condition.lock()
    available.append(runner)
    condition.signal()
    condition.unlock()
  }
}

private final class CodexAppServerRunner: @unchecked Sendable {
  let executable: URL

  private let runLock = NSLock()
  private let messageCondition = NSCondition()
  private var process: Process?
  private var stdinHandle: FileHandle?
  private var stdoutBuffer = Data()
  private var pendingMessages: [[String: Any]] = []
  private var stderrTail = Data()
  private var didReachEOF = false
  private var nextRequestID = 1
  private var isInitialized = false

  init(executable: URL) {
    self.executable = executable
  }

  func run(
    prompt: String,
    imagePaths: [String],
    cwd: String,
    model: String,
    effort: String,
    networkAccess: Bool,
    fullAccess: Bool,
    timeoutSeconds: TimeInterval
  ) throws -> String {
    runLock.lock()
    defer { runLock.unlock() }

    try startIfNeeded()
    try initializeIfNeeded(timeoutSeconds: timeoutSeconds)
    let threadID = try startThread(
      cwd: cwd,
      model: model,
      fullAccess: fullAccess,
      timeoutSeconds: timeoutSeconds
    )
    return try startTurn(
      threadID: threadID,
      prompt: prompt,
      imagePaths: imagePaths,
      cwd: cwd,
      model: model,
      effort: effort,
      networkAccess: networkAccess,
      fullAccess: fullAccess,
      timeoutSeconds: timeoutSeconds
    )
  }

  func reset() {
    runLock.lock()
    defer { runLock.unlock() }
    stopProcess()
  }

  private func startIfNeeded() throws {
    if let process, process.isRunning, stdinHandle != nil {
      return
    }

    stopProcess()

    let process = Process()
    process.executableURL = executable
    process.arguments = ["app-server", "--listen", "stdio://"]

    let stdin = Pipe()
    let stdout = Pipe()
    let stderr = Pipe()
    process.standardInput = stdin
    process.standardOutput = stdout
    process.standardError = stderr

    stdout.fileHandleForReading.readabilityHandler = { [weak self] handle in
      let data = handle.availableData
      self?.appendStdout(data)
    }
    stderr.fileHandleForReading.readabilityHandler = { [weak self] handle in
      let data = handle.availableData
      self?.appendStderr(data)
    }
    process.terminationHandler = { [weak self] _ in
      self?.markEOF()
    }

    self.process = process
    self.stdinHandle = stdin.fileHandleForWriting
    self.stdoutBuffer = Data()
    self.pendingMessages = []
    self.stderrTail = Data()
    self.didReachEOF = false
    self.isInitialized = false

    try process.run()
  }

  private func initializeIfNeeded(timeoutSeconds: TimeInterval) throws {
    guard !isInitialized else { return }

    _ = try request(
      method: "initialize",
      params: [
        "clientInfo": [
          "name": "screenshot_to_thought",
          "title": "Screenshot to Thought",
          "version": "0.1.0"
        ],
        "capabilities": [
          "experimentalApi": true
        ]
      ],
      timeoutSeconds: timeoutSeconds
    )
    try send(method: "initialized", id: nil, params: [:])
    isInitialized = true
  }

  private func startThread(
    cwd: String,
    model: String,
    fullAccess: Bool,
    timeoutSeconds: TimeInterval
  ) throws -> String {
    let result = try request(
      method: "thread/start",
      params: [
        "model": model,
        "cwd": cwd,
        "runtimeWorkspaceRoots": [cwd],
        "sandbox": fullAccess ? "danger-full-access" : "read-only",
        "approvalPolicy": "never",
        "ephemeral": true
      ],
      timeoutSeconds: timeoutSeconds
    )

    guard let thread = result["thread"] as? [String: Any],
          let threadID = thread["id"] as? String else {
      throw CodexAppServerTransportError.missingResponse("thread/start did not include result.thread.id")
    }
    return threadID
  }

  private func startTurn(
    threadID: String,
    prompt: String,
    imagePaths: [String],
    cwd: String,
    model: String,
    effort: String,
    networkAccess: Bool,
    fullAccess: Bool,
    timeoutSeconds: TimeInterval
  ) throws -> String {
    let requestID = nextID()
    var input: [[String: Any]] = [
      [
        "type": "text",
        "text": prompt,
        "text_elements": []
      ]
    ]
    input.append(contentsOf: imagePaths.map { path in
      [
        "type": "localImage",
        "path": path
      ]
    })

    try send(
      method: "turn/start",
      id: requestID,
      params: [
        "threadId": threadID,
        "input": input,
        "cwd": cwd,
        "runtimeWorkspaceRoots": [cwd],
        "sandboxPolicy": sandboxPolicy(fullAccess: fullAccess, networkAccess: networkAccess),
        "approvalPolicy": "never",
        "model": model,
        "effort": effort
      ]
    )

    let deadline = Date().addingTimeInterval(timeoutSeconds)
    var turnID: String?
    var streamedText = ""
    var completedText: String?

    while Date() < deadline {
      let message = try nextMessage(until: deadline)

      if intValue(message["id"]) == requestID {
        if let error = message["error"] as? [String: Any] {
          throw CodexAppServerTransportError.responseError(describe(error))
        }
        if let result = message["result"] as? [String: Any],
           let turn = result["turn"] as? [String: Any] {
          turnID = (turn["id"] as? String) ?? turnID
          completedText = extractAgentText(from: turn) ?? completedText
          if let status = turn["status"] as? String, status == "failed" {
            throw CodexAppServerTransportError.responseError(extractTurnError(from: turn))
          }
          if let status = turn["status"] as? String, status == "completed",
             let completedText, !completedText.isEmpty {
            return completedText
          }
        }
        continue
      }

      guard let method = message["method"] as? String,
            let params = message["params"] as? [String: Any] else {
        continue
      }

      if method == "turn/started",
         let turn = params["turn"] as? [String: Any] {
        turnID = (turn["id"] as? String) ?? turnID
      } else if method == "item/agentMessage/delta",
                params["threadId"] as? String == threadID,
                turnMatches(params["turnId"] as? String, expected: turnID) {
        streamedText += params["delta"] as? String ?? ""
      } else if method == "item/completed",
                params["threadId"] as? String == threadID,
                turnMatches(params["turnId"] as? String, expected: turnID),
                let item = params["item"] as? [String: Any],
                item["type"] as? String == "agentMessage" {
        completedText = item["text"] as? String ?? completedText
      } else if method == "turn/completed",
                params["threadId"] as? String == threadID,
                let turn = params["turn"] as? [String: Any],
                turnMatches(turn["id"] as? String, expected: turnID) {
        if let status = turn["status"] as? String, status == "failed" {
          throw CodexAppServerTransportError.responseError(extractTurnError(from: turn))
        }
        if let text = extractAgentText(from: turn), !text.isEmpty {
          return text
        }
        if let completedText, !completedText.isEmpty {
          return completedText
        }
        if !streamedText.isEmpty {
          return streamedText
        }
        throw CodexAppServerTransportError.missingResponse("turn/completed had no agent message text")
      } else if method == "error" || method == "warning" || method == "guardianWarning" {
        if let message = params["message"] as? String, !message.isEmpty {
          completedText = completedText ?? "Codex app-server \(method): \(message)"
        }
      }
    }

    throw CodexAppServerTransportError.timeout("turn/start exceeded \(Int(timeoutSeconds)) seconds")
  }

  private func sandboxPolicy(fullAccess: Bool, networkAccess: Bool) -> [String: Any] {
    if fullAccess {
      return ["type": "dangerFullAccess"]
    }
    return [
      "type": "readOnly",
      "networkAccess": networkAccess
    ]
  }

  private func request(method: String, params: [String: Any], timeoutSeconds: TimeInterval) throws -> [String: Any] {
    let requestID = nextID()
    try send(method: method, id: requestID, params: params)
    let deadline = Date().addingTimeInterval(timeoutSeconds)

    while Date() < deadline {
      let message = try nextMessage(until: deadline)
      guard intValue(message["id"]) == requestID else {
        continue
      }
      if let error = message["error"] as? [String: Any] {
        throw CodexAppServerTransportError.responseError(describe(error))
      }
      guard let result = message["result"] as? [String: Any] else {
        throw CodexAppServerTransportError.missingResponse("\(method) response did not include a result object")
      }
      return result
    }

    throw CodexAppServerTransportError.timeout("\(method) exceeded \(Int(timeoutSeconds)) seconds")
  }

  private func send(method: String, id: Int?, params: [String: Any]) throws {
    guard let stdinHandle else {
      throw CodexAppServerTransportError.processExited(stderrString())
    }

    var message: [String: Any] = [
      "method": method,
      "params": params
    ]
    if let id {
      message["id"] = id
    }

    let data = try JSONSerialization.data(withJSONObject: message, options: [])
    var line = data
    line.append(0x0A)
    try stdinHandle.write(contentsOf: line)
  }

  private func nextID() -> Int {
    let id = nextRequestID
    nextRequestID += 1
    return id
  }

  private func appendStdout(_ data: Data) {
    guard !data.isEmpty else {
      markEOF()
      return
    }

    messageCondition.lock()
    stdoutBuffer.append(data)

    while let newline = stdoutBuffer.firstIndex(of: 0x0A) {
      let line = stdoutBuffer[..<newline]
      stdoutBuffer.removeSubrange(...newline)
      guard !line.isEmpty else { continue }
      if let object = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any] {
        pendingMessages.append(object)
      }
    }

    messageCondition.broadcast()
    messageCondition.unlock()
  }

  private func appendStderr(_ data: Data) {
    guard !data.isEmpty else { return }

    messageCondition.lock()
    stderrTail.append(data)
    if stderrTail.count > 16_384 {
      stderrTail = Data(stderrTail.suffix(16_384))
    }
    messageCondition.unlock()
  }

  private func markEOF() {
    messageCondition.lock()
    didReachEOF = true
    messageCondition.broadcast()
    messageCondition.unlock()
  }

  private func nextMessage(until deadline: Date) throws -> [String: Any] {
    messageCondition.lock()
    defer { messageCondition.unlock() }

    while pendingMessages.isEmpty {
      if didReachEOF {
        throw CodexAppServerTransportError.processExited(stderrString())
      }
      if Date() >= deadline {
        throw CodexAppServerTransportError.timeout("waiting for app-server message")
      }
      messageCondition.wait(until: deadline)
    }

    return pendingMessages.removeFirst()
  }

  private func stopProcess() {
    process?.standardOutput = nil
    process?.standardError = nil
    process?.terminationHandler = nil
    stdinHandle = nil
    if process?.isRunning == true {
      process?.terminate()
    }
    process = nil
    stdoutBuffer = Data()
    pendingMessages = []
    stderrTail = Data()
    didReachEOF = false
    isInitialized = false
  }

  private func stderrString() -> String {
    String(data: stderrTail, encoding: .utf8)?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
  }

  private func turnMatches(_ actual: String?, expected: String?) -> Bool {
    expected == nil || actual == nil || actual == expected
  }

  private func intValue(_ value: Any?) -> Int? {
    if let number = value as? NSNumber {
      return number.intValue
    }
    if let string = value as? String {
      return Int(string)
    }
    return nil
  }

  private func extractAgentText(from turn: [String: Any]) -> String? {
    guard let items = turn["items"] as? [[String: Any]] else {
      return nil
    }

    let agentMessages = items.filter { $0["type"] as? String == "agentMessage" }
    if let final = agentMessages.last(where: { $0["phase"] as? String == "final_answer" }),
       let text = final["text"] as? String {
      return text
    }
    return agentMessages.compactMap { $0["text"] as? String }.last
  }

  private func extractTurnError(from turn: [String: Any]) -> String {
    guard let error = turn["error"] as? [String: Any] else {
      return "turn failed without an error message"
    }
    if let message = error["message"] as? String {
      return message
    }
    return describe(error)
  }

  private func describe(_ object: [String: Any]) -> String {
    if let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]),
       let text = String(data: data, encoding: .utf8) {
      return text
    }
    return String(describing: object)
  }
}
