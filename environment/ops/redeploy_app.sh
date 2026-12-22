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
	echo "Redeploy an app stack (or single service) on a target VM via jump using Ansible (vm/redeploy playbook)."
	echo "  - Pulls latest tracked repo files (apps/<vm>/, src/app-bootstrap/, src/compose/) on the target VM"
	echo "  - Pulls latest Docker image(s) and force-recreates [service] (or the full stack if omitted)"
	echo "  - Does NOT sync jump or copy .env* secrets (use setup / 4-2.setup_vm.sh for secret/env changes)"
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
	"./homelab/apps/jump/redeploy_app.sh $VM_NAME${SERVICE_NAME:+ $SERVICE_NAME}"
