#!/bin/sh
set -eu

TEMPLATE_CONF="${1:-/_setup/templates/conf.yml}"
RULES_FILE="${2:-/_setup/templates/user_rules.txt}"
OUTPUT_CONF="${3:-/opt/adguardhome/conf/AdGuardHome.yaml}"

/scripts/parse_file.sh "$TEMPLATE_CONF" "$OUTPUT_CONF"

if [ ! -f "$RULES_FILE" ]; then
  exit 0
fi

tmp_yaml=$(mktemp)
trap 'rm -f "$tmp_yaml"' EXIT

while IFS= read -r line || [ -n "$line" ]; do
  # Strip trailing CR if present
  line=$(printf '%s' "$line" | tr -d '\r')
  case "$line" in
    "") continue ;;
    "#"*) continue ;;
  esac
  # Escape single quotes for YAML single-quoted list item
  escaped=$(printf '%s' "$line" | sed "s/'/''/g")
  printf "  - '%s'\n" "$escaped" >> "$tmp_yaml"
done < "$RULES_FILE"

if [ -s "$tmp_yaml" ]; then
  awk -v rules_file="$tmp_yaml" '
    /^user_rules: \[\]$/ {
      print "user_rules:"
      while ((getline r < rules_file) > 0) print r
      close(rules_file)
      next
    }
    { print }
  ' "$OUTPUT_CONF" > "${OUTPUT_CONF}.tmp" && mv "${OUTPUT_CONF}.tmp" "$OUTPUT_CONF"
fi
