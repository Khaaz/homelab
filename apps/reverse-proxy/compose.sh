#!/bin/sh
SCRIPT_DIR="$(dirname "$(realpath "$0")")"
export EXTRA_NETWORKING_APPS="dns cloud home-automation management media-management media-server ops personal sharing vpn"
exec "$SCRIPT_DIR/../../src/compose/run_compose.sh" "$SCRIPT_DIR" "$@"
