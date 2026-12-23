# Phase 4E: Unified Cloud & Photos Setup (`apps/cloud` — `INTERN` VLAN `32`)

> **Status**: **Done (Verified Locally)** — Internal-only (`cloud.${INTERNAL_DOMAIN}` / `nextcloud.${INTERNAL_DOMAIN}`, `office.${INTERNAL_DOMAIN}`, `photos.${INTERNAL_DOMAIN}` / `immich.${INTERNAL_DOMAIN}`), accessible via LAN + Tailscale to `admin` + `family`. Verified Nextcloud `35.0.4.3` (`nextcloud_html` named volume) + **Euro-Office `v9.3.10`** (`eurooffice` `11.0.7` connector, `JWT_SECRET`, internal `StorageUrl=http://nextcloud/`) + Immich `v3.4.2` (`passwordLogin: false`, `oauthAutoLaunch: true`, `isOnboarded: true`), Authelia OIDC (`client_secret_post`), `minica` CA trust, and Tier C MariaDB/PostgreSQL backups.

**Goal**: Enable a unified **`apps/cloud`** VM hosting **Nextcloud 35 + Collabora Online (Docs/Sheets/Slides)** (`cloud.<domain>`) and **Immich v3.4.2 + VectorChord** (`photos.<domain>`), with zero-touch `occ`/config seeding, **native Authelia OIDC SSO** (password login disabled), **Safe NAS HDD file/photo storage** (`/data/cloud/{nextcloud,immich}`), and **opt-in daily DB backup + first-boot auto-restore** via `/data/backups/intern/cloud`.

---

## 1. Safe-HDD Persistence & Full-Reset Architecture (Tier B + Tier C)

1. **Proxmox VM, `INTERN` Isolation & Scoped NAS Mounts (`apps/cloud/infra/proxmox.yml`)**:
   - **Keep `apps/cloud` on `INTERN` (VLAN `32`)**: Isolates your private files and photos from `EXTERN` VMs (`sandbox`, `sharing`, `personal`, `media-server`) via `firewall-srv`. Because `reverse-proxy` (SWAG) has an interface on VLAN `32`, SWAG can still securely expose `cloud.<EXTERNAL_DOMAIN>` & `photos.<EXTERNAL_DOMAIN>` externally via **native Authelia OIDC** whenever desired.
   - Bump specs from placeholder (`1` core / `2` GB RAM / `10` GB disk) to **`4` cores, `6144`–`8192` MB RAM, `30` GB local NVMe disk** to comfortably host Nextcloud, Collabora Online, MariaDB, Redis/Valkey, Immich Server, and Postgres/VectorChord together.
   - Mount scoped NAS exports in `proxmox.yml`:
     ```yaml
     nas:
       - ip: "10.10.32.30"
         nfs_export: "/cloud"
         mount_path: "/mnt/data"
       - ip: "10.10.32.30"
         nfs_export: "/backups/intern"
         mount_path: "/mnt/backups"
     ```
   - Update `apps/cloud/infra/init.sh` to create `/mnt/backups/cloud/{nextcloud,immich}` alongside `/mnt/data/{nextcloud/data,immich/library}` with `nobody:nogroup` / `2777` (relying on the `/backups/intern` export from `apps/nas/infra/init.sh`).
   - Create `apps/cloud/config/proxmox.env` (`DATA_FOLDER=/mnt/data`, `BACKUPS_FOLDER=/mnt/backups`).
2. **User Files & Photos on Safe HDD (Tier B)**:
   - Mount `${DATA_FOLDER:?err}/nextcloud/data:/var/www/html/data` onto NAS `/data/cloud/nextcloud/data`.
   - Mount `${DATA_FOLDER:?err}/immich:/data` onto NAS `/data/cloud/immich` (all original photos/videos survive server wipes cleanly).
   - Because `apps/nas/infra/init.sh` exports `/data/cloud` with NFSv4 `all_squash,anonuid=65534,anongid=65533`, Nextcloud's strict data-directory ownership check will fail unless configured: set `'check_data_directory_permissions' => false` via `occ` during bootstrap (or switch `/cloud` export to UID-mapped `33:33` if strict ownership is preferred).
3. **Local NVMe DBs + Opt-In Daily NAS Backup/Restore (Tier C)**:
   - Keep live MariaDB (`mariadb:11.8.10` LTS) and Immich Postgres (`ghcr.io/immich-app/postgres:16-vectorchord0.4.3`) on fast local VM NVMe (`${APPS_FOLDER}/mariadb` and `${APPS_FOLDER}/immich-postgres`) to avoid corruption/locking over NFS.
   - **Scheduled Daily Backup (`BACKUP_ENABLED=true`, opt-in)**: Use the shared `src/app-bootstrap/backup_restore.sh` helper to run daily `mariadb-dump` (Nextcloud) and `pg_dump` (Immich albums, face recognition, favorites, shared links) into `/mnt/backups/cloud/{nextcloud,immich}/latest.sql.gz` on the Safe NAS HDD.
   - **First-Boot Auto-Restore (`_setup/bash/restore_or_seed.sh`)**:
     - On clean reinstall, check `/mnt/backups/cloud/{nextcloud,immich}/latest.sql.gz` when databases are freshly initialized.
     - If backup exists: restore SQL dumps automatically, run `occ upgrade` (Nextcloud), and start cleanly without losing albums/shares/calendars.
     - If no backup exists (brand-new install): initialize fresh, seed settings/OIDC via `occ` / Immich config, and run `occ files:scan --all` / Immich library scan on `/mnt/data`.

---

## 2. Compose & Container Fixes (`apps/cloud/src/docker-compose/nextcloud.yml`)

1. **Image Pins**:
   - `nextcloud:35.0.4` (Hub 26 Summer)
   - `mariadb:11.8.10` (LTS; minimum supported by Nextcloud 35 is `10.11`)
   - `redis:8.4.10-alpine` (or `valkey/valkey:8-alpine`)
2. **Add `nextcloud-cron` Service**:
   - Add a `nextcloud-cron` container using `nextcloud:35.0.4` with `entrypoint: /cron.sh` sharing the `html`/`config`/`data` volumes so Nextcloud background jobs run via system cron rather than unreliable web-request triggers.
3. **Fix `nextcloud_post_processing` Bugs**:
   - Fix line 45 trailing whitespace after line continuation `\`.
   - Replace the fragile `sleep 30` with an idempotent readiness loop polling `php /var/www/html/occ status --output=json` (`installed: true` and `maintenance: false`) inside `apps/cloud/apps/nextcloud/_setup/bash/init.sh`.

---

## 3. Automated `occ` Configuration & Authelia OIDC (`user_oidc`)

In `apps/cloud/apps/nextcloud/_setup/bash/init.sh` (executed by `nextcloud_post_processing` or `post_start`):
1. **Trust Internal CA**: Run `/scripts/trust_certificate.sh "${INTERNAL_DOMAIN}"` inside `nextcloud`, `nextcloud-cron`, and `nextcloud_post_processing` so Nextcloud trusts `https://auth.${INTERNAL_DOMAIN}` (`minica` root CA).
2. **Core System Configuration (`occ config:system:set`)**:
   - `skeletondirectory --value=""`
   - `trusted_domains 0 --value="cloud.${INTERNAL_DOMAIN}"` (and `cloud.${EXTERNAL_DOMAIN}` if externally exposed)
   - `trusted_proxies 0 --value="${RP_IP}"`
   - `overwriteprotocol --value="https"`
   - `overwrite.cli.url --value="https://cloud.${INTERNAL_DOMAIN}"`
   - `check_data_directory_permissions --value="false" --type=boolean`
   - `default_phone_region --value="FR"`, `maintenance_window_start --value="1" --type=integer`
   - Configure Redis memcache/file-locking (`memcache.distributed`, `memcache.locking`) if not already auto-set by `REDIS_HOST`.
3. **Authelia OIDC Integration (`user_oidc`)**:
   - Install & enable app: `php /var/www/html/occ app:install user_oidc || php /var/www/html/occ app:enable user_oidc`
   - Set token auth method: `php /var/www/html/occ config:app:set user_oidc default_token_endpoint_auth_method --value="client_secret_post"`
   - Register provider:
     ```sh
     php /var/www/html/occ user_oidc:provider Authelia \
       --clientid="nextcloud" \
       --clientsecret="${NEXTCLOUD_OIDC_CLIENT_SECRET}" \
       --discoveryuri="https://auth.${INTERNAL_DOMAIN}/.well-known/openid-configuration" \
       --scope="openid email profile groups" \
       --group-provisioning=1
     ```
   - Add `NEXTCLOUD_OIDC_CLIENT_SECRET="generate_token(64)"` to `config/global-config.default.toml` (`[cloud]`) and add the `nextcloud` OIDC client (with Authelia `4.39.28` `claims_policies`) in `apps/reverse-proxy/apps/authelia/_setup/templates/configuration.yml`.

---

## 4. SWAG Reverse Proxy, DNS & Dashboard

1. **Fix `apps/reverse-proxy/apps/swag/_setup/templates/nginx/proxy-confs/nextcloud.internal.subdomain.conf`** (and add `nextcloud.external.subdomain.conf` + `photos.{internal,external}.subdomain.conf`):
   - **Bug fix**: Currently sets `$upstream_proto https;` while `nextcloud.yml` exposes plain HTTP on `:80` — change `$upstream_proto http;`.
   - Ensure `client_max_body_size 0;` (large file uploads), `proxy_buffering off;`, and standard Nextcloud `/.well-known/carddav` / `/.well-known/caldav` redirects.
   - **Sync Client Auth**: Do **NOT** gate `/remote.php/`, `/ocs/`, or `/index.php/apps/user_oidc/` behind Authelia ForwardAuth — Nextcloud Desktop/Mobile/DAV clients use Nextcloud OAuth/App Passwords directly.
2. **Enable Stack**:
   - Set `enabled=true` under `[cloud]` in `config/global-config.default.toml`.
   - Uncomment `cloud` and add `photos` in `apps/dns/apps/unbound/_setup/templates/unbound.conf`, `apps/reverse-proxy/apps/homer/_setup/templates/config.yml`, and `apps/management/compose.sh`.

---

## 5. Collabora Online (`collabora.yml` — Docs / Sheets / Slides)

- **Compose (`apps/cloud/src/docker-compose/collabora.yml`)**:
  - Image: `collabora/code:latest-pinned` (pinned Dec 2026 release) sharing the `cloud` bridge network.
  - Env vars: `aliasgroup1=https://cloud.${EXTERNAL_DOMAIN}:443,https://cloud.${INTERNAL_DOMAIN}:443`, `extra_params=--o:ssl.enable=false --o:ssl.termination=true` (TLS terminated at SWAG).
- **Zero-UI Wiring via `occ` (`init.sh`)**:
  - `php /var/www/html/occ app:install richdocuments || php /var/www/html/occ app:enable richdocuments`
  - `php /var/www/html/occ config:app:set richdocuments wopi_url --value="https://cloud.${EXTERNAL_DOMAIN}"` (internal/proxy endpoint) and allowlist `CLD_IP`.
  - Add `/browser/` and `/cool/` (with WebSocket headers) location blocks to SWAG `nextcloud.*.subdomain.conf` -> `http://${CLD_IP}:9980`. Zero extra login required (uses Nextcloud WOPI tokens).

---

## 6. Immich Photos (`apps/cloud/src/docker-compose/immich.yml` — `photos.<domain>`)

- **Compose & Lightweight Scope (No ML for Now)**:
  - Images: `ghcr.io/immich-app/immich-server:v3.4.2`, `ghcr.io/immich-app/postgres:16-vectorchord0.4.3`, `valkey/valkey:8-alpine`.
  - **Omit `immich-machine-learning` (and `model-cache`) for now** to keep `apps/cloud` simple and low-footprint (smart search / facial recognition ML can be added later if desired).
  - Mount `${DATA_FOLDER:?err}/immich:/data`.
- **100% Config-as-Code & Authelia OIDC**:
  - Mount rendered `immich-config.json` (`IMMICH_CONFIG_FILE=/config/immich-config.json`) configuring native Authelia OIDC (`oauth.enabled: true`, `issuerUrl: https://auth.${EXTERNAL_DOMAIN}/.well-known/openid-configuration`, `clientId: immich`, `clientSecret: ${IMMICH_OIDC_CLIENT_SECRET}`, `autoRegister: true`) and **`passwordLogin.enabled: false`** (with zero manual UI clicks).
  - Add the `immich` OIDC client (`https://photos.${EXTERNAL_DOMAIN}/auth/login`, `https://photos.${INTERNAL_DOMAIN}/auth/login`, mobile app redirect `app.immich:///oauth-callback`) to Authelia `configuration.yml` and `config/global-config.default.toml`.
- **SWAG Proxy (`photos.internal.subdomain.conf` & `photos.external.subdomain.conf`)**:
  - Proxy to `http://${CLD_IP}:2283` with `client_max_body_size 0;`, WebSocket headers, and **no Authelia ForwardAuth** (so Immich Mobile App + native OIDC work seamlessly).
