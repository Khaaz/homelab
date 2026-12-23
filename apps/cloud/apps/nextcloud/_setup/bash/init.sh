#!/bin/sh
set -eu

INTERNAL_DOMAIN="${INTERNAL_DOMAIN:?err}"
NEXTCLOUD_OIDC_CLIENT_SECRET="${NEXTCLOUD_OIDC_CLIENT_SECRET:?err}"
EURO_OFFICE_JWT_SECRET="${EURO_OFFICE_JWT_SECRET:?err}"

occ() {
	runuser -u www-data -- php /var/www/html/occ "$@"
}

echo "NEXTCLOUD_INIT: Trusting internal CA certificate for ${INTERNAL_DOMAIN}..."
if [ -f "/scripts/trust_certificate.sh" ]; then
	sh /scripts/trust_certificate.sh "$INTERNAL_DOMAIN" || echo "WARN: Could not fetch CA cert from https://${INTERNAL_DOMAIN}/ca."
fi

echo "NEXTCLOUD_INIT: Waiting for Nextcloud installation to finish..."
READY="false"
i=0
while [ "$i" -lt 90 ]; do
	if occ status --output=json 2>/dev/null | grep -q '"installed":true'; then
		READY="true"
		break
	fi
	i=$((i + 1))
	sleep 2
done

if [ "$READY" != "true" ]; then
	echo "ERROR: Nextcloud did not report installed=true within 180s." >&2
	exit 1
fi

# Import internal CA into Nextcloud certificate store for outbound OIDC / WOPI calls
CA_FILE="/usr/local/share/ca-certificates/${INTERNAL_DOMAIN}.crt"
if [ -f "$CA_FILE" ]; then
	occ security:certificates:import "$CA_FILE" || echo "WARN: Certificate import returned non-zero (may already be imported)."
fi

echo "NEXTCLOUD_INIT: Applying core system configuration..."
occ config:system:set default_phone_region --value="FR"
occ config:system:set maintenance_window_start --value="2" --type="integer"
occ config:system:set overwrite.cli.url --value="https://cloud.${INTERNAL_DOMAIN}"
occ config:system:set overwriteprotocol --value="https"
occ config:system:set allow_local_remote_servers --value="true" --type="boolean"

# Ensure trusted_domains and trusted_proxies include internal domains and SWAG/Docker networks
occ config:system:set trusted_domains 0 --value="localhost"
occ config:system:set trusted_domains 1 --value="127.0.0.1"
occ config:system:set trusted_domains 2 --value="cloud.${INTERNAL_DOMAIN}"
occ config:system:set trusted_domains 3 --value="nextcloud.${INTERNAL_DOMAIN}"
occ config:system:set trusted_domains 4 --value="nextcloud"

occ config:system:set trusted_proxies 0 --value="10.10.32.10"
occ config:system:set trusted_proxies 1 --value="172.16.0.0/12"
occ config:system:set trusted_proxies 2 --value="192.168.0.0/16"
occ config:system:set trusted_proxies 3 --value="127.0.0.1"

echo "NEXTCLOUD_INIT: Installing & enabling required apps..."
for app in user_oidc eurooffice calendar contacts tasks notes; do
	if occ app:list --output=json 2>/dev/null | grep -q "\"${app}\":"; then
		occ app:enable "$app" >/dev/null 2>&1 || true
	else
		occ app:install "$app" || echo "WARN: Failed to install app '${app}'."
	fi
done

echo "NEXTCLOUD_INIT: Disabling legacy/noisy apps..."
for app in richdocuments firstrunwizard weather_status survey_client; do
	occ app:disable "$app" >/dev/null 2>&1 || true
done

echo "NEXTCLOUD_INIT: Configuring Authelia OIDC (user_oidc)..."
occ config:app:set user_oidc allow_multiple_user_backends --value="0"
occ config:system:set user_oidc default_token_endpoint_auth_method --value="client_secret_post"

occ user_oidc:provider Authelia \
	--clientid="nextcloud" \
	--clientsecret="$NEXTCLOUD_OIDC_CLIENT_SECRET" \
	--discoveryuri="https://auth.${INTERNAL_DOMAIN}/.well-known/openid-configuration" \
	--scope="openid profile email groups" \
	--mapping-uid="preferred_username" \
	--mapping-display-name="name" \
	--mapping-email="email" \
	--mapping-groups="groups" \
	--group-provisioning=1 \
	--check-bearer=0 \
	--send-id-token-hint=1

echo "NEXTCLOUD_INIT: Configuring Euro-Office (eurooffice)..."
occ config:app:set eurooffice DocumentServerUrl --value="https://office.${INTERNAL_DOMAIN}/"
occ config:app:set eurooffice DocumentServerInternalUrl --value="http://euro-office/"
occ config:app:set eurooffice StorageUrl --value="http://nextcloud/"
occ config:app:set eurooffice jwt_secret --value="$EURO_OFFICE_JWT_SECRET"
occ config:app:set eurooffice jwt_header --value="AuthorizationJwt"

echo "NEXTCLOUD_INIT: Waiting for Euro-Office healthcheck..."
EO_READY="false"
j=0
while [ "$j" -lt 45 ]; do
	if curl -fsS "http://euro-office/healthcheck" 2>/dev/null | grep -qx "true"; then
		EO_READY="true"
		break
	fi
	j=$((j + 1))
	sleep 2
done

if [ "$EO_READY" = "true" ]; then
	occ eurooffice:documentserver --check || echo "WARN: Euro-Office documentserver check returned non-zero."
else
	echo "WARN: Euro-Office not healthy after 90s; skipping documentserver check."
fi

echo "NEXTCLOUD_INIT: Running DB index and maintenance repair..."
occ db:add-missing-indices || true
occ maintenance:repair --include-expensive || true

echo "NEXTCLOUD_INIT: Done."
