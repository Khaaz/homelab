# Phase 6 (Future / Hardware-Gated): TrueNAS Migration & Long-Term Expansions

**Goal**: Document future upgrades gated by extra hardware or later milestones — specifically migrating storage from the single-disk Alpine `nas` VM (`apps/nas`) to **TrueNAS SCALE** when multiple HDDs are added for ZFS redundancy.

---

## 1. Future Multi-HDD TrueNAS SCALE Migration (Replacing `apps/nas`)

Currently, the server has **one** 8 TB Seagate IronWolf SATA HDD passed through (`pci_sata_mapping`) to the lightweight Alpine `apps/nas` VM. When multiple HDDs are installed:

1. **Preserve the Exact NFSv4 Export Contract (Zero Downstream Breakage)**:
   - Keep the exact same VM IP (`10.10.32.30`, `INTERN` VLAN `32`, `order_tier: 2`), NFSv4 exports, and Samba shares so **zero** downstream app VMs (`cloud`, `media-management`, `media-server`, `home-automation`, `personal`) need mount changes:
     - `/mnt/<pool>/media` -> exported as `/media` (scoped to `media-server`, `media-management`, and LAN; `all_squash` `nobody:nogroup` `65534:65533`)
     - `/mnt/<pool>/cloud` -> exported as `/cloud` (scoped strictly to `cloud` VM)
     - `/mnt/<pool>/apps/{extern,intern}` -> exported as `/apps/{extern,intern}` (zone-isolated; `<app>` subfolders managed by each app VM)
     - `/mnt/<pool>/backups/{extern,intern}` -> exported as `/backups/{extern,intern}` (zone-isolated; `<app>` subfolders managed by each app VM)
     - `/mnt/<pool>/share` -> general LAN NAS share (NFS + Samba `[share]`/`[media]`)
2. **Proxmox Host & VM Changes**:
   - Pass through either an **HBA controller** (ideal) or multiple `pci_sata_mapping` / VirtIO-SCSI raw disks to the `truenas` VM (`kernel: standard`, `8`–`16` GB RAM recommended for ZFS ARC).
   - Boot/manage TrueNAS SCALE declaratively via Terraform VM creation + TrueNAS REST/WebSocket API or config backup restore (`truenas-config.tar` saved off-box / gitignored secrets) to preserve the zero-manual-setup philosophy as much as possible.
3. **Data Migration**:
   - Replicate data from the single 8 TB `ext4` disk -> new ZFS pool (mirror / RAIDZ) -> verify mounts on all consumer VMs -> retire `apps/nas/infra/init.sh`.

---

## 2. Other Deferred Phase 6 Items

- **Home Assistant Advanced IoT**: Wall-mounted management kiosk mode tablet/screen, **ESPHome** nodes, and optional Zigbee/Thread USB coordinator + **Zigbee2MQTT** / **Mosquitto** (`apps/home-automation`).
- **Dedicated LAN Management VM (`lan-mgmt`)**: Optional minimal non-Docker Alpine VM (reachable only via `jump`) to isolate manual home-LAN scripts, diagnostic packages, and SSH keys (e.g. Raspberry Pi, ISP/FAI or UniFi router, connected LAN devices) from `jump` if separating those duties becomes worthwhile later.
- **Autonomous Monitoring Agents (`apps/harness` Stage 2)**: Scheduled autonomous health/log-triage agents inside `apps/harness` using the read-only Dozzle `/api/mcp` + `homelab-debug` boundary to summarize anomalies and send alerts.
- **Additional Storage Hardware**: Update Proxmox memory allocation across VMs if RAM is expanded beyond 32 GB to accommodate TrueNAS ZFS ARC alongside `apps/cloud` and `apps/harness`.

---

## 3. Future Tooling & Seeding Refactors

- **Declarative Arr Profile/CF Sync (`Recyclarr` / `Configarr`) + Major Version Bumps**: Replace the large raw SQLite dumps (`apps/media-management/apps/{radarr,radarr4k,sonarr,sonarr4k}/_setup/sql/init.sql`) with API-driven TRaSH sync (including upcoming major bumps such as **Sonarr v5**), removing the need for Ansible's first-boot double-cycle hack (`setup.playbook.yml`).
- **Shared Bootstrap Base Image (`homelab-bootstrap` in `zot`)**: Pre-build a minimal Alpine image containing `envsubst`, `sqlite3`, `curl`, and `jq` (hosted in Phase 4C `apps/ops` `zot`) so `*-pre-start` and cron sidecars stop running `apk add` / `apt-get` at runtime.
- **Python `tomllib` Config Parser**: Replace the custom bash regex parser (`src/environment/generate-env/config_parser.sh` and `strip_comment.sh`) with Python `tomllib` (standard library in Debian 13 Python 3.13) to handle quoted/special characters natively.
- **Local Uncommitted Code Deployment (`--local` for `redeploy` / `setup`)**: Extend `iac/ansible/playbooks/vm/tasks/sync-app-files.yml` with an optional `--local` mode that tars local `src/app-bootstrap/`, `src/compose/`, `apps/<vm>/`, `apps/*/infra/proxmox.yml`, and `apps/*/config/networking.env.default` from the controller to `jump:/tmp/...` and lets Ansible `unarchive` onto `<vm>` instead of `git clone`—allowing WIP testing without pushing commits to GitHub.
