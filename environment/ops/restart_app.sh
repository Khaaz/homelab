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
	echo "Usage: $0 <vm> [service]"
	echo "Simple container restart on a target VM via jump (no Ansible, no git pull, no secret sync)."
	echo "Runs: ./compose.sh --proxmox restart [service]"
	exit 1
}

if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
	usage
fi

case "$1" in
	-h|--help)
		usage
		;;
esac

VM_NAME="$1"
SERVICE_NAME="${2:-}"

ssh -i "$SCRIPT_DIR/../../config/ssh/jump/admin_key" \
	-o StrictHostKeyChecking=no \
	-p 2222 \
	admin@192.168.1.200 \
	"./homelab/apps/jump/restart_app.sh $VM_NAME${SERVICE_NAME:+ $SERVICE_NAME}"
