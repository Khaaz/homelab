#!/bin/sh

## Prerequesites
get_script_dir() {
	local script_dir
	script_dir=$(dirname "$(realpath "$0")")
	echo "$script_dir"
}
SCRIPT_DIR=$(get_script_dir)

## Usage
usage() {
	echo "Usage: $0 [--proxmox] [compose options...] <compose command> [compose options...]"
	echo "  --proxmox: Use proxmox IP from infra/proxmox.yml files (get_proxmox_ip.sh)"
	echo "           If not specified, uses ip from infra/local.env* files"
	echo "  compose command: Docker compose command (up, down, restart...)"
	echo "  compose options: Additional arguments passed to docker compose"
	exit 1
}

## Input verification
LOCAL_FLAG="true"
COMMAND=""
while [ $# -gt 0 ]; do
	case "$1" in
		--proxmox)
			LOCAL_FLAG="false"
			shift
			;;
		--help)
			usage
			;;
		*)
			COMMAND="$COMMAND $1"
			shift
			;;
	esac
done

if [ -z "$COMMAND" ]; then
	usage
fi

#
## Core
#
add_env_file() {
	[ -f "$1" ] && echo "--env-file $1"
}

source_ips() {
	SOURCED_SCRIPT_DIR="$SCRIPT_DIR/src"
	. "$SCRIPT_DIR/src/source_apps_ip.sh"
}

source_dozzle_agents() {
	. "$SCRIPT_DIR/src/source_dozzle_agents.sh"
}

# compose envs
DEFAULT_ENV_FILE="$SCRIPT_DIR/config/.env.default"
GENERATED_ENV_FILE="$SCRIPT_DIR/config/.env.generated"
OVERRIDE_ENV_FILE="$SCRIPT_DIR/config/.env"
NETWORKING_ENV_FILE="$SCRIPT_DIR/config/networking.env.default"
NETWORKING_OVERRIDE_ENV_FILE="$SCRIPT_DIR/config/networking.env"

# apps
MM_NETWORKING_ENV_FILE="$SCRIPT_DIR/../media-management/config/networking.env.default"
MM_NETWORKING_OVERRIDE_ENV_FILE="$SCRIPT_DIR/../media-management/config/networking.env"
MS_NETWORKING_ENV_FILE="$SCRIPT_DIR/../media-server/config/networking.env.default"
MS_NETWORKING_OVERRIDE_ENV_FILE="$SCRIPT_DIR/../media-server/config/networking.env"

# Environment specific env files
PROXMOX_ENV_FILE="$SCRIPT_DIR/config/proxmox.env"
LOCAL_ENV_FILE="$SCRIPT_DIR/config/local.env.default"
LOCAL_ENV_OVERRIDE_FILE="$SCRIPT_DIR/config/local.env"

# source
COMPOSE_FILE="$(printf -- '-f %s ' $SCRIPT_DIR/src/docker-compose/*.yml)"

# Set the default environment file path
export ROOT_PATH=$SCRIPT_DIR
echo "Root: $SCRIPT_DIR"

if [ "$LOCAL_FLAG" = "true" ]; then
	LOCAL_ARG="--local"
fi
echo "Sourcing IPs"
source_ips $LOCAL_ARG

echo "Sourcing Dozzle remote agents"
source_dozzle_agents

# If present, includes proxmox.env or local.env depending on the environment
PROXMOX_ENV_ARG=""
LOCAL_ENV_ARG=""
if [ "$LOCAL_FLAG" = "false" ]; then
	PROXMOX_ENV_ARG=$(add_env_file "$PROXMOX_ENV_FILE")
else
	LOCAL_ENV_ARG="$(add_env_file "$LOCAL_ENV_FILE") $(add_env_file "$LOCAL_ENV_OVERRIDE_FILE")"
fi

docker compose $COMPOSE_FILE \
	--env-file $DEFAULT_ENV_FILE \
	--env-file $NETWORKING_ENV_FILE $(add_env_file "$NETWORKING_OVERRIDE_ENV_FILE") \
	--env-file $MM_NETWORKING_ENV_FILE $(add_env_file "$MM_NETWORKING_OVERRIDE_ENV_FILE") \
	--env-file $MS_NETWORKING_ENV_FILE $(add_env_file "$MS_NETWORKING_OVERRIDE_ENV_FILE") \
	$PROXMOX_ENV_ARG \
	$(add_env_file "$GENERATED_ENV_FILE") $(add_env_file "$OVERRIDE_ENV_FILE") \
	$LOCAL_ENV_ARG \
	$COMMAND
