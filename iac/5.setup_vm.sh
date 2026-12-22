#!/bin/sh

## Prerequesites
get_script_dir() {
	# Get the directory of the currently running script
	local script_dir=$(dirname "$(realpath "$0")")
	echo "$script_dir"
}
SCRIPT_DIR=$(get_script_dir)

## Usage
usage() {
	echo "Usage: $0 <playbook> --app <app_name> --ip <ip> --key <path_to_key> [--service <service_name>] [--refresh-config <none|generated|full>]"
	echo
	echo "Options:"
	echo "  --service, -s          Optional Docker service name (used by redeploy playbook)"
	echo "  --refresh-config, -rc  Set config refresh level (default: full)"
	echo "    - none      : do nothing"
	echo "    - generated : copy .env.generated"
	echo "    - full      : also copy .env and networking.env from controller root (override if present)"
	echo
	echo "Examples:"
	echo "  $0 setup --app media-server --ip 10.10.31.11 --key /workspace/config/ssh/media-server/automation_key"
	echo "  $0 redeploy --app media-server --service jellyfin --ip 10.10.31.11 --key /workspace/config/ssh/media-server/automation_key"

	exit 1
}

## Input verification
PLAYBOOK="setup"
REFRESH_CONFIG="full"
APP=""
SERVICE=""
IP=""
KEY=""
while [ $# -gt 0 ]; do
	case "$1" in
		--service|-s)
			SERVICE=$2
			shift 2
			;;
		--refresh-config|-rc)
			REFRESH_CONFIG=$2
			shift 2
			;;
		--app)
			APP=$2
			shift 2
			;;
		--ip)
			IP=$2
			shift 2
			;;
		--key)
			KEY=$2
			shift 2
			;;
		--help)
			usage
			;;
		*)
			PLAYBOOK=$1
			shift
			;;
	esac
done

if [ -z "$PLAYBOOK" ] || [ -z "$APP" ] || [ -z "$IP" ] || [ -z "$KEY" ]; then
	usage
fi

#
## Core
#
# Execute the command
$SCRIPT_DIR/src/ansible.sh "vm/$PLAYBOOK" --private-key "$KEY" -i "$IP," -e "app_name=$APP refresh_config=$REFRESH_CONFIG service_name=$SERVICE" "$@"
