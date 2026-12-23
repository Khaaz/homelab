#!/bin/sh
set -e

usage() {
	echo "Usage: $(basename "${0}") <stack_dir> [--proxmox] [compose options...] <compose command> [compose options...]"
	echo "  --proxmox: Use proxmox IP from infra/proxmox.yml files and include *.override files"
	echo "             If not specified, uses IP from infra/local.env* files"
	exit 1
}

STACK_DIR="${1:-}"
if [ -z "$STACK_DIR" ] || [ ! -d "$STACK_DIR" ]; then
	usage
fi
STACK_DIR="$(realpath "$STACK_DIR")"
shift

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
			if [ -z "$COMMAND" ]; then
				COMMAND="$1"
			else
				COMMAND="$COMMAND $1"
			fi
			shift
			;;
	esac
done

if [ -z "$COMMAND" ]; then
	usage
fi

add_env_file() {
	if [ -f "$1" ]; then
		echo "--env-file $1"
	fi
}

export ROOT_PATH="$STACK_DIR"
SCRIPT_DIR="$STACK_DIR"
echo "Root: $STACK_DIR"

DEFAULT_ENV_FILE="$STACK_DIR/config/.env.default"
GENERATED_ENV_FILE="$STACK_DIR/config/.env.generated"
OVERRIDE_ENV_FILE="$STACK_DIR/config/.env"
NETWORKING_ENV_FILE="$STACK_DIR/config/networking.env.default"
NETWORKING_OVERRIDE_ENV_FILE="$STACK_DIR/config/networking.env"
PROXMOX_ENV_FILE="$STACK_DIR/config/proxmox.env"
LOCAL_ENV_FILE="$STACK_DIR/config/local.env.default"
LOCAL_ENV_OVERRIDE_FILE="$STACK_DIR/config/local.env"

LOCAL_ARG=""
if [ "$LOCAL_FLAG" = "true" ]; then
	LOCAL_ARG="--local"
fi

if [ -f "$STACK_DIR/src/source_apps_ip.sh" ]; then
	source_ips() {
		SOURCED_SCRIPT_DIR="$STACK_DIR/src"
		. "$STACK_DIR/src/source_apps_ip.sh"
	}
	echo "Sourcing IPs"
	source_ips $LOCAL_ARG
fi

if [ -f "$STACK_DIR/src/source_dozzle_agents.sh" ]; then
	source_dozzle_agents() {
		. "$STACK_DIR/src/source_dozzle_agents.sh"
	}
	echo "Sourcing Dozzle remote agents"
	source_dozzle_agents
fi

COMPOSE_FILE=""
for f in "$STACK_DIR"/src/docker-compose/*.yml; do
	[ -f "$f" ] && COMPOSE_FILE="$COMPOSE_FILE -f $f"
done

if [ "$LOCAL_FLAG" = "false" ]; then
	for f in "$STACK_DIR"/src/docker-compose/*.override; do
		case "$f" in
			*/local.override|*.local.override) continue ;;
		esac
		[ -f "$f" ] && COMPOSE_FILE="$COMPOSE_FILE -f $f"
	done
else
	if [ -f "$STACK_DIR/src/docker-compose/local.override" ]; then
		COMPOSE_FILE="$COMPOSE_FILE -f $STACK_DIR/src/docker-compose/local.override"
	fi
	for f in "$STACK_DIR"/src/docker-compose/*.local.override; do
		[ -f "$f" ] && COMPOSE_FILE="$COMPOSE_FILE -f $f"
	done
fi

ENV_ARGS="--env-file $DEFAULT_ENV_FILE"
ENV_ARGS="$ENV_ARGS --env-file $NETWORKING_ENV_FILE $(add_env_file "$NETWORKING_OVERRIDE_ENV_FILE")"

for extra_app in ${EXTRA_NETWORKING_APPS:-}; do
	ENV_ARGS="$ENV_ARGS $(add_env_file "$STACK_DIR/../$extra_app/config/networking.env.default")"
	ENV_ARGS="$ENV_ARGS $(add_env_file "$STACK_DIR/../$extra_app/config/networking.env")"
done

if [ "$LOCAL_FLAG" = "false" ]; then
	ENV_ARGS="$ENV_ARGS $(add_env_file "$PROXMOX_ENV_FILE")"
fi

ENV_ARGS="$ENV_ARGS $(add_env_file "$GENERATED_ENV_FILE") $(add_env_file "$OVERRIDE_ENV_FILE")"

if [ "$LOCAL_FLAG" = "true" ]; then
	ENV_ARGS="$ENV_ARGS $(add_env_file "$LOCAL_ENV_FILE") $(add_env_file "$LOCAL_ENV_OVERRIDE_FILE")"
fi

if [ "${DRY_RUN:-0}" = "1" ]; then
	echo "DRY_RUN: docker compose$COMPOSE_FILE $ENV_ARGS $COMMAND"
	exit 0
fi

exec docker compose $COMPOSE_FILE $ENV_ARGS $COMMAND
