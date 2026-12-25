#!/bin/sh
set -eu

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
WEBSITE_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

echo "==> Checking docs data is up to date (ignoring timestamp)"
"$SCRIPT_DIR/build.sh" --check

echo "==> Python syntax & lint checks (docs/website/server/)"
python3 -m py_compile "$WEBSITE_DIR"/server/*.py "$WEBSITE_DIR"/server/parsers/*.py
if command -v ruff >/dev/null 2>&1; then
  ruff check --config "$WEBSITE_DIR/server/ruff.toml" "$WEBSITE_DIR/server"
else
  echo "  (ruff not installed locally — skipped)"
fi

echo "==> JavaScript syntax & lint checks (docs/website/src/js/)"
for f in "$WEBSITE_DIR"/build/data.js "$WEBSITE_DIR"/src/js/*.js "$WEBSITE_DIR"/src/js/pages/*.js; do
  node --check "$f"
done
if command -v eslint >/dev/null 2>&1; then
  eslint --no-config-lookup -c "$WEBSITE_DIR/src/eslint.config.mjs" "$WEBSITE_DIR/src/js"
else
  echo "  (eslint not installed locally — skipped)"
fi

echo "All website checks passed."
