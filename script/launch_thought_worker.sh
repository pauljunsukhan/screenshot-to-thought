#!/usr/bin/env bash
set -euo pipefail

echo "launch_wrapper_started=$(date -u '+%Y-%m-%dT%H:%M:%SZ') pid=$$"
echo "launch_wrapper_command=$*"
exec "$@"
