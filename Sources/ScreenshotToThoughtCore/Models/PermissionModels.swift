import Foundation

public enum PermissionGrantState: String, Codable, Equatable, Sendable {
  case granted
  case limited
  case required
  case denied
  case unavailable
  case unknown

  public var isReady: Bool {
    self == .granted || self == .limited
  }
}

public struct PermissionItemSnapshot: Codable, Equatable, Identifiable, Sendable {
  public var id: String { title }
  public var title: String
  public var state: PermissionGrantState
  public var detail: String

  public init(title: String, state: PermissionGrantState, detail: String) {
    self.title = title
    self.state = state
    self.detail = detail
  }
}

public struct AppPermissionSnapshot: Codable, Equatable, Sendable {
  public var photos: PermissionItemSnapshot

  public init(photos: PermissionItemSnapshot) {
    self.photos = photos
  }
}
