#!/bin/sh
set -eu

MAINTAINERR_URL="http://127.0.0.1:6246"
RULES_FILE="/_setup/templates/rules.json"

sh /scripts/lib/install_dependencies.sh curl jq

if [ ! -f "$RULES_FILE" ]; then
  echo "MAINTAINERR_RULES: Template file not found: $RULES_FILE" >&2
  exit 1
fi

echo "MAINTAINERR_RULES: Waiting for Maintainerr API..."
attempts=0
until curl -fsS "$MAINTAINERR_URL/api/settings" >/dev/null 2>&1; do
  attempts=$((attempts + 1))
  if [ "$attempts" -ge 20 ]; then
    echo "MAINTAINERR_RULES: Timed out waiting for Maintainerr API." >&2
    exit 1
  fi
  sleep 3
done

# Fetch Jellyfin libraries; skip gracefully on first boot if Jellyfin is not ready yet
if ! libs_json=$(curl -fsS "$MAINTAINERR_URL/api/media-server/libraries" 2>/dev/null); then
  echo "MAINTAINERR_RULES: Media server unreachable yet; skipping rule seeding until next restart."
  exit 0
fi

if [ "$(printf '%s' "$libs_json" | jq 'length')" -eq 0 ]; then
  echo "MAINTAINERR_RULES: No Jellyfin libraries found yet; skipping rule seeding."
  exit 0
fi

constants_json=$(curl -fsS "$MAINTAINERR_URL/api/rules/constants")
existing_rules_json=$(curl -fsS "$MAINTAINERR_URL/api/rules")

rule_count=$(jq 'length' "$RULES_FILE")
idx=0
while [ "$idx" -lt "$rule_count" ]; do
  entry=$(jq -c ".[$idx]" "$RULES_FILE")
  idx=$((idx + 1))

  name=$(printf '%s' "$entry" | jq -r '.name')
  lib_type=$(printf '%s' "$entry" | jq -r '.libraryType')

  if printf '%s' "$existing_rules_json" | jq -e --arg n "$name" 'any(.[]; .name == $n)' >/dev/null; then
    echo "MAINTAINERR_RULES: Rule group '$name' already exists; skipping."
    continue
  fi

  lib_id=$(printf '%s' "$libs_json" | jq -r --arg t "$lib_type" 'first(.[] | select(.type == $t) | .id) // empty')
  if [ -z "$lib_id" ]; then
    echo "MAINTAINERR_RULES: No '$lib_type' library found yet; skipping '$name'."
    continue
  fi

  payload=$(printf '%s' "$entry" | jq -c --arg lib "$lib_id" --argjson consts "$constants_json" '
    def resolve_app($app): first($consts.applications[] | select(.name == $app) | .id) // null;
    def resolve_prop($app; $prop): first($consts.applications[] | select(.name == $app) | .props[] | select(.name == $prop) | .id) // null;
    .libraryId = $lib
    | del(.libraryType)
    | .rules |= map({
        operator: .operator,
        action: .action,
        firstVal: [resolve_app(.app), resolve_prop(.app; .prop)],
        customVal: {
          ruleTypeId: .ruleTypeId,
          value: .value
        },
        section: .section
      })
  ')

  if printf '%s' "$payload" | jq -e 'any(.rules[]; .firstVal[0] == null or .firstVal[1] == null)' >/dev/null; then
    echo "MAINTAINERR_RULES: WARN missing rule constant for '$name'; skipping." >&2
    continue
  fi

  resp=$(curl -fsS -X POST -H "Content-Type: application/json" -d "$payload" "$MAINTAINERR_URL/api/rules")
  code=$(printf '%s' "$resp" | jq -r '.code // 1')
  if [ "$code" != "1" ]; then
    msg=$(printf '%s' "$resp" | jq -r '.result // "unknown error"')
    echo "MAINTAINERR_RULES: Failed creating '$name': $msg" >&2
    exit 1
  fi
  echo "MAINTAINERR_RULES: Seeded '$name'"
done

echo "MAINTAINERR_RULES: Seeding complete."
