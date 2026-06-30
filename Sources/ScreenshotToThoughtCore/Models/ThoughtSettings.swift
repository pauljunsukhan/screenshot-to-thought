import Foundation

public enum ThoughtAgentProvider: String, CaseIterable, Codable, Equatable, Identifiable, Sendable {
  case automatic
  case codex
  case claudeCode

  public var id: String { rawValue }

  public var label: String {
    switch self {
    case .automatic:
      return "Automatic"
    case .codex:
      return "Codex"
    case .claudeCode:
      return "Claude Code"
    }
  }
}

public struct ThoughtSettings: Codable, Equatable, Sendable {
  public var preferredProvider: ThoughtAgentProvider
  public var tasteProfile: String
  public var updatedAt: Date

  public init(
    preferredProvider: ThoughtAgentProvider = .automatic,
    tasteProfile: String = ThoughtSettings.defaultTasteProfile,
    updatedAt: Date = Date()
  ) {
    self.preferredProvider = preferredProvider
    self.tasteProfile = tasteProfile
    self.updatedAt = updatedAt
  }

  public static let defaultTasteProfile = """
  # User Biography
  Paul builds agentic developer tools, macOS utilities, AI-assisted knowledge workflows, local memory systems, and product infrastructure. He is interested in becoming an FTE at OpenAI or Anthropic, working at a frontier AI lab, and building toward that level of taste, rigor, and technical fluency.

  Paul is also developing startup ideas around Gen Z-ifying the trades, starting with practical domains like HVAC, electrical work, field service, technician training, dispatch, quoting, workflow software, and modern education/media for skilled trades.

  Paul often saves screenshots that might help him understand, build, debug, write, research, decide, or return to an idea later. He frequently screenshots Reddit threads, technical/professional websites, arXiv and paper articles, Twitter/X posts, project writeups, screenshots of cool tools, and fragments of ideas that could become learning material, startup direction, product taste, or future experiments.

  # Screenshots of Thought
  Include screenshots that feel useful for future thinking: technical explanations, architecture, code, agent workflows, research, product strategy, professional references, writing material, rigorous examples, active curiosities, frontier-lab career preparation, startup ideation, trades modernization, and cool projects worth studying.

  # Exclude
  Exclude screenshots that are mainly momentary logistics, casual entertainment, memes, receipts, shopping, purely social posts, throwaway captures, or things saved only to send once.

  # Feedback Calibration
  Be stricter with social, video, and feed screenshots that are only interesting headlines, vibes, or passing curiosity. Exclude X, Reddit, short-video, YouTube, and article-preview captures when they are mainly a feed item, political or news quote, reaction bait, creator thumbnail, cool gadget demo, retro-tech curiosity, or general nerd entertainment without durable technical detail, code, architecture, workflow, research substance, or an actionable idea.

  Do not promote a screenshot just because it mentions AI, Anthropic, OpenAI, agents, FPGA, old computing or telecom hardware, a smart-sounding quote, or a cool technical object. Include social posts only when the visible content itself contains reusable insight Paul would likely study again: concrete implementation details, benchmark or evaluation substance, product strategy, deep technical explanation, explicit workflow, or a clear startup or research lead. A mixed feed screenshot should usually be Other unless the central visible item is strongly reusable.

  # Taste
  Prefer leading-edge desires over generic educational value. A screenshot belongs here when future Paul is likely to pull on it again.
  """
}

public struct ThoughtWorkerStatus: Codable, Equatable, Sendable {
  public var lastRunAt: Date
  public var preferredProvider: ThoughtAgentProvider
  public var selectedProvider: ThoughtAgentProvider?
  public var availableProviders: [ThoughtAgentProvider]
  public var pendingJobCount: Int
  public var message: String

  public init(
    lastRunAt: Date = Date(),
    preferredProvider: ThoughtAgentProvider,
    selectedProvider: ThoughtAgentProvider?,
    availableProviders: [ThoughtAgentProvider],
    pendingJobCount: Int,
    message: String
  ) {
    self.lastRunAt = lastRunAt
    self.preferredProvider = preferredProvider
    self.selectedProvider = selectedProvider
    self.availableProviders = availableProviders
    self.pendingJobCount = pendingJobCount
    self.message = message
  }
}
