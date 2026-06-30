#!/usr/bin/env bash
set -euo pipefail

APP_SUPPORT="${SCREENSHOT_TO_THOUGHT_APP_SUPPORT:-$HOME/.screenshot-to-thought}"
LOG_FILE="$APP_SUPPORT/thought-agent-runs.jsonl"
LINES="${1:-20}"

if [[ ! -f "$LOG_FILE" ]]; then
  echo "agent_log=missing path=$LOG_FILE"
  exit 1
fi

tail -n "$LINES" "$LOG_FILE" | jq -r '
  "[\(.timestamp)] \(.event) provider=\(.provider) item=\(.itemID)" +
  (if .classification then " thought=\(.classification.isScreenshotOfThought) category=\(.classification.category) reason=\(.classification.reason)" else "" end) +
  (if .error then " error=\(.error)" else "" end) +
  (if .prompt then "\n  prompt=\(.prompt | split("\n")[0:3] | join(" "))" else "" end)
'
