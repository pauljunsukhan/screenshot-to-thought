#!/usr/bin/env bash
set -euo pipefail

APP_SUPPORT="${SCREENSHOT_TO_THOUGHT_APP_SUPPORT:-$HOME/.screenshot-to-thought}"
LABEL="com.hapticasensorics.screenshot-to-thought.worker"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
GUI_DOMAIN="gui/$(id -u)"

launchctl bootout "$GUI_DOMAIN" "$PLIST" >/dev/null 2>&1 || true
rm -f "$PLIST" "$APP_SUPPORT/thought-worker.pid"
echo "thought_worker=stopped label=$LABEL"
