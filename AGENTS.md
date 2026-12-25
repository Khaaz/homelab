# Homelab Agent Guide

This repository contains a fully automated, reproducible homelab built on **Debian + Proxmox VE**, **Packer**, **Terraform**, **Ansible**, and **Docker Compose** (running inside isolated **Alpine Linux** VMs).

---

## 1. Core Principles & Vigilance Rules

1. **Config-as-Code & Zero Manual UI Setup (Mandatory)**: **Everything** across every component and application—from bare-metal Debian preseed to Proxmox setup, VM provisioning, firewalling, DNS, TLS, SSO/OIDC, plugins, tracker catalogs, cleanup rules, integrations, backups, database seeding, and container startup—MUST be 100% automated and seeded in code so a full server reset or stack redeploy requires **zero manual UI setup**. Always prefer declarative `_setup/templates/` + `parse_file.sh` (or env vars / SQL seeds) over inline heredocs or ad-hoc setup; when a tool lacks a flat config file or depends on runtime IDs, drive its API seeding from a declarative `_setup/templates/*.json` catalog. Penalize or disqualify tools whose setup or OIDC/auth requires manual web UI clicks.
2. **Seeding & Bootstrap Vigilance (Critical)**:
   - On **every** change—especially application, image, or dependency version bumps—always inspect upstream's latest documentation, API specification, and source (API version paths, endpoints, auth headers, request DTOs, DB schemas, plugin manifests, and config keys) and update the seeding pipeline (`apps/<stack>/apps/<app>/_setup/`, `src/app-bootstrap/`, `compose.sh`, `post_start` hooks, and `infra/init.sh`) to match. Never rely on outdated API endpoints or unverified config keys.
   - Many apps seed directly into **SQLite** on every startup (`execute_sql.sh` using destructive `DELETE`/`INSERT` with explicit column names) or call **REST APIs** (`prowlarr`, `maintainerr`, `jellyfin`) or render **config templates** (`authelia`, `adguard`, `unbound`, `swag`, `seerr`, `cross-seed`). Schema, API auth, or config key changes across versions will silently or fatally break automation.
3. **Security & Network Isolation**:
   - Traffic is segmented across Proxmox bridges (`vmbr0`–`vmbr4`) and VLANs (`30`–`33`), enforced by dedicated firewall VMs (`firewall-gw`, `firewall-mgmt`, `firewall-srv`) and per-VM `nftables` (`apps/*/infra/nftable.conf`).
   - Single external HTTPS ingress via `reverse-proxy` (SWAG + Authelia ForwardAuth/OIDC + internal `minica` CA).
   - SSH is key-only (`config/ssh/`), with `jump` acting as the bastion for VM administration.
4. **Secret Hygiene**:
   - **Never commit** secrets or generated environment files. Gitignored files include `.env`, `.env.generated`, `local.env.generated`, `config/global-config.toml`, `config/global-config.generated.toml`, `config/users-config.toml`, `config/ssh/**/*_key` (except `*.dev`), and `iac/config/{packer,terraform}.env`.
5. **Persistence & Full-Reset Philosophy ("Safe HDD + Reseed Everything Else")**:
   - **Ephemeral NVMe (Cattle)**: The 256 GB NVMe boot SSD (Proxmox host + VM root disks) is disposable—we must be able to wipe and automatically reinstall the entire server from scratch (`preseed` -> Proxmox -> Packer -> Terraform -> Ansible -> `_setup/`).
   - **Durable NAS HDD ("Safe" Storage)**: Only what truly needs to be saved lives on the 8 TB Seagate IronWolf HDD (`/data/{apps,media,cloud,share}`), which `apps/nas/infra/init.sh` preserves across wipes (`blkid` skips formatting existing `ext4`).
   - **3-Tier App Persistence Standard** (enforced when choosing software or designing `_setup/`):
     - **Tier A — Purely Reseedable / Stateless (Preferred)**: 100% recreated from git + `global-config.toml` + `_setup/` (zero HDD state).
     - **Tier B — File-Native on NAS HDD**: User files stored directly as plain files on `/data/{media,cloud,apps/<app>}` (survives resets natively).
     - **Tier C — Local NVMe DB + Automated NAS Backup/Restore**: Never run live MariaDB/Postgres/heavy SQLite directly over NFS `all_squash` (risks file-locking/corruption). Keep live DBs on local VM NVMe, schedule automated dumps (`mariadb-dump`, `pg_dump`, `sqlite3 .backup`) to `/data/{apps,cloud}/<app>/backups/`, and auto-restore the latest dump on first boot if present (otherwise seed fresh).
6. **Single Auth Gate — Native OIDC or Disable-Auth Only (Mandatory)**:
   - Every web-facing service MUST either (a) support **native OIDC** integrated with Authelia (with local password login disabled/hidden when supported), or (b) have **no built-in auth / allow disabling auth** (or trust ForwardAuth headers like `Remote-User`) so SWAG + Authelia is the sole authentication gate.
   - **Any software that forces its own non-OIDC login is disqualified.**
7. **Documentation & Website Maintenance (Mandatory)**:
   - Whenever adding, removing, or modifying VMs, Docker services, ports, domains/SWAG routes, auth/OIDC, firewall rules, NAS mounts/exports, backups, or hardware passthrough:
     - Maintain `# @doc.name`, `# @doc.description`, `# @doc.repo`, `# @doc.icon`, and `# @doc.category` comments directly above each service in `apps/*/src/docker-compose/*.yml` (and `apps/<vm>/docs/meta.json` for non-Docker infrastructure VMs).
     - Update affected reference guides (`docs/*.md`), root `README.md`, and stack `apps/<vm>/README.md` so documentation stays aligned with code.
     - Verify `docs/website/server/` (`parser.py` and `parsers/*.py`) handles any new file or config structure and run `./docs/website/scripts/build.sh` to keep `docs/website/build/data.js` valid (never read or embed secret `.env`/TOML files).

---

## 2. Hardware & Application Landscape

- **Host Hardware**: MSI PRO B760M-P, Intel i5-14400 (iGPU passed through via `pci_igpu_mapping` to `media-server`), 32 GB DDR4, 256 GB NVMe, 8 TB Seagate IronWolf SATA HDD (`pci_sata_mapping` to `nas`).
- **Infrastructure VMs (non-Docker Alpine VMs, `docker: false`)**:
  - `firewall-gw` (Tier 0), `firewall-mgmt` (Tier 1), `firewall-srv` (Tier 1), `jump` (Tier 2), `nas` (Tier 2).
- **Active Docker Stacks** (`enabled=true` in [global-config.default.toml](config/global-config.default.toml)):
  - `dns` (Tier 1): AdGuard Home, Unbound
  - `reverse-proxy` (Tier 2): SWAG, Authelia, Homer, ddns-updater, `minica` (custom Go CA)
  - `management` (Tier 2): Dozzle (+ MCP), Homarr
  - `vpn` (Tier 2): Tailscale *(WIP authkey)*
  - `media-management` (Tier 3): Gluetun, qBittorrent, Prowlarr, FlareSolverr, Radarr, Radarr4k, Sonarr, Sonarr4k, Bazarr, Maintainerr, `cross-seed` *(SABnzbd/Tdarr/Unpackerr commented out)*
  - `media-server` (Tier 3, `kernel: standard` for QSV): Jellyfin (+ Moonbase), Seerr, Yamtrack + Redis, `media-server-backup` *(Plex `.disabled`)*
  - `sandbox` (Tier 3): Traefik, Nginx, zone2
- **Disabled / WIP Stacks** (`enabled=false` in [global-config.default.toml](config/global-config.default.toml)):
  - `cloud` (Nextcloud + Collabora Online, MariaDB, Redis, Immich + VectorChord), `home-automation` (Home Assistant), `harness` (Agent Gateway), `ops` (Zot Registry, webhook gateway), `personal` (Notes, Bookmarks, Recipes, Whiteboard), `sharing` (File Transfer, URL Shortener).

---

## 3. Repository Map & Lifecycle Order

| Path | Purpose |
|---|---|
| `config/` | Master TOML schemas/templates (`global-config.{default,template}.toml`, `users-config.template.toml`) and generated SSH keys (`config/ssh/`). |
| `src/` | Shared bash libraries: `environment/` (`generate_env.sh`, `generate_ssh_keys.sh`), `app-bootstrap/` (`parse_file.sh`, `parse_folder.sh`, `execute_sql.sh`, `trust_certificate.sh`), `utils/` (password/token/hash generators). |
| `preseed/` | Unattended Debian netinst ISO builder (`download_debian_iso.sh`, `generate_preseed_cfg.sh`, `create_preseed_iso.sh`). |
| `environment/` | Grouped orchestration scripts (`init/`, `dev/`, `provision/`, `ops/`), control-plane Docker container (`dev/docker/`), local dev Vagrant VM (`dev/vagrant/`), and CLI dispatcher (`environment/homelab`). |
| `iac/` | Step-by-step IaC: `1.setup_proxmox.sh` (Ansible host setup) -> `2.create_proxmox_vm_template.sh` (Packer Alpine `virt` 9000 & `standard` 9001 templates) -> `3.manage_proxmox_vms.sh` (Terraform 4-tier VMs) -> `4.setup_vm_jump.sh` -> `5.setup_vm.sh` (app deploy). |
| `apps/` | Per-VM stacks: `infra/` (`proxmox.yml`, `nftable.conf`, `init.sh`, `local.env*`), `config/` (`app-config.template.toml`, `.env*`, `networking.env*`), `src/docker-compose/` (`_base.yml` + service files), `apps/<svc>/_setup/` (SQL/bash/templates), and `compose.sh`. |
| `docs/` | Reference guides (`docs/*.md`) and zero-dependency dynamic documentation website (`docs/index.html`, `docs/website/`) deployed directly to GitHub Pages from `main` / `/docs` (with `docs/.nojekyll`). |

---

## 4. Operational Conventions & Guardrails

- **Compose Execution (`apps/*/compose.sh`)**: Always merges `_base.yml` and all active `*.yml` files (plus `*.override` when `--proxmox` is passed), layering `.env.default` -> `.env.generated` -> `.env` and `networking.env*`.
- **First-Boot Double Cycle (`iac/ansible/playbooks/vm/setup.playbook.yml`)**: On initial VM deployment (when `/root/.init` is absent), Ansible runs `compose.sh --proxmox up -d --wait`, pauses 60s, and runs `down`/`up` again so `post_start` DB/API/config seeds take effect cleanly.
- **Line Endings**: All `.sh` scripts, templates, and Linux configs **must** use **LF** line endings (watch out for Windows CRLF conversions).
- **Code Over Docs**: Several sub-READMEs (`preseed/README.md`, `iac/README.md`, `src/README.md`, `apps/{dns,management,media-server}/README.md`) have drifted from the actual implementation. Always verify against the scripts, playbooks, and compose files directly.
- **Documentation Style (Mandatory)**: Keep all documentation (`README.md`, `docs/*.md`, sub-READMEs) professional, concise, clear, and strictly factual. Avoid AI filler, conversational framing, hype adjectives, and marketing catchphrases.
- **Working Tree Caution**: Verify `git status` before making edits; do not overwrite unrelated uncommitted changes or commit credentials.

---

## 5. On-Demand Context & Plans

Load these `.agents/` files only when your task touches those domains:

- **Networking, Proxmox Bridges, VLANs, DNS, TLS, SSO**: [.agents/architecture-and-networking.md](.agents/architecture-and-networking.md)
- **End-to-End IaC Pipeline (Preseed, Ansible, Packer, Terraform, Env/SSH Gen)**: [.agents/automation-and-iac.md](.agents/automation-and-iac.md)
- **Per-App Docker Stacks & Database/API/Template Seeding**: [.agents/apps-and-seeding.md](.agents/apps-and-seeding.md)
- **Known Bugs, Version Traps & Hardcoded Gotchas**: [.agents/known-issues-and-gotchas.md](.agents/known-issues-and-gotchas.md)

Active implementation plans live under `.agents/plan/`:

- **Homelab Master Plan (Active Roadmap)**: [.agents/plan/README.md](.agents/plan/README.md)
- **Points of Attention & Open Decisions Tracker**: [.agents/plan/questions-and-decisions.md](.agents/plan/questions-and-decisions.md)
