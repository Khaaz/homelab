#!/bin/sh
set -eu

PROWLARR_URL="http://127.0.0.1:9696"
CATALOG_FILE="/_setup/templates/trackers.json"
API_KEY="${API_KEY_PROWLARR:?err}"

sh /scripts/lib/install_dependencies.sh curl jq

if [ ! -f "$CATALOG_FILE" ]; then
  echo "PROWLARR_TRACKERS: Catalog file not found: $CATALOG_FILE" >&2
  exit 1
fi

echo "PROWLARR_TRACKERS: Waiting for Prowlarr API..."
attempts=0
until curl -fsS -H "X-Api-Key: $API_KEY" "$PROWLARR_URL/api/v1/system/status" >/dev/null 2>&1; do
  attempts=$((attempts + 1))
  if [ "$attempts" -ge 30 ]; then
    echo "PROWLARR_TRACKERS: Timed out waiting for Prowlarr API" >&2
    exit 1
  fi
  sleep 3
done

# Normalize PROWLARR_TRACKERS (supports "a,b,c" or '["a","b","c"]')
normalized_ids=$(printf '%s' "${PROWLARR_TRACKERS:-}" | tr -d '[]"'\'' ')
is_id_enabled() {
  target="$1"
  old_ifs="$IFS"
  IFS=','
  for item in $normalized_ids; do
    if [ "$item" = "$target" ]; then
      IFS="$old_ifs"
      return 0
    fi
  done
  IFS="$old_ifs"
  return 1
}

resolve_value() {
  raw="$1"
  case "$raw" in
    \$\{*\})
      var_name="${raw#\$\{}"
      var_name="${var_name%\}}"
      printenv "$var_name" 2>/dev/null || true
      ;;
    *)
      printf '%s' "$raw"
      ;;
  esac
}

schemas_json=$(curl -fsS -H "X-Api-Key: $API_KEY" "$PROWLARR_URL/api/v1/indexer/schema")
tags_json=$(curl -fsS -H "X-Api-Key: $API_KEY" "$PROWLARR_URL/api/v1/tag")
existing_json=$(curl -fsS -H "X-Api-Key: $API_KEY" "$PROWLARR_URL/api/v1/indexer")

flaresolverr_tag_id=$(printf '%s' "$tags_json" | jq -r '.[] | select(.label == "flaresolverr") | .id' | head -n 1)
if [ -z "$flaresolverr_tag_id" ]; then
  flaresolverr_tag_id=$(curl -fsS -X POST -H "X-Api-Key: $API_KEY" -H "Content-Type: application/json" \
    -d '{"label":"flaresolverr"}' "$PROWLARR_URL/api/v1/tag" | jq -r '.id')
fi

active_defs_file=$(mktemp)
trap 'rm -f "$active_defs_file"' EXIT

tracker_count=$(jq 'length' "$CATALOG_FILE")
idx=0
while [ "$idx" -lt "$tracker_count" ]; do
  entry=$(jq -c ".[$idx]" "$CATALOG_FILE")
  idx=$((idx + 1))

  tid=$(printf '%s' "$entry" | jq -r '.id')
  tname=$(printf '%s' "$entry" | jq -r '.name')
  tdef=$(printf '%s' "$entry" | jq -r '.definitionName')
  tprio=$(printf '%s' "$entry" | jq -r '.priority')
  tprofile=$(printf '%s' "$entry" | jq -r '.appProfileId // (if .privacy == "public" then 2 else 1 end)')
  tfs=$(printf '%s' "$entry" | jq -r '.flaresolverr')

  if ! is_id_enabled "$tid"; then
    echo "PROWLARR_TRACKERS: Tracker '$tid' ($tname) is disabled in PROWLARR_TRACKERS."
    continue
  fi

  missing_secret=false
  for req_var in $(printf '%s' "$entry" | jq -r '.requiredEnvs[]'); do
    req_val=$(printenv "$req_var" 2>/dev/null || true)
    if [ -z "$req_val" ]; then
      echo "PROWLARR_TRACKERS: WARN skipping '$tid' ($tname) — required env var '$req_var' is empty."
      missing_secret=true
      break
    fi
  done
  if [ "$missing_secret" = true ]; then
    continue
  fi

  schema=$(printf '%s' "$schemas_json" | jq -c --arg d "$tdef" 'first(.[] | select(.definitionName == $d))')
  if [ -z "$schema" ] || [ "$schema" = "null" ]; then
    echo "PROWLARR_TRACKERS: WARN schema not found for definition '$tdef'; skipping '$tid'." >&2
    continue
  fi

  # Resolve field values from environment
  resolved_fields="{}"
  for fk in $(printf '%s' "$entry" | jq -r '.fields | keys[]'); do
    fraw=$(printf '%s' "$entry" | jq -r --arg k "$fk" '.fields[$k]')
    fval=$(resolve_value "$fraw")
    resolved_fields=$(printf '%s' "$resolved_fields" | jq -c --arg k "$fk" --arg v "$fval" '. + {($k): $v}')
  done

  if [ "$tfs" = "true" ] && [ -n "$flaresolverr_tag_id" ]; then
    tags_array="[$flaresolverr_tag_id]"
  else
    tags_array="[]"
  fi

  payload=$(printf '%s' "$schema" | jq -c \
    --arg name "$tname" \
    --argjson prio "$tprio" \
    --argjson appProfile "$tprofile" \
    --argjson tags "$tags_array" \
    --argjson f "$resolved_fields" \
    '.name = $name
     | .enable = true
     | .priority = $prio
     | .appProfileId = $appProfile
     | .tags = $tags
     | .fields |= ((. // []) | map(.name as $n | if ($n | type) == "string" and ($f | has($n)) then .value = $f[$n] else . end))')

  existing_id=$(printf '%s' "$existing_json" | jq -r --arg d "$tdef" 'first(.[] | select(.definitionName == $d) | .id) // empty')

  resp_file=$(mktemp)
  if [ -n "$existing_id" ]; then
    put_payload=$(printf '%s' "$payload" | jq -c --argjson id "$existing_id" '.id = $id')
    http_code=$(curl -sS -o "$resp_file" -w "%{http_code}" -X PUT -H "X-Api-Key: $API_KEY" -H "Content-Type: application/json" \
      -d "$put_payload" "$PROWLARR_URL/api/v1/indexer/${existing_id}?forceSave=true" || echo "000")
    if [ "$http_code" -lt 200 ] || [ "$http_code" -ge 300 ]; then
      err_msg=$(jq -r 'if type == "array" then (.[0].errorMessage // .[0].message // "error") elif type == "object" then (.message // .errorMessage // "error") else "error" end' "$resp_file" 2>/dev/null || echo "HTTP $http_code")
      rm -f "$resp_file"
      echo "PROWLARR_TRACKERS: ERROR updating '$tname' (id=$existing_id, def=$tdef, HTTP $http_code): $err_msg" >&2
      exit 1
    fi
    echo "PROWLARR_TRACKERS: Updated '$tname' (id=$existing_id, def=$tdef)"
  else
    http_code=$(curl -sS -o "$resp_file" -w "%{http_code}" -X POST -H "X-Api-Key: $API_KEY" -H "Content-Type: application/json" \
      -d "$payload" "$PROWLARR_URL/api/v1/indexer?forceSave=true" || echo "000")
    if [ "$http_code" -lt 200 ] || [ "$http_code" -ge 300 ]; then
      err_msg=$(jq -r 'if type == "array" then (.[0].errorMessage // .[0].message // "error") elif type == "object" then (.message // .errorMessage // "error") else "error" end' "$resp_file" 2>/dev/null || echo "HTTP $http_code")
      rm -f "$resp_file"
      echo "PROWLARR_TRACKERS: ERROR creating '$tname' (def=$tdef, HTTP $http_code): $err_msg" >&2
      exit 1
    fi
    echo "PROWLARR_TRACKERS: Created '$tname' (def=$tdef)"
  fi
  rm -f "$resp_file"

  printf '%s\n' "$tdef" >> "$active_defs_file"
done

# Delete indexers no longer in active_defs_file
printf '%s' "$existing_json" | jq -c '.[] | {id: .id, name: .name, def: (.definitionName // "")}' | while IFS= read -r row; do
  eid=$(printf '%s' "$row" | jq -r '.id')
  ename=$(printf '%s' "$row" | jq -r '.name')
  edef=$(printf '%s' "$row" | jq -r '.def')
  if [ -z "$edef" ] || ! grep -Fqx "$edef" "$active_defs_file"; then
    del_code=$(curl -sS -o /dev/null -w "%{http_code}" -X DELETE -H "X-Api-Key: $API_KEY" "$PROWLARR_URL/api/v1/indexer/${eid}" || echo "000")
    if [ "$del_code" -lt 200 ] || [ "$del_code" -ge 300 ]; then
      echo "PROWLARR_TRACKERS: ERROR removing inactive/legacy indexer '$ename' (id=$eid, HTTP $del_code)" >&2
      exit 1
    fi
    echo "PROWLARR_TRACKERS: Removed inactive/legacy indexer '$ename' (id=$eid)"
  fi
done

# Note: ApplicationIndexerSync is triggered by the prowlarr-sync service once all *arr apps are ready.
echo "PROWLARR_TRACKERS: Reconciliation complete."
