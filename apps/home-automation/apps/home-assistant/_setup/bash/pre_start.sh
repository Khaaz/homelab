#!/bin/sh
set -eu

INTERNAL_DOMAIN="${INTERNAL_DOMAIN:?err}"
HASS_OIDC_VERSION="1.4.0"
HASS_OIDC_URL="https://github.com/christiaangoossens/hass-oidc-auth/releases/download/v${HASS_OIDC_VERSION}/hass-oidc-auth.zip"

sh /scripts/lib/install_dependencies.sh curl unzip ca-certificates

# 1. Ensure backup directories exist
sh /init/create_dirs.sh /mnt/backups

# 2. Restore Tier C backups on first boot (no-op if files already exist or no backup present)
sh /scripts/backup_restore.sh --mode restore --type sqlite --app home-assistant --source /config/home-assistant_v2.db
sh /scripts/backup_restore.sh --mode restore --type tar --app home-assistant-storage --source /config/.storage

# 3. Install hass-oidc-auth custom component (idempotent by manifest version)
OIDC_DIR="/config/custom_components/auth_oidc"
INSTALLED_VERSION=""
if [ -f "$OIDC_DIR/manifest.json" ]; then
	INSTALLED_VERSION=$(sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$OIDC_DIR/manifest.json" | head -n 1 || true)
fi

if [ "$INSTALLED_VERSION" != "$HASS_OIDC_VERSION" ]; then
	echo "HA_PRE_START: Installing hass-oidc-auth v${HASS_OIDC_VERSION}..."
	TMP_DIR=$(mktemp -d)
	curl -fsSL "$HASS_OIDC_URL" -o "$TMP_DIR/hass-oidc-auth.zip"
	unzip -qo "$TMP_DIR/hass-oidc-auth.zip" -d "$TMP_DIR/extracted"
	mkdir -p /config/custom_components
	rm -rf "$OIDC_DIR"
	if [ -d "$TMP_DIR/extracted/custom_components/auth_oidc" ]; then
		cp -r "$TMP_DIR/extracted/custom_components/auth_oidc" "$OIDC_DIR"
	elif [ -d "$TMP_DIR/extracted/auth_oidc" ]; then
		cp -r "$TMP_DIR/extracted/auth_oidc" "$OIDC_DIR"
	else
		cp -r "$TMP_DIR/extracted" "$OIDC_DIR"
	fi
	rm -rf "$TMP_DIR"
	echo "HA_PRE_START: Installed hass-oidc-auth v${HASS_OIDC_VERSION}."
else
	echo "HA_PRE_START: hass-oidc-auth v${HASS_OIDC_VERSION} already installed."
fi

# 4. Build combined CA bundle (system public CAs + internal minica root CA)
mkdir -p /config/ca
cp /etc/ssl/certs/ca-certificates.crt /config/ca/ca-bundle.crt
if curl -k -fsSL --retry 3 --retry-delay 2 "https://${INTERNAL_DOMAIN}/ca" -o /config/ca/internal-ca.crt.tmp 2>/dev/null && [ -s /config/ca/internal-ca.crt.tmp ]; then
	mv -f /config/ca/internal-ca.crt.tmp /config/ca/internal-ca.crt
	echo "HA_PRE_START: Fetched internal CA from https://${INTERNAL_DOMAIN}/ca."
else
	rm -f /config/ca/internal-ca.crt.tmp
	echo "WARN: Could not refresh internal CA from https://${INTERNAL_DOMAIN}/ca."
fi
if [ -s /config/ca/internal-ca.crt ]; then
	printf '\n' >> /config/ca/ca-bundle.crt
	cat /config/ca/internal-ca.crt >> /config/ca/ca-bundle.crt
	echo "HA_PRE_START: Appended internal CA to /config/ca/ca-bundle.crt."
fi

# 5. Seed .storage/http directly so HA 2026.12+ promotes reverse-proxy settings immediately (avoids pending/not_promoted)
mkdir -p /config/.storage
cat > /config/.storage/http <<'EOF'
{
  "version": 3,
  "minor_version": 2,
  "key": "http",
  "data": {
    "stable": {
      "server_port": 8123,
      "use_x_forwarded_for": true,
      "trusted_proxies": [
        "10.10.32.10/32",
        "172.16.0.0/12",
        "192.168.0.0/16",
        "127.0.0.1/32"
      ],
      "cors_allowed_origins": [
        "https://cast.home-assistant.io"
      ],
      "login_attempts_threshold": -1,
      "ip_ban_enabled": true,
      "ssl_profile": "intermediate_v6",
      "use_x_frame_options": true,
      "ssl_peer_certificate_remote": false,
      "created_at": "2026-01-01T00:00:00+00:00",
      "error": null,
      "error_message": null
    },
    "pending": null,
    "yaml_migration_done": true
  }
}
EOF
chmod 600 /config/.storage/http

# 6. Render configuration.yaml and secrets.yaml declaratively
sh /scripts/parse_file.sh /_setup/templates/configuration.yaml /config/configuration.yaml
sh /scripts/parse_file.sh /_setup/templates/secrets.yaml /config/secrets.yaml

for f in automations.yaml scripts.yaml scenes.yaml; do
	[ -f "/config/$f" ] || echo "[]" > "/config/$f"
done

echo "HA_PRE_START: Done."
