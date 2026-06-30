import AppKit
import Foundation

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let outputDirectory = root.appendingPathComponent("dist", isDirectory: true)
let iconset = outputDirectory.appendingPathComponent("AppIcon.iconset", isDirectory: true)
let icon = outputDirectory.appendingPathComponent("AppIcon.icns")

try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

struct IconVariant {
  var filename: String
  var pixels: Int
}

let variants = [
  IconVariant(filename: "icon_16x16.png", pixels: 16),
  IconVariant(filename: "icon_16x16@2x.png", pixels: 32),
  IconVariant(filename: "icon_32x32.png", pixels: 32),
  IconVariant(filename: "icon_32x32@2x.png", pixels: 64),
  IconVariant(filename: "icon_128x128.png", pixels: 128),
  IconVariant(filename: "icon_128x128@2x.png", pixels: 256),
  IconVariant(filename: "icon_256x256.png", pixels: 256),
  IconVariant(filename: "icon_256x256@2x.png", pixels: 512),
  IconVariant(filename: "icon_512x512.png", pixels: 512),
  IconVariant(filename: "icon_512x512@2x.png", pixels: 1024)
]

for variant in variants {
  guard let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: variant.pixels,
    pixelsHigh: variant.pixels,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
  ) else {
    throw NSError(domain: "ScreenshotToThoughtIcon", code: 1)
  }

  bitmap.size = NSSize(width: variant.pixels, height: variant.pixels)
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)

  let rect = NSRect(x: 0, y: 0, width: variant.pixels, height: variant.pixels)
  let scale = CGFloat(variant.pixels) / 1024.0
  let radius = 220.0 * scale

  let background = NSBezierPath(roundedRect: rect.insetBy(dx: 28 * scale, dy: 28 * scale), xRadius: radius, yRadius: radius)
  NSColor(calibratedWhite: 0.97, alpha: 1).setFill()
  background.fill()

  let topGlow = NSBezierPath(roundedRect: rect.insetBy(dx: 46 * scale, dy: 46 * scale), xRadius: radius * 0.86, yRadius: radius * 0.86)
  NSColor(calibratedWhite: 1.0, alpha: 1).setFill()
  topGlow.fill()
  NSColor(calibratedWhite: 0.78, alpha: 1).setStroke()
  background.lineWidth = max(1, 16 * scale)
  background.stroke()

  let symbolRect = rect.insetBy(dx: 190 * scale, dy: 190 * scale)
  if let symbol = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: "Screenshot") {
    let configuration = NSImage.SymbolConfiguration(pointSize: 620 * scale, weight: .semibold)
    let configured = symbol.withSymbolConfiguration(configuration) ?? symbol
    configured.isTemplate = true
    NSColor.white.set()
    configured.draw(in: symbolRect)
  } else {
    let fallback = NSBezierPath(roundedRect: symbolRect, xRadius: 80 * scale, yRadius: 80 * scale)
    fallback.lineWidth = max(2, 52 * scale)
    NSColor.white.setStroke()
    fallback.stroke()
  }

  NSGraphicsContext.restoreGraphicsState()

  guard
    let png = bitmap.representation(using: .png, properties: [:])
  else {
    throw NSError(domain: "ScreenshotToThoughtIcon", code: 1)
  }
  try png.write(to: iconset.appendingPathComponent(variant.filename), options: .atomic)
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconset.path, "-o", icon.path]
try process.run()
process.waitUntilExit()
guard process.terminationStatus == 0 else {
  throw NSError(domain: "ScreenshotToThoughtIcon", code: Int(process.terminationStatus))
}
