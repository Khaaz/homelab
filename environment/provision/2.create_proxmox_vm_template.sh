#!/bin/sh

## Prerequesites
get_script_dir() {
	 # Get the directory of the currently running script
	local script_dir=$(dirname "$(realpath "$0")")
	echo "$script_dir"
}
SCRIPT_DIR=$(get_script_dir)

ROOT_DIR="$SCRIPT_DIR/../.."

## Usage
usage() {
	echo "Usage: $0 [--auto] [--dev]"
	echo "--auto mode will use sensible defaults (no-op in this script)"
	echo "--dev mode will use dev/vm settings"
	exit 1
}

## Input verification
DEV=false
AUTO=false
EXTRA_ARGS=""
while [ $# -gt 0 ]; do
	case "$1" in
		--dev)
			DEV=true
			;;
		--auto)
			AUTO=true
			;;
		--help)
			usage
			;;
		*)
			EXTRA_ARGS="$EXTRA_ARGS $1"
			;;
	esac
	shift
done

echo "================================================"
echo "WARN: This script necessits the port 8098 to be open"
echo "WARN: Use --packer when booting the environment to automatically bind the port"
echo "================================================"

if [ "$AUTO" = true ]; then
	echo "INFO: Executing in AUTO mode (infra ready)"
fi

#
## Core
#
DEV_ARGS=""
if [ "$DEV" = true ]; then
	DEV_ARGS="--dev"
fi

# Execute the command
if [ "$AUTO" = true ]; then
	# Execute with predefined arguments for automated mode
	$ROOT_DIR/iac/2.create_proxmox_vm_template.sh --kernel virt $DEV_ARGS $EXTRA_ARGS
	$ROOT_DIR/iac/2.create_proxmox_vm_template.sh --kernel standard $DEV_ARGS $EXTRA_ARGS
else
	# Pass through all parameters plus any additional flags
	$ROOT_DIR/iac/2.create_proxmox_vm_template.sh $DEV_ARGS $EXTRA_ARGS
fi
