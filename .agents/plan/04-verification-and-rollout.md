# Phase 1D: Staged Verification, Rollout & Reinstall Plan

**Goal**: Verify every upgraded stack locally first, validate Debian 13.8 Preseed + Proxmox VE 9 on a local **Vagrant VM** (with updated walkthrough docs), build/test `cloud`, `home-automation`, and `sandbox` locally, then perform the clean bare-metal server reinstall and live smoke tests before kicking off the post-reinstall `ops` / `management` / `harness` wave.

---

## Stage 1 — Local Verification of Upgraded Baseline *(In Progress)*

| Component | Status | Verification Summary / Checklist |
|---|---|---|
| **`media-management`** | **Verified OK** | All 13 containers boot healthy locally (`gluetun` WireGuard, `qbittorrent`, `prowlarr` 3.1.0 + 6 synced indexers via `sync_trackers.sh`, `cross-seed` private discovery, `radarr`/`sonarr`/`bazarr` + 4K counterparts, `flaresolverr`, `maintainerr`, `mm-dozzle-agent`). `infra/init/create_dirs.sh` verified via `qbittorrent-pre-start`. |
| **`dns` (AdGuard / Unbound)** | **Accepted OK** | Phase 1C/3C changes accepted; full live DNS & filter verification runs in Stage 4. |
| **`nas` (Samba / NFS)** | **Verified OK** | Samba (`192.168.1.200:445`) confirmed operational from Windows client after switching Wi-Fi profile to `Private`. |
| **`media-server`** | **Next Immediate Step** | Boot `apps/media-server` locally via `./compose.sh up -d --wait` and verify: `jellyfin-pre-start` runs `/_infra_init/create_dirs.sh /data` cleanly; Jellyfin `12.4` completes wizard (`StartupWizardCompleted == true`), loads plugins (`Buco7854` SSO, `Moonbase`, `OpenSubtitles`, `Merge Versions`), creates unified libraries with `-4k.mblink` paths; `seerr` v3.5.2 loads `settings.json` with 4K profiles/dirs; `yamtrack` `0.26.3` migrations succeed; `backup_restore.sh` defaults cleanly; idempotent across `down`/`up` restart. *(Note: `plex.yml.disabled` untouched; QSV hardware transcode already verified live on Proxmox VM.)* |

---

## Stage 2 — Local Vagrant VM: Debian 13.8 Preseed + Proxmox VE 9 Walkthrough

Once `media-server` passes Stage 1, run through the full host bootstrap on a local **Vagrant VM** while updating the repo's reproducible walkthrough documentation:

1. **Control Plane (`environment/`)**:
   - Rebuild control container (`environment/homelab` / `./local_env.sh`).
   - Verify `cat /etc/debian_version` (`13.x`), `proxmoxer`/`requests` (system + `pipx` Ansible Python), `ansible --version`, `community.general >=14.1.0`, `community.proxmox >=2.1.0`, `terraform version >=1.8.0`, `packer version`.
   - Run `./_.initialise.sh` (`generate_env.sh --auto` & `generate_ssh_keys.sh --auto --reset`).
2. **Debian 13.8 Preseed ISO (`preseed/`)**:
   - Build `--dev` ISO (`./0.create_preseed_iso.sh --preseed-cfg --dev`).
   - Boot unattended in local VM / Vagrant (BIOS & UEFI) and verify static IP, `automation` SSH key login, `sshd -t` exit `0`, and `/root/bin/reset_server.sh` syntax.
3. **Proxmox VE 9 Host Setup (`iac/1.setup_proxmox.sh --dev`)**:
   - Verify `uname -r` ends in `-pve`, `pveversion` shows `9.x`, deb822 `pve-no-subscription` apt clean, SSH hardened (`PermitRootLogin no`, `PasswordAuthentication no`, `KbdInteractiveAuthentication no`, `PermitEmptyPasswords no`).
   - Verify `TerraformRole` / `PackerRole` permissions (`VM.GuestAgent.Audit`, no `VM.Monitor`), `iac/config/{packer,terraform}.env` mode `0600`, subscription nag suppressed.
4. **Update Documentation**:
   - Record exact commands, prerequisites, troubleshooting tips, and repeatable Vagrant test steps so the entire Preseed + Proxmox 9 test can be rerun cleanly anytime.

*(Milestone: full upgraded baseline feature-parity ready — replaces old stack + Portainer swapped for Dozzle.)*

---

## Stage 3 — Pre-Reinstall Local Build & Test (New Stacks)

Build and verify locally via Docker Compose before wiping/reinstalling the bare-metal server:

1. **`apps/cloud`** ([12-cloud-nextcloud.md](12-cloud-nextcloud.md)): Nextcloud 35 + Collabora Online + Immich v3.4.2 + VectorChord (no ML container for now), OIDC config, Tier C backup hooks.
2. **`apps/home-automation`** ([09-home-automation.md](09-home-automation.md)): Home Assistant + `hass-oidc-auth` + automated onboarding + LAN device allowlist.
3. **`apps/sandbox`** ([13-sandbox-app-deployer.md](13-sandbox-app-deployer.md)): **`sbx` CLI** mini-PaaS + Traefik dynamic routing.

---

## Stage 4 — Full Bare-Metal Server Reinstall & Live Smoke Tests

1. **Pre-wipe safety check**: Ensure off-box backups exist for anything needed outside the 8 TB NAS `ext4` disk (`apps/nas/infra/init.sh` skips formatting existing `ext4` via `blkid`). Keep snapshots before any one-way DB migrations (`Homarr v2`, `Jellyfin 12`, `Radarr v7`, `Prowlarr v3`, `Maintainerr v3`, `Immich v3`, `Nextcloud 35`).
2. **Provisioning**:
   - `terraform init -upgrade`, `terraform validate` *(verifies new `init_scripts` cloud-init transfer)*, `terraform plan`, `terraform apply`.
   - Build Alpine `3.25.0` Packer templates (`virt` `9000` & `standard` `9001`).
   - Confirm 4-tier boot order (`firewall-gw` -> `dns`/`firewall-mgmt`/`firewall-srv` -> `jump`/`management`/`nas`/`reverse-proxy`/`vpn` -> `media-management`/`media-server`/`sandbox`/`cloud`/`home-automation`).
   - Verify cloud-init (`/var/log/cloud-init.log`, `/root/init_script.sh` & `/root/init/` ran and cleaned up), VLAN trunks, `nftables`, Docker, and NFS mounts.
3. **App Deployment & Deferred Live Checks** (`./environment/homelab setup <vm>`):

| Stack / Service | Live Verification Checks |
|---|---|
| **DNS (`adguard`, `unbound`)** | `adguard` v1.0.2 & `madnuttah/unbound` healthy (no `chroot` errors); internal `*.<INTERNAL_DOMAIN>` resolution; all 7 filter lists loaded. |
| **Reverse Proxy (`minica`, `swag`, `authelia`, `homer`, `ddns-updater`)** | `minica` CA cert generation; `swag` `nginx -t` clean (including `bazarr4k`); `authelia` 4.39.28 logs clean; `homer` dashboard links; `ddns-updater` clean. |
| **SSO / OIDC End-to-End** | Log in via Authelia OIDC (`admin` + test user) into **Homarr**, **Jellyfin**, **Yamtrack**, **Seerr**, **Nextcloud**, **Immich**, and **Home Assistant**; verify ForwardAuth on **Dozzle**, **AdGuard**, and `*arr`. |
| **Management (`homarr`, `dozzle`)** | `homarr` v2.16.0 idempotent across restart; **Dozzle** connects to all `dozzle-agent` hosts (`:7007`), streams logs, Start/Stop/Restart actions work (`DOZZLE_ENABLE_ACTIONS=true`), `/api/mcp` responds (`DOZZLE_ENABLE_MCP=true`). |
| **VPN (`tailscale`)** | Real VM subnet routing + Split DNS preserving local-LAN entry flow (`jump` SSH, AdGuard -> SWAG + Authelia). |
| **Media Management & Server** | Live rollout of latest commits (`create_dirs.sh`, `sync_trackers.sh`, `cross-seed`, `bazarr4k`), zero Radarr 4K path warnings, Jellyfin QSV `/dev/dri/renderD129` transcode & `Merge Versions`. |
| **`cloud`, `home-automation`, `sandbox`** | Live NFS/backup mounts, LAN allowlists for HA, `sbx` deploy/routing inside `sandbox`. |

---

## Stage 5 — Post-Reinstall Wave (`ops` + `management` Monitoring/Webhooks + `harness`)

Write the dedicated implementation plan once the reinstalled server is stable, covering:
- **`apps/ops`**: `zot` private registry + signed HMAC-SHA256 webhook redeploys.
- **`apps/management`**: Monitoring & central webhook hub (redeploys, backups, container up/down alerts e.g. via Dozzle, Seerr/Overseerr requests, release/CVE watchers).
- **`apps/harness`**: Debug gateway (`agent-ro` + Dozzle MCP) designed to evolve into continuous autonomous agents + persistent "second brain" data.
