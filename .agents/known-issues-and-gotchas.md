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

## 2. Confirmed Bugs Scheduled for Fix (Phase 1 / Respective Phases)

### Control Plane & Environment Scripts (`environment/`, `src/`)
1. **`environment/docker/Dockerfile:38` vs `requirement.txt`**: `Dockerfile` checks `requirements.txt` (plural), while the file is `environment/docker/requirement.txt` (singular). Also, Ansible runs in an isolated `pipx` venv (`Dockerfile:48`) separate from `/venv`, so `proxmoxer` (if used) must be injected into `pipx` or `ansible_python_interpreter=/venv/bin/python3` set.
2. **`environment/*.sh` argument parsing loops**: `3.manage_proxmox_vms.sh`, `4-1.setup_vm_jump.sh`, `generate_env.sh`, `generate_ssh_keys.sh`, and `_.pull_config.sh` lack a `*)` fallback in `while [ $# -gt 0 ]`, causing an infinite loop on unknown/pass-through flags. Additionally, `0.create_preseed_iso.sh`, `1.setup_proxmox.sh`, `2.create_proxmox_vm_template.sh`, and `3.manage_proxmox_vms.sh` pass `"$@"` after `shift`ing arguments away.
3. **`src/environment/generate-env/process_app_template.sh:55,63,71,78`**: Unescaped `sed` replacement/pattern metacharacters (`*`, `[`, `]`, `&`, `|`) in generated passwords/hashes can corrupt substitutions (replace with pure Bash parameter expansion).
4. **`src/environment/generate-env/process_global_config.sh:151`**: Leaves `config/global-config.generated.toml.tmp` behind.
5. **`src/app-bootstrap/trust_certificate.sh:40`**: Uses Bash `[[ ... ]]` in a `#!/bin/sh` script (fails on Debian `dash` containers; switch to POSIX `case`).

### Preseed (`preseed/`)
1. **`preseed/preseed-config/custom/scripts/reset_server.sh:35,45` & `iac/ansible/playbooks/proxmox/reset.playbook.yml:8`**: Defines `USB_BOOT_ENTRY` on line 35 but references undefined `$USB_ENTRY` on line 45; `reset.playbook.yml` invokes the script with no disk argument.
2. **`preseed/src/generate_preseed_cfg.sh:29`**: `$SCRIPT_DIR/config/../.env` resolves to `preseed/src/.env` instead of `preseed/config/.env`.
3. **`preseed/src/create_preseed_iso.sh:75-78`**: Runs `rm -rf /mnt/iso` before `umount /mnt/iso`.

### Proxmox Ansible, Packer & Terraform (`iac/`)
1. **`iac/ansible/playbooks/proxmox/3.hardening.playbook.yml`**: Never reverts `PermitEmptyPasswords yes` or PAM `nullok` added by preseed; uses `pveum aclmod` (use `pveum acl modify`) and `ChallengeResponseAuthentication` (replaced by `KbdInteractiveAuthentication` on Debian 13).
2. **`iac/ansible/playbooks/proxmox/4.prepare-resource-mapping.playbook.yml:44,51-53`**: Adds obsolete `vfio_virqfd` (merged into `vfio` in Linux 6.2+) and reboots unconditionally on every run.
3. **`iac/ansible/playbooks/proxmox/5.additional-setup.playbook.yml:13-19,36,43,50`**: Removes legacy `.list` enterprise repos (PVE 9 uses `.sources` deb822 files); `proxmoxlib.js` regex is fragile; `force: yes` re-downloads ~1 GB of ISOs on every run.
4. **`iac/ansible/playbooks/proxmox/6.setup-user.playbook.yml:62,85,173,184`**: Grants **`VM.Monitor`**, which was **removed in Proxmox VE 9** (replace with `VM.GuestAgent.Audit`); writes `packer.env` and `terraform.env` with mode `0755` instead of `0600`.
5. **`iac/ansible/playbooks/jump/setup.playbook.yml:22-27` & `2.refresh-ssh.playbook.yml:88`**: Runs `file` with `recurse: yes` on `/home/admin/homelab` before cloning it (fails on fresh Jump VM); `2.refresh-ssh.playbook.yml:88` sets private keys to `0700` instead of `0600`.
6. **`iac/ansible/playbooks/vm/setup.playbook.yml:60-77,227`**: Copies `src/app-bootstrap/` and `apps/<app>/` with `0644` (stripping execute bits from helper scripts); `rescue` block uses `set -o pipefail` without `executable: /bin/bash`.
7. **`iac/packer/build.pkr.hcl:34` & `answers.pkrtpl.hcl:29,39`**: `"reset machine-id"` is not a `#` comment and executes `reset`; `answers.pkrtpl.hcl` uses `//` C-style comments instead of `#`.
8. **`iac/terraform/modules/vm/main.tf:43,66`**: `try(var.vm_cfg.specs.additional_disks, [])` and `try(var.vm_cfg.specs.pci_devices, [])` return `null` when omitted, crashing `for_each` (wrap with `coalesce(try(...), [])`).
9. **`iac/terraform/main.tf:30-33,50,63,78,93`**: `local.vms_by_tier[0..3]` crashes if any tier is empty (use `lookup`); alphabetical VMID assignment shifts IDs when VMs are toggled (move to explicit `vm_id` in `proxmox.yml`).

### App Stacks, Compose & Seeding (`apps/`)
1. **`apps/vpn/infra/init.sh:1`**: Missing `#!/bin/sh` shebang (fails `ENOEXEC` when run directly by cloud-init `runcmd`).
2. **`apps/media-server/infra/init.sh:7-8`**: Uses `gpasswd --add` on Alpine without `shadow` installed (Alpine uses `addgroup`).
3. **`apps/media-server/infra/proxmox.yml:34`**: Second NAS mount IP is `10.10.32.31` instead of `10.10.32.30`.
4. **`apps/management/apps/homarr/_setup/sql/init.sql:18`**: Missing `DELETE FROM "user"` before `INSERT` (causes PK error on restart; replaced in Phase 1C Homarr v2).
5. **`apps/media-management/apps/prowlarr/_setup/sql/init.sql:107`**: `Sonarr 4K` points to `.23` (Radarr 4K's IP) instead of `.25`.
6. **`apps/media-management/apps/{radarr,radarr4k,sonarr,sonarr4k}/_setup/sql/init.sql`**: Positional `INSERT INTO QualityProfiles/CustomFormats/QualityDefinitions VALUES(...)` without column lists; `radarr/init.sql` deletes/inserts `QualityDefinitions` twice.
7. **`apps/media-server/apps/seerr/_setup/templates/settings.json`**: Uses `${API_KEY_OVERSEERR}` / `${WEBHOOK_OVERSERRR_DISCORD}` instead of `API_KEY_SEERR` / `WEBHOOK_SEERR_DISCORD`; ports are quoted strings; configures Plex (`mediaServerType: 1`) instead of Jellyfin.
8. **`apps/media-server/apps/jellyfin/_setup/templates/plugins/open-subtitles.xml`**: Invalid XML `<Username ${...}/>` and `<Password ${...}/>`.
9. **`apps/dns/apps/adguard/_setup/templates/conf.yml:113-116`**: Filter `id: 3` named `OISD Full` points to `adaway.org/hosts.txt`.
10. **`apps/reverse-proxy/apps/homer/_setup/templates/config.yml:209`**: Uses `${EXTERNAL_DOMAIN}` which is not passed by `homer.yml`.
