# Phase 0 (Preliminary): Repo & App Folder Cleanup and Blueprinting

> **Status**: **Completed**

**Goal**: Reorganize `apps/` directories, pre-folders, and per-group `README.md` files **before** starting heavy dependency upgrades or bare-metal reinstall work, so every planned VM, network zone, persistence tier, and app is cleanly mapped upfront.

---

## 1. Exact Folder & Config Cleanup Steps

1. **Remove Dropped WIP Stacks (`apps/vault/`, `apps/vscode-server/`)**:
   - Delete `apps/vault/` and `apps/vscode-server/` cleanly.
   - Remove their sections/IP references from:
     - `config/global-config.default.toml` & `config/global-config.template.toml`
     - `apps/dns/src/source_apps_ip.sh` & `apps/jump/src/source_vms_ip.sh`
     - `apps/dns/apps/unbound/_setup/templates/unbound.conf`
     - `apps/reverse-proxy/apps/homer/_setup/templates/config.yml`
     - `apps/reverse-proxy/compose.sh`, `apps/management/compose.sh`, and `environment/4-3.setup_vms.sh`.
2. **Merge `apps/immich/` into Unified `apps/cloud/` (`INTERN` VLAN `32`)**:
   - Consolidate Immich's compose and `_setup/` assets into `apps/cloud/` (`apps/cloud/apps/{nextcloud,collabora,immich}/` + `nextcloud.yml`, `collabora.yml`, `immich.yml`).
   - Retire/remove the redundant `apps/immich/` directory and remove standalone `immich` references from `global-config.*.toml`, `source_apps_ip.sh`, `source_vms_ip.sh`, `unbound.conf`, `homer`, and `4-3.setup_vms.sh` (keeping `photos` routed to `cloud`'s IP).
   - Update `apps/cloud/README.md` with Nextcloud, Collabora Online, and Immich details.
3. **Consolidate `apps/notes/` + `apps/whiteboard/` -> `apps/personal/` (`EXTERN` VLAN `31`, `enabled=false` until Phase 5B)**:
   - Create `apps/personal/` mirroring `apps/_template/` (`infra/proxmox.yml` on VLAN `31` `EXTERN`, `nftable.conf`, `config/`, `compose.sh`, `src/docker-compose/_base.yml`).
   - Add pre-folders: `apps/personal/apps/{notes-todo,bookmarks,recipes-shopping,whiteboard}/.gitkeep` (or `README.md` stubs).
   - Write `apps/personal/README.md` listing each planned app, status (`[TBD]` Phase 5B), Authelia auth mode, and persistence tier.
   - Retire redundant `apps/notes/` and `apps/whiteboard/` and update global IP/VM scripts accordingly.
4. **Scaffold `apps/sharing/` (`EXTERN` VLAN `31`, `enabled=false` until Phase 5C)**:
   - Mirror `apps/_template/` onto VLAN `31` `EXTERN`.
   - Create pre-folders `apps/sharing/apps/{file-transfer,url-shortener}/` and `apps/sharing/README.md` documenting public link sharing + Authelia admin gating.
5. **Scaffold `apps/ops/` (`MGMT` Tier 2, `enabled=false` until Phase 4C)**:
   - Mirror `apps/_template/` onto Tier 2 (`MGMT`/sub-management).
   - Create pre-folders `apps/ops/apps/{registry,redeploy-gateway}/` and `apps/ops/README.md` documenting its boundary (automation/registry/allowlisted redeploy only; `jump` remains strictly human-admin-only).
6. **Scaffold `apps/harness/` (`JAIL` VLAN `33`, `enabled=false` until Phase 4B)**:
   - Mirror `apps/_template/` onto VLAN `33` `JAIL` (`4c / 8GB / 40GB`, `nas: null`).
   - Create pre-folder `apps/harness/apps/gateway/` and `apps/harness/README.md` documenting Dozzle MCP `/api/mcp` gateway + read-only `homelab-debug` boundary.
7. **Clean `apps/sandbox/` (`EXTERN` VLAN `31`)**:
   - Ensure `apps/sandbox/src/docker-compose/sandbox.yml` contains strictly `sandbox1`/`sandbox2` nginx examples (no `zone2`).
   - Update `apps/sandbox/README.md` to document the planned `sbx` CLI mini-PaaS + Traefik `*.sandbox.<domain>` auto-routing.
8. **Update `apps/management/README.md` & Remaining Group READMEs**:
   - Document `apps/management` as **Observability, Monitoring, Watchers & Notifications**: **Dozzle (+ MCP)** *(replacing Portainer)*, **Homarr v2**, plus Phase 5 planned additions (**Gatus**, optional **Beszel**, Simple Release Watcher, Simple Security Feed Watcher, Notification Hub), marking each `Active` / `Planned` / `Future`.
   - Update `apps/nas/README.md` (zone-isolated `/data/backups/{extern,intern}` + future Phase 6 TrueNAS migration note).

---

## 2. Verification Before Moving to Phase 1

- All `apps/*` directories match the target VM inventory in [README.md](README.md) Section 4.
- `config/global-config.default.toml` & `config/global-config.template.toml` contain zero stale references to deleted folders (`vault`, `vscode-server`, `immich`, `notes`, `whiteboard`).
- `docker compose config` / script syntax checks pass for all modified compose/bash skeletons.
