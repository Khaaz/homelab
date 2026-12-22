#!/bin/sh
set -eu

## Prerequisites
get_script_dir() {
	local script_dir
	script_dir=$(dirname "$(realpath "$0")")
	echo "$script_dir"
}
SCRIPT_DIR=$(get_script_dir)
ROOT_DIR="$SCRIPT_DIR/../.."

## Usage
usage() {
	echo "Usage: $0 <vm> [service]"
	echo "Simple container restart on a target VM (no Ansible, no git pull, no secret sync)."
	exit 1
}

if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
	usage
fi

VM_NAME="$1"
SERVICE_NAME="${2:-}"

case "$VM_NAME" in
	""|*[!a-zA-Z0-9_-]*)
		echo "ERROR: Invalid VM name: $VM_NAME" >&2
		exit 1
		;;
esac

if [ -n "$SERVICE_NAME" ]; then
	case "$SERVICE_NAME" in
		*[!a-zA-Z0-9_-]*)
			echo "ERROR: Invalid service name: $SERVICE_NAME" >&2
			exit 1
			;;
	esac
fi

TARGET_IP=$("$SCRIPT_DIR/src/get_vm_ip.sh" "$VM_NAME")
if [ -z "$TARGET_IP" ]; then
	echo "ERROR: Could not resolve IP for VM '$VM_NAME'" >&2
	exit 1
fi

SSH_KEY="$ROOT_DIR/config/ssh/$VM_NAME/automation_key"
if [ ! -f "$SSH_KEY" ]; then
	echo "ERROR: SSH key not found: $SSH_KEY" >&2
	exit 1
fi

echo "INFO: Restarting VM='$VM_NAME' (${TARGET_IP})${SERVICE_NAME:+ service='$SERVICE_NAME'}..."

if [ -n "$SERVICE_NAME" ]; then
	ssh -i "$SSH_KEY" -o StrictHostKeyChecking=no "automation@$TARGET_IP" \
		"sudo sh -c 'cd /home/app/homelab/apps/$VM_NAME && ./compose.sh --proxmox restart $SERVICE_NAME'"
else
	ssh -i "$SSH_KEY" -o StrictHostKeyChecking=no "automation@$TARGET_IP" \
		"sudo sh -c 'cd /home/app/homelab/apps/$VM_NAME && ./compose.sh --proxmox restart'"
fi
