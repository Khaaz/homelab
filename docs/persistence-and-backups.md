# Persistence, Storage & Backups

Storage layout, 3-tier persistence model, NAS exports, and automated backup/restore mechanism.

> **Sources**: `apps/nas/infra/init.sh`, `apps/*/infra/proxmox.yml`, `src/app-bootstrap/backup_restore.sh`, and `.agents/plan/`.

---

## 1. Storage Architecture

The host separates disposable OS/VM disks from durable user data:

| Medium | Device / Mount | Lifecycle | Contents |
|---|---|---|---|
| **NVMe SSD (256 GB)** | Proxmox host root + VM root disks (`local-lvm`) | **Ephemeral** (wiped on bare-metal reinstall) | Proxmox VE, Alpine VM templates (`9000`, `9001`), VM root filesystems, live container DBs |
| **SATA HDD (8 TB)** | `pci_sata_mapping` -> `nas` VM (`/data`) | **Durable** (preserved across reinstalls) | Media library, user files, zone-isolated app data, and opt-in DB backups |

`apps/nas/infra/init.sh` identifies the single non-boot disk in `/dev/disk/by-id`, checks `blkid` before running `mkfs.ext4`, and mounts `/data` by UUID in `/etc/fstab` so existing `ext4` data is preserved across full server rebuilds.

---

## 2. Three-Tier Persistence Standard

| Tier | Description | Where State Lives | Examples |
|---|---|---|---|
| **Tier A** | Purely reseedable / stateless | Git + `global-config.toml` + `_setup/` (`init.sql`, templates, API scripts) | `dns`, `reverse-proxy` (SWAG/Authelia/Homer/DDNS), `dozzle`, `homarr`, `*arr`, `prowlarr`, `qbittorrent`, `bazarr`, `maintainerr`, `cross-seed`, `ops` (`zot`), `sandbox` |
| **Tier B** | File-native on durable storage | Direct plain files on `/data/{media,cloud,apps/<app>}` | Media files (`/data/media`), Nextcloud user files, Immich originals (`/data/cloud`), SilverBullet `.md` files (`Phase 5B`) |
| **Tier C** | Local NVMe DB + opt-in NAS backup/restore | Live DB on VM NVMe; periodic dumps to `/data/backups/{extern,intern}/<app>/` via `backup_restore.sh` | `jellyfin`, `seerr`, `yamtrack`, `nextcloud` (MariaDB), `immich` (PostgreSQL), `home-automation` *(Phase 4D/4E)* |

> **Constraint**: Live MariaDB, PostgreSQL, and heavy SQLite databases must stay on local VM NVMe rather than NFS (`all_squash`), avoiding file-locking and corruption issues.

---

## 3. NAS Exports (`apps/nas/infra/init.sh`)

`nas` (`10.10.32.30`) serves **NFSv4-only** (`vers2=n`, `vers3=n`, `vers4=y`) with `all_squash` (`anonuid=65534`, `anongid=65533` -> `nobody:nogroup`, `2777`) plus minimal Samba v2+ (`445/tcp`) shares for LAN clients.

| Path on HDD | Protocol | Allowed Sources | Mounted By (VM -> Path) | Purpose |
|---|---|---|---|---|
| `/data/apps/extern` | NFSv4 | `10.10.31.{11,13,15}` *(excludes `sandbox`)* | `media-server -> /mnt/apps-data` *(future `personal`, `sharing`)* | Extern-zone persistent app data |
| `/data/apps/intern` | NFSv4 | `10.10.32.{11,12,13}` | *(future `cloud`, `home-automation`)* | Intern-zone persistent app data |
| `/data/backups/extern` | NFSv4 | `10.10.31.{11,13,15}` *(excludes `sandbox`)* | `media-server -> /mnt/backups` (`/backups/{jellyfin,seerr,yamtrack}`) | Tier C backups for `extern` apps |
| `/data/backups/intern` | NFSv4 | `10.10.32.{11,12,13}` | *(future `cloud`, `home-automation`)* | Tier C backups for `intern` apps |
| `/data/media` | NFSv4 + Samba | `10.10.31.11` (`media-server`), `10.10.32.11` (`media-management`), `192.168.1.0/24` (LAN) | `media-management -> /mnt/data`, `media-server -> /mnt/data` | Torrents (`/torrents/cross-seed`), hardlinks, Movies/Series/Anime |
| `/data/cloud` | NFSv4 | `10.10.32.12` (`cloud` only) | `cloud` (`Phase 4E`) | Nextcloud data + Immich photos |
| `/data/share` | NFSv4 + Samba | `192.168.1.0/24` (LAN) | LAN clients | General-purpose LAN network share |

---

## 4. Shared Backup & Restore (`src/app-bootstrap/backup_restore.sh`)

Unified POSIX script for Tier C backup and first-boot restore:

```sh
/scripts/backup_restore.sh \
  --mode <backup|restore> \
  --type <sqlite|mariadb|postgres|tar> \
  --app <name> \
  --source <db-path-or-name> \
  [--retention 4]
```

- **Default state**: `backup_restore.sh` itself defaults to `BACKUP_ENABLED=false` unless enabled per stack; **`media-server` sets `BACKUP_ENABLED=true`** by default via `media-server-backup` ([backup.yml](file:///d:/dev/git/homelab/apps/media-server/src/docker-compose/backup.yml)) and pre-start restore hooks.
  - `--mode backup`: Writes timestamped dumps (`sqlite3 .backup`, `mariadb-dump | gzip`, `pg_dump | gzip`, or `tar -czf`) under `${BACKUP_ROOT:-/mnt/backups}/<app>/`, updates `latest.<ext>`, prunes archives beyond `--retention` (default `4`), and optionally notifies `BACKUP_WEBHOOK_URL` (`POST` JSON) on success.
  - `--mode restore`: Restores `latest.<ext>` only if the target file/DB/directory is absent or empty (runs `PRAGMA integrity_check` for SQLite and applies `PUID:PGID` ownership when set).

### Per-Stack Backup Schedule Policy

| Policy | Target Stacks / Services | Rationale |
|---|---|---|
| **None** *(Tier A)* | `dns`, `reverse-proxy`, `management`, `media-management` (`*arr`, `prowlarr`, `qbittorrent`, `bazarr`, `maintainerr`, `cross-seed`), `sandbox`, `ops` (`zot`) | 100% reseeded from git and `_setup/`; `*arr` re-indexes `/data/media` on boot |
| **Weekly** *(Active Tier C — `media-server-backup`, keep 4)* | `jellyfin` (Sun `03:15`), `seerr` (Sun `03:30`) | Preserves watch history, users, and request metadata on `/mnt/backups/{jellyfin,seerr}` |
| **Daily** *(Active Tier C — `media-server-backup`, keep 4)* | `yamtrack` (Daily `03:00`, live DB on NVMe) | Preserves tracking logs on `/mnt/backups/yamtrack`; live SQLite moved off NFS onto VM NVMe |
| **Daily** *(Opt-in Tier C — Phase 4D/4E)* | `nextcloud`, `immich`, `home-automation` | Preserves cloud DBs, photo DBs, and HA state |
