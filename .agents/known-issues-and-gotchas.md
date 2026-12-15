# Known Bugs, Gotchas & Version Traps

Load this context when troubleshooting existing scripts or planning fixes alongside upgrades.

---

## 1. Intentional / "How It Works" Operational Notes

These behaviors are intentional or expected constraints under normal usage (not bugs to fix blindly):

1. **`environment/generate_ssh_keys.sh:55`**: Skipping `$RESET_ARGS` for `proxmox` host key generation is **intentional** so `--reset` rotates VM/app keys without wiping Proxmox host keys.
2. **`environment/4-2.setup_vm.sh:88` & `iac/ansible/inventory.ini`**: Hardcoded `192.168.1.200` works as long as the Proxmox host stays at `.200`; update these if the host LAN IP ever changes.
3. **`src/app-bootstrap/lib/install_dependencies.sh:32-42`**: Checks `command -v "$dep"` against package names (`sqlite`, `ca-certificates`, `gettext`). Idempotent and reliable, though it re-runs `apk`/`apt-get` on boot when the package name doesn't match a binary name.
4. **`iac/packer/config/post_install.sh:16` & `iac/packer/ansible/setup.playbook.yml`**: Hardcoded `/dev/sda3` assumes Packer's single `scsi0` disk layout. Setting `PermitRootLogin no` inside the Ansible provisioner does not break subsequent Packer `shell` provisioners because Packer reuses its existing SSH connection.
5. **`iac/terraform/modules/vm/main.tf:81-83`**: `lifecycle { ignore_changes = [network_device] }` is **intentional** to avoid Proxmox MAC-regeneration churn on every apply; NIC/VLAN edits require tainting/recreating the VM (or updating in Proxmox directly).

---

## 2. Confirmed Bugs Scheduled for Fix (Remaining in Phase 1C)

*(Phase 1A & 1B bugs in `environment/`, `src/`, `preseed/`, `iac/`, `apps/{vpn,media-server}/infra/` have been fixed.)*

### App Stacks, Compose & Seeding (`apps/` — Phase 1C)
1. **`apps/management/apps/homarr/_setup/sql/init.sql:18`**: Missing `DELETE FROM "user"` before `INSERT` (causes PK error on restart; replaced in Phase 1C Homarr v2).
2. **`apps/media-management/apps/prowlarr/_setup/sql/init.sql:107`**: `Sonarr 4K` points to `.23` (Radarr 4K's IP) instead of `.25`.
3. **`apps/media-management/apps/{radarr,radarr4k,sonarr,sonarr4k}/_setup/sql/init.sql`**: Positional `INSERT INTO QualityProfiles/CustomFormats/QualityDefinitions VALUES(...)` without column lists; `radarr/init.sql` deletes/inserts `QualityDefinitions` twice.
4. **`apps/media-server/apps/seerr/_setup/templates/settings.json`**: Uses `${API_KEY_OVERSEERR}` / `${WEBHOOK_OVERSERRR_DISCORD}` instead of `API_KEY_SEERR` / `WEBHOOK_SEERR_DISCORD`; ports are quoted strings; configures Plex (`mediaServerType: 1`) instead of Jellyfin.
5. **`apps/media-server/apps/jellyfin/_setup/templates/plugins/open-subtitles.xml`**: Invalid XML `<Username ${...}/>` and `<Password ${...}/>`.
6. **`apps/dns/apps/adguard/_setup/templates/conf.yml:113-116`**: Filter `id: 3` named `OISD Full` points to `adaway.org/hosts.txt`.
7. **`apps/reverse-proxy/apps/homer/_setup/templates/config.yml:209`**: Uses `${EXTERNAL_DOMAIN}` which is not passed by `homer.yml`.
