# Phase 1B: Debian 13 (Trixie) Preseed & Proxmox VE 9 Upgrade

> **Status**: **Completed** *(Preseed & PVE 9 playbooks updated; live bare-metal reinstall & Vagrant box refresh execute during Phase 1D)*

**Goal**: Migrate the base host OS from **Debian 12.9 (`bookworm`)** to **Debian 13.8 (`trixie`)** and the hypervisor from **Proxmox VE 8** to **Proxmox VE 9** via a **full bare-metal reinstall** (confirmed strategy), updating the unattended Preseed ISO builder and all Proxmox Ansible provisioning playbooks (`1..6`).

---

## 1. Debian 12.9 -> Debian 13.8 (`trixie`) Preseed & ISO Changes

### 1.1 ISO Download & Build Scripts
| File | Current | Required Change |
|---|---|---|
| `preseed/src/download_debian_iso.sh:14-16` | `debian-12.9.0-amd64-netinst.iso` + Bookworm SHA-512 | Updated to Debian `13.8.0` (`https://cdimage.debian.org/cdimage/release/13.8.0/amd64/iso-cd/debian-13.8.0-amd64-netinst.iso` primary + `archive/13.8.0` fallback) with verified `EXPECTED_SHA512`. |
| `preseed/src/create_preseed_iso.sh:18` | `ISO="debian-12.9.0-amd64-netinst"` | Update default to `debian-13.8.0-amd64-netinst`. |
| `preseed/src/create_preseed_iso.sh:75-78` | `rm -rf /mnt/iso` before `umount /mnt/iso` | Move `umount /mnt/iso` **before** `rm -rf /mnt/iso` (`|| true`). |
| `preseed/src/create_preseed_iso.sh:135-142` | `xorriso` with `isolinux/` + `boot/grub/efi.img` | Verify `isolinux/` & `boot/grub/efi.img` paths on Debian 13.8 netinst ISO (hybrid BIOS + UEFI boot). |
| `preseed/src/generate_preseed_cfg.sh:29` | `$SCRIPT_DIR/config/../.env` | Fix swapped path to `$SCRIPT_DIR/../config/.env`. |
| `preseed/preseed-config/custom/scripts/reset_server.sh:35,45` | `USB_BOOT_ENTRY` defined, `$USB_ENTRY` used | Fix variable name (`$USB_BOOT_ENTRY`), and pass disk arg in `iac/ansible/playbooks/proxmox/reset.playbook.yml`. |

### 1.2 Preseed Configuration (`preseed/src/templates/preseed.cfg` & `preseed/preseed-config/preseed.cfg`)
1. **Mirror Suite**:
   - Line 69/70: Change `d-i mirror/suite string bookworm` -> `d-i mirror/suite string trixie`.
   - Verify `d-i apt-setup/services-select multiselect security, updates` correctly generates `trixie-security` and `trixie-updates` entries during Debian 13 installation.
2. **Packages (`pkgsel/include`)**:
   - Verify `openssh-server sudo net-tools curl wget vim dnsutils` all resolve cleanly in Trixie (`dnsutils` is transitional for `bind9-dnsutils` — consider updating to `bind9-dnsutils`).
3. **OpenSSH 10.0 & PAM Changes in `preseed/late_command` (Critical)**:
   - Currently lines 171–179 run `sed` on `/etc/ssh/sshd_config` (`PermitRootLogin yes`, `PermitEmptyPasswords yes`), replace `nullok_secure` -> `nullok` in `/etc/pam.d/common-auth`, and set `passwd automation -d`.
   - **Debian 13 Impact**:
     - OpenSSH split `sshd-session`/`sshd-auth` and tightened config validation (`sshd -t`).
     - OpenSSH on Debian 13 **no longer reads `~/.pam_environment`** (verify no scripts depend on it — none found).
     - `3.hardening.playbook.yml` currently leaves `PermitEmptyPasswords yes` and PAM `nullok` active!
   - **Recommended Update**:
     - Write bootstrap SSH overrides to a drop-in file `/target/etc/ssh/sshd_config.d/99-preseed-bootstrap.conf` (`PermitRootLogin yes`, `PubkeyAuthentication yes`) instead of mutating `/etc/ssh/sshd_config`, and run `in-target sshd -t`.
     - Avoid enabling `PermitEmptyPasswords yes` / `nullok` unless passwordless console login is explicitly needed (`automation` connects via SSH key!).
4. **Network & EFI**:
   - Verify `d-i netcfg/choose_interface select auto` and `d-i partman-efi/non_efi_system boolean true` on target hardware (predictable NIC naming unchanged in Trixie).

---

## 2. Proxmox VE 8 -> Proxmox VE 9 Fresh-Install Playbooks (`iac/ansible/playbooks/proxmox/`)

### 2.1 `1.install-proxmox.playbook.yml`
1. **Hostname Resolution Check (Prerequisite for PVE 9)**:
   - Proxmox VE requires `/etc/hosts` to map the hostname to its static IP (not `127.0.1.1`). Add a pre-task verifying `hostname --ip-address` returns `IP_SERVER` (or templating `/etc/hosts`) before installing `proxmox-ve`.
2. **Proxmox Trixie Keyring & deb822 Repo**:
   - Replace `proxmox-release-bookworm.gpg` with:
     - URL: `https://enterprise.proxmox.com/debian/proxmox-archive-keyring-trixie.gpg`
     - Dest: `/usr/share/keyrings/proxmox-archive-keyring.gpg`
     - Checksum: `sha256:136673be77aba35dcce385b28737689ad64fd785a797e57897589aed08db6e45`
   - Update `ansible.builtin.deb822_repository` (`proxmox-no-sub`):
     - `suites: [trixie]`
     - `signed_by: /usr/share/keyrings/proxmox-archive-keyring.gpg`
3. **Kernel Cleanup & Bootloader**:
   - Update line 68: `"linux-image-6.1*"` -> `"linux-image-6.12*"` (Debian 13 Trixie kernel ABI).
   - Ensure `systemd-boot` meta-package is absent (`state: absent`) if present so it does not interfere with GRUB UEFI boot on PVE 9.

### 2.2 `2.setup-networking.playbook.yml` & `templates/interfaces.j2`
- Verify `ifreload -a` (`ifupdown2`) and `iptables` (backed by `iptables-nft` on Debian 13) load `vmbr0`–`vmbr4` and all DNAT/SNAT/FORWARD rules cleanly after rebooting into PVE 9's kernel.
- Note: PVE 9 introduced stricter firewall validation rules in `pve-firewall` (e.g., rejects leading-zero ports, >18-char security group names); host `iptables` in `interfaces.j2` is unaffected, but respect PVE 9 syntax if `pve-firewall` rules are added later.

### 2.3 `3.hardening.playbook.yml`
1. **OpenSSH Deprecated Keyword (Breaking)**:
   - Line 88–89: Replace `ChallengeResponseAuthentication no` with **`KbdInteractiveAuthentication no`** (`ChallengeResponseAuthentication` is deprecated/removed in modern OpenSSH on Debian 13).
2. **Clean Up Preseed Bootstrap Auth**:
   - Explicitly enforce `PermitEmptyPasswords no`, remove `/etc/ssh/sshd_config.d/99-preseed-bootstrap.conf` (if created), and restore `nullok` -> `nullok_secure` (or `pam-auth-update`) if modified.
3. **Deprecated `pveum` Subcommand**:
   - Lines 35, 49: Update `pveum aclmod` -> `pveum acl modify` (consistent with playbook 6).

### 2.4 `4.prepare-resource-mapping.playbook.yml`
1. **Obsolete Kernel Module**:
   - Line 44: Remove **`vfio_virqfd`** from `/etc/modules` (it was merged into `vfio` in Linux 6.2 and does not exist on PVE 8/9 kernels).
2. **Idempotency**:
   - Make `Restart system to apply IOMMU` conditional (`when: grub_updated.changed or modules_updated.changed`).
3. **PCI Mappings**:
   - Verify `pvesh create /cluster/mapping/pci` creates `pci_igpu_mapping` and `pci_sata_mapping` cleanly under PVE 9 API.

### 2.5 `5.additional-setup.playbook.yml` (Critical PVE 9 Repo Format Change)
1. **Enterprise Repository Removal (Breaking Change)**:
   - PVE 9 (on Debian Trixie) uses **deb822 `.sources`** files (`/etc/apt/sources.list.d/pve-enterprise.sources` and `ceph.sources` / `ceph-squid.sources`), NOT legacy `.list` files!
   - `ansible.builtin.apt_repository` (lines 8–14) will NOT remove `.sources` files. Replace with `ansible.builtin.file: state: absent` (or `deb822_repository: state: absent`) for:
     - `/etc/apt/sources.list.d/pve-enterprise.sources`
     - `/etc/apt/sources.list.d/ceph.sources`
     - `/etc/apt/sources.list.d/pve-enterprise.list` (legacy fallback)
     - `/etc/apt/sources.list.d/ceph.list` (legacy fallback)
2. **Subscription Nag Patch (`proxmoxlib.js`)**:
   - Verify exact `/usr/share/javascript/proxmox-widget-toolkit/proxmoxlib.js` structure on PVE 9.x (the PVE 9 `checked_command` bypass intercepts `checked_command: function (orig_cmd) {` -> `orig_cmd(); return;` rather than fragile multi-line `Ext.Msg.show` regexes), and add a handler to restart `pveproxy.service`.
3. **ISO Downloads**:
   - Update to `debian-13.8.0-amd64-netinst.iso`, `alpine-virt-3.25.0-x86_64.iso`, and `alpine-standard-3.25.0-x86_64.iso` with verified checksums and `force: no` (so Ansible skips re-downloading when checksums match).

### 2.6 `6.setup-user.playbook.yml` (Critical PVE 9 RBAC Change)
1. **`VM.Monitor` Privilege Removed in PVE 9 (Breaking Change)**:
   - Lines 62 & 85: **`VM.Monitor` was removed in Proxmox VE 9**. Keeping it causes `pveum role add/modify` to fail (`invalid privilege 'VM.Monitor'`).
   - **Action**: Remove `VM.Monitor` from both `packer_privs` and `terraform_privs`, and add **`VM.GuestAgent.Audit`** (required in PVE 9 for querying guest agent status/IPs). Verify whether Packer `proxmox-iso` or Terraform `bpg/proxmox 0.125.2` requires any additional `VM.GuestAgent.*` privileges.
2. **Secret File Permissions**:
   - Lines 173 & 184: Change `mode: "0755"` to `mode: "0600"` for `iac/config/packer.env` and `iac/config/terraform.env`.

---

## 3. Live Host Path: Confirmed Full Bare-Metal Reinstall

**Confirmed Decision**: The server will be **entirely reinstalled from scratch** using the Debian `13.8.0` Preseed ISO + Proxmox VE 9 Ansible playbooks (`1..6`). This validates the full zero-touch pipeline end-to-end without carrying over PVE 8 legacy state.

- **Data Preservation**:
  - Back up any local files/backups you want to keep before wiping the NVMe boot SSD.
  - The 8 TB NAS HDD (`pci_sata_mapping`) is already formatted `ext4`; `apps/nas/infra/init.sh` checks `blkid` and skips `mkfs.ext4` if a filesystem already exists, preserving `/data` across VM/host rebuilds (still recommended to keep critical backups off-box before bare-metal wipe).

<details>
<summary>Reference Appendix: In-Place PVE 8.4 -> 9 Upgrade Steps (Not Used — Kept for Future Reference)</summary>

1. Fully update PVE 8 to **8.4** (`apt update && apt full-upgrade`).
2. Back up `/etc/pve`, `/etc/network/interfaces`, `/etc/hosts`, and all VM disks/appdata.
3. Run inside `tmux`: `pve8to9 --full` and resolve every warning/error (remove `systemd-boot` if flagged; verify `VM.Monitor` removal from custom roles).
4. Update Debian sources from `bookworm` -> `trixie` and PVE repo to `trixie pve-no-subscription` with `proxmox-archive-keyring.gpg`.
5. Run `apt update && apt dist-upgrade`, reboot into PVE 9 kernel, verify `uname -r` (`*-pve`), `pveversion`, `vmbr0..4`, PCI mappings, and re-run updated playbooks `4`, `5`, `6`.
6. Note: PVE 9 drops **cgroup v1** (no impact on our Alpine KVM VMs) and changes VM memory usage reporting in the Proxmox Web UI.

</details>

---

## 4. Vagrant Dev Box Refresh (`environment/vagrant/`)

Once the Debian 13.8 Preseed ISO is verified, rebuild `environment/vagrant/boxes/virtualbox.box` from a fresh Debian 13.8 preseeded VM so `environment/local_vm.sh` mirrors production Trixie + PVE 9.
