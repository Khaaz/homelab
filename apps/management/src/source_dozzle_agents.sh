#!/bin/sh

# Builds and exports DOZZLE_REMOTE_AGENT from enabled Docker stacks if not already set.
# Expected caller variables (from compose.sh):
#   SCRIPT_DIR, GENERATED_ENV_FILE, LOCAL_FLAG, and exported <STACK>_IP variables.

if [ -n "${DOZZLE_REMOTE_AGENT:-}" ]; then
	return 0 2>/dev/null || exit 0
fi

DOZZLE_AGENT_VMS="dns reverse-proxy media-management media-server sandbox vpn cloud home-automation personal sharing ops harness"
DEFAULT_ACTIVE_VMS="dns reverse-proxy media-management media-server sandbox vpn"
GLOBAL_CFG="$SCRIPT_DIR/../../config/global-config.generated.toml"
[ -f "$GLOBAL_CFG" ] || GLOBAL_CFG="$SCRIPT_DIR/../../config/global-config.default.toml"
DEFAULT_AGENT_PORT="${DOZZLE_AGENT_PORT:-7007}"
AGENTS=""

for vm in $DOZZLE_AGENT_VMS; do
	IS_ENABLED="false"
	ENV_KEY="ENABLED_$(echo "$vm" | tr '[:lower:]' '[:upper:]' | tr '-' '_')"

	if [ -f "$GENERATED_ENV_FILE" ]; then
		IS_ENABLED=$(awk -F= -v k="$ENV_KEY" '
			$1 == k {
				val = $2
				gsub(/["'\''[:space:]]/, "", val)
				print val
				exit
			}
		' "$GENERATED_ENV_FILE")
	elif [ -f "$GLOBAL_CFG" ]; then
		IS_ENABLED=$(awk -v sec="[$vm]" '
			$0 ~ "^[[:space:]]*\\[" { in_sec = ($1 == sec); next }
			in_sec && $0 ~ "^[[:space:]]*enabled[[:space:]]*=" {
				gsub(/[[:space:]]*#.*/, "", $0)
				sub(/^[^=]*=[[:space:]]*/, "", $0)
				gsub(/[[:space:]]/, "", $0)
				print $0
				exit
			}
		' "$GLOBAL_CFG")
	else
		case " $DEFAULT_ACTIVE_VMS " in
			*" $vm "*) IS_ENABLED="true" ;;
		esac
	fi

	if [ "$IS_ENABLED" = "true" ]; then
		VAR_NAME=$(echo "$vm" | tr '[:lower:]' '[:upper:]' | tr '-' '_')_IP
		eval "VM_IP=\${$VAR_NAME:-}"
		AGENT_PORT="$DEFAULT_AGENT_PORT"

		if [ "${LOCAL_FLAG:-true}" = "true" ] && [ -f "$SCRIPT_DIR/../$vm/config/local.env.default" ]; then
			LOCAL_PORT=$(awk -F= '
				$1 == "DOZZLE_AGENT_PORT" {
					val = $2
					gsub(/["'\''[:space:]]/, "", val)
					print val
					exit
				}
			' "$SCRIPT_DIR/../$vm/config/local.env.default")
			[ -n "$LOCAL_PORT" ] && AGENT_PORT="$LOCAL_PORT"
		fi

		if [ -n "$VM_IP" ]; then
			AGENTS="${AGENTS:+$AGENTS,}$VM_IP:$AGENT_PORT"
		fi
	fi
done

export DOZZLE_REMOTE_AGENT="$AGENTS"
