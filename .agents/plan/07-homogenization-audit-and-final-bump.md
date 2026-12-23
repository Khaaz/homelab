# 07: Homogenization Audit, End-to-End Check & Final Version Bump

> **Status**: **Final Main Phase** — Executed after `sandbox` ([03](03-sandbox-sbx-cli.md)), `ops` ([04](04-ops-registry-and-redeploy.md)), `management` ([05](05-management-monitoring-and-notifications.md)), and `harness` ([06](06-harness-agents-and-second-brain.md)) are complete, and before the "For After" plans ([08](08-later-personal-and-sharing-apps.md)–[09](09-future-hardware-and-refactors.md)).

**Goal**: Perform a full repository-wide consistency and uniformity pass, verify everything works end-to-end across local and Proxmox environments, and bump all images/dependencies to their latest stable releases one final time.

---

## 1. Uniformity & Consistency Audit

### 1.1 Compose & App File Structure
- Verify uniform layout across every `apps/<stack>/`: `compose.sh`, `config/`, `infra/`, `src/docker-compose/_base.yml` + per-service `*.yml` + `*.override`, `apps/<svc>/_setup/{templates,bash,sql}`, and `.gitignore`.
- Ensure consistent `dozzle-agent` naming, port, volume mount, and restart policy across all VMs.
- Standardize `pre-start` / `post_start` conventions, container naming, and healthchecks (including cold-boot retry/poll timeouts such as `maintainerr` `sync_rules.sh`).

### 1.2 Local Env Setup & Tooling
- Ensure uniform `local.override` files and `config/{app-config.template.toml,.env.default,.env.template,networking.env.default,networking.env.template,proxmox.env}` across active stacks.
- Verify `docs/local-testing.md` matches actual local Docker Desktop / Vagrant flows.
- Check `environment/` tooling (`homelab` CLI, control container, Vagrant scripts) for consistent flags, error handling, and docs.

### 1.3 Backup & Data Storage Parity (NFS vs Local `_data`)
- Audit env vars across all stacks (`DATA_FOLDER`, `APPS_FOLDER`, `BACKUPS_FOLDER`) for naming and path consistency.
- Verify alignment between Proxmox NFS mounts (`/mnt/data`, `/mnt/backups`, `/mnt/apps-data`) and local `_data` directory structures.
- Verify uniform permissions (`nobody:nogroup` / `2777`) and opt-in `src/app-bootstrap/backup_restore.sh` behavior (schedule, retention, webhook target, first-boot auto-restore) across all Tier C apps.

### 1.4 Init Scripts & Infra Files
- Standardize `infra/{proxmox.yml,init.sh,init/create_dirs.sh,app-infra.template.toml,local.env.default,local.env.template}` across all VMs.
- Ensure `create_dirs.sh` is the single shared source of truth called by both cloud-init (`infra/init.sh`) and local `*-pre-start` hooks.
- Enforce POSIX `#!/bin/sh`, `set -eu`, and LF line endings across all scripts.

### 1.5 `nftables` & Firewall Consistency
- Audit all `apps/*/infra/nftable.conf` files, firewall VMs (`firewall-gw`, `firewall-mgmt`, `firewall-srv`), and host `iac/ansible/playbooks/proxmox/templates/interfaces.j2` for consistent structure and default-deny posture.
- Remove any leftover/dead rules (e.g., old Portainer ports, retired VMs, or unused forwards).
- Confirm rules match documented zone boundaries, Tailscale `100.64.0.0/10` entry flow, HA least-privilege LAN allowlists, and `harness` JAIL isolation.

### 1.6 Logical & Consistent IPs and Ports
- Audit all VM IPs, Docker bridge subnets, static container IPs (including consistent placement for shared sidecars such as `dozzle-agent`, `dozzle`, and backup containers), and UI/service ports.
- Cross-check consistency across `config/global-config.default.toml`, `apps/*/infra/proxmox.yml`, `apps/*/config/networking.env.default`, `apps/dns/apps/unbound/_setup/templates/unbound.conf`, and `apps/reverse-proxy/apps/swag/_setup/templates/nginx/proxy-confs/*`.

### 1.7 Logical & Consistent VM IDs (`vm_id`)
- Audit all explicit `vm_id` assignments in `apps/*/infra/proxmox.yml` for a clean, predictable numbering convention grouped by tier/zone with no arbitrary gaps or collisions.
- Keep VM IDs cleanly separated from Packer template IDs (`9000` `virt`, `9001` `standard`).

---

## 2. Overall End-to-End Verification

- **Static checks across the repo**:
  - LF line endings on all `.sh`, templates, configs, and Markdown files.
  - `sh -n` / `bash -n` on scripts, `docker compose config` on every stack, `terraform validate`, `ansible-playbook --syntax-check`, and SWAG `nginx -t`.
- **Runtime double-check**:
  - Verify core flows locally and live: DNS/AdGuard/Unbound, SWAG + `minica` + Authelia OIDC/ForwardAuth, backups/restore, Dozzle + MCP, centralized notifications, `sbx`, `ops`, and `harness`.
- **Docs & architecture site sync**:
  - Regenerate the interactive local architecture website and confirm docs ([02-documentation-and-architecture-site.md](02-documentation-and-architecture-site.md)) match the audited repository with zero drift.

---

## 3. Final Version Bump to Latest Stable

- Do one final sweep bumping:
  - Docker image tags across all active stacks.
  - Plugins/extensions (Jellyfin, Home Assistant `hass-oidc-auth`, Nextcloud apps including Euro-Office connector).
  - Base images (Alpine, Debian) and OS ISOs (Debian Trixie, Alpine).
  - Control-plane packages, Ansible collections, and Packer/Terraform providers.
- **Seeding & Bootstrap Vigilance**: For every bump, verify upstream changelogs, API paths/auth/DTOs, DB schemas, and config keys before updating `_setup/` seeds, templates, or compose files. Re-test fresh boot and idempotent restarts after bumping.
