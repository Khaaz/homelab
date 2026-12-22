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
	echo "Runs Ansible vm/redeploy playbook on the target VM (pulls tracked git files & Docker images, recreates service or stack)."
	echo "Does NOT sync jump or copy .env* secrets (use ansible_vm.sh / setup for secret changes)."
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

if [ -n "$SERVICE_NAME" ]; then
	exec "$ROOT_DIR/iac/5.setup_vm.sh" redeploy --app "$VM_NAME" --ip "$TARGET_IP" --key "$SSH_KEY" --service "$SERVICE_NAME"
else
	exec "$ROOT_DIR/iac/5.setup_vm.sh" redeploy --app "$VM_NAME" --ip "$TARGET_IP" --key "$SSH_KEY"
fi
