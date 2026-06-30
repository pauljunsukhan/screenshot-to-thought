#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
PRODUCT_NAME="ScreenshotToThought"
APP_BUNDLE_NAME="${SCREENSHOT_TO_THOUGHT_APP_NAME:-Screenshot to Thought}"
APP_EXECUTABLE_NAME="ScreenshotToThought"
BUNDLE_ID="${SCREENSHOT_TO_THOUGHT_BUNDLE_ID:-com.hapticasensorics.ScreenshotToThought.dev}"
MIN_SYSTEM_VERSION="14.0"
SIGNING_MODE="${SCREENSHOT_TO_THOUGHT_SIGNING_MODE:-apple-development}"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_BUNDLE_NAME.app"
APP_CONTENTS="$APP_BUNDLE/Contents"
APP_MACOS="$APP_CONTENTS/MacOS"
APP_RESOURCES="$APP_CONTENTS/Resources"
APP_BINARY="$APP_MACOS/$APP_EXECUTABLE_NAME"
INFO_PLIST="$APP_CONTENTS/Info.plist"
ENTITLEMENTS="$ROOT_DIR/ScreenshotToThought.entitlements"
APP_ICON="$DIST_DIR/AppIcon.icns"
START_WORKER="${SCREENSHOT_TO_THOUGHT_START_WORKER:-1}"

plist_escape() {
  local value="$1"
  value="${value//&/&amp;}"
  value="${value//</&lt;}"
  value="${value//>/&gt;}"
  value="${value//\"/&quot;}"
  value="${value//\'/&apos;}"
  printf '%s' "$value"
}

pkill -x "$APP_EXECUTABLE_NAME" >/dev/null 2>&1 || true

swift build
BUILD_BINARY="$(swift build --show-bin-path)/$PRODUCT_NAME"
swift "$ROOT_DIR/script/generate_app_icon.swift"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_MACOS" "$APP_RESOURCES"
cp "$BUILD_BINARY" "$APP_BINARY"
chmod +x "$APP_BINARY"
cp "$APP_ICON" "$APP_RESOURCES/AppIcon.icns"

cat >"$INFO_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>$(plist_escape "$APP_EXECUTABLE_NAME")</string>
  <key>CFBundleIdentifier</key>
  <string>$(plist_escape "$BUNDLE_ID")</string>
  <key>CFBundleName</key>
  <string>$(plist_escape "$APP_BUNDLE_NAME")</string>
  <key>CFBundleDisplayName</key>
  <string>$(plist_escape "$APP_BUNDLE_NAME")</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>0.1.0</string>
  <key>CFBundleVersion</key>
  <string>$(date -u '+%Y%m%d%H%M%S')</string>
  <key>LSApplicationCategoryType</key>
  <string>public.app-category.productivity</string>
  <key>LSMinimumSystemVersion</key>
  <string>$MIN_SYSTEM_VERSION</string>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
  <key>NSPhotoLibraryUsageDescription</key>
  <string>Screenshot to Thought reads synced screenshots from Photos so it can OCR links into your private local timeline.</string>
  <key>NSPhotoLibraryAddUsageDescription</key>
  <string>Screenshot to Thought may save generated reference images to Photos in a future workflow.</string>
</dict>
</plist>
PLIST

sign_app() {
  local identity="${SCREENSHOT_TO_THOUGHT_CODESIGN_IDENTITY:-${CODESIGN_IDENTITY:-}}"
  case "$SIGNING_MODE" in
    apple-development)
      if [[ -z "$identity" ]]; then
        identity="$(security find-identity -v -p codesigning 2>/dev/null | awk -F '"' '/Apple Development/ { print $2; exit }')"
      fi
      ;;
    ad-hoc|adhoc)
      identity="-"
      ;;
    *)
      echo "usage: SCREENSHOT_TO_THOUGHT_SIGNING_MODE must be apple-development or ad-hoc" >&2
      exit 2
      ;;
  esac

  if [[ -z "$identity" ]]; then
    echo "warning: no Apple Development identity found; using ad-hoc signing, so TCC grants may not survive rebuilds." >&2
    identity="-"
  fi

  /usr/bin/codesign --force --deep --options runtime --entitlements "$ENTITLEMENTS" --sign "$identity" "$APP_BUNDLE" >/dev/null
  /usr/bin/codesign --verify --strict --deep "$APP_BUNDLE" >/dev/null
}

open_app() {
  /usr/bin/open -n "$APP_BUNDLE"
}

start_worker() {
  if [[ "$START_WORKER" == "1" ]]; then
    "$ROOT_DIR/script/start_thought_worker.sh" >/dev/null || true
  fi
}

probe_path() {
  local name="$1"
  printf '%s/.screenshot-to-thought/%s' "$HOME" "$name"
}

sign_app

case "$MODE" in
  run)
    open_app
    start_worker
    ;;
  --request-photos|request-photos)
    /usr/bin/open -n "$APP_BUNDLE" --args --request-photos
    ;;
  --photos-probe|photos-probe)
    probe_file="$(probe_path "photos-probe.txt")"
    rm -f "$probe_file"
    /usr/bin/open -n "$APP_BUNDLE" --args --photos-probe-file "$probe_file"
    for _ in {1..50}; do
      if [[ -f "$probe_file" ]]; then
        cat "$probe_file"
        exit 0
      fi
      sleep 0.1
    done
    echo "error: timed out waiting for Photos probe" >&2
    exit 1
    ;;
  --request-photos-probe|request-photos-probe)
    probe_file="$(probe_path "photos-request-probe.txt")"
    rm -f "$probe_file"
    /usr/bin/open -n "$APP_BUNDLE" --args --request-photos-probe-file "$probe_file"
    echo "waiting_for_photos_permission_probe=$probe_file"
    for _ in {1..1200}; do
      if [[ -f "$probe_file" ]]; then
        cat "$probe_file"
        exit 0
      fi
      sleep 0.25
    done
    echo "error: timed out waiting for Photos request probe" >&2
    exit 1
    ;;
  --debug|debug)
    lldb -- "$APP_BINARY"
    ;;
  --logs|logs)
    open_app
    /usr/bin/log stream --info --style compact --predicate "process == \"$APP_EXECUTABLE_NAME\""
    ;;
  --telemetry|telemetry)
    open_app
    /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\""
    ;;
  --verify|verify)
    open_app
    start_worker
    sleep 1
    pgrep -x "$APP_EXECUTABLE_NAME" >/dev/null
    ;;
  *)
    echo "usage: $0 [run|--request-photos|--photos-probe|--request-photos-probe|--debug|--logs|--telemetry|--verify]" >&2
    exit 2
    ;;
esac
