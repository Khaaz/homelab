#!/bin/sh
set -eu

## Prerequisites
get_script_dir() {
	local script_dir
	script_dir=$(dirname "$(realpath "$0")")
	echo "$script_dir"
}
SCRIPT_DIR=$(get_script_dir)

## Usage
usage() {
	echo "Usage: $0 [vm|routers]"
	echo "Pulls the latest firewall/networking rules and applies them to a VM or all routers."
	echo "  - Defaults to all routers (firewall-gw, firewall-mgmt, firewall-srv)"
	echo "  - Does NOT sync secrets or restart non-networking stacks"
	exit 1
}

if [ "$#" -gt 1 ]; then
	usage
fi

TARGET="${1:-}"
case "$TARGET" in
	-h|--help)
		usage
		;;
esac

ssh -i "$SCRIPT_DIR/../../config/ssh/jump/admin_key" \
	-o StrictHostKeyChecking=no \
	-p 2222 \
	admin@192.168.1.200 \
	"./homelab/apps/jump/refresh_networking.sh${TARGET:+ $TARGET}"
