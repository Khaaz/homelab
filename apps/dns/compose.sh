#!/bin/sh
SCRIPT_DIR="$(dirname "$(realpath "$0")")"
exec "$SCRIPT_DIR/../../src/compose/run_compose.sh" "$SCRIPT_DIR" "$@"
