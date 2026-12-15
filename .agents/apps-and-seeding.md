# Applications and Seeding Architecture Reference

Load this context before modifying any Docker Compose stack, `src/app-bootstrap/`, `_setup/` directory, database schema, or service configuration template.

---

## 1. Shared Bootstrap Engine (`src/app-bootstrap/`)

All stacks that run pre-start init containers or Compose `post_start` hooks mount `SCRIPTS_FOLDER` (`../../src/app-bootstrap`) at `/scripts`:

| Script | Behavior & Assumptions | Upgrade Hazards |
|---|---|---|
| `lib/install_dependencies.sh` | Reads `/etc/os-release` (`$ID`); supports **only** `alpine` (`apk add --no-cache`) and `debian\|ubuntu` (`apt-get update && apt-get install -y`). Maps `sqlite` -> `sqlite3` on Debian/Ubuntu. Checks `command -v "$dep"`, which fails on package names without a matching binary (`sqlite`, `ca-certificates`, `gettext`), re-running package manager on every start. | Breaks on distroless, Chisel, scratch, or non-root containers. |
| `parse_file.sh <in> <out> [replace=true]` | Installs `gettext`; runs `envsubst` restricted to currently-exported env vars (preserving nginx `$host`, Arr regexes, etc.). Skips write if `replace=false` and `<out>` exists. Applies `chown $PUID:$PGID` when both set. | Template vars must be explicitly exported in container `environment:`. |
| `parse_folder.sh <in_dir> <out_dir>` | Recursively calls `parse_file.sh` (always overwrites) and `chown -R $PUID:$PGID`. | Will overwrite runtime edits in target dir on restart. |
| `execute_sql.sh <db_path> [sql_path]` | Installs `sqlite` + `gettext`; runs `parse_file` + `sed "s/\\\\'/''/g"`; pipes into `sqlite3 "$DB_PATH"`. Fails if DB file doesn't exist yet. | **Runs on EVERY container start** via `DELETE`/`INSERT`. Tightly coupled to app SQLite schema; positional `INSERT`s break on any column addition/reorder. |
| `trust_certificate.sh <domain> [out_dir]` | Installs `curl ca-certificates`; fetches `https://${domain}/ca` (`-k -fsSL`); installs to `/usr/local/share/ca-certificates/${domain}.crt` (+ optional `out_dir`) and runs `update-ca-certificates`. | Uses Bash `[[` inside `#!/bin/sh`; requires `root` user and `apk`/`apt-get`. |

---

## 2. Seeding Mechanisms by Stack

### 2.1 Direct SQLite Database Seeding (`execute_sql.sh`)

| App | DB File | Tables Mutated in `_setup/sql/init.sql` | Schema / Seeding Risks |
|---|---|---|---|
| **Homarr** (`apps/management`) | `/appdata/db/db.sqlite` | `onboarding`, `serverSetting` (SuperJSON), `"user"` (`admin_default`, `provider='oidc'`), `"group"` (`everyone`, `admin`), `groupPermission`, `board`, `layout`, `section`. | **Missing `DELETE FROM "user"`** (re-run crashes with PK collision). Drizzle ORM schema changes frequently across v1.x -> v2.x. |
| **Radarr & Radarr4K** (`apps/media-management`) | `/config/radarr.db` | `AutoTagging`, `Config`, `DelayProfiles`, `DownloadClients` (qBit `.10`), `Indexers` (Prowlarr `.15`), `Metadata`, `NamingConfig`, `QualityDefinitions` (duplicated!), `RemotePathMappings`, `RootFolders`, `ScheduledTasks`, `Tags`, `CustomFormats` (116 rows), `QualityProfiles`. | **`QualityProfiles` uses positional `INSERT INTO QualityProfiles VALUES(...)` without column names!** Very fragile across Radarr v5 -> v6/v7 (.NET 10, `KometaMetadata` changes). |
| **Sonarr & Sonarr4K** (`apps/media-management`) | `/config/sonarr.db` | `AutoTagging`, `Config`, `DelayProfiles`, `DownloadClients`, `Indexers`, `Metadata`, `NamingConfig`, `RemotePathMappings`, `RootFolders`, `ScheduledTasks`, `Tags`, `QualityProfiles`, `CustomFormats` (115 rows), `QualityDefinitions`. | **Positional `INSERT`s** on `QualityProfiles`, `CustomFormats`, and second `QualityDefinitions` block. |
| **Prowlarr** (`apps/media-management`) | `/config/prowlarr.db` | `AppSyncProfiles`, `ApplicationIndexerMapping` (29 rows), `Applications` (Sonarr `.24`, Radarr `.22`, Radarr-4k `.23`, **Sonarr 4K `.23` bug** -> should be `.25`), `Config`, `DownloadClients`, `IndexerProxies` (FlareSolverr `.16`), `Indexers` (11 Cardigann), `ScheduledTasks`, `Tags`. | Named-column inserts; Prowlarr v2 -> v3 obfuscates secrets & may alter schema. |
| **Bazarr** (`apps/media-management`) | `/config/db/bazarr.db` | `table_movies_rootfolder`, `table_shows_rootfolder`, `table_settings_languages` (`eng`, `fra`), `table_languages_profiles` (`Main`). | Named-column inserts; verify column names on Bazarr 1.5 -> 1.6+. |
| **Maintainerr** *(disabled)* | `/opt/data/maintainerr.sqlite` | `settings`, `radarr_settings`, `sonarr_settings`. | References `${MM_HOST_IP}` (missing from compose env); v3 adds Jellyfin support & renames repo to `maintainerr/maintainerr`. |
| **Plex** *(disabled)* | `com.plexapp.plugins.library.db` | `library_sections`, `section_locations`. | Inactive (`.disabled`). |

### 2.2 REST API Seeding (`post_start` Bash Scripts)

- **Portainer CE** (`apps/management/apps/portainer/_setup/bash/`):
  - `init.sh` installs `apk add curl jq` (**requires `-alpine` tag**; standard Portainer image is `scratch` with no shell/`apk`).
  - `auth.sh`: `POST /api/auth` (`admin` + `PORTAINER_ADMIN_PASSWORD`) -> JWT.
  - `setup_settings.sh`: creates `admin` team (`/api/teams`), `PUT /api/settings` enabling `AuthenticationMethod=3` (OAuth -> Authelia) with `AuthStyle=1`, `OAuthAutoCreateUsers=true`, `UserSessionTimeout=720h`.
  - `create_environment.sh`: creates `homelab` endpoint group, assigns `admin` team `RoleId=4`, **deletes all existing endpoints**, recreates `endpointType=2` Docker Agent endpoints (`tcp://<ip>:19001`) for `management` (`127.0.0.1`), `dns`, `media-management`, `media-server`, `reverse-proxy`, `sandbox`, `vpn`.
- **Jellyfin** (`apps/media-server/apps/jellyfin/_setup/bash/`):
  - `init.sh` installs `jq` via `apt-get`, waits for `/System/Ping` + 15s, runs `init_setup_wizard.sh` and `init_plugins.sh`.
  - `init_setup_wizard.sh`: checks `/System/Info/Public` (`.StartupWizardCompleted`), calls `GET`/`POST /Startup/User`, `POST /Startup/Complete`. Uses `X-Emby-Authorization` with hardcoded `Version="10.11.4"`.
  - `init_plugins.sh`: authenticates via `POST /Users/AuthenticateByName` (`X-Emby-Token`), overwrites plugin repos via `POST /Repositories` (7 manifests: Jellyfin Stable, intro-skipper, File Transformation, InPlayerEpisodePreview, Home Screen Sections, Skin Manager, Jellyfin SSO), installs 8 plugins by name via `POST /Packages/Installed/{Name}`, restarts via `POST /System/Restart`.
  - **Jellyfin 12 Breaking Changes**: `X-Emby-Token` / `X-Emby-Authorization` legacy auth disabled by default (must migrate to `Authorization: MediaBrowser ...`) and `.NET 10` breaks 10.11 plugins!

### 2.3 Config Template & Static File Seeding

- **Authelia** (`apps/reverse-proxy/apps/authelia/`):
  - `authelia-pre-start-config` (`alpine`): `parse_folder.sh` renders `configuration.yml` (uses `X_AUTHELIA_CONFIG_FILTERS=template` for `AUTHELIA_OIDC_JWKS_KEY`) and `users_database.yml`.
  - `authelia-pre-start-users` (`alpine`): `init_users.sh` installs `jq openssl argon2`, appends JSON `$USERS` with argon2id hashes to `users_database.yml`.
  - **Authelia 4.39+ Hazards**: OIDC default ID Token claims stripped (requires `claims_policies`); `session.secret` & deprecated top-level `session.*` keys; Chisel glibc image (safe for us since init runs in `alpine`!).
- **AdGuard Home** (`apps/dns/apps/adguard/_setup/templates/conf.yml`): Overwritten every start via `adguard-pre-start` -> `/opt/adguardhome/conf/AdGuardHome.yaml`. Sets `schema_version: 31`, upstream `${UNBOUND_IP}`, 7 filter lists.
- **Unbound** (`apps/dns/apps/unbound/_setup/templates/unbound.conf`): Rendered via `unbound-pre-start` with all 19 stack IPs and split-horizon views.
- **SWAG** (`apps/reverse-proxy/apps/swag/`): Depends on `minica` build container (`apps/reverse-proxy/apps/ca/`). `post_start` parses `_setup/templates` (28 `proxy-confs/`, `authelia-server.conf`, `site-confs/`, `dns-conf/`). Static files live directly in `apps/swag/{nginx,authelia}/`.
- **Seerr / Jellyseerr** (`apps/media-server/apps/seerr/_setup/templates/settings.json`): Rendered by `post_start` to `/app/config/settings.json`. Currently broken/drifted (Plex `mediaServerType: 1`, `API_KEY_OVERSEERR` mismatch, string ports). Upstream merged into `ghcr.io/seerr-team/seerr:v3.x` (UID 1000, requires `init: true`, no `PUID`/`PGID`).
- **Jellyfin Templates & Static Configs** (`apps/media-server/apps/jellyfin/`): Pre-start renders `system.xml` (no-overwrite), `branding.xml`, `sso.xml`, `open-subtitles.xml` (malformed XML tags). Static `config/` commits `encoding.xml` (QSV `/dev/dri/renderD129`), libraries, and 12 plugin XML/JSON files.
- **Other Templated / Static Configs**:
  - `homer` (`apps/reverse-proxy`): `post_start` renders `config.yml` (missing `EXTERNAL_DOMAIN` in env).
  - `ddns-updater` (`apps/reverse-proxy`): pre-start renders `config.${DNS_PROVIDER}.json` (`cloudflare` has deprecated `zone_identifier`/`ipv6_suffix`).
  - `bazarr` (`apps/media-management`): `post_start` renders `config.yaml`.
  - `prowlarr`/`radarr`/`sonarr`: `post_start` renders `config.xml`.
  - `qbittorrent` (`apps/media-management`): static mounted `qBittorrent.conf` (`Meta\MigrationVersion=8`) & `categories.json`.
  - `vscode-server` (`apps/vscode-server`): pre-start renders `config.yaml` (compose has `${VSCODE_SERVER_PASSWORD}` typo).

### 2.4 Env-Only / Post-Processing Stacks
- **Yamtrack** (`apps/media-server`): Configured via `SOCIALACCOUNT_PROVIDERS` JSON env + `trust_certificate.sh`.
- **Nextcloud** (`apps/cloud`, WIP): Env-seeded + `nextcloud_post_processing` (`sleep 30 && php occ ...`).
- **Vaultwarden** (`apps/vault`, WIP), **Tailscale** (`apps/vpn`, WIP authkey), **Traefik + Nginx + zone2** (`apps/sandbox`), **Gluetun + FlareSolverr** (`apps/media-management`), **Immich** (`apps/immich`, WIP), **Home Assistant** (`apps/home-automation`, WIP).

---

## 3. Persistence Tier Classification ("Safe HDD + Reseed Everything Else")

NAS exports (`/data/{apps,media,cloud,share}`) use NFSv4 `all_squash,anonuid=65534,anongid=65533` (`apps/nas/infra/init.sh`). To support **full bare-metal server resets** without database corruption over squashed NFS:

- **Tier A (Purely Reseedable / Stateless)**: `adguard`, `unbound`, `swag`, `minica`, `homer`, `ddns-updater`, `authelia` *(users/config in git + `global-config.toml`; optional DB backup only if preserving 2FA/WebAuthn devices)*, `prowlarr`, `flaresolverr`, `gluetun`, `traefik`, `sandbox`, `dozzle` *(planned)*, `release-argus` *(planned)*, `apprise` *(planned)*.
- **Tier B (File-Native on NAS `/data`)**: Media libraries & torrent payloads (`media-management`, `media-server`), Nextcloud user files (`/data/cloud/nextcloud/data`), Markdown notes (e.g. `SilverBullet`/`Flatnotes` on `/data/apps/notes/`).
- **Tier C (Local NVMe DB + Automated NAS Backup/Restore)**: Live DB stays on local VM NVMe; periodic dump/snapshot runs to `/mnt/apps-data/<app>/backups/` (or `/mnt/data/nextcloud/backups/`), and first-boot init auto-restores the latest dump if found on HDD:
  - `nextcloud` (MariaDB `mariadb-dump`), `yamtrack` (already mounted on `/mnt/apps-data/yamtrack` — prefer local DB + backup if concurrency grows), `jellyfin` (watched history `jellyfin.db`), `seerr` (request DB `db.sqlite3`), `radarr*`/`sonarr*`/`bazarr` (monitored libraries) + `qbittorrent` (`BT_backup/`), `home-automation` (`.storage/` + `home-assistant_v2.db`), and any DB-backed Phase 4 tools (`memos`, `linkding`/`karakeep`, `opencve`).

---

## 4. Authentication Mode Classification (Authelia Single-Gate Standard)

Every web-facing service must use **Authelia** as the sole authentication gate (either via native OIDC or via disabled/header auth behind SWAG ForwardAuth):

- **Native OIDC (Authelia)**: `homarr` (`AUTH_PROVIDERS=oidc`), `jellyfin` (`Buco7854/jellyfin-plugin-sso`), `seerr` (planned via PR `#2715` / Milestone 9), `yamtrack` (`SOCIALACCOUNT_PROVIDERS`), `nextcloud` (`user_oidc`), `home-assistant` (`hass-oidc-auth`), `immich` *(future — OIDC + `passwordLogin.enabled: false`)*.
- **Auth-Disabled / ForwardAuth Behind SWAG + Authelia**: `adguard` (`users: []`), `radarr*`/`sonarr*`/`prowlarr` (`AuthenticationMethod=External`), `bazarr` (auth disabled), `qbittorrent` (`WebUI\AuthSubnetWhitelist`), `maintainerr` (no built-in auth by design), `homer`, `dozzle` (`DOZZLE_AUTH_PROVIDER=forward-proxy`), `vscode-server` (`--auth none`), `apprise-api`, `release-argus`, `silverbullet`/`flatnotes`.
- **Headless / No Web UI**: `unbound`, `minica`, `ddns-updater`, `gluetun`, `flaresolverr`, `cross-seed`, `trivy`, lightweight OSV/GHSA CVE watcher.
- **Auth Caveats to Track**: `vaultwarden` *(WIP/disabled — requires Master Password vault decryption)*, `opencve` v2 *(no disable-auth toggle; requires custom `django-allauth` `openid_connect` config in `settings.py`)*.
