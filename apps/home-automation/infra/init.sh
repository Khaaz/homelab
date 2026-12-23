#!/bin/sh

"$(dirname "$0")/init/create_dirs.sh" /mnt/backups

# Ensure backup directories are writable by Tier C backup cron container
if [ -d /mnt/backups ]; then
	chown -R nobody:nogroup /mnt/backups/home-assistant /mnt/backups/home-assistant-storage
	chmod -R 2777 /mnt/backups/home-assistant /mnt/backups/home-assistant-storage
fi
