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
	echo "Usage: $0 [vm|routers]"
	echo "Pulls latest repo changes on jump and applies apps/<vm>/infra/nftable.conf on the target VM."
	echo "Defaults to all routers: firewall-gw, firewall-mgmt, firewall-srv."
	exit 1
}

if [ "$#" -gt 1 ]; then
	usage
fi

TARGET="${1:-routers}"
case "$TARGET" in
	-h|--help)
		usage
		;;
	routers)
		TARGETS="firewall-gw firewall-mgmt firewall-srv"
		;;
	""|*[!a-zA-Z0-9_-]*)
		echo "ERROR: Invalid VM name: $TARGET" >&2
		exit 1
		;;
	*)
		TARGETS="$TARGET"
		;;
esac

echo "INFO: Pulling latest tracked changes on jump..."
git -C "$ROOT_DIR" pull --ff-only

if [ "$TARGET" != "routers" ]; then
	if [ ! -f "$ROOT_DIR/apps/$TARGET/infra/nftable.conf" ]; then
		echo "ERROR: nftable.conf not found: $ROOT_DIR/apps/$TARGET/infra/nftable.conf" >&2
		exit 1
	fi
fi

FAILED=""
for vm in $TARGETS; do
	echo "=== Applying firewall rules on $vm ==="
	TARGET_IP=$("$SCRIPT_DIR/src/get_vm_ip.sh" "$vm")
	if [ -z "$TARGET_IP" ]; then
		echo "ERROR: Could not resolve IP for VM '$vm'" >&2
		FAILED="$FAILED $vm"
		continue
	fi

	SSH_KEY="$ROOT_DIR/config/ssh/$vm/automation_key"
	if [ ! -f "$SSH_KEY" ]; then
		echo "ERROR: SSH key not found: $SSH_KEY" >&2
		FAILED="$FAILED $vm"
		continue
	fi

	if ! "$ROOT_DIR/iac/5.setup_vm.sh" networking --app "$vm" --ip "$TARGET_IP" --key "$SSH_KEY"; then
		echo "ERROR: Failed to apply firewall rules on '$vm'" >&2
		FAILED="$FAILED $vm"
	fi
done

if [ -n "$FAILED" ]; then
	echo "ERROR: Firewall update failed for:$FAILED" >&2
	exit 1
fi
