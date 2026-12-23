# Phase 4D: Home Assistant Setup (`apps/home-automation`)

> **Status**: **Done (Verified Locally)** — Internal-only (`home-assistant.${INTERNAL_DOMAIN}`, `ha.${INTERNAL_DOMAIN}`), accessible via LAN + Tailscale to `admin` + `family`. Verified `hass-oidc-auth` `v1.4.0` (`client_secret_post` + PKCE `S256`), automated `/api/onboarding/*`, SWAG WebSocket proxy, `minica` CA trust bundle, and Tier C SQLite + `.storage` tar backups.

**Goal**: Enable `apps/home-automation` as a clean, automated **Home Assistant** stack (`2026.12.2`) with declarative `configuration.yaml` seeding, SWAG WebSocket reverse proxy support, and optional IoT/Zigbee/MQTT extensions.

---

## 1. Compose & Image Fixes (`apps/home-automation/src/docker-compose/home-assistant.yml`)

1. **Image Selection**:
   - Use **`ghcr.io/home-assistant/home-assistant:2026.12.2`** (official image — recommended over `linuxserver/homeassistant` for clean `network_mode: host` and upstream add-on/component parity) OR `lscr.io/linuxserver/homeassistant:2026.12.2`.
2. **Fix Current WIP Compose Bugs**:
   - Replace literal `/path/to/homeassistant/data:/config` with `${APPS_FOLDER:?err}/home-assistant:/config`.
   - Remove hardcoded `PUID=1000`, `PGID=1000`, `TZ=Etc/UTC` -> use `${TIMEZONE:?err}` (and `${PUID}/${PGID}` if LinuxServer image).
   - Remove duplicate port bindings (`${PORT_UI_HOME_ASSISTANT}:8123` + `8123:8123`).
   - Switch to **`network_mode: host`** (strongly recommended for mDNS / Zeroconf / SSDP / Matter local IoT discovery) OR document bridge + mDNS limitations.
   - Mount `/etc/localtime:/etc/localtime:ro` and `/run/dbus:/run/dbus:ro` (if Bluetooth/D-Bus needed).

---

## 2. Automated Configuration Seeding (`_setup/`)

1. **`apps/home-automation/apps/home-assistant/_setup/templates/configuration.yaml`**:
   - Rendered via `home-assistant-pre-start` (`alpine`) using `/scripts/parse_file.sh` (`to_replace=false` or modular `!include` files so UI edits persist without clobbering!).
   - Seed `http:` block:
     ```yaml
     http:
       use_x_forwarded_for: true
       trusted_proxies:
         - ${RP_IP}
         - 127.0.0.1
     ```
   - Seed `homeassistant:` (`name`, `unit_system: metric`, `time_zone: ${TIMEZONE}`, `external_url` / `internal_url`).
2. **Authelia OIDC Integration (`hass-oidc-auth`)**:
   - Home Assistant core forces its own login, and the old `hass-auth-header` project is **archived/abandoned** — do **NOT** use it.
   - Instead, use **`hass-oidc-auth`** (HACS custom integration — modern OIDC 1.0 + PKCE with official Authelia support and full iOS/Android Companion App compatibility).
   - Pre-install `custom_components/auth_oidc/` automatically during pre-start (or bundle in a custom build / NAS-persisted `custom_components`) and declare in `configuration.yaml`:
     ```yaml
     auth_oidc:
       client_id: home-assistant
       client_secret: ${HA_OIDC_CLIENT_SECRET} # or PKCE public client
       discovery_url: https://auth.${EXTERNAL_DOMAIN}/authelia/.well-known/openid-configuration
       features:
         automatic_user_linking: true
         automatic_person_creation: true
     ```
   - Add the `home-assistant` OIDC client to `apps/reverse-proxy/apps/authelia/_setup/templates/configuration.yml` and `config/global-config.default.toml`.
3. **Onboarding Seeding (100% Config-as-Code)**:
   - Automate initial onboarding via a `post_start` script calling HA's `/api/onboarding/*` REST endpoints whenever starting fresh (matching `automatic_user_linking: true` so the Authelia OIDC user binds automatically with zero manual wizard clicks; skipped automatically when a Safe-HDD `.storage/` backup is restored).

---

## 3. Reverse Proxy, Mobile App & Network Considerations

1. **SWAG Proxy Conf (`apps/reverse-proxy/apps/swag/_setup/templates/nginx/proxy-confs/ha.internal.subdomain.conf` + optional external)**:
   - Include standard WebSocket headers (`Upgrade`, `Connection "Upgrade"`).
   - **Mobile Companion App & Native OIDC Routing**: With **`hass-oidc-auth`**, SWAG should **bypass Authelia ForwardAuth** on HA (`/api/`, `/auth/`, `/auth/oidc/*`, `/manifest.json`, `/service_worker.js` — i.e., rely on native `hass-oidc-auth` -> Authelia OIDC rather than double-gating with ForwardAuth) so WebSockets and the iOS/Android Companion App authenticate seamlessly via Authelia OIDC. Optionally configure HA's built-in `trusted_networks` only if passwordless LAN-only kiosks are ever desired.
2. **Firewall & VLANs (`apps/home-automation/infra/`, `firewall-gw`, Proxmox `interfaces.j2`)**:
   - **Strict least-privilege HA -> LAN egress**: Allow only explicitly specified destination IPs and exact required ports/protocols per IoT device (e.g., Hue, AWTRIX, Xiaomi local API ports) across `firewall-gw` and Proxmox `interfaces.j2` (preserving `10.10.32.13` source identification without blanket `192.168.1.0/24` access). Explicitly block unnecessary ports (such as SSH `22/tcp`).
   - **Zero direct LAN -> HA ingress**: Home LAN devices MUST NOT initiate direct connections to `home-automation` (only stateful `established,related` replies to HA-initiated flows; user/mobile app access goes exclusively through SWAG + `hass-oidc-auth`).
   - Verify whether local device discovery (Hue, Xiaomi, AWTRIX, Matter/mDNS) needs targeted multicast/discovery handling or static IP configuration instead of opening broad LAN visibility.

---

## 4. Devices & Optional IoT Extensions (Confirmed)

- **Confirmed Initial Devices (Zero USB Dongle Required)**:
  - **Philips Hue**: Built-in Hue integration over local LAN (auto-discovered via `network_mode: host`).
  - **Xiaomi Home (Pet Feeder)**: Official Xiaomi Home integration (or HACS `Xiaomi Miot Auto`) configured via LAN/account.
  - **Ulanzi TC001 Desktop Clock**: Flash **AWTRIX 3** firmware once -> Home Assistant sends messages/icons over LAN via HTTP API (or Mosquitto MQTT if added later).
  - **Future Expansion (Deferred)**: Wall-mounted management kiosk dashboard + **ESPHome** nodes when ready.
- **USB Dongle Passthrough (Future/Optional)**: If a Zigbee/Thread/Z-Wave USB coordinator is added later, wire a Proxmox USB resource mapping in `iac/ansible/playbooks/proxmox/4.prepare-resource-mapping.playbook.yml` + Terraform `usb` block + `devices:` mount in `home-assistant.yml`.
- **Companion Services (Future/Optional)**: **Eclipse Mosquitto**, **Zigbee2MQTT**, **Python Matter Server**, and **ESPHome** can be added to `apps/home-automation/src/docker-compose/` when needed.
- **Dashboard & DNS**: Uncomment `home-automation` in `unbound.conf`, `homer/config.yml`, and `management/compose.sh`.

---

## 5. Safe-HDD Persistence & Full-Reset Alignment (Tier C)

Home Assistant stores user dashboards, device pairings, automations created via UI, and entity registries in `/config/.storage/` and `home-assistant_v2.db`:
1. Add zone-isolated NAS `/backups/intern` mount (`10.10.32.30:/backups/intern` -> `/mnt/backups`) in `apps/home-automation/infra/proxmox.yml` and create `/mnt/backups/home-automation` in `apps/home-automation/infra/init.sh`.
2. Keep live HA `/config` and `home-assistant_v2.db` on local VM NVMe for speed and safe SQLite locking.
3. Enable opt-in **Daily** backups (`BACKUP_ENABLED=true` via shared `src/app-bootstrap/backup_restore.sh`) archiving `/config/.storage/`, YAML configs (`automations.yaml`, `scripts.yaml`, `scenes.yaml`), and `sqlite3 home-assistant_v2.db ".backup ..."` to `/mnt/backups/home-automation/latest.tar.gz` on the Safe NAS HDD.
4. On first boot after a server wipe, `backup_restore.sh` automatically restores `/mnt/backups/home-automation/latest.tar.gz` if present; otherwise HA seeds fresh from `_setup/templates/` + `hass-oidc-auth` + `/api/onboarding/*`.
