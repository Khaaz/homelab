#!/bin/sh
set -eu

INTERNAL_DOMAIN="${INTERNAL_DOMAIN:?err}"
ADMIN_PASSWORD="${ADMIN_PASSWORD:?err}"
BASE_URL="http://127.0.0.1:2283"

echo "IMMICH_INIT: Waiting for Immich server at ${BASE_URL}..."
i=0
while [ "$i" -lt 60 ]; do
	if curl -fsS "${BASE_URL}/api/server/ping" >/dev/null 2>&1; then
		break
	fi
	i=$((i + 1))
	sleep 2
done

if ! curl -fsS "${BASE_URL}/api/server/ping" >/dev/null 2>&1; then
	echo "ERROR: Immich server did not respond to /api/server/ping within 120s." >&2
	exit 1
fi

STATUS_JSON=$(curl -fsS "${BASE_URL}/api/server/config" 2>/dev/null || echo "{}")
if echo "$STATUS_JSON" | grep -q '"isInitialized":false'; then
	echo "IMMICH_INIT: Creating initial admin account (admin@${INTERNAL_DOMAIN})..."
	PAYLOAD=$(INTERNAL_DOMAIN="$INTERNAL_DOMAIN" ADMIN_PASSWORD="$ADMIN_PASSWORD" node -e '
		console.log(JSON.stringify({
			email: `admin@${process.env.INTERNAL_DOMAIN}`,
			password: process.env.ADMIN_PASSWORD,
			name: "admin"
		}));
	')
	if curl -fsS -X POST -H "Content-Type: application/json" -d "$PAYLOAD" "${BASE_URL}/api/auth/admin-sign-up" >/dev/null; then
		echo "IMMICH_INIT: Initial admin account created."
	else
		echo "WARN: admin-sign-up returned non-zero (may already be initialized)."
	fi
else
	echo "IMMICH_INIT: Immich is already initialized; skipping admin-sign-up."
fi

echo "IMMICH_INIT: Done."
