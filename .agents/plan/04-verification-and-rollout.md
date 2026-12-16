# Track 4: Verification, Clean-Room Rollout & Rollback Plan

**Goal**: Prove that every upgraded dependency, Debian 13 Preseed, Proxmox VE 9 setup, Alpine 3.25 VM template, and Docker seeding script works from a **completely clean slate** before applying upgrades to the live homelab.

---

## 0. Pre-Rollout Code & Diff Review Checkpoint (Next Session First Step)

Before running any clean-room build or live rollout:
1. Review `git status` and `git diff` across all **Phase 0, 1A, 1B, and 1C** changes (`environment/`, `src/`, `preseed/`, `iac/`, `config/`, `apps/`).
2. Double-check any final tweaks, pin adjustments, or naming/firewall details and commit the Phase 0–1C changes cleanly before proceeding to Section 1 below.

---

## 1. Clean-Room End-to-End Verification (Dev / Sandbox First)

Execute in order using `--dev` (`environment/local_vm.sh` + local dev keys) or an isolated test target:

1. **Control Plane (`environment/`)**:
   - Rebuild `environment` Docker image (`./local_env.sh`).
   - Verify inside container:
     - `cat /etc/debian_version` shows `13.x` (`trixie`).
     - `python3 -c "import proxmoxer, requests; print(proxmoxer.__version__)"` succeeds (and Ansible's `pipx` Python can `import proxmoxer`).
     - `ansible --version`, `ansible-galaxy collection list` (`community.general >=14.1.0`, `community.proxmox >=2.1.0`), `terraform version` (`>=1.8.0`), `packer version`.
   - Run `./_.initialise.sh` (verify `generate_env.sh --auto` leaves no `.tmp` files and `generate_ssh_keys.sh --auto --reset` resets `proxmox`, `vm`, and `apps/*` keys cleanly).
2. **Debian 13.8 Preseed ISO (`preseed/`)**:
   - Run `./0.create_preseed_iso.sh --preseed-cfg --dev`.
   - Boot the generated `debian-13.8.0-amd64-netinst_preseed_dev.iso` unattended in VirtualBox (BIOS & UEFI).
   - Verify after reboot: static IP `192.168.1.200`, `automation` SSH key login works, `sshd -t` exits 0, `/root/bin/reset_server.sh` passes shellcheck/syntax check.
3. **Proxmox VE 9 Host Setup (`iac/1.setup_proxmox.sh --dev`)**:
   - Verify `uname -r` ends in `-pve`, `pveversion` shows `9.x`.
   - Verify `apt update` runs cleanly with zero enterprise repo errors (only `.sources` deb822 `pve-no-subscription` active).
   - Verify `/etc/ssh/sshd_config` has `PermitRootLogin no`, `PasswordAuthentication no`, `KbdInteractiveAuthentication no`, `PermitEmptyPasswords no`.
   - Verify `pveum role list` / `pveum role permissions TerraformRole` & `PackerRole` contain `VM.GuestAgent.Audit` and **no** `VM.Monitor`.
   - Verify `pvesh get /cluster/mapping/pci` (on bare-metal hardware) and UI subscription nag suppressed.
   - Verify `iac/config/{packer,terraform}.env` permissions are `0600`.
4. **Alpine 3.25 VM Templates (`iac/2.create_proxmox_vm_template.sh --auto`)**:
   - Verify both `virt` (VMID `9000`) and `standard` (VMID `9001`) build without Packer or Ansible errors.
   - Re-run `setup-cloud-init` / clean verification.
5. **Terraform VM Provisioning (`iac/3.manage_proxmox_vms.sh`)**:
   - Run `terraform init -upgrade`, `terraform validate`, `terraform plan` (inspect for unexpected replacements/recreations!), `terraform apply`.
   - Confirm all 4 tiers boot in order (`firewall-gw` -> `dns`/`firewall-mgmt`/`firewall-srv` -> `jump`/`management`/`nas`/`reverse-proxy`/`vpn` -> `media-management`/`media-server`/`sandbox`).
   - Verify cloud-init succeeded on every VM (`/var/log/cloud-init.log`), VLAN trunks (`ethN.30..33`) are up, `nftables` active, `docker` 29.10 running, `/root/init_script.sh` ran & deleted, and `/data` NFS mounts attached on `media-management`/`media-server`.
6. **Jump & App Deployment (`iac/4.setup_all_vms.sh`)**:
   - Verify Jump clones repo, refreshes configs, and deploys every enabled app VM through the `/root/.init` double `compose down/up` cycle without errors.

---

## 2. Per-Stack Seeding & Functional Smoke Tests

Run on freshly seeded containers **and** again after a `docker compose down && docker compose up -d` restart to prove **idempotency**:

| Stack / Service | Verification Checks |
|---|---|
| **DNS (`adguard`, `unbound`)** | `adguard` v1.0.2 & `madnuttah/unbound` healthy (no `chroot` permission errors); `dig @<dns_ip> homarr.<INTERNAL_DOMAIN>` resolves; no `schema_version` errors in AdGuard logs; all 7 filter lists loaded. |
| **Reverse Proxy (`minica`, `swag`, `authelia`, `homer`, `ddns-updater`)** | `minica` builds & generates `root.crt`; `curl -k https://<INTERNAL_DOMAIN>/ca` returns cert; `swag` `nginx -t` clean; `authelia` 4.39.28 logs zero config deprecations/errors; `homer` dashboard loads all links; `ddns-updater` logs clean. |
| **SSO / OIDC End-to-End** | Log in via Authelia OIDC (`admin` + a test user in `family`/`user` group) into **Homarr**, **Jellyfin**, and **Yamtrack** (and verify ForwardAuth on **Dozzle** / **AdGuard** / **Arr**) — verify `groups`, `email`, and `preferred_username` claims map admin rights properly. |
| **Management (`homarr`, `dozzle`)** | `homarr` v2.16.0 starts cleanly, `execute_sql.sh` exits `0` on **both** 1st boot and restart (`admin_default` PK conflict fixed!), Dashboard & groups intact; **Dozzle** connects outbound to all `dozzle-agent` hosts (`:7007`), logs stream, Start/Stop/Restart actions work (`DOZZLE_ENABLE_ACTIONS=true`), and `/api/mcp` responds (`DOZZLE_ENABLE_MCP=true`). |
| **Media Management (`prowlarr`, `radarr*`, `sonarr*`, `bazarr`, `maintainerr`, `qbittorrent`, `gluetun`, `flaresolverr`)** | Every `init.sql` exits `0` on 1st boot and restart with zero SQLite column/syntax errors; Prowlarr v3 syncs indexers to `Sonarr`, `Sonarr 4K` (`.25`), `Radarr`, `Radarr-4k`; Maintainerr 3.x connects to Jellyfin; FlareSolverr test passes; qBittorrent reachable through Gluetun VPN. |
| **Media Server (`jellyfin`, `seerr`, `yamtrack`)** | Jellyfin 12.4 wizard completed (`StartupWizardCompleted == true`), all plugins including `Buco7854` SSO installed & loaded, QSV `/dev/dri/renderD129` hardware transcode passes; Seerr v3.5.x connects to Jellyfin + Radarr/Sonarr with valid `settings.json`; Yamtrack `0.26.3` migrations succeed; `plex.yml.disabled` untouched. |
| **Opt-In Backups & `redeploy_app.sh`** | Verify `src/app-bootstrap/backup_restore.sh` defaults to `BACKUP_ENABLED=false`, zone-isolated `/data/backups/{extern,intern}` mounts attach cleanly, and `environment/redeploy_app.sh` on `jump` pulls & recreates a target service cleanly. |
| **Planned Phase 4–5 Stacks (`cloud`, `vpn`, `harness`, `ops`, `home-automation`, `personal`, `sharing`)** | Run `docker compose config` / folder validation on cleaned post-Phase-0 stacks so every blueprint validates cleanly before Phases 3–5. |

---

## 3. Clean-Reinstall & Backup Notes

Since the host will be **reinstalled from scratch** via Debian `13.8.0` Preseed + Proxmox VE 9, ensure off-box backups exist for any media/appdata you want to preserve before wiping the NVMe boot drive (the 8 TB NAS `ext4` disk is preserved by `apps/nas/infra/init.sh` if not wiped). Keep pre-upgrade snapshots/archives before applying any live container upgrades so one-way DB migrations (`Homarr v2`, `Jellyfin 12`, `Radarr v7`, `Prowlarr v3`, `Maintainerr v3`, `Immich v3`, `Nextcloud 35`) can be restored cleanly if needed.
