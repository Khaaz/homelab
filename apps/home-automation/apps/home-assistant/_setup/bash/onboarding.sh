#!/bin/sh
set -eu

INTERNAL_DOMAIN="${INTERNAL_DOMAIN:?err}"
ADMIN_PASSWORD="${ADMIN_PASSWORD:?err}"
TIMEZONE="${TIMEZONE:-Europe/Paris}"
HA_LATITUDE="${HA_LATITUDE:-48.8566}"
HA_LONGITUDE="${HA_LONGITUDE:-2.3522}"
HA_ELEVATION="${HA_ELEVATION:-35}"
HA_CURRENCY="${HA_CURRENCY:-EUR}"
HA_COUNTRY="${HA_COUNTRY:-FR}"
BASE_URL="http://127.0.0.1:8123"

echo "HA_ONBOARD: Waiting for Home Assistant at ${BASE_URL}..."
i=0
while [ "$i" -lt 60 ]; do
	if curl -fsS "${BASE_URL}/manifest.json" >/dev/null 2>&1; then
		break
	fi
	i=$((i + 1))
	sleep 2
done

if ! curl -fsS "${BASE_URL}/manifest.json" >/dev/null 2>&1; then
	echo "ERROR: Home Assistant did not respond within 120s." >&2
	exit 1
fi

ONBOARDING=$(curl -sS -w "\n%{http_code}" "${BASE_URL}/api/onboarding" || true)
HTTP_CODE=$(echo "$ONBOARDING" | tail -n 1)
BODY=$(echo "$ONBOARDING" | sed '$d')

if [ "$HTTP_CODE" = "404" ]; then
	echo "HA_ONBOARD: Onboarding already completed (404)."
	exit 0
fi

# Check if all steps are already done
PENDING=$(echo "$BODY" | python3 -c "
import sys, json
try:
    data = json.load(sys.stdin)
    print(','.join(s['step'] for s in data if not s.get('done', False)))
except Exception:
    print('')
")

if [ -z "$PENDING" ]; then
	echo "HA_ONBOARD: All onboarding steps already completed."
	exit 0
fi

echo "HA_ONBOARD: Pending steps: ${PENDING}"

AUTH_CODE=""
if echo ",${PENDING}," | grep -q ",user,"; then
	echo "HA_ONBOARD: Creating owner user 'admin'..."
	USER_PAYLOAD=$(BASE_URL="$BASE_URL" ADMIN_PASSWORD="$ADMIN_PASSWORD" python3 -c "
import os, json
print(json.dumps({
    'client_id': os.environ['BASE_URL'] + '/',
    'name': 'admin',
    'username': 'admin',
    'password': os.environ['ADMIN_PASSWORD'],
    'language': 'en'
}))
")
	AUTH_CODE=$(curl -fsS -X POST -H "Content-Type: application/json" -d "$USER_PAYLOAD" "${BASE_URL}/api/onboarding/users" | python3 -c "import sys,json; print(json.load(sys.stdin).get('auth_code',''))")
fi

# Exchange auth_code for an access token if available so core_config/analytics/integration are authorized
TOKEN=""
if [ -n "$AUTH_CODE" ]; then
	TOKEN=$(curl -fsS -X POST "${BASE_URL}/auth/token" \
		-d "grant_type=authorization_code" \
		-d "code=${AUTH_CODE}" \
		-d "client_id=${BASE_URL}/" | python3 -c "import sys,json; print(json.load(sys.stdin).get('access_token',''))")
fi

AUTH_HEADER=""
if [ -n "$TOKEN" ]; then
	AUTH_HEADER="Authorization: Bearer ${TOKEN}"
fi

call_step() {
	step_path="$1"
	payload="$2"
	if [ -n "$AUTH_HEADER" ]; then
		curl -fsS -X POST -H "Content-Type: application/json" -H "$AUTH_HEADER" -d "$payload" "${BASE_URL}${step_path}" >/dev/null
	else
		curl -fsS -X POST -H "Content-Type: application/json" -d "$payload" "${BASE_URL}${step_path}" >/dev/null
	fi
}

if echo ",${PENDING}," | grep -q ",core_config,"; then
	echo "HA_ONBOARD: Submitting core_config..."
	CORE_PAYLOAD=$(TIMEZONE="$TIMEZONE" HA_LATITUDE="$HA_LATITUDE" HA_LONGITUDE="$HA_LONGITUDE" HA_ELEVATION="$HA_ELEVATION" HA_CURRENCY="$HA_CURRENCY" HA_COUNTRY="$HA_COUNTRY" python3 -c "
import os, json
print(json.dumps({
    'location_name': 'Home',
    'latitude': float(os.environ['HA_LATITUDE']),
    'longitude': float(os.environ['HA_LONGITUDE']),
    'elevation': int(os.environ['HA_ELEVATION']),
    'unit_system': 'metric',
    'time_zone': os.environ['TIMEZONE'],
    'currency': os.environ['HA_CURRENCY'],
    'country': os.environ['HA_COUNTRY']
}))
")
	call_step "/api/onboarding/core_config" "$CORE_PAYLOAD" || echo "WARN: core_config step returned non-zero."
fi

if echo ",${PENDING}," | grep -q ",analytics,"; then
	echo "HA_ONBOARD: Submitting analytics opt-out..."
	call_step "/api/onboarding/analytics" '{}' || echo "WARN: analytics step returned non-zero."
fi

if echo ",${PENDING}," | grep -q ",integration,"; then
	echo "HA_ONBOARD: Completing integration step..."
	INT_PAYLOAD=$(BASE_URL="$BASE_URL" python3 -c "import os,json; print(json.dumps({'client_id': os.environ['BASE_URL'] + '/', 'redirect_uri': os.environ['BASE_URL'] + '/?auth_callback=1'}))")
	call_step "/api/onboarding/integration" "$INT_PAYLOAD" || echo "WARN: integration step returned non-zero."
fi

echo "HA_ONBOARD: Done."
