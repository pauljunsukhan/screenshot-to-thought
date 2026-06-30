#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_SUPPORT="${SCREENSHOT_TO_THOUGHT_APP_SUPPORT:-$HOME/.screenshot-to-thought}"
LOG_DIR="${SCREENSHOT_TO_THOUGHT_LOG_DIR:-$HOME/Library/Logs/ScreenshotToThought}"
STDOUT_LOG="$LOG_DIR/thought-worker.out.log"
STDOUT_LOG_MAX_BYTES="${SCREENSHOT_TO_THOUGHT_STDOUT_LOG_MAX_BYTES:-5000000}"
AGENT_LOG_MAX_BYTES="${SCREENSHOT_TO_THOUGHT_AGENT_LOG_MAX_BYTES:-25000000}"
BATCH_SIZE="${SCREENSHOT_TO_THOUGHT_WORKER_BATCH_SIZE:-10}"
INTERVAL="${SCREENSHOT_TO_THOUGHT_WORKER_INTERVAL:-10}"
LABEL="com.hapticasensorics.screenshot-to-thought.worker"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
GUI_DOMAIN="gui/$(id -u)"
NVM_BIN_PATHS="$(find "$HOME/.nvm/versions/node" -maxdepth 2 -type d -name bin 2>/dev/null | tr '\n' ':' || true)"
WORKER_PATH=""

mkdir -p "$APP_SUPPORT" "$LOG_DIR" "$HOME/Library/LaunchAgents"

cd "$ROOT_DIR"
swift build --product ScreenshotThoughtWorker >/dev/null
WORKER_PATH="$(swift build --show-bin-path)/ScreenshotThoughtWorker"

if [[ ! -x "$WORKER_PATH" ]]; then
  echo "error: worker binary was not built: $WORKER_PATH" >&2
  exit 1
fi

cat >"$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>$ROOT_DIR/script/launch_thought_worker.sh</string>
    <string>$WORKER_PATH</string>
    <string>--watch</string>
    <string>--batch-size</string>
    <string>$BATCH_SIZE</string>
    <string>--interval</string>
    <string>$INTERVAL</string>
    <string>--app-support</string>
    <string>$APP_SUPPORT</string>
  </array>
  <key>EnvironmentVariables</key>
  <dict>
    <key>HOME</key>
    <string>$HOME</string>
    <key>PATH</key>
    <string>${NVM_BIN_PATHS}$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
    <key>USER</key>
    <string>$USER</string>
    <key>NSUnbufferedIO</key>
    <string>YES</string>
    <key>SCREENSHOT_TO_THOUGHT_AGENT_LOG_MAX_BYTES</key>
    <string>$AGENT_LOG_MAX_BYTES</string>
  </dict>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <true/>
  <key>ThrottleInterval</key>
  <integer>10</integer>
  <key>StandardOutPath</key>
  <string>$STDOUT_LOG</string>
  <key>StandardErrorPath</key>
  <string>$STDOUT_LOG</string>
  <key>WorkingDirectory</key>
  <string>$ROOT_DIR</string>
</dict>
</plist>
PLIST

launchctl bootout "$GUI_DOMAIN" "$PLIST" >/dev/null 2>&1 || true
if [[ -f "$STDOUT_LOG" ]] && [[ "$(stat -f '%z' "$STDOUT_LOG")" -gt "$STDOUT_LOG_MAX_BYTES" ]]; then
  mv "$STDOUT_LOG" "$STDOUT_LOG.1"
fi
launchctl bootstrap "$GUI_DOMAIN" "$PLIST"
launchctl kickstart -k "$GUI_DOMAIN/$LABEL" >/dev/null 2>&1 || true

echo "thought_worker=started label=$LABEL batch_size=$BATCH_SIZE interval=$INTERVAL"
echo "worker_binary=$WORKER_PATH"
echo "launch_agent=$PLIST"
echo "stdout_log=$STDOUT_LOG"
echo "agent_log=$APP_SUPPORT/thought-agent-runs.jsonl"
