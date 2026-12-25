#!/bin/sh
set -eu

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
WEBSITE_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
SERVER_PY="$WEBSITE_DIR/server/server.py"

for arg in "$@"; do
  case "$arg" in
    --check)
      exec python3 "$SERVER_PY" "$@"
      ;;
  esac
done

exec python3 "$SERVER_PY" --build "$@"
