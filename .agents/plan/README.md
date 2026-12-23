# Homelab Master Plan

> **Status**: **In Progress** — Core tooling, IaC, Debian `13.8` Preseed + Proxmox VE `9` playbooks, active Docker stack upgrades, Tailscale (`vpn`), `cloud` (base + OIDC), and `home-automation` (base + OIDC) are implemented. **Immediate next steps**: finish local testing (`media-server` + Moonfin export + TV setup, `cloud`, `home-automation`), finish Debian `13.8` Preseed + Proxmox VE `9` testing on Vagrant, complete documentation & the interactive local architecture website, then execute the full bare-metal reinstall and the `sandbox` / `ops` / `management` / `harness` wave.
> **Context**: Load [AGENTS.md](../../AGENTS.md) and `.agents/*.md` before executing any plan.
> **Open Questions & Decisions**: Track remaining choices (`Q1`, `Q7`–`Q16`) in [questions-and-decisions.md](questions-and-decisions.md).

---

## 0. Core Architectural Principles

1. **"Safe HDD + Reseed Everything Else"** — the server can be wiped and reinstalled automatically from scratch:
   - **NVMe SSD (Host + VM Root Disks)**: Ephemeral — recreated automatically via `preseed` -> Proxmox -> Packer -> Terraform -> Ansible -> `_setup/`.
   - **8 TB NAS HDD (`/data/{apps/{extern,intern},media,cloud,backups/{extern,intern},share}`)**: Durable storage preserved across wipes (`apps/nas/infra/init.sh` skips formatting existing `ext4` via `blkid`). `/apps` and `/backups` are zone-isolated (`extern`/`intern`), `/media` and `/cloud` are scoped to their owning VMs, and `/share` is the LAN NAS share.
   - **3-Tier Persistence Standard**:
     1. **Tier A (Purely Reseedable / Stateless — Preferred)**: 100% recreated from git + `global-config.toml` + `_setup/`.
     2. **Tier B (File-Native on Safe HDD)**: Plain user files directly on `/data/{media,cloud,apps/<app>}`.
     3. **Tier C (Local NVMe DB + Opt-In NAS Backup/Restore)**: Live DBs stay on local VM NVMe (never live MariaDB/Postgres/heavy SQLite over NFS `all_squash`). Opt-in dumps (`BACKUP_ENABLED=false` default) go to `/data/backups/{extern,intern}/<app>/` with first-boot auto-restore.
2. **Strict Authelia Single-Gate Auth**:
   - Every web-facing service must support **native OIDC** (Authelia) or **disable built-in auth / trust ForwardAuth** behind SWAG + Authelia. Software forcing its own non-OIDC login is disqualified.
3. **Config-as-Code / Zero Manual UI Setup**:
   - Settings, OIDC/auth, integrations, routes, and catalogs are declared in code (env vars, config templates, SQL/API seeds, CLI) with zero manual UI clicks after a reset.

---

## 1. Completed Work (Summary)

Detailed plans for completed work have been removed. Summary of what is already built and/or verified:

- **Repository & Folder Cleanup**: Removed `apps/vault` and `apps/vscode-server`; merged `apps/immich` into `apps/cloud` (`INTERN` VLAN `32`); consolidated `apps/notes` and `apps/whiteboard` into `apps/personal` (`EXTERN` VLAN `31`); scaffolded `apps/sharing`, `apps/ops`, and `apps/harness`; removed `zone2` from `apps/sandbox`.
- **Tooling & IaC Upgrades**: Control container pinned to `debian:13.8-slim` (fixed `requirements.txt` & `pipx` injection for `proxmoxer`/`requests`); upgraded Ansible (`community.general >=14.1.0`, `community.proxmox >=2.1.0`), Terraform (`bpg/proxmox 0.125.2`), Packer Alpine `3.25.0` templates (`9000` `virt` / `9001` `standard`), Go `minica`, explicit `vm_id`s, unified `environment/homelab` ops CLI, `infra/init/create_dirs.sh` + Terraform cloud-init `init_scripts` transfer, zone-isolated NAS exports (`/data/{apps,backups}/{extern,intern}`, scoped `/media` and `/cloud`), and shared opt-in `src/app-bootstrap/backup_restore.sh`.
- **Debian `13.8` Preseed & Proxmox VE `9` Code**: Updated `preseed/` ISO builder and templates (`trixie`, OpenSSH drop-in, fixed paths/`reset_server.sh`) and Proxmox playbooks `1..6` (`proxmox-archive-keyring-trixie.gpg`, deb822 repo cleanup, `KbdInteractiveAuthentication`, `vfio_virqfd` removal, `VM.Monitor` -> `VM.GuestAgent.Audit`, `0600` env files, nag patch). *(Runtime testing pending in [01-testing-and-rollout.md](01-testing-and-rollout.md).)*
- **Active Docker Stacks Upgraded (Dec 2026)**:
  - `reverse-proxy`: `SWAG 5.11.0`, `Authelia 4.39.28` (`claims_policies`), `Homer v26.12.1`, `ddns-updater v2.10.0`, Go `minica`.
  - `management`: Replaced Portainer across all VMs with **Dozzle `v11.6.3` (+ `dozzle-agent :7007`, `DOZZLE_ENABLE_ACTIONS=true`, `DOZZLE_ENABLE_MCP=true`)**; upgraded `Homarr v2.16.0` SQLite seeds.
  - `dns`: `AdGuard Home v1.0.2` (11 curated filter lists, `12h` auto-refresh, `cache_optimistic: true`, DoH/Private Relay canary `user_rules.txt`) + switched `mvance/unbound` -> `madnuttah/unbound:1.26.3-0`.
  - `media-management`: `Gluetun v3.41.3` (WireGuard), `qBittorrent 5.3.1`, `Prowlarr 3.1.0` (removed dead static indexers, added `trackers.json` catalog + `PROWLARR_TRACKERS` + `/api/v1/indexer` `sync_trackers.sh`), `FlareSolverr v3.5.2`, `Radarr 7.0.3` / `Sonarr 4.0.20` / `Bazarr 1.6.3` + 4K counterparts (HDR10-preferred, non-DV-only, non-TrueHD, `x265 (HD)` tuned), `Maintainerr 3.34.0` (dry-run `DO_NOTHING` review rules + manual "Leaving Soon" collections), `cross-seed 6.13.10`.
  - `media-server`: `Jellyfin 12.4` (`Buco7854/jellyfin-plugin-sso`, auto-seeded `Moonbase` plugin + `moonbase.xml`, `Merge Versions`, SWAG `/moonfin` proxy), `Seerr v3.5.2` (`trustProxy: true`, pre-seeded Authelia OIDC clients awaiting upstream PR `#2715`), `Yamtrack 0.26.3` + `Redis 8.4.10-alpine`, `media-server-backup` cron sidecar. *(Plex `.disabled` frozen legacy.)*
  - `vpn`: `Tailscale v1.106.6` subnet router + Split DNS preserving local-LAN entry flow (`--snat-subnet-routes=false`, `100.64.0.0/10` firewall/DNAT rules, OAuth client config).
  - `cloud` (base): Unified `apps/cloud` (`INTERN` VLAN `32`, internal-only, `admin` + `family`) with `Nextcloud 35.0.4` (`nextcloud_html` volume) + `Euro-Office v9.3.10` (`eurooffice 11.0.7`) + `Immich v3.4.2` + `VectorChord` (no ML), Authelia OIDC, and Tier C DB backup hooks.
  - `home-automation` (base): `Home Assistant 2026.12.2` (`INTERN` VLAN `32`, internal-only, `admin` + `family`) with `hass-oidc-auth v1.4.0`, automated `/api/onboarding/*`, SWAG WebSocket proxy, and Tier C backup hooks.
- **Verified So Far**:
  - `media-management`: All 13 containers verified healthy locally.
  - `nas`: Samba SMB (`192.168.1.200:445`) verified live.
  - `firewall-srv`: Live `nftables` updated via Ansible (`10.10.32.11` -> `10.10.31.11:{8096,5056}`).
  - `media-server` iGPU: Intel QSV/VAAPI/OpenCL (`/dev/dri/renderD129`) verified live.
  - `dns`: Accepted OK (live smoke check on reinstall).
  - `cloud` & `home-automation`: Base setups and Authelia OIDC verified locally.
  - `environment/homelab` CLI: `setup` and `refresh-networking` tested against `firewall-srv`.

---

## 2. Active Roadmap (Remaining Work)

| Bucket | Plan | Scope |
|---|---|---|
| **Immediate** | [01-testing-and-rollout.md](01-testing-and-rollout.md) | Finish local `media-server` test, Moonfin config export & TV setup; finish testing `cloud` & `home-automation`; finish Debian `13.8` Preseed + Proxmox VE `9` Vagrant test; full bare-metal reinstall & live smoke tests. |
| **Documentation & Site** | [02-documentation-and-architecture-site.md](02-documentation-and-architecture-site.md) | Unified per-app README template (`Q1`), root/sub-README & `docs/*.md` overhaul, and **interactive local architecture website** dynamically parsing `proxmox.yml`, `nftable.conf`, `interfaces.j2`, Docker Compose, DNS & SWAG configs. |
| **Next Steps** | [03-sandbox-sbx-cli.md](03-sandbox-sbx-cli.md) | Build & test **`sbx` CLI** mini-PaaS on `apps/sandbox` (CLI-only, `--config` TOML + `--env-file`, Traefik auto-routing) — last missing utility piece. |
| **Next Steps** | [04-ops-registry-and-redeploy.md](04-ops-registry-and-redeploy.md) | Enable **`apps/ops`** (Tier 2): `zot` private Docker registry (Tier A, no backups) + SWAG HMAC-SHA256 webhook triggering allowlisted redeploys. |
| **Next Steps** | [05-management-monitoring-and-notifications.md](05-management-monitoring-and-notifications.md) | Expand **`apps/management`**: centralized notification hub (`Q8`, Discord first / extensible), Dozzle live alerting & MCP boundary, uptime/metrics (`Q7`: Gatus/Beszel), release watcher (`Q9`), and security CVE feed watcher (`Q10`). |
| **Next Steps** | [06-harness-agents-and-second-brain.md](06-harness-agents-and-second-brain.md) | Enable **`apps/harness`** (`JAIL` VLAN `33`): read-only Dozzle MCP + `agent-ro` debug gateway -> long-lasting autonomous agents -> persistent second brain & personal assistant. |
| **Final Main Phase** | [07-homogenization-audit-and-final-bump.md](07-homogenization-audit-and-final-bump.md) | Repo-wide uniformity audit (compose/app structure, local env/tooling, NFS vs local `_data` & backups, init scripts, `nftables`, logical IPs/ports & `vm_id`s), full end-to-end check, and final version bump to latest stable. |
| **For After** | [08-later-personal-and-sharing-apps.md](08-later-personal-and-sharing-apps.md) | Deferred user apps: **`apps/personal`** (`Q11`–`Q14`: Notes/Todo, Bookmarks, Recipes, Whiteboard) and **`apps/sharing`** (`Q15`–`Q16`: File Transfer, URL Shortener). |
| **For After** | [09-future-hardware-and-refactors.md](09-future-hardware-and-refactors.md) | Long-term items: TrueNAS SCALE multi-HDD migration, HA kiosk/ESPHome/Zigbee, optional `lan-mgmt`, Recyclarr/Configarr + Sonarr v5, `homelab-bootstrap` image, Python `tomllib`, `--local` deploy mode, Seerr native OIDC (`#2715`). |

---

## 3. Confirmed Decisions Log

| Area | Decision |
|---|---|
| **Host OS & Hypervisor** | Full bare-metal reinstall using Debian `13.8.0 (trixie)` Preseed + Proxmox VE `9` playbooks (`nas` 8 TB `ext4` HDD preserved by `blkid` guard). Validate on a local Vagrant VM first. |
| **VM Zones** | `apps/cloud` & `apps/home-automation` on `INTERN` (VLAN `32`, internal-only, `admin` + `family`); `apps/personal`, `apps/sharing`, `apps/sandbox`, `apps/media-server` on `EXTERN` (VLAN `31`); `apps/harness` on `JAIL` (VLAN `33`). |
| **`jump` vs `management` vs `ops`** | `jump` = human full admin only; `management` = observability, monitoring, watchers & central notifications; `ops` = automation, `zot` private registry & allowlisted redeploy gateway. |
| **Auth & Config-as-Code** | Strict Authelia single-gate (native OIDC or auth-disabled/ForwardAuth only) + 100% Config-as-Code (zero manual UI clicks). |
| **Jellyfin & Media** | Jellyfin `12.4` + `Buco7854/jellyfin-plugin-sso` + `Moonbase` + `Merge Versions`; separate 4K Arr stack + `-4k` folders; HDR10-preferred (avoid DV-only and TrueHD); WireGuard Gluetun; `cross-seed` hardlinks; Prowlarr `trackers.json` API v1 sync; Maintainerr dry-run rules; Plex `.disabled` frozen. |
| **Portainer -> Dozzle** | Dozzle `v11.6.3` + `dozzle-agent` (`:7007`), `DOZZLE_ENABLE_ACTIONS=true`, `DOZZLE_AUTH_PROVIDER=forward-proxy`, `DOZZLE_ENABLE_MCP=true`. |
| **Unbound & AdGuard** | `madnuttah/unbound-docker` (`chroot: ""`) + AdGuard Home `v1.0.2` with 11 filter lists and canary bypass rules. |
| **Safe-HDD & Backups** | Shared `backup_restore.sh` (`BACKUP_ENABLED=false` default) + zone-isolated `/data/{apps,backups}/{extern,intern}`. None: Arr; Weekly: Jellyfin/Seerr; Daily: Yamtrack/Nextcloud/Immich/HA. |
| **Cloud Office & Local Testing** | Euro-Office (`v9.3.10` + `eurooffice` `11.0.7`) alongside Nextcloud `35.0.4` (`nextcloud_html` volume) + Immich `v3.4.2` (no ML). `local.override` + local `apps/dns` Unbound enable full local Docker Desktop testing without affecting `--proxmox`. |
| **`apps/sandbox` Deployer** | `sbx` CLI only (Dozzle handles visual logs/restarts; no separate deployer Web GUI). |
| **LAN Access Policy** | HA: strict per-device IP/port-allowlisted outbound HA -> LAN only (no port `22`, no blanket `192.168.1.0/24`, zero LAN -> HA ingress). Manual LAN admin remains in `jump` (outbound-only via key SSH, with clearly separated scripts and commented packages: `global` vs `proxmox`/homelab vs `lan`); dedicated `lan-mgmt` deferred to [09-future-hardware-and-refactors.md](09-future-hardware-and-refactors.md). |
| **Tailscale Entry Flow** | Clients keep `100.64.0.0/10` source IPs (`--snat-subnet-routes=false`) and follow the exact LAN entry flow (`jump` SSH, AdGuard -> SWAG + Authelia). |

---

## 4. VM & Apps Inventory

| VM Folder | Tier / Zone | Services Inside | Status |
|---|---|---|---|
| `firewall-gw`, `firewall-mgmt`, `firewall-srv` | Tier 0–1 / Core | Alpine `nftables` firewalls | Active (`firewall-srv` updated live) |
| `dns` | Tier 1 / Core | AdGuard Home `v1.0.2`, `madnuttah/unbound` | Active (accepted OK; live check on reinstall) |
| `jump` | Tier 2 / `MGMT` | Human-only SSH bastion (`environment/homelab` CLI) | Active |
| `nas` | Tier 2 / `INTERN` (32) | Single-HDD Alpine NFSv4/Samba (`-> TrueNAS later`) | Active (SMB verified live) |
| `reverse-proxy` | Tier 2 / Trunk | SWAG `5.11.0`, Authelia `4.39.28`, `minica`, Homer, `ddns-updater` | Active (OIDC live test on reinstall) |
| `management` | Tier 2 / `MGMT` | Dozzle + MCP, Homarr v2; *(Next: Notification Hub, Gatus/Beszel, Watchers)* | Active (live test on reinstall + [05](05-management-monitoring-and-notifications.md)) |
| `vpn` | Tier 2 / `vmbr4` | Tailscale Subnet Router + Split DNS | Active (code done; live test on reinstall) |
| `ops` | Tier 2 / `MGMT` | `zot` Docker Registry, SWAG HMAC Webhook Redeploy Gateway | Next ([04](04-ops-registry-and-redeploy.md)) |
| `media-management` | Tier 3 / `INTERN` (32) | Gluetun (WireGuard), qBittorrent, Prowlarr (`trackers.json`), FlareSolverr, Radarr/4K, Sonarr/4K, Bazarr/4K, Maintainerr v3, `cross-seed` | Active (verified locally) |
| `media-server` | Tier 3 / `EXTERN` (31) | Jellyfin `12.4` (+ Moonfin + `Buco7854` + `Merge Versions`), Seerr v3, Yamtrack *(Plex frozen)* | Active (iGPU live; **local/Moonfin/TV test next**) |
| `home-automation` | Tier 3 / `INTERN` (32) | Home Assistant `2026.12.2` (`hass-oidc-auth` `v1.4.0`, Hue, Xiaomi Home, Ulanzi TC001) | Active (base/OIDC local; **finish testing**) |
| `cloud` | Tier 3 / `INTERN` (32) | Nextcloud `35.0.4` + Euro-Office `v9.3.10`, Immich `v3.4.2` (no ML) | Active (base/OIDC local; **finish testing**) |
| `sandbox` | Tier 3 / `EXTERN` (31) | Traefik v3 + `sbx` CLI mini-PaaS (`sandbox1`/`sandbox2` examples) | Active (**`sbx` build/test next** — [03](03-sandbox-sbx-cli.md)) |
| `harness` | Tier 3 / `JAIL` (33) | Agent Gateway (Dozzle MCP + `agent-ro`) -> autonomous agents -> second brain | Next ([06](06-harness-agents-and-second-brain.md)) |
| `personal` | Tier 3 / `EXTERN` (31) | Notes & Todo (`Q11`), Bookmarks (`Q12`), Recipes (`Q13`), Whiteboard (`Q14`) | For after ([08](08-later-personal-and-sharing-apps.md)) |
| `sharing` | Tier 3 / `EXTERN` (31) | File/Media Transfer (`Q15`), URL Shortener (`Q16`) | For after ([08](08-later-personal-and-sharing-apps.md)) |
