# Homelab Master Plan

> **Status**: **In Progress** — **Phase 0, 1A–1C, 3A–3C & 4A** **complete**; **Phase 2 (`14-documentation-and-readmes.md` using `Q1`)** is next, followed by **Phase 1D Clean-Room Verification & Rollout**.
> **Context**: Load [AGENTS.md](../../AGENTS.md) and `.agents/*.md` before executing any phase.
> **Open Questions & Decisions**: Resolve remaining open choices (`Q1` in Phase 2; `Q7`–`Q16` in Phase 5) in [questions-and-decisions.md](questions-and-decisions.md) as we reach each phase.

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

## 1. Overall Roadmap (Phases 0–6)

| Phase | Status | Sub-Plan | Scope & Goal |
|---|---|---|---|
| **Pre-Flight** | **Ready** *(`Q1`, `Q7`–`Q16` deferred)* | [questions-and-decisions.md](questions-and-decisions.md) | Remaining open choices only (`Q1`: Phase 2 README template; `Q7`–`Q16`: Phase 5 app/tooling picks). |
| **Phase 0 (Preliminary)** | **Done** | [00-preliminary-folder-cleanup.md](00-preliminary-folder-cleanup.md) | Reorganize `apps/` folders upfront: drop `vault` & `vscode-server`, merge `immich` -> `cloud`, consolidate `notes` + `whiteboard` -> `personal`, scaffold `ops`/`harness`/`sharing`, add pre-folders & group READMEs. |
| **Phase 1A** | **Done** *(runtime tested in 1B/1D)* | [01-tooling-and-iac-deps.md](01-tooling-and-iac-deps.md) | Control container (`debian:13.8-slim`, fix `requirements.txt` & `pipx`), Ansible/Packer/Terraform (`bpg/proxmox 0.125.2`), Go `minica`, Alpine `3.25.0`, explicit `vm_id`, `redeploy_app.sh` on `jump`, zone-isolated `/data/{apps,backups}/{extern,intern}` + scoped `/media`/`/cloud`, and confirmed bug fixes from [known-issues-and-gotchas.md](../known-issues-and-gotchas.md). |
| **Phase 1B** | **Done** *(bare-metal reinstall in 1D)* | [02-debian-proxmox-upgrade.md](02-debian-proxmox-upgrade.md) | **Full bare-metal reinstall** setup with Debian `13.8.0 (trixie)` Preseed + Proxmox VE `9` playbooks. |
| **Phase 1C** | **Done** *(smoke-tested in 1D)* | [03-docker-apps-and-seeding.md](03-docker-apps-and-seeding.md) + [07-portainer-replacement.md](07-portainer-replacement.md) | Bump all active Docker stacks to Dec 2026 releases (`Authelia 4.39.28`, `Homarr v2.16.0`, `Jellyfin 12.4` + `Buco7854` SSO + `API_KEY_JELLYFIN`, `Seerr v3.5.2`, `madnuttah/unbound:1.26.3-0`, `Maintainerr 3.34.0` enabled, `AdGuard v1.0.2`, `Yamtrack 0.26.3`, Arr SQLite seeds), replace Portainer with **Dozzle `v11.6.3` (+ MCP)**, add opt-in `backup_restore.sh`, harden firewalls, and add `docs/*.md`. |
| **Phase 1D** | Pending *(after Phase 3 & Phase 2)* | [04-verification-and-rollout.md](04-verification-and-rollout.md) | Clean-room scratch build, end-to-end IaC verification, idempotent DB/API seeding checks, and OIDC login tests. |
| **Phase 2** | **Next** (`Q1`) | [14-documentation-and-readmes.md](14-documentation-and-readmes.md) | Rewrite root `README.md` and all drifted sub-READMEs (`preseed/`, `iac/`, `src/`, `apps/*/README.md`) to match the real upgraded setup using your template file (`Q1`). |
| **Phase 3A** | **Done** *(smoke-tested in 1D)* | [05-media-moonfin-and-seerr.md](05-media-moonfin-and-seerr.md) | Auto-seeded **Moonbase** Jellyfin plugin (`moonbase.xml`), SWAG `/Moonfin/` proxy routes, pre-seeded **Seerr OIDC** clients + `trustProxy: true`, NAS `/mnt/backups` mount, and Smart TV install guide (`apps/media-server/README.md`). |
| **Phase 3B** | **Done** *(smoke-tested in 1D)* | [06-arr-trackers-and-cross-seed.md](06-arr-trackers-and-cross-seed.md) | Removed static dead indexers, added `trackers.json` catalog + `PROWLARR_TRACKERS` + `sync_trackers.sh` (`/api/v1/indexer`), tuned TRaSH `x265 (HD)` (`+100`), added Maintainerr dry-run `sync_rules.sh`, and deployed private-only **`cross-seed:6.13.10`** + qBittorrent webhook. |
| **Phase 3C** | **Done** *(smoke-tested in 1D)* | [17-adguard-adblocking-tuning.md](17-adguard-adblocking-tuning.md) | Upgraded AdGuard Home filter lists (`HaGeZi Multi PRO`, `TIF`, `OISD Big`, `DoH/VPN/Proxy Bypass`, Smart-TV + Native OS telemetry), set `12h` auto-refresh and `cache_optimistic: true`, and added declarative `user_rules.txt` + `render_config.sh`. |
| **Phase 4A** | **Done** *(smoke-tested in 1D)* | [08-vpn-tailscale.md](08-vpn-tailscale.md) | Enable **Tailscale** (`apps/vpn`) Subnet Router + Split DNS preserving the **exact local-LAN entry flow & firewall rules** (`jump` SSH, AdGuard -> SWAG + Authelia). |
| **Phase 4B** | Pending | [10-harness-agent-vm.md](10-harness-agent-vm.md) | Enable **`apps/harness`** (`4c / 8GB / 40GB`, `JAIL` VLAN `33`) as the isolated **Agent Gateway** exposing **Dozzle MCP `/api/mcp`** + `homelab-debug` over **Tailscale + SSH forced-command (`agent-ro`)**; Stage 2 autonomous agent (`OpenCode`) deferred to Phase 6. |
| **Phase 4C** | Pending | [15-ops-redeploy-and-registry.md](15-ops-redeploy-and-registry.md) | Enable **`apps/ops`** (Tier 2 sub-management): **`zot`** Private Docker Registry (external `registry.<EXTERNAL_DOMAIN>` + internal, Tier A no backups) + **SWAG HMAC-SHA256 webhook** triggering targeted `redeploy-allowlisted.sh` image re-fetch & redeploy (keeping `jump` human-admin-only). |
| **Phase 4D** | Pending | [09-home-automation.md](09-home-automation.md) | Enable **Home Assistant** (`apps/home-automation`, `INTERN` VLAN `32`) with `hass-oidc-auth`, automated `/api/onboarding/*`, Philips Hue, Xiaomi Home, and Ulanzi TC001 (`AWTRIX 3`). |
| **Phase 4E** | Pending | [12-cloud-nextcloud.md](12-cloud-nextcloud.md) | Enable unified **`apps/cloud`** (`INTERN` VLAN `32`): **Nextcloud 35 + Collabora Online** (`cloud.<domain>`) + **Immich v3.4.2 + VectorChord** (`photos.<domain>`, **no ML/deep-learning container** for now) with native Authelia OIDC and daily opt-in backups to `/data/backups/intern/cloud`. |
| **Phase 4F** | Pending | [13-sandbox-app-deployer.md](13-sandbox-app-deployer.md) | Deploy custom **`sbx` CLI** mini-PaaS (**CLI-only** for now, `--config` TOML + `--env-file`, Dozzle for UI logs/restarts) + zero-config Traefik `*.sandbox.<domain>` routing inside **`apps/sandbox`** (`EXTERN` VLAN `31`). |
| **Phase 5A** | Pending (`Q7`–`Q10`) | [11-notes-bookmarks-watchers-notifs.md](11-notes-bookmarks-watchers-notifs.md#track-5a-observability-watchers--notifications-appsmanagement) | Add observability & alerting to **`apps/management`**: **Gatus** / **Beszel** (`Q7`), **Notification Hub** (`Q8`), **Simple Release Watcher** (`Q9`), and **Simple Security Feed Watcher** (`Q10`). |
| **Phase 5B** | Pending (`Q11`–`Q14`) | [11-notes-bookmarks-watchers-notifs.md](11-notes-bookmarks-watchers-notifs.md#track-5b-personal-productivity-vm-appspersonal--extern-vlan-31) | Enable **`apps/personal`** (`EXTERN` VLAN `31` behind Authelia): **Notes & Todo** (`Q11`), **Bookmarks & Links** (`Q12`), **Recipes & Shopping List** (`Q13`), and **Whiteboard** (`Q14`). |
| **Phase 5C** | Pending (`Q15`–`Q16`) | [11-notes-bookmarks-watchers-notifs.md](11-notes-bookmarks-watchers-notifs.md#track-5c-public-sharing-vm-appssharing--extern-vlan-31) | Enable **`apps/sharing`** (`EXTERN` VLAN `31`): **Media / File Transfer** (`Q15`, SwissTransfer-like) and **URL Shortener** (`Q16`). |
| **Phase 6 (Future)** | Future | [16-future-truenas-migration.md](16-future-truenas-migration.md) | Hardware-gated **TrueNAS SCALE** migration (multi-HDD ZFS replacing `apps/nas`), HA kiosk mode & ESPHome, and autonomous agents in `apps/harness`. |

---

## 2. Confirmed Decisions Log

| Area | Decision |
|---|---|
| **Host OS & Proxmox Migration** | **Entirely reinstall** bare-metal server using Debian `13.8.0 (trixie)` Preseed + Proxmox VE `9` playbooks (`nas` 8 TB `ext4` HDD preserved by `blkid` guard). |
| **VM Groups & Network Zones** | **`apps/cloud`** on **`INTERN`** (VLAN `32`); **`apps/personal`** & **`apps/sharing`** on **`EXTERN`** (VLAN `31`); **`apps/vault` & `apps/vscode-server` deleted** in Phase 0; **`apps/immich` merged into `apps/cloud`**. |
| **`jump` vs `management` vs `ops`** | **`jump`** = human full admin only; **`management`** = observability, monitoring, watchers & Discord alerts (Dozzle + MCP, Homarr, Gatus, Beszel, watchers); **`ops`** = automation, Private Registry & allowlisted redeploy gateway. |
| **Jellyfin & SSO** | Migrate to **Jellyfin `12.4`** and switch SSO plugin to **`Buco7854/jellyfin-plugin-sso`** (`5.x`, same GUID). |
| **Plex** | Keep `plex.yml.disabled` and Plex `_setup/` **untouched / frozen** for legacy reference only. |
| **Unbound** | Switch from `mvance/unbound` to **`madnuttah/unbound-docker`** (`chroot: ""` + `/usr/local/unbound/unbound.conf`). |
| **Maintainerr** | Upgrade to **`ghcr.io/maintainerr/maintainerr:3.34.0`** (enabled in Phase 1C, `API_KEY_JELLYFIN` + `firewall-srv` wired), configured in **Dry-Run / Collection-Only mode** (`DO_NOTHING` review rules + manual "Leaving Soon" collection for explicit cleanup in Phase 3B). |
| **Portainer -> Dozzle** | Replace Portainer directly in Phase 1 with **Dozzle + `dozzle agent`** (`DOZZLE_ENABLE_ACTIONS=true`, `DOZZLE_ENABLE_MCP=true`). |
| **Safe-HDD & Opt-In Backups** | Shared `backup_restore.sh` disabled by default (`BACKUP_ENABLED=false`) + zone-isolated `/data/{apps,backups}/{extern,intern}` (and `/media`, `/cloud` scoped strictly to owning VMs; `/share` = LAN NAS) — None: Arr; Weekly: Jellyfin/Seerr; Daily: Yamtrack/Nextcloud/Immich/HA. |
| **Authentication & Config-as-Code** | Strict Authelia single-gate (**native OIDC** or **auth-disabled / ForwardAuth** only) + **100% Config-as-Code** (zero manual UI clicks). Root guide uses **`AGENTS.md`**. |
| **Arr Dynamic Trackers** | Generic **`trackers.json` catalog** in Prowlarr + `PROWLARR_TRACKERS` enable array + env secrets in `global-config.toml`, reconciled idempotently via **`/api/v1/indexer`** on every redeploy (`C411`, `V3X`, plus working public trackers). |
| **`apps/harness` Transport & Runtime** | Local IDE connects over **Tailscale + SSH forced-command (`agent-ro`)** to Dozzle MCP + `homelab-debug`; Stage 2 autonomous runtime tentatively **`OpenCode`**, deferred to Phase 6. |
| **`apps/ops` Registry & Webhook** | **`zot`** (`ghcr.io/project-zot/zot`) exposed internally + externally (`registry.<EXTERNAL_DOMAIN>`), **Tier A ephemeral (no image backups)**; automated redeploys triggered via **signed SWAG HMAC-SHA256 webhook** (`hooks.<EXTERNAL_DOMAIN>/redeploy/<app>`) targeting `zot` / configured registry. |
| **`apps/cloud` Immich Scope** | Deploy Immich **without** `immich-machine-learning` for now (`immich-server` + `postgres:16-vectorchord` + `valkey` only) to keep `apps/cloud` lightweight. |
| **`apps/sandbox` Deployer** | **`sbx` CLI only** for now (Dozzle handles visual logs/restarts; no separate deployer Web GUI). |
| **LAN Access Policy (HA & `jump`)** | **HA (`Phase 4D`)**: strict per-device IP/port-allowlisted outbound HA -> LAN only (no port `22`, no blanket `192.168.1.0/24`, zero direct LAN -> HA ingress). **Manual LAN admin**: kept in `jump` for now (outbound-only to LAN `22` / explicitly allowlisted ports, reachable only via `firewall-gw` + key-only SSH, never initiated from LAN), with clearly separated scripts and commented packages (`global` vs `proxmox`/homelab vs `lan`). Dedicated **`lan-mgmt`** VM deferred to Phase 6. |

---

## 3. Execution Order Summary

`Phase 0 (Cleanup) -> Phase 1A–1C (Deps + Debian 13/PVE 9 + Dozzle + Review/docs/) -> Phase 3A–3C (Media + Arr + AdGuard) -> Phase 2 (READMEs) -> Phase 1D (Clean-Room Verification & Rollout) -> Phase 4 (vpn -> harness -> ops -> home-automation -> cloud -> sandbox) -> Phase 5 (obs/watchers -> personal -> sharing) -> Phase 6 (TrueNAS & Future)`

---

## 4. VM & Apps Inventory (Target Post-Phase-0 Structure)

| VM Folder | Tier / Zone | Services Inside | Status |
|---|---|---|---|
| `firewall-gw`, `firewall-mgmt`, `firewall-srv` | Tier 0–1 / Core | Alpine `nftables` firewalls | Active (Phase 1 upgrade) |
| `dns` | Tier 1 / Core | AdGuard Home `v1.0.2`, `madnuttah/unbound` | Active (Phase 1 upgrade + 3C ad-blocking tuning) |
| `jump` | Tier 2 / `MGMT` | Human-only SSH bastion (`redeploy_app.sh`) | Active (Phase 1) |
| `nas` | Tier 2 / `INTERN` (32) | Single-HDD Alpine NFSv4/Samba (`-> Phase 6 TrueNAS`) | Active (Phase 1A `{apps,backups}/{extern,intern}`, scoped `/media`/`/cloud`, LAN `/share` + Phase 1B/1D) |
| `reverse-proxy` | Tier 2 / Trunk | SWAG `5.11.0`, Authelia `4.39.28`, `minica`, Homer, `ddns-updater` | Active (Phase 1 upgrade) |
| `management` | Tier 2 / `MGMT` | **Dozzle + MCP**, **Homarr v2**; *(Phase 5A: Observability `Q7`, Notifs `Q8`, Release Watcher `Q9`, Security Watcher `Q10`)* | Active (Phase 1 Dozzle swap) |
| `vpn` | Tier 2 / `vmbr4` | **Tailscale** Subnet Router + Split DNS (local-LAN flow) | Active (Phase 4A) |
| `ops` | Tier 2 / `MGMT` | **Zot Docker Registry** (external + internal, no backup), **SWAG HMAC Webhook Redeploy Gateway** | Planned (Phase 4C) |
| `media-management` | Tier 3 / `INTERN` (32) | Gluetun, qBittorrent, Prowlarr (unified `trackers` API v1 sync), FlareSolverr, Radarr/4K, Sonarr/4K, Bazarr, Maintainerr v3, `cross-seed` | Active (Phase 1 + 3B) |
| `media-server` | Tier 3 / `EXTERN` (31) | Jellyfin 12.4 (+ Moonfin + `Buco7854`), Seerr v3, Yamtrack *(Plex frozen legacy)* | Active (Phase 1 + 3A) |
| `home-automation` | Tier 3 / `INTERN` (32) | **Home Assistant** (`hass-oidc-auth`, Hue, Xiaomi Home, Ulanzi TC001) | Planned (Phase 4D) |
| `cloud` | Tier 3 / `INTERN` (32) | **Nextcloud 35 + Collabora Online** (`cloud.`) + **Immich v3.4.2** (`photos.`, no ML) | Planned (Phase 4E) |
| `harness` | Tier 3 / `JAIL` (33) | **Agent Gateway** (Tailscale + SSH `agent-ro`, Dozzle MCP + `homelab-debug`; Stage 2 `OpenCode` deferred to Phase 6) | Planned (Phase 4B) |
| `sandbox` | Tier 3 / `EXTERN` (31) | Traefik v3 + **`sbx` CLI** mini-PaaS (`sandbox1`/`sandbox2` examples, CLI-only) | Active (Phase 1 + 4F) |
| `personal` | Tier 3 / `EXTERN` (31) | **Notes & Todo** (`Q11`), **Bookmarks** (`Q12`), **Recipes & Shopping** (`Q13`), **Whiteboard** (`Q14`) | Planned (Phase 5B) |
| `sharing` | Tier 3 / `EXTERN` (31) | **File/Media Transfer** (`Q15`), **URL Shortener** (`Q16`) | Planned (Phase 5C) |
| *(Removed in Phase 0)* | — | `apps/vault`, `apps/vscode-server`, standalone `apps/immich`, `apps/notes`, `apps/whiteboard` | Removed / Merged |
