# 09 (For After / Long-Term): Hardware-Gated Migrations & Refactors

> **Status**: **For After / Long-Term** — Items gated by future hardware upgrades, upstream releases, or optional engineering refactors.

---

## 1. Multi-HDD TrueNAS SCALE Migration (Replacing `apps/nas`)

Currently, the server uses **one** 8 TB Seagate IronWolf SATA HDD passed through (`pci_sata_mapping`) to Alpine `apps/nas`. When multiple HDDs are added for ZFS redundancy:

1. **Preserve the exact NFSv4/SMB export contract** (zero downstream VM mount changes):
   - VM IP `10.10.32.30` (`INTERN` VLAN `32`, `order_tier: 2`).
   - `/media` (scoped to `media-server`, `media-management`, LAN; `all_squash` `65534:65533`).
   - `/cloud` (scoped strictly to `cloud`).
   - `/apps/{extern,intern}` and `/backups/{extern,intern}` (zone-isolated).
   - `/share` (general LAN NAS share).
2. **Host & VM Changes**: Pass through an HBA controller (preferred) or multiple SATA/VirtIO-SCSI disks to `truenas` (`kernel: standard`, `8`–`16` GB RAM for ZFS ARC; revisit host RAM allocation if upgrading past 32 GB). Automate setup via Terraform + TrueNAS API / off-box config backup restore.
3. **Migration**: Replicate single 8 TB `ext4` data -> new ZFS pool -> verify consumer mounts -> retire `apps/nas/infra/init.sh`.

---

## 2. Other Deferred Expansions

- **Home Assistant Advanced IoT**: Wall-mounted kiosk tablet/screen, **ESPHome** nodes, optional Zigbee/Thread USB coordinator + **Zigbee2MQTT** / **Mosquitto** / **Matter Server** (`apps/home-automation`).
- **Dedicated LAN Management VM (`lan-mgmt`)**: Optional minimal non-Docker Alpine VM (reachable only via `jump`) if separating manual home-LAN admin scripts/keys from `jump` becomes worthwhile.
- **Immich Machine Learning (`immich-machine-learning` + `model-cache`)**: Optional future addition to `apps/cloud` if smart search / facial recognition ML is desired later.
- **Seerr Native Authelia OIDC**: Switch `apps/media-server` `seerr` from Jellyfin auth to native Authelia OIDC once upstream [`seerr-team/seerr#2715`](https://github.com/seerr-team/seerr/pull/2715) ([Milestone 9](https://github.com/seerr-team/seerr/milestone/9)) releases (Authelia `seerr` / `seerr-external` clients and secrets are already pre-seeded).

---

## 3. Future Tooling & Seeding Refactors

- **Declarative Arr Profile/CF Sync (`Recyclarr` / `Configarr`) + Major Version Bumps**: Replace large raw SQLite dumps (`apps/media-management/apps/{radarr,radarr4k,sonarr,sonarr4k}/_setup/sql/init.sql`) with API-driven TRaSH sync (including upcoming bumps such as **Sonarr v5**), removing the need for Ansible's first-boot double-cycle hack (`setup.playbook.yml`).
- **Shared Bootstrap Base Image (`homelab-bootstrap` in `zot`)**: Pre-build a minimal Alpine image with `envsubst`, `sqlite3`, `curl`, and `jq` (hosted in `apps/ops` `zot`) so `*-pre-start` and cron sidecars stop installing packages at runtime.
- **Python `tomllib` Config Parser**: Replace the custom bash regex parser (`src/environment/generate-env/config_parser.sh` and `strip_comment.sh`) with Python `tomllib` (stdlib in Debian 13 Python 3.13).
- **Local Uncommitted Code Deployment (`--local` flag)**: Extend `iac/ansible/playbooks/vm/tasks/sync-app-files.yml` with an optional `--local` mode that tars local repo files to `jump:/tmp/...` and lets Ansible `unarchive` onto `<vm>` instead of `git clone` for WIP testing without pushing to GitHub.
