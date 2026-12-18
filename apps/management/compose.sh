#!/bin/sh
SCRIPT_DIR="$(dirname "$(realpath "$0")")"
export EXTRA_NETWORKING_APPS="media-management media-server"
exec "$SCRIPT_DIR/../../src/compose/run_compose.sh" "$SCRIPT_DIR" "$@"
