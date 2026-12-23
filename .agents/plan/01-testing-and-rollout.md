# 01: Testing, Moonfin Setup & Bare-Metal Rollout

**Goal**: Finish local testing for `media-server` (including exporting Moonfin settings and setting up the Smart TV), `cloud`, and `home-automation`, complete the Debian `13.8` Preseed + Proxmox VE `9` Vagrant test, and perform the clean bare-metal server reinstall with live smoke tests.

---

## Stage 1 — Finish Local Testing & Moonfin Configuration

### 1.1 `media-server`, Moonfin Export & Smart TV Setup
1. **Local `apps/media-server` verification**:
   - Boot via `./compose.sh up -d --wait`.
   - Verify `jellyfin-pre-start` runs `/_infra_init/create_dirs.sh /data` cleanly.
   - Verify Jellyfin `12.4` completes setup (`StartupWizardCompleted == true`), loads all `init_plugins.sh` plugins (`Intro Skipper`, `File Transformation`, `InPlayerEpisodePreview`, `Home Screen Sections`, `Skin Manager`, `Buco7854` SSO, `Open Subtitles`, `TheTVDB`, `Moonbase`, `Merge Versions`) resolving `.NET 10` / Jellyfin 12 builds cleanly, and creates unified libraries with `-4k.mblink` paths.
   - Verify `seerr` v3.5.2 loads `settings.json` with 4K profiles/dirs, `yamtrack` `0.26.3` migrations succeed, `backup_restore.sh` defaults cleanly, and restarts (`down`/`up`) are idempotent.
   - Keep `plex.yml.disabled` untouched (QSV hardware transcode is already verified live on Proxmox).
2. **Finish Moonfin config locally & export to global config**:
   - Complete Moonfin configuration locally in the UI (layout, libraries, home rows, playback/subtitle preferences, Seerr proxy options).
   - Export the finalized settings back into `apps/media-server/apps/jellyfin/_setup/templates/plugins/moonbase.xml` (and any required `global-config.*.toml` / template variables) so server deployments seed them automatically with zero manual UI setup.
   - Re-test a fresh local `down`/`up` (or wiped plugin config) to confirm the exported settings apply automatically.
3. **Set up Moonfin on the Smart TV**:
   - Follow the step-by-step guide in `apps/media-server/README.md` (Android TV / Google TV / Fire TV, Samsung Tizen `.wgt`, or LG webOS `.ipk` + Homebrew Channel + Auto Dev Token Refresh).
   - Connect to Jellyfin, sign in via Quick Connect (with Authelia SSO active), and verify library playback/audio passthrough and the proxied Seerr request tab.
   - **References**: [Moonfin Plugin](https://github.com/Moonfin-Client/Plugin), [Reverse-Proxy & Seerr Wiki](https://github.com/Moonfin-Client/Plugin/wiki/Reverse-Proxy-and-Seerr), Discussions `#92` & `#313`, and [Moonfin Smart-TV](https://github.com/Moonfin-Client/Smart-TV).

### 1.2 Finish Testing `home-automation` (`apps/home-automation`)
Base stack, `hass-oidc-auth` `v1.4.0`, and Authelia OIDC are already verified locally. Remaining checks:
- Verify automated `/api/onboarding/*` behavior on a clean start vs restored `.storage/` state.
- Verify Tier C daily SQLite (`home-assistant_v2.db`) + `.storage/` backup and first-boot auto-restore (`BACKUP_ENABLED=true`).
- Verify strict least-privilege outbound LAN IoT allowlist rules (Philips Hue, Xiaomi Home, Ulanzi TC001 / AWTRIX 3) across `firewall-gw` / `interfaces.j2` — exact IP/port only, no port `22`, no blanket `192.168.1.0/24`, zero LAN -> HA ingress.

### 1.3 Finish Testing `cloud` (`apps/cloud`)
Base stack, Nextcloud `35.0.4`, Euro-Office `v9.3.10`, Immich `v3.4.2`, and Authelia OIDC are already verified locally. Remaining checks:
- Verify end-to-end Nextcloud + Euro-Office document create, edit, and save round-trip (`StorageUrl=http://nextcloud/`, `JWT_SECRET`).
- Verify Immich photo upload, library browse, and `oauthAutoLaunch: true` / `passwordLogin: false` flow (and mobile redirect if used).
- Verify NFS mount permission handling (`check_data_directory_permissions => false`) and `nextcloud-cron` execution.
- Verify sync/DAV/OIDC client auth bypass (`/remote.php/`, `/ocs/`, and `/index.php/apps/user_oidc/` are **not** gated behind Authelia ForwardAuth).
- Verify Tier C daily MariaDB (`nextcloud`) and PostgreSQL/VectorChord (`immich`) backup dumps + first-boot auto-restore.

### 1.4 Build & Locally Test `sbx` CLI (`apps/sandbox`)
- Implement and test the CLI-only `sbx` deployer specified in [03-sandbox-sbx-cli.md](03-sandbox-sbx-cli.md) (can run right before or right after Stage 2).

---

## Stage 2 — Finish Testing Debian 13.8 Preseed + Proxmox VE 9 (Vagrant)

1. **Control Plane (`environment/dev/docker/`)**:
   - Rebuild the control container.
   - Verify `cat /etc/debian_version` (`13.x`), `xorriso`, `mount -o loop`, `proxmoxer`/`requests` (both system and Ansible `pipx` env), `ansible --version`, `community.general >=14.1.0`, `community.proxmox >=2.1.0`, `terraform version >=1.8.0`, and `packer version`.
   - Run `./_.initialise.sh` (`generate_env.sh --auto` & `generate_ssh_keys.sh --auto --reset`).
2. **Debian `13.8` Preseed ISO (`preseed/`)**:
   - Build `--dev` ISO (`./0.create_preseed_iso.sh --preseed-cfg --dev`), confirming `isolinux/` & `boot/grub/efi.img` hybrid BIOS/UEFI paths.
   - Boot unattended in local VM / Vagrant (BIOS & UEFI).
   - Verify static IP, `trixie-security`/`trixie-updates` apt sources and package resolution (`bind9-dnsutils` / transitional `dnsutils`), `automation` SSH key login, `sshd -t` exit `0`, and `/root/bin/reset_server.sh` syntax.
3. **Proxmox VE `9` Host Setup (`iac/1.setup_proxmox.sh --dev`)**:
   - Verify `uname -r` ends in `-pve` and `pveversion` shows `9.x`.
   - Verify deb822 `pve-no-subscription` apt is clean (`pve-enterprise.sources` and `ceph.sources` removed).
   - Verify `ifreload -a` (`ifupdown2`) and `iptables-nft` load `vmbr0`–`vmbr4` and DNAT/SNAT/FORWARD rules cleanly after reboot.
   - Verify `pvesh create /cluster/mapping/pci` creates `pci_igpu_mapping` and `pci_sata_mapping` cleanly.
   - Verify SSH hardening (`PermitRootLogin no`, `PasswordAuthentication no`, `KbdInteractiveAuthentication no`, `PermitEmptyPasswords no`).
   - Verify `TerraformRole` / `PackerRole` permissions (`VM.GuestAgent.Audit` present, `VM.Monitor` absent; confirm whether Packer `proxmox` plugin `1.2.4` or Terraform `bpg/proxmox 0.125.2` needs additional `VM.GuestAgent.*` privileges or hits PVE 9.2+ routing issues), `iac/config/{packer,terraform}.env` mode `0600`, subscription nag suppressed, and `vfio_virqfd` absent.
4. **Refresh Vagrant Box & Record Findings**:
   - Rebuild `environment/dev/vagrant/boxes/virtualbox.box` if needed once the Trixie ISO passes cleanly.
   - Capture exact commands and any troubleshooting fixes for the docs overhaul ([02-documentation-and-architecture-site.md](02-documentation-and-architecture-site.md)).

---

## Stage 3 — Full Bare-Metal Server Reinstall & Live Smoke Tests

1. **Pre-wipe safety check**:
   - Back up any off-box files needed outside the 8 TB NAS `ext4` disk (`apps/nas/infra/init.sh` skips formatting existing `ext4` via `blkid`).
   - If an older `/data/apps/yamtrack` directory exists on the 8 TB HDD from prior runs, reconcile/migrate it with the current local NVMe DB + `/data/backups/extern/yamtrack` and `/data/apps/extern/` zone layout.
   - Take snapshots before any one-way DB migrations (`Homarr v2`, `Jellyfin 12`, `Radarr v7`, `Prowlarr v3`, `Maintainerr v3`, `Immich v3`, `Nextcloud 35`).
2. **One-time Tailscale external prerequisite** (for zero-touch rejoin):
   - Create OAuth Client in Tailscale Admin Console with `auth_keys` (Write) scoped to `tag:homelab-router`.
   - Add `autoApprovers.routes` in Tailscale ACL policy for `tag:homelab-router` covering `TS_ROUTES` (and `exitNode` if enabled).
   - Set Global Nameserver to `192.168.1.200` with Override DNS servers enabled. *(Offline fallback: disconnect Tailscale or toggle off "Use Tailscale DNS" on the client if the homelab is offline; optional Split DNS restricted to `${INTERNAL_DOMAIN}` remains an alternative.)*
3. **Provisioning**:
   - `terraform init -upgrade`, `terraform validate` (verifies `init_scripts` cloud-init transfer), `terraform plan`, `terraform apply` (confirm `bpg/proxmox 0.125.2` `proxmox_virtual_environment_file` and `disk` blocks produce zero spurious diffs).
   - Build Alpine `3.25.0` Packer templates (`virt` `9000` & `standard` `9001`, Linux `7.3 LTS`, GRUB `2.16`, Docker `29.10`): verify `USE_EFI=1 setup-alpine` partitions (`/dev/sda1` EFI, `/dev/sda2` swap, `/dev/sda3` root for `post_install.sh`), `iso9660`/`cloud-init`/`qemu-guest-agent`/`cloud-utils-growpart`/`e2fsprogs-extra`, Docker `29.10` Compose `post_start` hook support, `linux-firmware-intel`/`intel-media-driver`/`libva-utils` (`standard` kernel) + `nftables`/`nfs-utils`/`samba`, and `ansible` on `jump`.
   - Confirm 4-tier boot order (`firewall-gw` -> `dns`/`firewall-mgmt`/`firewall-srv` -> `jump`/`management`/`nas`/`reverse-proxy`/`vpn` -> `media-management`/`media-server`/`sandbox`/`cloud`/`home-automation`).
   - Verify `/var/log/cloud-init.log`, `/root/init_script.sh` + `/root/init/` cleanup, VLAN trunks, `nftables`, Docker, and NFS mounts.
   - *(Note: if Proxmox `pve-firewall` is ever enabled later, PVE 9 enforces stricter syntax — no leading-zero ports, `<=18`-char security group names.)*
4. **App Deployment & Live Verification** (`./environment/homelab setup <vm>`):

| Stack / Service | Live Verification Checks |
|---|---|
| `dns` (`adguard`, `unbound`) | `adguard v1.0.2` & `madnuttah/unbound` healthy (no `chroot` errors); `*.<INTERNAL_DOMAIN>` resolution; all 11 filter lists + `user_rules.txt` loaded. |
| `reverse-proxy` (`minica`, `swag`, `authelia`, `homer`, `ddns-updater`) | `minica` multi-stage Alpine `3.25` build outputs `/swag/www/root.crt` & `/swag/keys-private/cert.{crt,key}`; `swag` `nginx -t` clean (incl. `bazarr4k`, `/moonfin`); SWAG `authelia-server.conf` (`/api/authz/auth-request`) works with `authelia 4.39.28` `server.address: 'tcp://:9091/authelia'`; `homer` links; `ddns-updater` clean. |
| SSO / OIDC End-to-End | Authelia OIDC login (`admin` + test user) into **Homarr**, **Jellyfin**, **Yamtrack**, **Nextcloud**, **Immich**, **Home Assistant**; ForwardAuth on **Dozzle**, **AdGuard**, `*arr`. |
| `management` (`homarr`, `dozzle`) | `homarr v2.16.0` idempotent across restart; **Dozzle** connects to all `dozzle-agent` hosts (`:7007`), streams logs, actions work (`DOZZLE_ENABLE_ACTIONS=true`), `/api/mcp` responds (`DOZZLE_ENABLE_MCP=true`). |
| `vpn` (`tailscale`) | Real VM subnet routing + Split DNS preserving local-LAN entry flow (`jump` SSH, AdGuard -> SWAG + Authelia). |
| `media-management` & `media-server` | Live rollout (`create_dirs.sh`, `sync_trackers.sh`, `cross-seed`, `bazarr4k`), zero Radarr 4K path warnings, Jellyfin QSV `/dev/dri/renderD129` transcode, `Merge Versions`, exported Moonfin config & TV playback. |
| `cloud`, `home-automation`, `sandbox` | Live NFS/backup mounts, HA LAN allowlists, `sbx` deploy/routing inside `sandbox`. |

- **Minor caveat to watch**: `maintainerr/_setup/bash/sync_rules.sh` polls `60s` (`20×3s`) vs `90s` healthcheck `start_period` — bump poll timeout if cold-boot timeout recurs.
