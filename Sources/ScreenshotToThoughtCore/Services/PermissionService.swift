import AppKit
import Foundation
@preconcurrency import Photos

public enum PermissionService {
  public static let photosSettingsURL =
    "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Photos"
  public static let photosSettingsFallbackURL =
    "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos"

  public static func snapshot() -> AppPermissionSnapshot {
    let photosState = currentPhotosState()
    return AppPermissionSnapshot(
      photos: PermissionItemSnapshot(
        title: "Photos",
        state: photosState,
        detail: photosDetail(state: photosState)
      )
    )
  }

  public static func currentPhotosState() -> PermissionGrantState {
    switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
    case .authorized:
      return .granted
    case .limited:
      return .limited
    case .notDetermined:
      return .required
    case .denied:
      return .denied
    case .restricted:
      return .unavailable
    @unknown default:
      return .unknown
    }
  }

  @MainActor
  public static func requestPhotosAndGuide() async -> PermissionGrantState {
    activateForUserFacingPermissionFlow()
    let status = await withCheckedContinuation { continuation in
      PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
        continuation.resume(returning: status)
      }
    }
    let state = photosState(from: status)
    if !state.isReady {
      openPhotosSettings()
    }
    return state
  }

  @MainActor
  @discardableResult
  public static func openPhotosSettings() -> Bool {
    openSystemSettingsPane(photosSettingsURL, fallbackRawURL: photosSettingsFallbackURL)
  }

  @MainActor
  public static func activateForUserFacingPermissionFlow() {
    NSApp.setActivationPolicy(.regular)
    NSApp.activate(ignoringOtherApps: true)
  }

  private static func photosState(from status: PHAuthorizationStatus) -> PermissionGrantState {
    switch status {
    case .authorized:
      return .granted
    case .limited:
      return .limited
    case .notDetermined:
      return .required
    case .denied:
      return .denied
    case .restricted:
      return .unavailable
    @unknown default:
      return .unknown
    }
  }

  private static func photosDetail(state: PermissionGrantState) -> String {
    switch state {
    case .granted:
      return "Ready to scan synced screenshots through PhotoKit."
    case .limited:
      return "Limited Photos access is available; choose screenshots if new items do not appear."
    case .required:
      return "Required for reading iPhone screenshots synced into Photos."
    case .denied:
      return "Photos access is denied. Open System Settings to grant access."
    case .unavailable:
      return "Photos access is restricted on this Mac."
    case .unknown:
      return "Photos access is in an unknown state."
    }
  }

  @MainActor
  @discardableResult
  private static func openSystemSettingsPane(_ rawURL: String, fallbackRawURL: String) -> Bool {
    guard let url = URL(string: rawURL) else { return false }
    if NSWorkspace.shared.open(url) {
      activateSystemSettingsSoon()
      return true
    }
    guard let fallbackURL = URL(string: fallbackRawURL) else { return false }
    let opened = NSWorkspace.shared.open(fallbackURL)
    if opened {
      activateSystemSettingsSoon()
    }
    return opened
  }

  @MainActor
  private static func activateSystemSettingsSoon() {
    DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(300)) {
      for bundleIdentifier in ["com.apple.SystemSettings", "com.apple.systempreferences"] {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).first else {
          continue
        }
        if #available(macOS 14.0, *) {
          app.activate()
        } else {
          app.activate(options: [.activateIgnoringOtherApps])
        }
        return
      }
    }
  }
}
