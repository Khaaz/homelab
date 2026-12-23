#!/bin/sh

# Install Intel media drivers for transcoding
apk add linux-firmware-intel linux-firmware-i915 intel-media-driver libva-utils

# Enable Intel GuC/HuC firmware for iGPU QSV hardware acceleration
mkdir -p /etc/modprobe.d
echo "options i915 enable_guc=3" > /etc/modprobe.d/i915.conf

# Add users to video group for transcoding
addgroup admin video
addgroup app video

# Create dl directories
mkdir -p /mnt/data/media/anime
mkdir -p /mnt/data/media/anime-4k
mkdir -p /mnt/data/media/movies
mkdir -p /mnt/data/media/movies-4k
mkdir -p /mnt/data/media/series
mkdir -p /mnt/data/media/series-4k

mkdir -p /mnt/data/transcode

chown -R nobody:nogroup /mnt/data
chmod -R 2777 /mnt/data

# Create backup directories for Tier C NVMe database dumps
if [ -d /mnt/backups ]; then
	mkdir -p /mnt/backups/jellyfin /mnt/backups/seerr /mnt/backups/yamtrack
	chown -R nobody:nogroup /mnt/backups/jellyfin /mnt/backups/seerr /mnt/backups/yamtrack
	chmod -R 2777 /mnt/backups/jellyfin /mnt/backups/seerr /mnt/backups/yamtrack
fi
