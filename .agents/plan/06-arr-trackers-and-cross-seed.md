# Phase 3B: Arr Stack — Dynamic French Trackers & Cross-Seeding

**Goal**: Clean out dead/legacy public trackers in `media-management`, manage all public and private French trackers (**`C411`**, **`V3X`**) from **one unified declarative config file** synced via Prowlarr's **`/api/v1/indexer`** REST API on every redeploy (zero SQL edits needed to add/edit/remove trackers), and deploy automated **`cross-seed`** with zero-space hardlinks.

---

## 1. Tracker Cleanup & Unified Config-Driven Sync (`trackers.json`)

### 1.1 Remove Dead Legacy Trackers (Keep Working Public Ones)
- **Locked**: Remove **dead/broken** public trackers (`Torrent9`, `LimeTorrents`, `BitSearch`, `EZTV`, `kickasstorrents.ws`, `cpasbien clone`, `OxTorrent`, `ZkTorrent`, `Internet Archive`, `Torlock`), while **keeping working public trackers** (`1337x`, `The Pirate Bay`, etc.) in:
  - `apps/media-management/apps/prowlarr/_setup/sql/init.sql` (clean static app/download-client plumbing only; indexer definitions move to the unified tracker config below)
  - `apps/media-management/apps/radarr/_setup/sql/init.sql` (`Indexers`)
  - `apps/media-management/apps/radarr4k/_setup/sql/init.sql` (`Indexers`)
  - `apps/media-management/apps/sonarr/_setup/sql/init.sql` (`Indexers`)
  - `apps/media-management/apps/sonarr4k/_setup/sql/init.sql` (`Indexers`)

### 1.2 Dynamic Tracker Credentials in `config/global-config.default.toml`
Under `[media-management]`, define optional private tracker credential variables (empty string `""` = tracker automatically skipped/removed):
- `C411_API_KEY=""` (plus `C411_BASE_URL` default/override if needed)
- `V3X_PASSKEY=""` (or `V3X_API_KEY=""`, plus `V3X_BASE_URL` default/override)
- Keep `SHAREWOOD_PASSKEY=""` *(optional/legacy toggle if present)*

Update `apps/media-management/config/app-config.template.toml` and `prowlarr.yml` to export these variables cleanly.

### 1.3 Single Unified `trackers` Config + Prowlarr `/api/v1/indexer` Sync
Instead of editing raw SQL or maintaining one file per tracker:
1. **Single Trackers Config (`apps/media-management/apps/prowlarr/_setup/templates/trackers.json`)**:
   - **One unified JSON file** declaring every managed public and private tracker (e.g., `1337x`, `The Pirate Bay`, `C411`, `V3X`), including `name`, `definition`/`implementation`, `baseUrl`, credential placeholder (`${C411_API_KEY}`, `${V3X_PASSKEY}`), `requires_key: true|false`, `flaresolverr_tag`, and `priority`.
   - Any required custom Cardigann definitions for `C411` or `V3X` are placed in `apps/media-management/apps/prowlarr/Definitions/Custom/` (mounted to `/config/Definitions/Custom/`).
2. **Idempotent Redeploy Reconciliation (`apps/media-management/apps/prowlarr/_setup/bash/sync_trackers.sh`)**:
   - Runs in `prowlarr` `post_start` (after rendering `trackers.json` via `/scripts/parse_file.sh` and polling `http://127.0.0.1:${PORT_UI_PROWLARR}/api/v1/health` with `X-Api-Key: ${API_KEY_PROWLARR}`).
   - Reconciles `trackers.json` against **`/api/v1/indexer`** and **`/api/v1/indexer/schema`**:
     - **Add / Update (`POST` / `PUT /api/v1/indexer`)**: Creates missing enabled trackers or updates changed URLs/keys/tags in place.
     - **Key-Gated Skip / Remove (`DELETE /api/v1/indexer/{id}`)**: Any entry marked `requires_key: true` whose rendered key is empty — or any previously managed tracker removed from `trackers.json` — is cleanly omitted/deleted so no broken indexer triggers health warnings.
     - **Auto-Sync to Arr Apps (`POST /api/v1/command` -> `ApplicationIndexerSync`)**: Pushes the updated indexer set directly to `Radarr`, `Radarr4K`, `Sonarr`, and `Sonarr4K`.
   - **IaC Redeploy Workflow**: Editing `trackers.json` or updating keys in `global-config.toml` and running a normal IaC VM redeploy (`4-2.setup_vm.sh` / `redeploy_app.sh` -> pull repo + restart containers) automatically reconciles all trackers without touching SQLite.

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

## 3. Safe-HDD Persistence & Full-Reset Alignment

- **Media & Torrent Payloads (Tier B)**: All media, torrents, and cross-seed hardlinks live safely on NAS `/data/media` (`/mnt/data`).
- **Prowlarr, Radarr, Sonarr, Bazarr & `cross-seed` Configs (Tier A)**: Reseeded declaratively from `_setup/`.
- **Library & DBs (Locked — Zero Backups)**: **No backups** for `Radarr*`, `Sonarr*`, `Bazarr`, `Maintainerr`, `Prowlarr`, or `qBittorrent` — they are 100% reseeded from code and automatically re-sync existing media on `/data/media`.
