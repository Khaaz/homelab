#!/bin/sh
set -e

BACKUPS_DIR="${1:-/mnt/backups}"

(
	umask 000
	if [ -n "$BACKUPS_DIR" ]; then
		mkdir -p \
			"$BACKUPS_DIR/home-assistant" \
			"$BACKUPS_DIR/home-assistant-storage"
	fi
)
