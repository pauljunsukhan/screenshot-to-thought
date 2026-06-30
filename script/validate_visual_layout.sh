#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_BUNDLE_NAME="${SCREENSHOT_TO_THOUGHT_APP_NAME:-Screenshot to Thought}"
APP_EXECUTABLE_NAME="ScreenshotToThought"
BUNDLE_ID="${SCREENSHOT_TO_THOUGHT_BUNDLE_ID:-com.hapticasensorics.ScreenshotToThought.dev}"
APP_BUNDLE="$ROOT_DIR/dist/$APP_BUNDLE_NAME.app"
ARTIFACT_ROOT="${SCREENSHOT_TO_THOUGHT_VALIDATION_DIR:-$ROOT_DIR/.devspace/validation}"
RUN_ID="$(date -u '+%Y%m%dT%H%M%SZ')"
OUT_DIR="$ARTIFACT_ROOT/$RUN_ID"

CAPTURE_DARK=1
SKIP_BUILD=0
KEEP_RUNNING=0
TIMEOUT_SECONDS="${SCREENSHOT_TO_THOUGHT_WINDOW_TIMEOUT:-15}"
FOREHEAD_LIMIT="${SCREENSHOT_TO_THOUGHT_FOREHEAD_LIMIT:-72}"
SIDEBAR_MIN_SCORE="${SCREENSHOT_TO_THOUGHT_SIDEBAR_MIN_SCORE:-0.004}"
DARK_MAX_LUMA="${SCREENSHOT_TO_THOUGHT_DARK_MAX_LUMA:-0.48}"
WINDOW_MIN_WIDTH="${SCREENSHOT_TO_THOUGHT_WINDOW_MIN_WIDTH:-900}"
WINDOW_MIN_HEIGHT="${SCREENSHOT_TO_THOUGHT_WINDOW_MIN_HEIGHT:-560}"

usage() {
  cat <<'USAGE'
usage: script/validate_visual_layout.sh [options]

Builds and launches the macOS app, finds the real app window with CoreGraphics,
captures it by window id, and writes validation artifacts under .devspace/validation.

Options:
  --skip-build          Reuse dist/Screenshot to Thought.app and launch it directly.
  --skip-dark           Capture only the current/system appearance.
  --keep-running        Leave the app running after validation.
  --output-dir PATH     Write artifacts to PATH instead of a timestamped directory.
  --timeout SECONDS     Seconds to wait for the app window.
  -h, --help            Show this help text.

Environment knobs:
  SCREENSHOT_TO_THOUGHT_FOREHEAD_LIMIT       Max top content inset in pixels. Default: 72.
  SCREENSHOT_TO_THOUGHT_SIDEBAR_MIN_SCORE    Min vertical split edge score. Default: 0.004.
  SCREENSHOT_TO_THOUGHT_DARK_MAX_LUMA        Max dark chrome luma. Default: 0.48.
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --skip-build)
      SKIP_BUILD=1
      shift
      ;;
    --skip-dark)
      CAPTURE_DARK=0
      shift
      ;;
    --keep-running)
      KEEP_RUNNING=1
      shift
      ;;
    --output-dir)
      OUT_DIR="${2:?missing value for --output-dir}"
      shift 2
      ;;
    --timeout)
      TIMEOUT_SECONDS="${2:?missing value for --timeout}"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      usage >&2
      exit 2
      ;;
  esac
done

mkdir -p "$OUT_DIR"

log() {
  echo "[$(date -u '+%H:%M:%S')] $*"
}

fail() {
  echo "error: $*" >&2
  echo "validation_artifacts=$OUT_DIR" >&2
  exit 1
}

if ! command -v swift >/dev/null 2>&1; then
  fail "swift is required for window enumeration and image analysis"
fi

if ! command -v screencapture >/dev/null 2>&1; then
  fail "screencapture is required for window-id capture"
fi

terminate_app() {
  pkill -x "$APP_EXECUTABLE_NAME" >/dev/null 2>&1 || true
  sleep 0.5
}

cleanup() {
  local status=$?
  if [[ "$KEEP_RUNNING" != "1" ]]; then
    terminate_app
  fi
  if [[ "$status" -eq 0 ]]; then
    echo "validation_artifacts=$OUT_DIR"
  fi
}
trap cleanup EXIT

write_summary_header() {
  {
    echo "run_id=$RUN_ID"
    echo "app_bundle=$APP_BUNDLE"
    echo "bundle_id=$BUNDLE_ID"
    echo "window_timeout_seconds=$TIMEOUT_SECONDS"
    echo "forehead_limit=$FOREHEAD_LIMIT"
    echo "sidebar_min_score=$SIDEBAR_MIN_SCORE"
    echo "dark_max_luma=$DARK_MAX_LUMA"
    echo "window_min_width=$WINDOW_MIN_WIDTH"
    echo "window_min_height=$WINDOW_MIN_HEIGHT"
  } >"$OUT_DIR/summary.txt"
}

write_window_listing() {
  local output_path="$1"
  swift - <<'SWIFT' >"$output_path"
import CoreGraphics
import Foundation

func number(_ value: Any?) -> Double {
  if let number = value as? NSNumber {
    return number.doubleValue
  }
  if let double = value as? Double {
    return double
  }
  if let int = value as? Int {
    return Double(int)
  }
  return 0
}

func clean(_ value: String) -> String {
  value
    .replacingOccurrences(of: "\t", with: " ")
    .replacingOccurrences(of: "\n", with: " ")
    .replacingOccurrences(of: "|", with: " ")
}

let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
print("id\tpid\towner\tname\tx\ty\twidth\theight\tlayer")
for window in windows {
  let id = (window[kCGWindowNumber as String] as? NSNumber)?.intValue ?? 0
  let pid = (window[kCGWindowOwnerPID as String] as? NSNumber)?.intValue ?? 0
  let owner = clean(window[kCGWindowOwnerName as String] as? String ?? "")
  let name = clean(window[kCGWindowName as String] as? String ?? "")
  let layer = (window[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0
  let bounds = window[kCGWindowBounds as String] as? [String: Any] ?? [:]
  let x = Int(number(bounds["X"]).rounded())
  let y = Int(number(bounds["Y"]).rounded())
  let width = Int(number(bounds["Width"]).rounded())
  let height = Int(number(bounds["Height"]).rounded())
  print("\(id)\t\(pid)\t\(owner)\t\(name)\t\(x)\t\(y)\t\(width)\t\(height)\t\(layer)")
}
SWIFT
}

target_window_line() {
  local pid="$1"
  swift - "$pid" "$APP_BUNDLE_NAME" "$APP_EXECUTABLE_NAME" <<'SWIFT'
import CoreGraphics
import Foundation

struct WindowCandidate {
  var id: Int
  var pid: Int
  var owner: String
  var name: String
  var x: Int
  var y: Int
  var width: Int
  var height: Int
  var area: Int { width * height }
}

func number(_ value: Any?) -> Double {
  if let number = value as? NSNumber {
    return number.doubleValue
  }
  if let double = value as? Double {
    return double
  }
  if let int = value as? Int {
    return Double(int)
  }
  return 0
}

func clean(_ value: String) -> String {
  value
    .replacingOccurrences(of: "\t", with: " ")
    .replacingOccurrences(of: "\n", with: " ")
    .replacingOccurrences(of: "|", with: " ")
}

let targetPID = Int(CommandLine.arguments[1]) ?? -1
let targetOwner = CommandLine.arguments[2]
let targetExecutable = CommandLine.arguments[3]
let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []

let candidates: [WindowCandidate] = windows.compactMap { window in
  let layer = (window[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0
  guard layer == 0 else {
    return nil
  }

  let pid = (window[kCGWindowOwnerPID as String] as? NSNumber)?.intValue ?? 0
  let owner = clean(window[kCGWindowOwnerName as String] as? String ?? "")
  guard pid == targetPID || owner == targetOwner || owner == targetExecutable else {
    return nil
  }

  let bounds = window[kCGWindowBounds as String] as? [String: Any] ?? [:]
  let width = Int(number(bounds["Width"]).rounded())
  let height = Int(number(bounds["Height"]).rounded())
  guard width >= 300, height >= 300 else {
    return nil
  }

  return WindowCandidate(
    id: (window[kCGWindowNumber as String] as? NSNumber)?.intValue ?? 0,
    pid: pid,
    owner: owner,
    name: clean(window[kCGWindowName as String] as? String ?? ""),
    x: Int(number(bounds["X"]).rounded()),
    y: Int(number(bounds["Y"]).rounded()),
    width: width,
    height: height
  )
}

if let best = candidates.sorted(by: { $0.area > $1.area }).first {
  print("\(best.id)|\(best.pid)|\(best.owner)|\(best.name)|\(best.x)|\(best.y)|\(best.width)|\(best.height)")
}
SWIFT
}

current_app_pid() {
  pgrep -x "$APP_EXECUTABLE_NAME" | tail -n 1 || true
}

wait_for_window() {
  local label="$1"
  local listing_path="$OUT_DIR/windows-$label.tsv"
  local deadline=$((SECONDS + TIMEOUT_SECONDS))
  local line=""
  local pid=""

  while [[ "$SECONDS" -le "$deadline" ]]; do
    write_window_listing "$listing_path"
    pid="$(current_app_pid)"
    if [[ -n "$pid" ]]; then
      line="$(target_window_line "$pid")"
      if [[ -n "$line" ]]; then
        echo "$line"
        return 0
      fi
    fi
    sleep 0.5
  done

  echo "missing_window_label=$label" >>"$OUT_DIR/summary.txt"
  echo "latest_window_listing=$listing_path" >>"$OUT_DIR/summary.txt"
  fail "timed out waiting for $APP_BUNDLE_NAME window; see $listing_path"
}

analyze_capture() {
  local image_path="$1"
  local label="$2"
  local expect_dark="$3"
  local metrics_path="$4"

  swift - "$image_path" "$label" "$expect_dark" "$metrics_path" "$FOREHEAD_LIMIT" "$SIDEBAR_MIN_SCORE" "$DARK_MAX_LUMA" "$WINDOW_MIN_WIDTH" "$WINDOW_MIN_HEIGHT" <<'SWIFT'
import AppKit
import Foundation

func stderr(_ message: String) {
  FileHandle.standardError.write(Data((message + "\n").utf8))
}

func argument<T>(_ index: Int, parse: (String) -> T?) -> T {
  guard CommandLine.arguments.indices.contains(index), let value = parse(CommandLine.arguments[index]) else {
    stderr("invalid_argument_index=\(index)")
    exit(2)
  }
  return value
}

let imagePath = CommandLine.arguments[1]
let label = CommandLine.arguments[2]
let expectDark = CommandLine.arguments[3] == "1"
let metricsPath = CommandLine.arguments[4]
let foreheadLimit: Int = argument(5) { Int($0) }
let sidebarMinScore: Double = argument(6) { Double($0) }
let darkMaxLuma: Double = argument(7) { Double($0) }
let windowMinWidth: Int = argument(8) { Int($0) }
let windowMinHeight: Int = argument(9) { Int($0) }

guard let image = NSImage(contentsOfFile: imagePath),
      let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
  stderr("capture_check=failed label=\(label) reason=image_unreadable path=\(imagePath)")
  exit(1)
}

let width = cgImage.width
let height = cgImage.height
let bytesPerPixel = 4
let bytesPerRow = width * bytesPerPixel
var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)
let colorSpace = CGColorSpaceCreateDeviceRGB()
let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

guard let context = CGContext(
  data: &pixels,
  width: width,
  height: height,
  bitsPerComponent: 8,
  bytesPerRow: bytesPerRow,
  space: colorSpace,
  bitmapInfo: bitmapInfo
) else {
  stderr("capture_check=failed label=\(label) reason=context_unavailable")
  exit(1)
}

context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

func rgba(x: Int, y: Int) -> (r: Double, g: Double, b: Double, a: Double) {
  let clampedX = min(max(x, 0), width - 1)
  let clampedY = min(max(y, 0), height - 1)
  let offset = clampedY * bytesPerRow + clampedX * bytesPerPixel
  return (
    Double(pixels[offset]) / 255.0,
    Double(pixels[offset + 1]) / 255.0,
    Double(pixels[offset + 2]) / 255.0,
    Double(pixels[offset + 3]) / 255.0
  )
}

func luma(x: Int, y: Int) -> Double {
  let pixel = rgba(x: x, y: y)
  return 0.2126 * pixel.r + 0.7152 * pixel.g + 0.0722 * pixel.b
}

var minX = width
var minY = height
var maxX = -1
var maxY = -1

for y in 0..<height {
  for x in 0..<width {
    if rgba(x: x, y: y).a > 0.02 {
      minX = min(minX, x)
      minY = min(minY, y)
      maxX = max(maxX, x)
      maxY = max(maxY, y)
    }
  }
}

var failures: [String] = []
if maxX < minX || maxY < minY {
  failures.append("empty_capture")
  minX = 0
  minY = 0
  maxX = max(width - 1, 0)
  maxY = max(height - 1, 0)
}

let trimWidth = maxX - minX + 1
let trimHeight = maxY - minY + 1
let windowSizeOK = trimWidth >= windowMinWidth && trimHeight >= windowMinHeight
if !windowSizeOK {
  failures.append("window_too_small")
}

let topScanEnd = min(maxY, minY + 160)
var topContentInset = topScanEnd - minY
var topContentScore = 0.0

func topContentCandidate(xStart rawXStart: Int, xEnd rawXEnd: Int) -> (inset: Int, score: Double)? {
  let xStart = min(max(rawXStart, minX), maxX)
  let xEnd = min(max(rawXEnd, minX), maxX)
  guard xStart + 8 < xEnd, minY < topScanEnd else {
    return nil
  }

  var bestScore = 0.0
  for y in minY...topScanEnd {
    var previous = luma(x: xStart, y: y)
    var rowMax = 0.0
    stride(from: xStart + 4, through: xEnd, by: 4).forEach { x in
      let current = luma(x: x, y: y)
      rowMax = max(rowMax, abs(current - previous))
      previous = current
    }
    if rowMax > bestScore {
      bestScore = rowMax
    }
    if rowMax > 0.035 {
      return (y - minY, rowMax)
    }
  }
  return (topScanEnd - minY, bestScore)
}

let topContentZones = [
  (minX + 80, min(maxX - 8, minX + min(430, max(260, trimWidth / 2)))),
  (minX + Int(Double(trimWidth) * 0.42), maxX - 80),
  (max(minX + 80, maxX - 360), maxX - 40)
]

let topCandidates = topContentZones.compactMap { topContentCandidate(xStart: $0.0, xEnd: $0.1) }
if let bestCandidate = topCandidates.min(by: { left, right in
  if left.inset == right.inset {
    return left.score > right.score
  }
  return left.inset < right.inset
}) {
  topContentInset = bestCandidate.inset
  topContentScore = topCandidates.map(\.score).max() ?? bestCandidate.score
}

let topForeheadOK = topContentInset <= foreheadLimit
if !topForeheadOK {
  failures.append("top_forehead_too_tall")
}

let splitStart = max(minX + 240, 0)
let splitEnd = min(maxX - 8, minX + 450)
let splitYStart = min(maxY, minY + 80)
let splitYEnd = max(minY, maxY - 70)
var sidebarSplitX = -1
var sidebarSplitScore = 0.0

if splitStart < splitEnd && splitYStart < splitYEnd {
  for x in splitStart...splitEnd {
    var total = 0.0
    var samples = 0
    stride(from: splitYStart, through: splitYEnd, by: 4).forEach { y in
      total += abs(luma(x: x - 2, y: y) - luma(x: x + 2, y: y))
      samples += 1
    }
    let score = samples > 0 ? total / Double(samples) : 0.0
    if score > sidebarSplitScore {
      sidebarSplitScore = score
      sidebarSplitX = x - minX
    }
  }
}

let sidebarSplitOK = sidebarSplitScore >= sidebarMinScore
if !sidebarSplitOK {
  failures.append("sidebar_split_not_detected")
}

func averageLuma(xRange: ClosedRange<Int>, yRange: ClosedRange<Int>, strideBy: Int = 4) -> Double {
  var total = 0.0
  var samples = 0
  for y in stride(from: yRange.lowerBound, through: yRange.upperBound, by: strideBy) {
    for x in stride(from: xRange.lowerBound, through: xRange.upperBound, by: strideBy) {
      let pixel = rgba(x: x, y: y)
      if pixel.a > 0.1 {
        total += luma(x: x, y: y)
        samples += 1
      }
    }
  }
  return samples > 0 ? total / Double(samples) : 0.0
}

let fullMeanLuma = averageLuma(xRange: minX...maxX, yRange: minY...maxY, strideBy: 8)
let chromeXStart = min(max(minX + 80, minX), maxX)
let chromeXEnd = min(max(chromeXStart, minX + 260), maxX)
let chromeYStart = min(max(minY + 70, minY), maxY)
let chromeYEnd = min(max(chromeYStart, minY + 180), maxY)
let chromeMeanLuma = averageLuma(xRange: chromeXStart...chromeXEnd, yRange: chromeYStart...chromeYEnd, strideBy: 3)
let darkModeOK = !expectDark || chromeMeanLuma <= darkMaxLuma
if !darkModeOK {
  failures.append("dark_mode_not_detected")
}

let checks: [String: Any] = [
  "windowSize": windowSizeOK,
  "topForehead": topForeheadOK,
  "sidebarSplit": sidebarSplitOK,
  "darkMode": expectDark ? darkModeOK : NSNull()
]

let payload: [String: Any] = [
  "label": label,
  "imagePath": imagePath,
  "width": width,
  "height": height,
  "nonTransparentBounds": [
    "x": minX,
    "y": minY,
    "width": trimWidth,
    "height": trimHeight
  ],
  "topContentInset": topContentInset,
  "topContentScore": topContentScore,
  "foreheadLimit": foreheadLimit,
  "sidebarSplitX": sidebarSplitX,
  "sidebarSplitScore": sidebarSplitScore,
  "sidebarMinScore": sidebarMinScore,
  "fullMeanLuma": fullMeanLuma,
  "chromeMeanLuma": chromeMeanLuma,
  "darkMaxLuma": darkMaxLuma,
  "checks": checks,
  "failures": failures
]

do {
  let data = try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
  try data.write(to: URL(fileURLWithPath: metricsPath))
} catch {
  stderr("capture_check=failed label=\(label) reason=metrics_write_failed error=\(error)")
  exit(1)
}

if failures.isEmpty {
  print("capture_check=ok label=\(label) width=\(trimWidth) height=\(trimHeight) top_inset=\(topContentInset) sidebar_score=\(String(format: "%.5f", sidebarSplitScore)) chrome_luma=\(String(format: "%.3f", chromeMeanLuma))")
} else {
  stderr("capture_check=failed label=\(label) failures=\(failures.joined(separator: ",")) metrics=\(metricsPath)")
  exit(1)
}
SWIFT
}

capture_window() {
  local label="$1"
  local expect_dark="$2"
  local window_line="$3"
  local window_id window_pid owner window_name x y width height
  IFS='|' read -r window_id window_pid owner window_name x y width height <<<"$window_line"

  local image_path="$OUT_DIR/$label.png"
  local metrics_path="$OUT_DIR/$label.metrics.json"
  local capture_err="$OUT_DIR/$label.screencapture.err"

  log "capturing label=$label owner=$owner window_id=$window_id bounds=${width}x${height}+${x}+${y}"
  if ! screencapture -x -l "$window_id" "$image_path" 2>"$capture_err"; then
    fail "screencapture failed for window_id=$window_id; see $capture_err"
  fi
  if [[ ! -s "$image_path" ]]; then
    fail "screencapture produced an empty file for window_id=$window_id path=$image_path"
  fi

  analyze_capture "$image_path" "$label" "$expect_dark" "$metrics_path"
  {
    echo "capture_label=$label"
    echo "window_id=$window_id"
    echo "window_pid=$window_pid"
    echo "window_owner=$owner"
    echo "window_name=$window_name"
    echo "window_bounds=${width}x${height}+${x}+${y}"
    echo "image=$image_path"
    echo "metrics=$metrics_path"
  } >>"$OUT_DIR/summary.txt"
}

launch_existing_app() {
  [[ -d "$APP_BUNDLE" ]] || fail "app bundle not found: $APP_BUNDLE"
  terminate_app
  /usr/bin/open -n "$APP_BUNDLE"
}

launch_dark_app() {
  [[ -d "$APP_BUNDLE" ]] || fail "app bundle not found: $APP_BUNDLE"
  terminate_app
  /usr/bin/open -n "$APP_BUNDLE" --args --visual-validation-dark-mode
}

build_and_launch_app() {
  log "building and launching $APP_BUNDLE_NAME"
  if ! SCREENSHOT_TO_THOUGHT_START_WORKER=0 "$ROOT_DIR/script/build_and_run.sh" --verify >"$OUT_DIR/build.log" 2>&1; then
    tail -n 60 "$OUT_DIR/build.log" >&2 || true
    fail "build or launch failed; see $OUT_DIR/build.log"
  fi
}

cd "$ROOT_DIR"
write_summary_header

if [[ "$SKIP_BUILD" == "1" ]]; then
  log "launching existing app bundle"
  launch_existing_app
else
  build_and_launch_app
fi

system_window="$(wait_for_window system)"
capture_window system 0 "$system_window"

if [[ "$CAPTURE_DARK" == "1" ]]; then
  log "relaunching with dark appearance override"
  launch_dark_app
  dark_window="$(wait_for_window dark)"
  capture_window dark 1 "$dark_window"
fi

echo "validation=ok"
