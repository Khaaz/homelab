# Track 3: Docker Applications, Dependencies & Seeding Migration Plan

**Goal**: Bump all Docker images across all 20 `apps/` stacks to their latest stable releases (as of **December 2026**) and adapt every SQLite seed, REST API script, config template, and Compose definition so zero-touch seeding works cleanly.

---

## 1. Master Docker Image Upgrade Matrix

> **Note**: "Working-Tree" shows uncommitted local edits currently in the repo; "HEAD" shows the last committed state.

| Stack | Service | File(s) | HEAD Tag | Working-Tree Tag | Target Tag (Dec 2026) | Type | Risk | Seeding Impact |
|---|---|---|---|---|---|---|---|---|
| *(Shared)* | `pre-start` init containers | `dns/{adguard,unbound}.yml`, `media-server/jellyfin.yml`, `reverse-proxy/{authelia,ddns}.yml` | `alpine:3.22` / `3.20` / `latest` | `alpine:3.23.5` | **`alpine:3.25.0`** | Minor | Low | Verify `apk add` in `install_dependencies.sh` & `authelia/init_users.sh`. |
| *(Shared)* | `portainer-agent` -> **`dozzle-agent`** | `apps/*/_base.yml` | `2.35.0-alpine` | `2.39.5-alpine` | **`amir20/dozzle:<latest>` (`agent :7007`, RW socket)** | **Replace** | Low | **Locked**: Replace directly in Phase 1 (see [07-portainer-replacement.md](07-portainer-replacement.md)). |
| **management** | `portainer` -> **`dozzle`** | `apps/management/src/docker-compose/` | `2.35.0-alpine` | `2.39.5-alpine` | **`amir20/dozzle:<latest>`** (`MCP=true`, `ACTIONS=true`) | **Replace** | Low | **Locked**: Drop Portainer + bash API seeding; replace directly with Dozzle in Phase 1. |
| **management** | `homarr` | `apps/management/src/docker-compose/homarr.yml` | `v1.43.2` | `v1.1.0` *(downgrade!)* | **`v2.16.0`** | **Major** | **CRITICAL** | Drizzle SQLite schema (`init.sql`), `DELETE FROM "user"` missing, `SECRET_ENCRYPTION_KEY`, Authelia 4.39 OIDC. |
| **reverse-proxy** | `authelia` | `apps/reverse-proxy/src/docker-compose/authelia.yml` | `:4` | `4.38.10` | **`4.39.28`** | Minor/Breaking | **CRITICAL** | OIDC default claims stripped (`claims_policies`), `session.secret`, Chisel glibc image, `VOLUME` removed. |
| **reverse-proxy** | `swag` | `apps/reverse-proxy/src/docker-compose/swag.yml` | `5.1.0` | `5.1.0` | **`5.11.0`** | Minor | Med | Diff upstream `nginx.conf`/`proxy.conf`/`ssl.conf`/`authelia-server.conf` against static/templated confs. |
| **reverse-proxy** | `dashboard` (`homer`) | `apps/reverse-proxy/src/docker-compose/homer.yml` | `v25.10.1` | `v26.4.2` | **`v26.12.1`** | Major/Minor | Low | Verify `config.yml` & pass `EXTERNAL_DOMAIN` in env. |
| **reverse-proxy** | `ddns-updater` | `apps/reverse-proxy/src/docker-compose/ddns.yml` | `:2` | `v2.10.0` | **latest `v2.x`** | Minor | Low | Check `zone_identifier`/`ipv6_suffix` deprecation warnings in `config.cloudflare.json`. |
| **reverse-proxy** | `minica` | `apps/reverse-proxy/apps/ca/Dockerfile` + `go.mod` | `golang:latest` (`go 1.15`) | `golang:latest` | **`golang:1.26-alpine`** (`go 1.26`) | Major | Low | Verify `minica` builds cleanly & keeps `/bin/sh` for `entrypoint.sh`. |
| **dns** | `adguard` | `apps/dns/src/docker-compose/adguard.yml` | `v0.107.70` | `v0.107.78` | **`v1.0.2`** | **Major** | Med | Config schema backward-compatible from `v0.107.x`; check `schema_version` in `conf.yml`, fix filter #3 URL. |
| **dns** | `unbound` | `apps/dns/src/docker-compose/unbound.yml` | `mvance/unbound:1.22.0` | `1.22.0` | **`madnuttah/unbound:1.26.1-1`** *(or latest)* | **Switch** | Med | **Confirmed switch** to `madnuttah/unbound-docker`: distroless non-root (`chroot: ""` mandatory), config path `/usr/local/unbound/unbound.conf`. |
| **media-server** | `jellyfin` | `apps/media-server/src/docker-compose/jellyfin.yml` | `10.11` | `10.11.11` | **`12.4`** | **Major** | **CRITICAL** | **Confirmed migration**: switch SSO plugin to `Buco7854/jellyfin-plugin-sso` (`5.x`), migrate `X-Emby-*` auth headers, case-insensitive users. *(See [05-media-moonfin-and-seerr.md](05-media-moonfin-and-seerr.md) for Moonfin).* |
| **media-server** | `seerr` | `apps/media-server/src/docker-compose/seer.yml` | `fallenbagel/jellyseerr:latest` | `jellyseerr:2.7.0` | **`ghcr.io/seerr-team/seerr:v3.5.2`** *(or OIDC PR #2715)* | **Major** | **CRITICAL** | Image rename, `init: true`, UID 1000 (no `PUID`/`PGID`), remove `theme.park:readarr`, fix `settings.json` bugs & Jellyfin type. *(OIDC prep in [05-media-moonfin-and-seerr.md](05-media-moonfin-and-seerr.md)).* |
| **media-server** | `yamtrack` | `apps/media-server/src/docker-compose/yamtrack.yml` | `0.24` | `0.24` | **`0.26.3`** | Minor | Med | **Skip `0.26.0`** (datetime crash); `0.26.3` includes hotfixes + SQLite concurrency; test Authelia 4.39 OIDC. |
| **media-server** | `yamtrack-redis` | `apps/media-server/src/docker-compose/yamtrack.yml` | `redis:7-alpine` | `7.4.2-alpine` | **`redis:8.4.10-alpine`** *(or `8.10.x-alpine`)* | **Major** | Low | Redis 8.0 EOL Dec 1, 2026; check `REDIS_URL` compatibility. |
| **media-server** | `plex` *(disabled)* | `apps/media-server/src/docker-compose/plex.yml.disabled` | `1.42.2` | `1.42.2` | **FROZEN (Legacy — Do Not Touch)** | None | None | **Confirmed**: Keep `plex.yml.disabled` and Plex `_setup/` untouched for legacy reference only. |
| **media-management** | `radarr` / `radarr4k` | `apps/media-management/src/docker-compose/radarr*.yml` | `5.27.5` | `5.27.5` | **Latest v6/v7 stable** *(verify tag)* | **Major** | **CRITICAL** | .NET 10, `KometaMetadata` changes, **positional `QualityProfiles` INSERT** in `init.sql` will break on schema changes! |
| **media-management** | `sonarr` / `sonarr4k` | `apps/media-management/src/docker-compose/sonarr*.yml` | `4.0.15` | `4.0.15` | **`4.0.20`+** *(or v5 if stable)* | Patch/Minor | **HIGH** | **Positional INSERTs** (`QualityProfiles`, `CustomFormats`, `QualityDefinitions`) in `init.sql`! |
| **media-management** | `prowlarr` | `apps/media-management/src/docker-compose/prowlarr.yml` | `2.0.5` | `2.0.5` | **`3.1.0`+** | **Major** | **CRITICAL** | v2->v3 schema & secret obfuscation; fix Sonarr 4K `.23` -> `.25` bug in `init.sql`; verify `config.xml`. |
| **media-management** | `bazarr` | `apps/media-management/src/docker-compose/bazarr.yml` | `1.5.3` | `1.5.3` | **`1.6.2`** | Minor | Med | Verify `bazarr.db` table columns (`table_*`) & `config.yaml`. |
| **media-management** | `qbittorrent` | `apps/media-management/src/docker-compose/qbittorrent.yml` | `5.1.2` | `5.1.2` | **`5.3.1`** | Minor | Med | Verify `qBittorrent.conf` (`Meta\MigrationVersion=8` & WebUI settings). |
| **media-management** | `gluetun` | `apps/media-management/src/docker-compose/gluetun.yml` | `v3.40.0` | `v3.40.0` | **`v3.43.0`** | Minor | Low | Alpine 3.24 base; verify ProtonVPN env vars & `/dev/net/tun`. |
| **media-management** | `flaresolverr` | `apps/media-management/src/docker-compose/prowlarr.yml` | `v3.4.2` | `v3.4.2` | **Latest `v3.x`** | Patch/Minor | Low | Verify Prowlarr v3 `FlareSolverrSettings` compatibility. |
| **media-management** | `maintainerr` *(disabled)* | `apps/media-management/src/docker-compose/maintainerr.yml.disabled` | `jorenn92/maintainerr:2.19.0` | `2.19.0` | **`ghcr.io/maintainerr/maintainerr:3.x`** | **Major** | **HIGH** | **Confirmed upgrade**: org moved to `maintainerr/maintainerr`; v3 adds Jellyfin support; update `init.sql` (Plex -> Jellyfin, fix `MM_HOST_IP`). |
| **sandbox** | `traefik` | `apps/sandbox/src/docker-compose/traefik.yml` | `v3.1` | `v3.7.8` | **`v3.8.2`** | Minor | Low | Verify Docker provider API against Alpine 3.25's Docker 29.10! |
| **sandbox** | `sandbox1`, `sandbox2` | `apps/sandbox/src/docker-compose/sandbox.yml` | `nginx:alpine` | `1.27.4-alpine` | **`1.28-alpine`** / **`1.30-alpine`** | Minor | Low | Static nginx proxies. |
| **vpn** | `tailscale` *(WIP)* | `apps/vpn/src/docker-compose/tailscale.yml` | `v1.90` | `v1.98.9` | **`v1.106.5`** | Minor | Low | Placeholder `TS_AUTHKEY` still needs OAuth client secret setup. |
| **cloud** *(Phase 4E)* | `nextcloud`, `collabora`, `mariadb`, `redis`, `immich-*` | `apps/cloud/src/docker-compose/` | unpinned | `34.0.1` / `11.8.8` / `v1.129.0` | **`nextcloud:35.0.4`**, **`collabora/code`**, **`mariadb:11.8.10`**, **`immich-*:v3.4.2`**, **`postgres:16-vectorchord0.4.3`**, **`valkey/valkey:8-alpine`** | **Major** | **CRITICAL** | Unified `apps/cloud` (`INTERN` VLAN `32` locked; merged in Phase 0); replace `pgvecto.rs` -> VectorChord, add `nextcloud-cron` & `immich` OIDC (see [12-cloud-nextcloud.md](12-cloud-nextcloud.md)). |
| **home-automation** *(Phase 4D)* | `home-assistant` | `apps/home-automation/.../home-assistant.yml` (+ `_template`) | `latest` | `2026.7.2` | **`2026.12.2`** | Minor | Med | Security patch; fix placeholder `/path/to/homeassistant/data` & duplicate port `8123` (see [09-home-automation.md](09-home-automation.md)). |

*(Out-of-scope / custom: commented-out `sabnzbd`/`tdarr`/`unpackerr` in `media-management/_base.yml`; `DOCKER_MODS` `theme.park` tags should be pinned or verified on major Arr/Seerr upgrades; `apps/vault`, `apps/vscode-server`, and `zone2` removed in Phase 0.)*

---

## 2. Deep-Dive Migration & Seeding Adaptation Plans

### 2.1 Homarr (`v1.43.2 -> v2.16.0`)
- **Breaking Changes**: Drizzle SQLite schema evolves across v1 -> v2; `SECRET_ENCRYPTION_KEY` is strictly required for integration decryption; MySQL dropped (we already use SQLite `/appdata/db/db.sqlite`).
- **Action Plan**:
  1. Revert the accidental uncommitted `v1.1.0` tag in `homarr.yml` and target `v2.16.0`.
  2. Boot a disposable `homarr:v2.16.0` container with an empty `/appdata/db` volume and inspect `sqlite3 db.sqlite ".schema"` + default seed rows (`onboarding`, `serverSetting`, `user`, `group`, `groupPermission`, `board`, `layout`, `section`).
  3. Update `apps/management/apps/homarr/_setup/sql/init.sql` to match the exact v2.16.0 columns and JSON payloads, and add `DELETE FROM "user";` (or `INSERT OR REPLACE`) before inserting `admin_default` so container restarts are idempotent.
  4. Verify OIDC login against Authelia `4.39.28` (`AUTH_OIDC_FORCE_USERINFO=true` + claims policy).
  5. Verify `homarr:v2.16.0` still runs as root with `sh` + `apk`/`apt-get` for `post_start` (`trust_certificate.sh` and `execute_sql.sh`); if Homarr moved to non-root or distroless, move SQL seeding into a `pre-start` init container or helper script.

### 2.2 Authelia (`4.38.10 -> 4.39.28`)
- **Breaking Changes**:
  1. **OIDC Default ID Token Claims (CRITICAL)**: Authelia `4.39` stops injecting non-standard claims (`email`, `groups`, `preferred_username`, `name`) into ID Tokens by default. Clients relying on ID Token claims instead of UserInfo (`portainer`, `homarr`, `jellyfin`, `yamtrack`) can fail authentication or group mapping.
     - **Fix**: Define an explicit `claims_policies` block under `identity_providers.oidc` in `apps/reverse-proxy/apps/authelia/_setup/templates/configuration.yml` (granting `email`, `groups`, `preferred_username`, `name` to ID tokens) and attach `claims_policy` to each of the 6 OIDC clients.
  2. **Session Configuration**: Add explicit `session.secret: '${AUTHELIA_SESSION_SECRET}'` (generated in `config/global-config.default.toml`) and remove deprecated top-level `session.name`/`inactivity`/`expiration`/`remember_me` keys outside `session.cookies` if flagged by Authelia 4.39 startup validation.
  3. **Chisel Base Image & `VOLUME` Removal**: Authelia `4.39` replaced Alpine with a Chisel glibc image (no shell/apk) and removed `VOLUME`. Our `authelia.yml` already mounts `${APPS_FOLDER}/authelia:/config` explicitly and runs init scripts in `alpine` `pre-start` containers, so it is safe — verify `authelia` container has no `post_start` hooks.
  4. **SWAG `authelia-server.conf`**: Verify `http://authelia:${PORT_UI_AUTHELIA}/api/authz/auth-request` works with `server.address: 'tcp://:9091/authelia'` under 4.39.28 (or adjust to `/authelia/api/authz/auth-request` if subpath routing changed).

### 2.3 Jellyfin (`10.11.11 -> 12.4`) — Confirmed Migration + SSO Plugin Switch
- **Confirmed Decisions**:
  - Migrate to **`jellyfin/jellyfin:12.4`**.
  - Switch SSO plugin repository in `init_plugins.sh` & `system.xml` from archived `9p4/jellyfin-plugin-sso` -> **`https://github.com/Buco7854/jellyfin-plugin-sso`** (`5.x` targets Jellyfin 12 / `.NET 10` and preserves the original plugin GUID so `SSO-Auth.xml` stays drop-in compatible!).
  - Leave `apps/media-server/src/docker-compose/plex.yml.disabled` and `apps/media-server/apps/plex/` **untouched** (frozen legacy).
- **SSO Plugin Alternatives Evaluated (For Reference)**:
  - **`k0lin/jellyfin-plugin-sso`** & **`danbro96/jellyfin-plugin-sso`**: Other active same-GUID community forks tracking Jellyfin 12 (with Android login fixes); easy fallback if `Buco7854` hits an edge case.
  - **`DaniCatGames/jellyfin-openid-connect`**: Clean modern Jellyfin 12 rewrite with an improved configuration UI, `sub` claim handling, and SSRF hardening, **but** uses a new GUID and configuration format (`SSO-Auth.xml` would need rewriting). Best alternative if you ever want to leave the legacy `9p4` codebase behind.
- **Required Changes for Jellyfin `12.4`**:
  1. **Legacy Auth Headers Disabled**: Jellyfin 12 disables `X-Emby-Token`, `X-Emby-Authorization`, and `/emby/*` routes by default.
     - **Fix in `init_setup_wizard.sh` & `init_plugins.sh`**: Replace `-H "X-Emby-Authorization: $AUTH_HEADER"` and `-H "X-Emby-Token: $TOKEN"` with `Authorization: MediaBrowser Client="...", Device="...", DeviceId="...", Version="12.4.0", Token="$TOKEN"`, and bump `VERSION="12.4"`.
  2. **Plugin Compatibility Verification**: Verify all 8 plugins in `init_plugins.sh` (`Intro Skipper`, `File Transformation`, `InPlayerEpisodePreview`, `Home Screen Sections`, `Skin Manager`, `SSO Authentication` via `Buco7854`, `Open Subtitles`, `TheTVDB`) resolve `.NET 10` / Jellyfin 12 builds cleanly on first boot. (Moonfin plugin addition is planned in [05-media-moonfin-and-seerr.md](05-media-moonfin-and-seerr.md).)
  3. **Fix `open-subtitles.xml`**: Replace invalid `<Username ${...}/>` / `<Password ${...}/>` syntax with valid XML `<Username>${...}</Username>` / `<Password>${...}</Password>`.
  4. **Case-Insensitive Usernames**: Ensure no duplicate usernames differing only by case exist in seeded/Authelia users.

### 2.4 Seerr (`fallenbagel/jellyseerr:2.7.0 -> ghcr.io/seerr-team/seerr:v3.5.2`)
- **Breaking Changes & Existing Bugs**:
  - Image moved to `ghcr.io/seerr-team/seerr:v3.5.2`.
  - Runs as `node` (UID `1000`); **`PUID`/`PGID` env vars are ignored** — either set `user: "${PUID}:${PGID}"` in `seer.yml` or ensure host dir ownership matches.
  - Add **`init: true`** to `seer.yml` (required in Seerr v3).
  - Remove bogus `DOCKER_MODS=ghcr.io/themepark-dev/theme.park:readarr`.
  - Fix `apps/media-server/apps/seerr/_setup/templates/settings.json`:
    - Fix `${API_KEY_OVERSEERR}` -> `${API_KEY_SEERR}` and `${WEBHOOK_OVERSERRR_DISCORD}` -> `${WEBHOOK_SEERR_DISCORD}` (and align `.env.template` / `seer.yml`).
    - Convert quoted string ports (`"${PORT_UI_RADARR}"`) to unquoted JSON integers.
    - Switch `mediaServerType` from `1` (Plex) to `2` (Jellyfin) and populate the `"jellyfin"` block (`ip`, `port: 8096`, `externalHostname`, `jellyfinForgotPasswordUrl`) so Seerr boots pre-wired to Jellyfin + Radarr/Sonarr.

### 2.5 Arr Stack (`Radarr 5 -> 6/7`, `Prowlarr 2 -> 3.1`, `Sonarr 4.0.15 -> 4.0.20+`, `Bazarr 1.5 -> 1.6`, `Maintainerr 2 -> 3`)
- **Critical Seeding Hardening (Required Before/During Upgrade)**:
  1. **Eliminate ALL positional `INSERT INTO ... VALUES(...)` statements**:
     - `apps/media-management/apps/radarr/_setup/sql/init.sql` & `radarr4k/_setup/sql/init.sql`: `QualityProfiles`
     - `apps/media-management/apps/sonarr/_setup/sql/init.sql` & `sonarr4k/_setup/sql/init.sql`: `QualityProfiles`, `CustomFormats`, and second `QualityDefinitions` block
     - Rewrite every positional `INSERT` with an explicit column list `INSERT INTO Table (Col1, Col2, ...) VALUES (...)` matching the upgraded DB schema!
  2. **Schema Diff Protocol per App**:
     - Start a fresh container of the target version (`radarr` v7/v6, `prowlarr` `3.1.0+`, `sonarr` `4.0.20+`, `bazarr` `1.6.2`, `maintainerr` `3.x`) -> let it initialize an empty DB -> run `sqlite3 <db> ".schema"` -> diff every table and column against `init.sql`.
  3. **Known Fixes to Bundle**:
     - Remove duplicate `QualityDefinitions` `DELETE`/`INSERT` block in `radarr/init.sql`.
     - Audit `KometaMetadata` row in `radarr/init.sql` (legacy Kometa metadata handlers were modified/scrubbed in Radarr v7).
     - Fix `Sonarr 4K` IP in `prowlarr/init.sql:107` (`${DOCKER_SUBNET}.23` -> `${DOCKER_SUBNET}.25`).
     - Validate `config.xml` (`AllowedHosts` / `UrlBase` strictness in .NET 10 / Prowlarr v3 / Radarr v7).
     - Update `maintainerr.yml.disabled` image to `ghcr.io/maintainerr/maintainerr:3.x`, export `${MM_HOST_IP}` + `${JELLYFIN_*}` in compose, and update `apps/media-management/apps/maintainerr/_setup/sql/init.sql` against the v3 schema (migrating from Plex settings to Jellyfin settings). Maintainerr v3 has **no built-in authentication by design**, so it cleanly satisfies the single-gate auth standard via SWAG + Authelia ForwardAuth.

### 2.6 Unified `apps/cloud` (`Nextcloud 35 + Collabora + Immich v3.4.2`)
- **`apps/cloud`** (`INTERN` VLAN `32`, merged in Phase 0 — full spec in [12-cloud-nextcloud.md](12-cloud-nextcloud.md)):
  - **Nextcloud**: Bump `nextcloud:35.0.4`, `mariadb:11.8.10`, `valkey/valkey:8-alpine` (or `redis:8.4.10-alpine`), fix line 45 trailing space (`\' \ `), add `nextcloud-cron`, replace `sleep 30` with an `occ status` readiness loop, and wire **Collabora Online**.
  - **Immich**: Replace `pgvecto-rs` with `ghcr.io/immich-app/postgres:16-vectorchord0.4.3`, update `/usr/src/app/upload` -> `/data`, and configure native Authelia OIDC (`passwordLogin.enabled: false`; `immich-machine-learning` omitted for now).

### 2.7 Unbound (`madnuttah/unbound`), Portainer, AdGuard Home, Yamtrack, SWAG & Shared `src/app-bootstrap/`
- **Unbound (`mvance/unbound:1.22.0 -> madnuttah/unbound:1.26.1-1`)** *(Confirmed Switch)*:
  - Image is **distroless/unprivileged non-root**, so **`chroot: ""` is mandatory** in `apps/dns/apps/unbound/_setup/templates/unbound.conf` (any non-empty `chroot` crashes with `Operation not permitted`).
  - Set `directory: "/usr/local/unbound"` and update volume mount in `apps/dns/src/docker-compose/unbound.yml` from `/opt/unbound/etc/unbound/unbound.conf` -> `/usr/local/unbound/unbound.conf` (and optional `/usr/local/unbound/conf.d/`).
  - Verify listening port (`5335` unprivileged default vs `53` with `CAP_NET_BIND_SERVICE` / `adguard/conf.yml` upstream alignment) and delete legacy `mvance` chroot artifacts (`apps/dns/apps/unbound/{dev/null,dev/random,dev/urandom,var/root.key}`).
- **Portainer -> Dozzle (Locked)**: Replaced directly in Phase 1 with **`amir20/dozzle` + `dozzle agent`** (`DOZZLE_ENABLE_ACTIONS=true`, `DOZZLE_ENABLE_MCP=true`, ForwardAuth — zero DB/API seeding; see [07-portainer-replacement.md](07-portainer-replacement.md)).
- **AdGuard Home (`v1.0.2`)**: Schema backward-compatible from `v0.107.x`; verify `schema_version` written by `v1.0.2` and update `conf.yml` to match + fix filter #3 URL mismatch.
- **Yamtrack (`0.26.3`)**: Pin `0.26.3` (skip `0.26.0`), verify Django migrations & OIDC with Authelia `4.39.28`. Note that `apps/media-server/infra/proxmox.yml` mounts `/apps/extern` at `/mnt/apps-data` (so Yamtrack writes to `/data/apps/extern/yamtrack` on NAS; if preserving an older `/data/apps/yamtrack` directory on the 8 TB disk, move it under `/data/apps/extern/yamtrack`).
- **SWAG (`5.11.0`)**: Diff upstream LinuxServer default `nginx.conf`, `proxy.conf`, `ssl.conf`, `authelia-server.conf` against `apps/reverse-proxy/apps/swag/` templates and static files.
- **Shared `src/app-bootstrap/` & Opt-In Backups (Locked)**: Fix `lib/install_dependencies.sh` binary-vs-package mapping (`sqlite3`, `envsubst`, `update-ca-certificates`), fix `[[` bashism in `trust_certificate.sh:40`, confirm every container with `post_start` hooks still ships `sh` + `apk`/`apt-get` + root execution, and add reusable **`src/app-bootstrap/backup_restore.sh`** (`BACKUP_ENABLED=false` default, per-app override hooks, writing to `/mnt/backups/<app>` on NAS zone-isolated `/data/backups/{extern,intern}`).
