#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_SUPPORT="${SCREENSHOT_TO_THOUGHT_APP_SUPPORT:-$HOME/.screenshot-to-thought}"
FEED_FILE="$APP_SUPPORT/feed.json"
PENDING_DIR="$APP_SUPPORT/thought-classification/pending"
RUN_COUNT=1

usage() {
  cat <<'USAGE'
usage: script/check_thought_system.sh [--run-count N] [--no-run]

Checks the Screenshot to Thought agent loop:
  1. Reads feed and queue counts.
  2. Probes Codex / Claude Code availability.
  3. Optionally runs N real pending image judgments.
  4. Verifies pending decreases and completed increases.
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --run-count)
      RUN_COUNT="${2:?missing value for --run-count}"
      shift 2
      ;;
    --no-run)
      RUN_COUNT=0
      shift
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

if ! command -v jq >/dev/null 2>&1; then
  echo "error: jq is required for this health check" >&2
  exit 2
fi

if [[ ! -f "$FEED_FILE" ]]; then
  echo "error: feed file not found: $FEED_FILE" >&2
  exit 1
fi

state_count() {
  local state="$1"
  jq -r --arg state "$state" '[.items[] | select(.thoughtClassification.state == $state)] | length' "$FEED_FILE"
}

thought_count() {
  jq -r '[.items[] | select(.thoughtClassification.state == "completed" and .thoughtClassification.isScreenshotOfThought == true)] | length' "$FEED_FILE"
}

pending_job_count() {
  if [[ ! -d "$PENDING_DIR" ]]; then
    printf '0\n'
    return
  fi
  find "$PENDING_DIR" -maxdepth 1 -type f -name '*.json' | wc -l | tr -d ' '
}

print_summary() {
  local prefix="$1"
  echo "${prefix}_completed=$(state_count completed)"
  echo "${prefix}_pending=$(state_count pending)"
  echo "${prefix}_failed=$(state_count failed)"
  echo "${prefix}_thought=$(thought_count)"
  echo "${prefix}_pending_jobs=$(pending_job_count)"
}

cd "$ROOT_DIR"

echo "[probe]"
./script/run_thought_worker.sh --probe

before_completed="$(state_count completed)"
before_failed="$(state_count failed)"
before_pending_jobs="$(pending_job_count)"

echo "[before]"
print_summary before

if [[ "$RUN_COUNT" -gt 0 && "$before_pending_jobs" -gt 0 ]]; then
  if [[ "$RUN_COUNT" -gt "$before_pending_jobs" ]]; then
    RUN_COUNT="$before_pending_jobs"
  fi
  echo "[run]"
  echo "processing_jobs=$RUN_COUNT"
  ./script/run_thought_worker.sh --limit "$RUN_COUNT"
else
  echo "[run]"
  echo "processing_jobs=0"
fi

after_completed="$(state_count completed)"
after_failed="$(state_count failed)"
after_pending_jobs="$(pending_job_count)"

echo "[after]"
print_summary after

echo "[latest]"
jq -r '
  [.items[]
    | select(.thoughtClassification.state == "completed")
    | {
        id,
        title,
        thought: .thoughtClassification.isScreenshotOfThought,
        category: .thoughtClassification.category,
        provider: .thoughtClassification.provider,
        reason: .thoughtClassification.reason,
        judgedAt: .thoughtClassification.judgedAt
      }
  ]
  | sort_by(.judgedAt // "")
  | reverse
  | .[0:5][]
  | "completed_item=\(.id) thought=\(.thought) category=\(.category) provider=\(.provider) title=\(.title) reason=\(.reason)"
' "$FEED_FILE"

if [[ "$RUN_COUNT" -gt 0 && "$before_pending_jobs" -gt 0 ]]; then
  if [[ "$after_completed" -le "$before_completed" ]]; then
    echo "health=failed"
    echo "reason=completed_count_did_not_increase" >&2
    exit 1
  fi
  if [[ "$after_pending_jobs" -ge "$before_pending_jobs" ]]; then
    echo "health=failed"
    echo "reason=pending_jobs_did_not_decrease" >&2
    exit 1
  fi
  if [[ "$after_failed" -gt "$before_failed" ]]; then
    echo "health=failed"
    echo "reason=failed_count_increased" >&2
    exit 1
  fi
fi

echo "health=ok"
