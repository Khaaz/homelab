# Phase 3B: Arr Stack — Dynamic French Trackers & Cross-Seeding

> **Status**: **Done** *(implementation complete; live runtime verification in Phase 1D)*

**Goal**: Clean out dead/legacy public trackers in `media-management`, manage all public and private French trackers (**`C411`**, **`V3X`**) from **one unified declarative config file** synced via Prowlarr's **`/api/v1/indexer`** REST API on every redeploy (zero SQL edits needed to add/edit/remove trackers), deploy automated **`cross-seed`** with zero-space hardlinks, tune `x265 (HD)`, and seed Maintainerr dry-run rules.

### Implemented Files
- `config/global-config.default.toml`, `apps/media-management/config/{app-config.template.toml,.env.template,networking.env.default}`: Added `PROWLARR_TRACKERS`, `C411_API_KEY`, `V3X_API_KEY`, `API_KEY_CROSS_SEED`, and `PORT_SERVICE_CROSS_SEED=2468`.
- `apps/media-management/apps/prowlarr/_setup/sql/init.sql`: Removed static legacy `Indexers` rows (`1337x`–`ZkTorrent`) so `sync_trackers.sh` manages indexers exclusively via API.
- `apps/media-management/apps/prowlarr/_setup/templates/trackers.json`, `_setup/bash/sync_trackers.sh`, `src/docker-compose/prowlarr.yml`: Added unified tracker catalog (`1337x`, `tpb`, `torrent9`, `limetorrents`, `c411`, `v3x`) and idempotent `/api/v1/indexer` + `ApplicationIndexerSync` reconciler in `post_start`.
- `apps/media-management/src/docker-compose/cross-seed.yml`, `apps/media-management/apps/cross-seed/_setup/{templates/config.js,bash/init_config.sh}`, `infra/init.sh`, `src/docker-compose/gluetun.yml`: Deployed `ghcr.io/cross-seed/cross-seed:6.13.10` (`172.19.10.17`), dynamic private-only Prowlarr torznab discovery rendered via `parse_file.sh`, `/mnt/data/torrents/cross-seed` hardlinks, and `FIREWALL_OUTBOUND_SUBNETS` access from Gluetun.
- `apps/media-management/apps/qbittorrent/{_setup/templates/qBittorrent.conf,.gitignore}`, `src/docker-compose/qbittorrent.yml`: Templated `qBittorrent.conf` in `qbittorrent-pre-start` with `[AutoRun]` webhook to `cross-seed:2468/api/webhook`.
- `apps/media-management/apps/{radarr,radarr4k,sonarr,sonarr4k}/_setup/sql/init.sql`: Set CF ID `23` (`x265 (HD)`) score to `100` across `Multi VO` / `Multi VF` / `4K` profiles (and set `radarr4k` CF `91` `x265 (no HDR/DV)` to `0` to match `sonarr4k`).
- `apps/media-management/apps/maintainerr/_setup/{templates/rules.json,bash/sync_rules.sh}` & `src/docker-compose/maintainerr.yml`: Seeded 3 dry-run (`DO_NOTHING`) review rules + 2 manual `"Leaving Soon"` deletion collections from declarative `rules.json` via dynamic Jellyfin library lookup.

---

## 1. Tracker Cleanup & Unified Config-Driven Sync (`trackers.json`)

### 1.1 Remove Dead Legacy Trackers (Keep Working Public Ones)
- **Locked**: Remove **dead/broken** public trackers (`Torrent9`, `LimeTorrents`, `BitSearch`, `EZTV`, `kickasstorrents.ws`, `cpasbien clone`, `OxTorrent`, `ZkTorrent`, `Internet Archive`, `Torlock`), while **keeping working public trackers** (`1337x`, `The Pirate Bay`, etc.) in:
  - `apps/media-management/apps/prowlarr/_setup/sql/init.sql` (clean static app/download-client plumbing only; indexer definitions move to the unified tracker config below)
  - `apps/media-management/apps/radarr/_setup/sql/init.sql` (`Indexers`)
  - `apps/media-management/apps/radarr4k/_setup/sql/init.sql` (`Indexers`)
  - `apps/media-management/apps/sonarr/_setup/sql/init.sql` (`Indexers`)
  - `apps/media-management/apps/sonarr4k/_setup/sql/init.sql` (`Indexers`)

### 1.2 Tracker Enable Array & Credentials in `config/global-config.default.toml`
Under `[media-management]`, define:
- **Enabled tracker list** (JSON array of tracker catalog `id`s to activate):
  - `PROWLARR_TRACKERS='["1337x", "c411", "v3x"]'` *(easily add/remove IDs here without touching SQL or JSON templates)*
- **Optional per-tracker secrets** (empty string `""` disables/skips key-gated trackers):
  - `C411_API_KEY=""` (plus `C411_BASE_URL` default/override if needed)
  - `V3X_PASSKEY=""` (or `V3X_API_KEY=""`, plus `V3X_BASE_URL` default/override)
  - Keep `SHAREWOOD_PASSKEY=""` *(optional/legacy toggle if present)*

Update `apps/media-management/config/app-config.template.toml` and `prowlarr.yml` to export `PROWLARR_TRACKERS` and the tracker secret variables cleanly.

### 1.3 Single Catalog (`trackers.json`) + Env/Secret-Matched `/api/v1/indexer` Sync
Instead of editing raw SQL or maintaining one file per tracker:
1. **Tracker Catalog (`apps/media-management/apps/prowlarr/_setup/templates/trackers.json`)**:
   - **One generic catalog JSON file** defining all supported trackers keyed by short `id` (e.g., `"1337x"`, `"tpb"`, `"c411"`, `"v3x"`, `"sharewood"`), including `name`, `definition`/`implementation`, `baseUrl`, `required_envs` (e.g., `["C411_API_KEY"]`), field templates (`${C411_API_KEY}`), `flaresolverr_tag`, and `priority`.
   - Any required custom Cardigann definitions for `C411` or `V3X` are placed in `apps/media-management/apps/prowlarr/Definitions/Custom/` (mounted to `/config/Definitions/Custom/`).
2. **Idempotent Redeploy Reconciliation (`apps/media-management/apps/prowlarr/_setup/bash/sync_trackers.sh`)**:
   - Runs in `prowlarr` `post_start` (after rendering `trackers.json` via `/scripts/parse_file.sh` and polling `http://127.0.0.1:${PORT_UI_PROWLARR}/api/v1/health` with `X-Api-Key: ${API_KEY_PROWLARR}`).
   - Reads `PROWLARR_TRACKERS` + environment secrets and reconciles against **`/api/v1/indexer`** and **`/api/v1/indexer/schema`**:
     - **Match & Enable (`POST` / `PUT /api/v1/indexer`)**: Enables/updates each tracker whose `id` is in `PROWLARR_TRACKERS` **and** whose `required_envs` are all non-empty.
     - **Skip / Remove (`DELETE /api/v1/indexer/{id}`)**: Any catalog tracker **not** in `PROWLARR_TRACKERS` — or missing a required secret (logs a clear warning if listed in `PROWLARR_TRACKERS`) — is cleanly skipped/removed so no broken indexer triggers health warnings.
     - **Auto-Sync to Arr Apps (`POST /api/v1/command` -> `ApplicationIndexerSync`)**: Pushes the updated indexer set directly to `Radarr`, `Radarr4K`, `Sonarr`, and `Sonarr4K`.
   - **IaC Redeploy Workflow**: Editing `PROWLARR_TRACKERS` or tracker secrets in `global-config.toml` (or adjusting `trackers.json`) and running a normal IaC VM redeploy (`4-2.setup_vm.sh` / `redeploy_app.sh`) automatically enables, updates, or removes trackers without touching SQLite.

> **Note**: Exact `C411` and `V3X` URLs, Cardigann definitions, and auth field names will be filled into `trackers.json` when implementing Phase 3B with your active keys.

---

## 2. Automated Cross-Seeding (`ghcr.io/cross-seed/cross-seed:6`)

### 2.1 Compose & Volume Layout (`apps/media-management/src/docker-compose/cross-seed.yml`)
- Service `cross-seed`:
  - Image: `ghcr.io/cross-seed/cross-seed:6` (pin exact `6.x` release at implementation time).
  - `user: "${PUID:?err}:${PGID:?err}"` (cross-seed uses Docker `user:`, not `PUID`/`PGID` env vars).
  - `command: daemon`
  - `restart: unless-stopped`
  - Network: `media-management` static IP (e.g., `${MEDIA_MANAGEMENT_DOCKER_SUBNET:?err}.17`).
  - **CRITICAL Hardlink Mount Alignment**:
    - qBittorrent currently mounts `${DATA_FOLDER:?err}/torrents:/data` (verify exact paths in `qbittorrent.yml` & `categories.json`!).
    - `cross-seed` **must** mount `${DATA_FOLDER:?err}/torrents:/data` (identical container path on the same NFS `/data` filesystem) so `linkType: "hardlink"` creates zero-byte hardlinks without cross-device errors (`EXDEV`).
  - Volumes:
    - `${APPS_FOLDER:?err}/cross-seed:/config`
    - `${DATA_FOLDER:?err}/torrents:/data`

### 2.2 Host Directory Prep (`apps/media-management/infra/init.sh`)
- Add `/mnt/data/torrents/cross-seed` to `mkdir -p` so `linkDirs` exists with `nobody:nogroup` and `2777` permissions before container startup.

### 2.3 Seeded Configuration (`apps/media-management/apps/cross-seed/_setup/templates/config.js` + `init.sh`)
- Render `config.js` in `pre-start` (`alpine` container) or `post_start` via `/scripts/parse_file.sh`:
  - `torrentClients: ["qbittorrent:http://admin:admin!@${DOCKER_SUBNET}.10:${PORT_UI_QBITTORRENT}"]` *(or templated qBit credentials)*
  - `action: "inject"`, `linkType: "hardlink"`, `matchMode: "safe"` *(locked)*
  - `linkDirs: ["/data/cross-seed"]`
  - `delay: 30`, `searchCadence: "12days"`, `excludeRecentSearch: "2d"`, `minDataAge: "10m"`, `blocklist: true`
  - `includeEpisodes: true`, `includeNonVideos: false`
  - **Dynamic Private-Only `torznab` Feed Discovery**: Populate `torznab` dynamically from Prowlarr API (`GET /api/v1/indexer`) **filtered strictly to private trackers (`privacy == "private"`)** so `cross-seed` only cross-seeds to your enabled private trackers and **never** to public trackers.
- **qBittorrent Completion Webhook (Locked)**:
  - Configure qBittorrent "Run external program on torrent finished" -> `cross-seed` webhook endpoint `:2468/api/webhook` for instant private-tracker cross-seed matching on newly completed downloads.

---

## 3. TRaSH Profile Tuning (H.265 / HEVC) & Maintainerr Default Rules

### 3.1 Prefer Lighter H.265 / HEVC Over H.264 (`radarr*` & `sonarr*`)
- **Context**: TRaSH only blocks `x265 (HD)` (`-10000` in CF ID `23`) to avoid heavily compressed micro re-encodes of HD scene releases — not for TV compatibility (modern TVs/players decode HEVC natively, and the i5-14400 QSV iGPU handles any edge-case hardware transcode on `media-server`).
- **Planned Tuning**: Lift `x265 (HD)` in `apps/media-management/apps/{radarr,radarr4k,sonarr,sonarr4k}/_setup/sql/init.sql` from `-10000` to a modest positive preference (`+50`..`+200`) while keeping `LQ` / `FR LQ` blocked at `-10000` and preserving `QualityDefinitions` `MinSize` floors so clean HEVC encodes are preferred over larger H.264 releases without grabbing low-bitrate micro-rips.

### 3.2 Maintainerr Dry-Run Mode & Manual Cleanup (`apps/media-management/apps/maintainerr/_setup/`)
- **Decision Locked (Dry-Run + Explicit Manual Collection)**:
  - Automated detection rules (e.g., watched > 30–60d, stale unwatched > 120–180d, excluding `keep`-tagged items) run in **Dry-Run / Collection-Only mode** (`arrAction = DO_NOTHING`, `deleteAfterDays = null`) so Maintainerr surfaces cleanup candidates for review without ever auto-deleting.
  - A dedicated **manual "Leaving Soon" collection** (`useRules = false`) handles deletions + Seerr request resets **only** for items you explicitly add to it.
  - Seed idempotently via a Maintainerr REST API script (`sync_rules.sh`) that resolves Jellyfin's dynamic `libraryId` UUIDs via Maintainerr's media-server libraries API (zero hardcoded library IDs across full server resets).

---

## 4. Safe-HDD Persistence & Full-Reset Alignment

- **Media & Torrent Payloads (Tier B)**: All media, torrents, and cross-seed hardlinks live safely on NAS `/data/media` (`/mnt/data`).
- **Prowlarr, Radarr, Sonarr, Bazarr & `cross-seed` Configs (Tier A)**: Reseeded declaratively from `_setup/`.
- **Library & DBs (Locked — Zero Backups)**: **No backups** for `Radarr*`, `Sonarr*`, `Bazarr`, `Maintainerr`, `Prowlarr`, or `qBittorrent` — they are 100% reseeded from code and automatically re-sync existing media on `/data/media`.
