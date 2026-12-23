#!/bin/sh
set -eu

DOCKER_SUBNET="${DOCKER_SUBNET:?err}"
API_KEY="${API_KEY_PROWLARR:?err}"
PROWLARR_URL="http://${DOCKER_SUBNET}.15:9696"

sh /scripts/lib/install_dependencies.sh curl jq

echo "PROWLARR_SYNC: Waiting for Prowlarr API at ${PROWLARR_URL}..."
attempts=0
until curl -fsS -H "X-Api-Key: $API_KEY" "$PROWLARR_URL/api/v1/system/status" >/dev/null 2>&1; do
  attempts=$((attempts + 1))
  if [ "$attempts" -ge 20 ]; then
    echo "PROWLARR_SYNC: WARN timed out waiting for Prowlarr API; skipping sync." >&2
    exit 0
  fi
  sleep 3
done

wait_for_app() {
  app_name="$1"
  app_url="$2"
  echo "PROWLARR_SYNC: Waiting for ${app_name} at ${app_url}..."
  attempts=0
  until curl -fsS "$app_url" >/dev/null 2>&1; do
    attempts=$((attempts + 1))
    if [ "$attempts" -ge 20 ]; then
      echo "PROWLARR_SYNC: WARN timed out waiting for ${app_name}; continuing anyway." >&2
      return 0
    fi
    sleep 3
  done
  echo "PROWLARR_SYNC: ${app_name} is ready."
}

wait_for_app "radarr"   "http://${DOCKER_SUBNET}.22:7878/ping"
wait_for_app "radarr4k" "http://${DOCKER_SUBNET}.23:7878/ping"
wait_for_app "sonarr"   "http://${DOCKER_SUBNET}.24:8989/ping"
wait_for_app "sonarr4k" "http://${DOCKER_SUBNET}.25:8989/ping"

# Test all applications to verify API keys and clear any prior Prowlarr backoff state
echo "PROWLARR_SYNC: Testing all Prowlarr applications..."
attempts=0
apps_valid=false
while [ "$attempts" -lt 10 ]; do
  testall_json=$(curl -sS -X POST -H "X-Api-Key: $API_KEY" "$PROWLARR_URL/api/v1/applications/testall" 2>/dev/null || true)
  if [ -n "$testall_json" ] && printf '%s' "$testall_json" | jq -e 'type == "array" and length > 0 and all(.isValid == true)' >/dev/null 2>&1; then
    apps_valid=true
    echo "PROWLARR_SYNC: All Prowlarr applications passed testall."
    break
  fi
  attempts=$((attempts + 1))
  sleep 3
done
if [ "$apps_valid" != true ]; then
  echo "PROWLARR_SYNC: WARN not all applications passed testall; attempting sync anyway." >&2
fi

echo "PROWLARR_SYNC: Triggering ApplicationIndexerSync (forceSync=true)..."
resp=$(curl -sS -X POST -H "X-Api-Key: $API_KEY" -H "Content-Type: application/json" \
  -d '{"name":"ApplicationIndexerSync","forceSync":true}' \
  "$PROWLARR_URL/api/v1/command" 2>&1 || true)

cmd_id=$(printf '%s' "$resp" | jq -r '.id // empty' 2>/dev/null || true)
if [ -z "$cmd_id" ]; then
  echo "PROWLARR_SYNC: WARN failed to trigger ApplicationIndexerSync: $resp" >&2
  exit 0
fi

echo "PROWLARR_SYNC: Waiting for command id=${cmd_id} to complete..."
attempts=0
while [ "$attempts" -lt 80 ]; do
  status_json=$(curl -fsS -H "X-Api-Key: $API_KEY" "$PROWLARR_URL/api/v1/command/${cmd_id}" 2>/dev/null || true)
  status=$(printf '%s' "$status_json" | jq -r '.status // empty' 2>/dev/null || true)
  case "$status" in
    completed)
      echo "PROWLARR_SYNC: ApplicationIndexerSync completed."
      exit 0
      ;;
    failed|aborted|cancelled)
      msg=$(printf '%s' "$status_json" | jq -r '.message // .body.message // "no details"' 2>/dev/null || true)
      echo "PROWLARR_SYNC: WARN ApplicationIndexerSync ended with status='${status}': ${msg}" >&2
      exit 0
      ;;
  esac
  attempts=$((attempts + 1))
  sleep 3
done

echo "PROWLARR_SYNC: WARN timed out waiting for ApplicationIndexerSync (id=${cmd_id})." >&2
exit 0
