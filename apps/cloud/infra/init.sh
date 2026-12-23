#!/bin/sh

"$(dirname "$0")/init/create_dirs.sh" /mnt/data /mnt/backups

# Ensure backup directories are writable by Tier C backup cron container
if [ -d /mnt/backups ]; then
	chown -R nobody:nogroup /mnt/backups/nextcloud-db /mnt/backups/immich-db
	chmod -R 2777 /mnt/backups/nextcloud-db /mnt/backups/immich-db
fi
