# Homelab Master Plan

> **Status**: **In Progress** — **Phase 0, 1A–1C, 3A–3C, 4A, 4D & 4E** complete in code; **`media-management`, `cloud` (Nextcloud + Euro-Office + Immich), `home-automation` (Home Assistant), `dns` (AdGuard + Unbound), and `reverse-proxy` (SWAG + Authelia OIDC) verified locally**, `nas` SMB & `firewall-srv` verified live. **Immediate next step**: finish local **`media-server`** Moonfin settings export, build/test **`sandbox` (`sbx`)**, then **local Vagrant Debian 13.8 Preseed + Proxmox VE 9 walkthrough**, **full bare-metal reinstall**, and the **post-reinstall `ops` + `management` + `harness` wave**.
> **Context**: Load [AGENTS.md](../../AGENTS.md) and `.agents/*.md` before executing any phase.
> **Open Questions & Decisions**: Resolve remaining open choices (`Q1` in Phase 2; `Q7`–`Q16` in Phase 5 / post-reinstall wave) in [questions-and-decisions.md](questions-and-decisions.md) as we reach each phase.

---

## 0. Core Architectural Philosophy ("Safe HDD + Reseed", Single Auth Gate & Config-as-Code)

Every sub-plan and software choice follows three strict rules:

1. **"Safe HDD + Reseed Everything Else"** — so the entire server can be **wiped and reinstalled automatically from scratch**:
   - **NVMe SSD (Host + VM Root Disks)**: Ephemeral — everything here must be recreated automatically by `preseed` -> Proxmox -> Packer -> Terraform -> Ansible -> `_setup/`.
   - **8 TB NAS HDD (`/data/{apps/{extern,intern},media,cloud,backups/{extern,intern},share}`)**: The **"safe" storage** preserved across wipes (`apps/nas/infra/init.sh` skips formatting existing `ext4`). `/apps` and `/backups` are zone-isolated (`extern`/`intern`), `/media` and `/cloud` are scoped strictly to their owning VMs, and `/share` acts as the real LAN NAS share.
   - **3-Tier Persistence Standard**:
     1. **Tier A (Purely Reseedable / Stateless — Preferred)**: Recreated 100% from git + `global-config.toml` + `_setup/`.
     2. **Tier B (File-Native on Safe HDD)**: User files live directly on `/data/{media,cloud,apps/<app>}` with zero DB restore needed.
     3. **Tier C (Local NVMe DB + Opt-In NAS Backup/Restore)**: Live DBs stay on fast local VM NVMe (never run live MariaDB/Postgres/heavy SQLite over NFS `all_squash`), while opt-in dumps (`BACKUP_ENABLED=false` default) go to zone-isolated `/data/backups/{extern,intern}/<app>/` (with `<app>` subfolders managed by each app VM's `infra/init.sh`) and a first-boot hook auto-restores the latest backup if present.
2. **Strict Authelia Single-Gate Auth Standard**:
   - Every web-facing service MUST either support **native OIDC** (Authelia) **OR** **disable built-in auth / trust ForwardAuth** behind SWAG + Authelia. Software forcing a non-OIDC login is disqualified.
3. **Config-as-Code / Zero Manual UI Configuration**:
   - Every service's settings, auth/OIDC, integrations, routes, and watchlists MUST be declared in code (env vars, config templates, CLI, or idempotent `_setup/` seeds) — never manual UI actions that must be redone after a wipe/reinstall.

---

## 0.5 Current Verification & Readiness Snapshot

| State | Component / Item | Notes |
|---|---|---|
| **Verified / Accepted OK** | **`media-management`** | All 13 containers verified healthy locally (`gluetun` WireGuard, `qbittorrent`, `prowlarr` 3.1.0 + `sync_trackers.sh` 6 indexers, `cross-seed` private discovery, `radarr`/`sonarr`/`bazarr` + 4K counterparts, `flaresolverr`, `maintainerr`, `mm-dozzle-agent`, `infra/init/create_dirs.sh`). |
| **Verified / Accepted OK** | **`nas`** | Samba SMB share (`192.168.1.200:445`) confirmed working after switching Windows Wi-Fi profile from `Public` to `Private`. |
| **Verified / Accepted OK** | **`firewall-srv`** | Live `nftables` updated via Ansible (`10.10.32.11` -> `10.10.31.11:{8096,5056}`). |
| **Verified / Accepted OK** | **`dns` (AdGuard / Unbound)** | Changes from Phase 1C/3C accepted as OK; live smoke-test deferred to full rollout. |
| **Verified / Accepted OK** | **Ops CLI (`environment/homelab`)** | Unified `provision`, `setup`, `redeploy`, `restart`, `refresh-networking` commands implemented and `setup`/`networking` tested against `firewall-srv`. |
| **Verified Live (Hardware)** | **`media-server` iGPU** | Intel QSV / VAAPI / OpenCL (`i915` GuC/HuC, `/dev/dri/renderD129`) verified inside live Jellyfin container. |
| **Deferred to Full Reinstall** | **`vpn` (Tailscale)** | Implemented in code (Phase 4A); wait for real VM in full reinstall to verify subnet routing & split DNS. |
| **Deferred to Full Reinstall** | **`management` (Dozzle + Homarr)** | Replaced Portainer in code (Phase 1C); wait for full live setup to verify Dozzle agents, actions, MCP, and Homarr v2. |
| **Deferred to Full Reinstall** | **`reverse-proxy` OIDC / live rollout** | Live end-to-end Authelia OIDC login tests, `terraform validate`/`plan` (including new `init_scripts` cloud-init transfer), and live deploy of latest `media-management`/`media-server` commits. |
| **Next / Pending** | **Staged Rollout** | 1) Local `media-server` test -> 2) Local Vagrant Debian 13.8 Preseed + Proxmox VE 9 walkthrough (+ docs) -> 3) Local build/test of `cloud`, `home-automation`, `sandbox` (`sbx`) -> 4) Full bare-metal reinstall -> 5) Post-reinstall `ops` + `management` (monitoring/webhooks) + `harness` wave -> 6) Phase 2 full README overhaul (`Q1`) & Phase 5B/5C (`personal`, `sharing`). |
| **Minor Backlog** | **Known Caveats** | `maintainerr/_setup/bash/sync_rules.sh` polls `60s` (`20×3s`) vs `90s` healthcheck `start_period` (bump if cold-boot timeout recurs); optional local-code deploy mode (without pushing to git). |

---

## 1. Overall Roadmap (Phases 0–6)

| Phase | Status | Sub-Plan | Scope & Goal |
|---|---|---|---|
| **Pre-Flight** | **Ready** *(`Q1`, `Q7`–`Q16` deferred)* | [questions-and-decisions.md](questions-and-decisions.md) | Remaining open choices (`Q1`: Phase 2 README template; `Q7`–`Q10`: post-reinstall `management` wave; `Q11`–`Q16`: Phase 5B/5C apps). |
| **Phase 0 (Preliminary)** | **Done** | [00-preliminary-folder-cleanup.md](00-preliminary-folder-cleanup.md) | Reorganize `apps/` folders upfront: drop `vault` & `vscode-server`, merge `immich` -> `cloud`, consolidate `notes` + `whiteboard` -> `personal`, scaffold `ops`/`harness`/`sharing`, add pre-folders & group READMEs. |
| **Phase 1A** | **Done** *(runtime validated in 1D)* | [01-tooling-and-iac-deps.md](01-tooling-and-iac-deps.md) | Control container (`debian:13.8-slim`, fix `requirements.txt` & `pipx`), Ansible/Packer/Terraform (`bpg/proxmox 0.125.2`), Go `minica`, Alpine `3.25.0`, explicit `vm_id`, `environment/homelab` ops CLI, `infra/init/create_dirs.sh` + Terraform `init_scripts` cloud-init transfer, zone-isolated `/data/{apps,backups}/{extern,intern}` + scoped `/media`/`/cloud`. |
| **Phase 1B** | **Done** *(Vagrant test next, bare-metal reinstall in 1D)* | [02-debian-proxmox-upgrade.md](02-debian-proxmox-upgrade.md) | **Full bare-metal reinstall** setup with Debian `13.8.0 (trixie)` Preseed + Proxmox VE `9` playbooks. |
| **Phase 1C** | **Done** *(`media-management` OK, `dns` accepted OK, `media-server` local next, `management` in 1D)* | [03-docker-apps-and-seeding.md](03-docker-apps-and-seeding.md) + [07-portainer-replacement.md](07-portainer-replacement.md) | Bump active Docker stacks to Dec 2026 releases (`Authelia 4.39.28`, `Homarr v2.16.0`, `Jellyfin 12.4` + `Buco7854` SSO + `API_KEY_JELLYFIN`, `Seerr v3.5.2`, `madnuttah/unbound:1.26.3-0`, `Maintainerr 3.34.0`, `AdGuard v1.0.2`, `Yamtrack 0.26.3`, Arr SQLite seeds + 4K stack), replace Portainer with **Dozzle `v11.6.3` (+ MCP)**, add opt-in `backup_restore.sh`, harden firewalls, and add `docs/*.md`. |
| **Phase 1D** | **In Progress (Staged)** | [04-verification-and-rollout.md](04-verification-and-rollout.md) | `media-server` local test -> **local Vagrant Preseed + PVE 9 walkthrough (+ docs)** -> *(after 4E/4D/4F local tests)* **full bare-metal reinstall & live smoke tests** (including Tailscale, Dozzle/Homarr, OIDC, `terraform validate`). |
| **Phase 2** | **Deferred** *(`Q1`)* | [14-documentation-and-readmes.md](14-documentation-and-readmes.md) | Full root `README.md` & sub-README overhaul using your template (`Q1`). *(Preseed/Vagrant walkthrough docs are written incrementally during Stage 2 of Phase 1D.)* |
| **Phase 3A** | **Done** *(local test next)* | [05-media-moonfin-and-seerr.md](05-media-moonfin-and-seerr.md) | Auto-seeded **Moonbase** Jellyfin plugin (`moonbase.xml`), SWAG `/Moonfin/` proxy routes, pre-seeded **Seerr OIDC** clients + `trustProxy: true`, 4K profile alignment, NAS `/mnt/backups` mount, and Smart TV install guide. |
| **Phase 3B** | **Done** *(verified locally)* | [06-arr-trackers-and-cross-seed.md](06-arr-trackers-and-cross-seed.md) | Removed dead static indexers, added `trackers.json` catalog + `PROWLARR_TRACKERS` + fixed `sync_trackers.sh` (`/api/v1/indexer`), HDR10-preferred / non-DV-only / non-TrueHD scoring, `radarr4k`/`sonarr4k`/`bazarr4k`, Maintainerr dry-run `sync_rules.sh`, **`cross-seed:6.13.10`** + WireGuard Gluetun. |
| **Phase 3C** | **Done** *(accepted OK)* | [17-adguard-adblocking-tuning.md](17-adguard-adblocking-tuning.md) | Upgraded AdGuard Home filter lists (`HaGeZi Multi PRO`, `TIF`, `OISD Big`, `DoH/VPN/Proxy Bypass`, Smart-TV + Native OS telemetry), `12h` auto-refresh, `cache_optimistic: true`, `user_rules.txt` + `render_config.sh`. |
| **Phase 4A** | **Done** *(live test on full reinstall)* | [08-vpn-tailscale.md](08-vpn-tailscale.md) | Enable **Tailscale** (`apps/vpn`) Subnet Router + Split DNS preserving the **exact local-LAN entry flow & firewall rules** (`jump` SSH, AdGuard -> SWAG + Authelia). |
| **Phase 4E** | **Done** *(verified locally with Authelia OIDC)* | [12-cloud-nextcloud.md](12-cloud-nextcloud.md) | **`apps/cloud`** (`INTERN` VLAN `32`, **internal-only**, `admin` + `family`): **Nextcloud 35 + Euro-Office `v9.3.10`** (`cloud.<domain>`, `office.<domain>`, `nextcloud_html` volume) + **Immich v3.4.2 + VectorChord** (`photos.<domain>`, no ML) with native Authelia OIDC and daily Tier C backups to `/data/backups/intern`. |
| **Phase 4D** | **Done** *(verified locally with Authelia OIDC)* | [09-home-automation.md](09-home-automation.md) | **Home Assistant 2026.12.2** (`apps/home-automation`, `INTERN` VLAN `32`, **internal-only**, `admin` + `family`) with `hass-oidc-auth` `v1.4.0` (`client_secret_post` + PKCE S256), automated `/api/onboarding/*`, bridge networking (static-IP IoT across `firewall-gw`), and daily Tier C backups. |
| **Phase 4F** | **Pending (Pre-Reinstall Local Test)** | [13-sandbox-app-deployer.md](13-sandbox-app-deployer.md) | Build & test custom **`sbx` CLI** mini-PaaS (**CLI-only**, `--config` TOML + `--env-file`, Dozzle for UI logs/restarts) + zero-config Traefik `*.sandbox.<domain>` routing inside **`apps/sandbox`** (`EXTERN` VLAN `31`). |
| **Phase 4C** | **Post-Reinstall Wave** *(plan later)* | [15-ops-redeploy-and-registry.md](15-ops-redeploy-and-registry.md) | Enable **`apps/ops`** (Tier 2 sub-management): **`zot`** Private Docker Registry (external + internal, Tier A no backups) + **SWAG HMAC-SHA256 webhook** triggering targeted `redeploy-allowlisted.sh` image re-fetch & redeploy. |
| **Phase 5A** | **Post-Reinstall Wave** *(plan later, `Q7`–`Q10`)* | [11-notes-bookmarks-watchers-notifs.md](11-notes-bookmarks-watchers-notifs.md#track-5a-observability-watchers--notifications-appsmanagement) | Monitoring, alerting & webhook hub on **`apps/management`**: **Gatus** / **Beszel** (`Q7`), **Notification Hub** (`Q8` — redeploys, backups, container up/down via Dozzle/health, Seerr/Overseerr requests), **Release Watcher** (`Q9`), **Security Feed Watcher** (`Q10`). |
| **Phase 4B** | **Post-Reinstall Wave** *(plan later)* | [10-harness-agent-vm.md](10-harness-agent-vm.md) | Enable **`apps/harness`** (`4c / 8GB / 40GB`, `JAIL` VLAN `33`): Agent Gateway exposing **Dozzle MCP `/api/mcp`** + `homelab-debug` over **Tailscale + SSH forced-command (`agent-ro`)**, designed to evolve into continuous autonomous agents + persistent "second brain" data. |
| **Phase 5B** | **Pending** *(`Q11`–`Q14`)* | [11-notes-bookmarks-watchers-notifs.md](11-notes-bookmarks-watchers-notifs.md#track-5b-personal-productivity-vm-appspersonal--extern-vlan-31) | Enable **`apps/personal`** (`EXTERN` VLAN `31` behind Authelia): **Notes & Todo** (`Q11`), **Bookmarks & Links** (`Q12`), **Recipes & Shopping List** (`Q13`), and **Whiteboard** (`Q14`). |
| **Phase 5C** | **Pending** *(`Q15`–`Q16`)* | [11-notes-bookmarks-watchers-notifs.md](11-notes-bookmarks-watchers-notifs.md#track-5c-public-sharing-vm-appssharing--extern-vlan-31) | Enable **`apps/sharing`** (`EXTERN` VLAN `31`): **Media / File Transfer** (`Q15`, SwissTransfer-like) and **URL Shortener** (`Q16`). |
| **Phase 6 (Future)** | Future | [16-future-truenas-migration.md](16-future-truenas-migration.md) | Hardware-gated **TrueNAS SCALE** migration (multi-HDD ZFS replacing `apps/nas`), HA kiosk mode & ESPHome, and expanded autonomous agents. |

---

## 2. Confirmed Decisions Log

| Area | Decision |
|---|---|
| **Host OS & Proxmox Migration** | **Entirely reinstall** bare-metal server using Debian `13.8.0 (trixie)` Preseed + Proxmox VE `9` playbooks (`nas` 8 TB `ext4` HDD preserved by `blkid` guard). Validate first on a local **Vagrant VM** while updating setup docs. |
| **VM Groups & Network Zones** | **`apps/cloud`** on **`INTERN`** (VLAN `32`); **`apps/personal`** & **`apps/sharing`** on **`EXTERN`** (VLAN `31`); **`apps/vault` & `apps/vscode-server` deleted** in Phase 0; **`apps/immich` merged into `apps/cloud`**. |
| **`jump` vs `management` vs `ops`** | **`jump`** = human full admin only; **`management`** = observability, monitoring, watchers & Discord alerts (Dozzle + MCP, Homarr, Gatus, Beszel, watchers); **`ops`** = automation, Private Registry & allowlisted redeploy gateway. |
| **Jellyfin & SSO** | Migrate to **Jellyfin `12.4`** and switch SSO plugin to **`Buco7854/jellyfin-plugin-sso`** (`5.x`, same GUID). |
| **Media 4K & Codec Tuning** | Separate `radarr4k`/`sonarr4k`/`bazarr4k` + `-4k` folders + unified Jellyfin libraries with **`Merge Versions`** plugin; HDR10-preferred (avoid DV-only and TrueHD) scoring; per-stack `infra/init/create_dirs.sh` called by both `infra/init.sh` and `*-pre-start`, with Terraform cloud-init `init_scripts` transfer. |
| **VPN Download Client & Ops CLI** | **Gluetun** switched to **WireGuard**; unified **`environment/homelab`** CLI (`provision`, `setup`, `redeploy`, `restart`, `refresh-networking`). |
| **Plex** | Keep `plex.yml.disabled` and Plex `_setup/` **untouched / frozen** for legacy reference only. |
| **Unbound** | Switch from `mvance/unbound` to **`madnuttah/unbound-docker`** (`chroot: ""` + `/usr/local/unbound/unbound.conf`). |
| **Maintainerr** | Upgrade to **`ghcr.io/maintainerr/maintainerr:3.34.0`** (enabled in Phase 1C, `API_KEY_JELLYFIN` + `firewall-srv` wired), configured in **Dry-Run / Collection-Only mode** (`DO_NOTHING` review rules + manual "Leaving Soon" collection for explicit cleanup in Phase 3B). |
| **Portainer -> Dozzle** | Replace Portainer directly in Phase 1 with **Dozzle + `dozzle agent`** (`DOZZLE_ENABLE_ACTIONS=true`, `DOZZLE_ENABLE_MCP=true`). |
| **Safe-HDD & Opt-In Backups** | Shared `backup_restore.sh` disabled by default (`BACKUP_ENABLED=false`) + zone-isolated `/data/{apps,backups}/{extern,intern}` (and `/media`, `/cloud` scoped strictly to owning VMs; `/share` = LAN NAS) — None: Arr; Weekly: Jellyfin/Seerr; Daily: Yamtrack/Nextcloud/Immich/HA. |
| **Authentication & Config-as-Code** | Strict Authelia single-gate (**native OIDC** or **auth-disabled / ForwardAuth** only) + **100% Config-as-Code** (zero manual UI clicks). Root guide uses **`AGENTS.md`**. |
| **Arr Dynamic Trackers** | Generic **`trackers.json` catalog** in Prowlarr + `PROWLARR_TRACKERS` enable array + env secrets in `global-config.toml`, reconciled idempotently via **`/api/v1/indexer`** on every redeploy (`C411`, `V3X`, plus working public trackers). |
| **Post-Reinstall `ops` / `management` / `harness` Wave** | Dedicated detailed plan to be written after full server reinstall, covering **`zot`** private registry + HMAC webhook redeploys (`ops`), monitoring & central webhook routing (`management` — redeploys, backups, container up/down e.g. via Dozzle, Seerr/Overseerr requests), and an evolvable **`harness`** (debug access via Tailscale + SSH `agent-ro` + Dozzle MCP now, evolving to continuous agents + persistent "second brain" data). |
| **Cloud & Home Automation Exposure / Auth** | **Internal-only** (LAN + Tailscale, zero public exposure), single OIDC issuer `https://auth.${INTERNAL_DOMAIN}`, accessible to **`admin` + `family`**. **Euro-Office (`v9.3.10` + `eurooffice` `11.0.7`)** replaces Collabora alongside Nextcloud (`nextcloud_html` named volume). `local.override` + local `apps/dns` Unbound enable full local Docker Desktop testing without affecting `--proxmox`. |
| **`apps/sandbox` Deployer** | **`sbx` CLI only** for now (Dozzle handles visual logs/restarts; no separate deployer Web GUI). |
| **LAN Access Policy (HA & `jump`)** | **HA (`Phase 4D`)**: strict per-device IP/port-allowlisted outbound HA -> LAN only (no port `22`, no blanket `192.168.1.0/24`, zero direct LAN -> HA ingress). **Manual LAN admin**: kept in `jump` for now (outbound-only to LAN `22` / explicitly allowlisted ports, reachable only via `firewall-gw` + key-only SSH, never initiated from LAN), with clearly separated scripts and commented packages (`global` vs `proxmox`/homelab vs `lan`). Dedicated **`lan-mgmt`** VM deferred to Phase 6. |

---

## 3. Execution Order Summary

`Phase 0 -> Phase 1A–1C & 3A–3C & 4A (Code) -> Local Media Verification (media-management OK -> media-server next) -> Local Vagrant Preseed/PVE9 Test (+ docs) -> Local Build & Test (cloud -> home-automation -> sandbox sbx) -> Full Bare-Metal Reinstall & Live Verification (Tailscale, Dozzle/management, OIDC, all stacks) -> Post-Reinstall Wave (ops + management monitoring/webhooks + harness) -> Phase 2 (Full READMEs Q1) & Phase 5B/5C (personal -> sharing) -> Phase 6 (TrueNAS & Future)`

---

## 4. VM & Apps Inventory (Target Post-Phase-0 Structure)

| VM Folder | Tier / Zone | Services Inside | Status |
|---|---|---|---|
| `firewall-gw`, `firewall-mgmt`, `firewall-srv` | Tier 0–1 / Core | Alpine `nftables` firewalls | Active (`firewall-srv` updated live) |
| `dns` | Tier 1 / Core | AdGuard Home `v1.0.2`, `madnuttah/unbound` | Active (accepted OK; live check on reinstall) |
| `jump` | Tier 2 / `MGMT` | Human-only SSH bastion (`environment/homelab` ops CLI) | Active |
| `nas` | Tier 2 / `INTERN` (32) | Single-HDD Alpine NFSv4/Samba (`-> Phase 6 TrueNAS`) | Active (SMB verified OK) |
| `reverse-proxy` | Tier 2 / Trunk | SWAG `5.11.0`, Authelia `4.39.28`, `minica`, Homer, `ddns-updater` | Active (OIDC live test on reinstall) |
| `management` | Tier 2 / `MGMT` | **Dozzle + MCP**, **Homarr v2**; *(Post-reinstall: Observability `Q7`, Notifs `Q8`, Release `Q9`, Security `Q10`)* | Active (Dozzle live test on reinstall) |
| `vpn` | Tier 2 / `vmbr4` | **Tailscale** Subnet Router + Split DNS (local-LAN flow) | Active (code done; live test on reinstall) |
| `ops` | Tier 2 / `MGMT` | **Zot Docker Registry** (external + internal, no backup), **SWAG HMAC Webhook Redeploy Gateway** | Planned (post-reinstall wave) |
| `media-management` | Tier 3 / `INTERN` (32) | Gluetun (WireGuard), qBittorrent, Prowlarr (`trackers.json` API v1 sync), FlareSolverr, Radarr/4K, Sonarr/4K, Bazarr/4K, Maintainerr v3, `cross-seed` | Active (verified locally & operational) |
| `media-server` | Tier 3 / `EXTERN` (31) | Jellyfin 12.4 (+ Moonfin + `Buco7854` + `Merge Versions`), Seerr v3, Yamtrack *(Plex frozen legacy)* | Active (iGPU verified live; **local test next**) |
| `home-automation` | Tier 3 / `INTERN` (32) | **Home Assistant 2026.12.2** (`hass-oidc-auth` v1.4.0, Hue, Xiaomi Home, Ulanzi TC001) | Active (**verified locally w/ Authelia OIDC**) |
| `cloud` | Tier 3 / `INTERN` (32) | **Nextcloud 35.0.4 + Euro-Office `v9.3.10`** (`cloud.`, `office.`) + **Immich v3.4.2** (`photos.`, no ML) | Active (**verified locally w/ Authelia OIDC**) |
| `harness` | Tier 3 / `JAIL` (33) | **Agent Gateway** (Tailscale + SSH `agent-ro`, Dozzle MCP + `homelab-debug`; evolves to continuous agents + second brain) | Planned (post-reinstall wave) |
| `sandbox` | Tier 3 / `EXTERN` (31) | Traefik v3 + **`sbx` CLI** mini-PaaS (`sandbox1`/`sandbox2` examples, CLI-only) | Active (pre-reinstall local `sbx` build/test) |
| `personal` | Tier 3 / `EXTERN` (31) | **Notes & Todo** (`Q11`), **Bookmarks** (`Q12`), **Recipes & Shopping** (`Q13`), **Whiteboard** (`Q14`) | Planned (Phase 5B) |
| `sharing` | Tier 3 / `EXTERN` (31) | **File/Media Transfer** (`Q15`), **URL Shortener** (`Q16`) | Planned (Phase 5C) |
| *(Removed in Phase 0)* | — | `apps/vault`, `apps/vscode-server`, standalone `apps/immich`, `apps/notes`, `apps/whiteboard` | Removed / Merged |
