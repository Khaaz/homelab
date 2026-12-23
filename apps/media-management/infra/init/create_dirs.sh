#!/bin/sh
set -e

DATA_DIR="${1:-/mnt/data}"

(
	umask 000
	mkdir -p \
		"$DATA_DIR/media/anime" \
		"$DATA_DIR/media/anime-4k" \
		"$DATA_DIR/media/movies" \
		"$DATA_DIR/media/movies-4k" \
		"$DATA_DIR/media/series" \
		"$DATA_DIR/media/series-4k" \
		"$DATA_DIR/torrents/anime" \
		"$DATA_DIR/torrents/anime-4k" \
		"$DATA_DIR/torrents/cross-seed" \
		"$DATA_DIR/torrents/incomplete" \
		"$DATA_DIR/torrents/movies" \
		"$DATA_DIR/torrents/movies-4k" \
		"$DATA_DIR/torrents/series" \
		"$DATA_DIR/torrents/series-4k" \
		"$DATA_DIR/torrents/unsorted"
)
