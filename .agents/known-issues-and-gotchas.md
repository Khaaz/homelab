# Known Bugs, Gotchas & Version Traps

Load this context when troubleshooting existing scripts or planning fixes alongside upgrades.

---

## 1. Intentional / "How It Works" Operational Notes

These behaviors are intentional or expected constraints under normal usage (not bugs to fix blindly):

1. **`environment/init/generate_ssh_keys.sh:55`**: Skipping `$RESET_ARGS` for `proxmox` host key generation is **intentional** so `--reset` rotates VM/app keys without wiping Proxmox host keys.
2. **`environment/provision/4-2.setup_vm.sh:88` & `iac/ansible/inventory.ini`**: Hardcoded `192.168.1.200` works as long as the Proxmox host stays at `.200`; update these if the host LAN IP ever changes.
3. **`src/app-bootstrap/lib/install_dependencies.sh:32-42`**: Checks `command -v "$dep"` against package names (`sqlite`, `ca-certificates`, `gettext`). Idempotent and reliable, though it re-runs `apk`/`apt-get` on boot when the package name doesn't match a binary name.
4. **`iac/packer/config/post_install.sh:16` & `iac/packer/ansible/setup.playbook.yml`**: Hardcoded `/dev/sda3` assumes Packer's single `scsi0` disk layout. Setting `PermitRootLogin no` inside the Ansible provisioner does not break subsequent Packer `shell` provisioners because Packer reuses its existing SSH connection.
5. **`iac/terraform/modules/vm/main.tf:81-83`**: `lifecycle { ignore_changes = [network_device] }` is **intentional** to avoid Proxmox MAC-regeneration churn on every apply; NIC/VLAN edits require tainting/recreating the VM (or updating in Proxmox directly).
6. **Jellyfin `12.4.0` API Authentication Header**: `X-Emby-Token` and `?api_key=` return `HTTP 401` on Jellyfin `12.4.0`. Always send `Authorization: MediaBrowser Token="<token>"` (already used in `init_setup_wizard.sh` and `init_plugins.sh`).

---

## 2. Confirmed Bugs Scheduled for Fix

*All confirmed bugs from Phases 1A, 1B, and 1C (across `environment/`, `src/`, `preseed/`, `iac/`, and `apps/`) have been resolved. Live runtime verification & smoke tests are scheduled for Phase 1D.*
