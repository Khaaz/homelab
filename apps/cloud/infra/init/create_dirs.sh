#!/bin/sh
set -e

DATA_DIR="${1:-/mnt/data}"
BACKUPS_DIR="${2:-/mnt/backups}"

(
	umask 000
	mkdir -p \
		"$DATA_DIR/nextcloud" \
		"$DATA_DIR/immich"
	if [ -n "$BACKUPS_DIR" ]; then
		mkdir -p \
			"$BACKUPS_DIR/nextcloud-db" \
			"$BACKUPS_DIR/immich-db"
	fi
)
