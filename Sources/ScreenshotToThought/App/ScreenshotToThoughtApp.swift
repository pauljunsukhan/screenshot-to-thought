import AppKit
import ScreenshotToThoughtCore
import SwiftUI

@main
struct ScreenshotToThoughtApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
  @StateObject private var model = AppModel()

  var body: some Scene {
    WindowGroup("") {
      ContentView()
        .environmentObject(model)
        .task {
          await model.start()
        }
    }
    .windowStyle(.hiddenTitleBar)
    .commands {
      CommandGroup(after: .newItem) {
        Button("Scan Now") {
          Task { await model.scanNow() }
        }
        .keyboardShortcut("r", modifiers: [.command])

        Button("Open Timeline") {
          model.openTimeline()
        }
        .keyboardShortcut("l", modifiers: [.command])
      }
    }

    MenuBarExtra("Screenshot", systemImage: "camera.viewfinder") {
      MenuBarContent()
        .environmentObject(model)
    }
  }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
  func applicationDidFinishLaunching(_ notification: Notification) {
    let arguments = CommandLine.arguments.dropFirst()
    applyValidationLaunchArguments(arguments)
    NSApp.setActivationPolicy(.regular)
    NSApp.activate(ignoringOtherApps: true)
    handleCommandLineArguments(arguments)
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    false
  }

  private func applyValidationLaunchArguments(_ arguments: ArraySlice<String>) {
    if arguments.contains("--visual-validation-dark-mode") {
      NSApp.appearance = NSAppearance(named: .darkAqua)
    }
  }

  private func handleCommandLineArguments(_ arguments: ArraySlice<String>) {
    if let probeFile = value(after: "--photos-probe-file", in: arguments) {
      writePhotosProbe(to: probeFile, request: false)
    } else if let probeFile = value(after: "--request-photos-probe-file", in: arguments) {
      writePhotosProbe(to: probeFile, request: true)
    } else if arguments.contains("--request-photos") {
      Task { @MainActor in
        _ = await PermissionService.requestPhotosAndGuide()
      }
    }
  }

  private func value(after flag: String, in arguments: ArraySlice<String>) -> String? {
    let values = Array(arguments)
    guard let index = values.firstIndex(of: flag), values.indices.contains(index + 1) else {
      return nil
    }
    return values[index + 1]
  }

  private func writePhotosProbe(to path: String, request: Bool) {
    Task { @MainActor in
      let state = request
        ? await PermissionService.requestPhotosAndGuide()
        : PermissionService.currentPhotosState()
      let payload = """
      photos_status=\(state.rawValue)
      bundle_identifier=\(Bundle.main.bundleIdentifier ?? "unknown")
      executable=\(Bundle.main.executableURL?.path ?? "unknown")
      """
      let url = URL(fileURLWithPath: path)
      try? FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(),
        withIntermediateDirectories: true
      )
      try? payload.write(toFile: path, atomically: true, encoding: .utf8)
      NSApp.terminate(nil)
    }
  }
}

private struct MenuBarContent: View {
  @EnvironmentObject private var model: AppModel

  var body: some View {
    Button(model.isScanning ? "Scanning..." : "Scan Now") {
      Task { await model.scanNow() }
    }
    .disabled(model.isScanning)

    Button("Open Timeline") {
      model.openTimeline()
    }

    Button("Photos Permission") {
      Task { await model.requestPhotos() }
    }

    Divider()

    Text("\(model.items.count) item\(model.items.count == 1 ? "" : "s")")
    Text(model.scanMessage)

    Divider()

    Button("Quit") {
      NSApp.terminate(nil)
    }
  }
}
