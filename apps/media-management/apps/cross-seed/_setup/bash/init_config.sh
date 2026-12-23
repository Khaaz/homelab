#!/bin/sh
set -eu

PROWLARR_URL="http://${DOCKER_SUBNET:?err}.15:9696"

sh /scripts/lib/install_dependencies.sh curl jq

echo "CROSS_SEED: Waiting for Prowlarr API at $PROWLARR_URL..."
attempts=0
until curl -fsS -H "X-Api-Key: ${API_KEY_PROWLARR:?err}" "$PROWLARR_URL/api/v1/system/status" >/dev/null 2>&1; do
  attempts=$((attempts + 1))
  if [ "$attempts" -ge 30 ]; then
    echo "CROSS_SEED: Prowlarr unreachable; using empty torznab list." >&2
    break
  fi
  sleep 3
done

# Poll briefly so Prowlarr post_start tracker reconciliation finishes on fresh boot
TORZNAB_URLS="[]"
count=0
sync_attempts=0
while [ "$sync_attempts" -lt 10 ]; do
  sync_attempts=$((sync_attempts + 1))
  if indexers=$(curl -fsS -H "X-Api-Key: ${API_KEY_PROWLARR:?err}" "$PROWLARR_URL/api/v1/indexer" 2>/dev/null); then
    TORZNAB_URLS=$(printf '%s' "$indexers" | jq -c \
      --arg base "$PROWLARR_URL" \
      --arg key "${API_KEY_PROWLARR:?err}" \
      '[.[] | select(.enable == true and (.privacy == "private" or .privacy == "semiPrivate")) | "\($base)/\(.id)/api?apikey=\($key)"]')
    count=$(printf '%s' "$TORZNAB_URLS" | jq 'length')
    if [ "$count" -gt 0 ]; then
      break
    fi
  fi
  sleep 3
done
export TORZNAB_URLS

echo "CROSS_SEED: Discovered $count private/semi-private Prowlarr indexer(s) for torznab."

/scripts/parse_file.sh /_setup/templates/config.js /config/config.js
