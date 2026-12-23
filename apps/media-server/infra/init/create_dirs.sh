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
		"$DATA_DIR/transcode"
)
