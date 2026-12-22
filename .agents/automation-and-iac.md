# Automation and IaC Pipeline Reference

Load this context when modifying the control container, env/SSH key generation, Debian preseed ISO, Proxmox Ansible playbooks, Packer templates, Terraform modules, or VM deployment playbooks.

---

## 1. Control Plane (`environment/`)

- **Docker Control Container**: `environment/dev/local_env.sh` -> `environment/dev/src/env.sh` -> `environment/dev/src/docker-compose.yml` -> `environment/dev/docker/Dockerfile`.
  - Debian container with `CAP_ADD: SYS_ADMIN`, `/dev/loop{0,1,2}` (required for `mount -o loop` during ISO repacking), `/workspace` bind mount, and `-p 8098:8098` when `--packer` is passed (`env.sh`).
  - Installs APT tools (`packages.txt`), Python venv (`/venv`, note `Dockerfile:38` currently checks `requirements.txt` while the file is `requirement.txt`), Ansible via `pipx` + Galaxy collections (`ansible-galaxy.yml`: `community.general`, `community.proxmox`), and HashiCorp `packer` + `terraform`.
- **Local Dev VM**: `environment/dev/local_vm.sh` -> `environment/dev/src/vm.sh` -> `environment/dev/vagrant/Vagrantfile`.
  - Boots `environment/dev/vagrant/boxes/virtualbox.box` (4 GB RAM, 2 vCPUs, bridged, static `192.168.1.200`, `homelab`/`homelab!`) and pre-answers `grub-pc/install_devices` for `/dev/sda`.
- **Top-Level Orchestration Scripts (`environment/`)**:
  1. `_.initialise.sh` -> `generate_env.sh --auto` + `generate_ssh_keys.sh --auto`
  2. `0.create_preseed_iso.sh` -> `preseed/create_preseed_iso.sh`
  3. `1.setup_proxmox.sh` -> `iac/1.setup_proxmox.sh` (`--dev` targets `vm-local` instead of `proxmox-node1`)
  4. `2.create_proxmox_vm_template.sh` -> `iac/2.create_proxmox_vm_template.sh` (`--auto` builds `virt` + `standard`)
  5. `3.manage_proxmox_vms.sh` -> `iac/3.manage_proxmox_vms.sh` (Terraform)
  6. `4.setup_all_vms.sh` -> `4-1.setup_vm_jump.sh` + `4-3.setup_vms.sh` (runs `4-2.setup_vm.sh` per enabled VM)
  - Helper utilities: `_.pull_config.sh`, `ssh_proxmox.sh`, `ssh_jump.sh`, `ssh_vm.sh`, `exec_command_proxmox.sh`, `exec_command_vm.sh`.

---

## 2. Config & SSH Key Generation (`config/`, `src/environment/`, `src/utils/`)

- **Master Schema**: `config/global-config.default.toml` supports inline directives evaluated by `src/environment/generate-env/process_global_config.sh`:
  - `not_implemented()` (fails validation if section is enabled)
  - `generate_password(N)` (`src/utils/generate_password.sh`)
  - `generate_token(N)` (`src/utils/generate_token.sh`)
  - `generate_hex(N)` & `generate_rsa()` (`openssl genrsa -traditional 4096 | base64 -w0`)
- **Precedence Chain (`src/environment/generate-env/main.sh`)**:
  1. `config/global-config.default.toml` -> `config/global-config.generated.toml` (preserves previously generated values).
  2. Overridden by non-empty values in `config/global-config.toml`.
  3. `user_parser.sh` merges `config/users-config.toml` into `users.ADMIN_PASSWORD` and JSON `users.USERS`.
  4. `process_app_template.sh` resolves `${key}` -> `${app.key}` -> `${global.key}` and `password_{sha512,argon,bcrypt}` / `hash_argon` directives to render:
     - `apps/<app>/config/.env.generated` (from `app-config.template.toml`)
     - `apps/<app>/infra/local.env.generated` (from `app-infra.template.toml`)
     - `{environment,preseed,iac}/config/.env.generated`
- **SSH Keys (`src/environment/generate-ssh-keys/main.sh`)**: Generates 4096-bit passwordless RSA keys (`*_key`, `*_key.pub`) in `config/ssh/{proxmox,vm}/` (`admin`, `automation`, `root`) and `config/ssh/<app>/` (`admin`, `automation`).

---

## 3. Unattended Debian Preseed (`preseed/`)

- `preseed/src/download_debian_iso.sh`: Downloads & SHA-512 verifies Debian netinst ISO into `preseed/iso/`.
- `preseed/src/create_preseed_iso.sh`: Mounts ISO via loop, extracts to `/root/extracted_iso`, copies `isolinux/menu.cfg` (BIOS) and `boot/grub/grub.cfg` (UEFI), renders `preseed/src/templates/preseed.cfg` via `generate_preseed_cfg.sh` (with `--preseed-cfg`) or uses static `preseed/preseed-config/preseed.cfg`, injects `custom/scripts/reset_server.sh`, `custom/ssh/automation.sudoers`, and `automation_key[.dev].pub`, and repacks hybrid ISO via `xorriso -as mkisofs` with label `DEBIAN_PRESEED`.
- `late_command`: Enables root SSH & empty passwords, creates `homelab` (sudo) + `automation` (NOPASSWD sudo, SSH key), copies `/root/bin/reset_server.sh`.

---

## 4. Proxmox Host Setup (`iac/ansible/playbooks/proxmox/`)

`setup.playbook.yml` runs 7 sequential stages against `homelab`:
1. `../common/wait-for-connection.playbook.yml`: Wait for SSH (600s).
2. `1.install-proxmox.playbook.yml`: Add `pve-no-subscription` deb822 repo + GPG key, `apt full-upgrade`, install `proxmox-default-kernel` + reboot, preseed `postfix` (`Local only`), install `proxmox-ve postfix open-iscsi chrony`, purge `os-prober` & stock Debian kernel, `update-grub` + reboot.
3. `2.setup-networking.playbook.yml`: Auto-detect physical NIC, template `interfaces.j2` -> `/etc/network/interfaces`, flush iptables, `ifreload -a`.
4. `3.hardening.playbook.yml`: Add `admin_key.pub` to `homelab`, create `homelab@pam` & `admin@pve` (`Administrator`), lock `root` (`passwd -l`, `/usr/sbin/nologin`), disable root/password SSH.
5. `4.prepare-resource-mapping.playbook.yml`: Enable `intel_iommu=on`/`amd_iommu=on` + `iommu=pt` in GRUB, load VFIO modules, update initramfs, reboot, create `pci_igpu_mapping` and `pci_sata_mapping` via `pvesh`.
6. `5.additional-setup.playbook.yml`: Remove enterprise repos, patch `proxmoxlib.js` subscription nag, download Debian & Alpine ISOs to `/var/lib/vz/template/iso/`.
7. `6.setup-user.playbook.yml`: Create `packer@pve` (`PackerRole`) & `terraform@pve` (`TerraformRole`), rotate API tokens (`-privsep 0`), write `iac/config/{packer,terraform}.env` on controller.

---

## 5. Packer Alpine VM Templates (`iac/packer/`)

- `iac/src/packer.sh` builds `virt` (VMID `9000`, `alpine-virt-template`) and `standard` (VMID `9001`, `alpine-standard-template`).
- `source.pkr.hcl`: Q35 + OVMF UEFI, 4m EFI disk, 5 GB raw SCSI (`virtio-scsi-pci`), HTTP server `:8098` serving `/answers`, `/post-install`, `/root-key`. `boot_command` brings up DHCP, runs `USE_EFI=1 setup-alpine -f /root/answers`, executes `post_install.sh` (chroots `/dev/sda3`, installs `sudo qemu-guest-agent cloud-init cloud-utils-growpart e2fsprogs-extra`, configures `90_pve.cfg` `[ NoCloud, ConfigDrive ]`, loads `iso9660`), reboots.
- `build.pkr.hcl`: Runs `iac/packer/ansible/setup.playbook.yml` (`python3`, `py3-pip`, keymap, base tools, `nftables`, `git`, `docker` group, SSH hardening), then clears root password, runs `setup-cloud-init`, cleans cloud-init state, truncates `/etc/machine-id`, and converts to template.

---

## 6. Terraform VM Provisioning (`iac/terraform/`)

- Uses `bpg/proxmox` (API token + SSH `automation` user for SFTP snippet uploads), `Tobotimus/toml` (`provider::toml::decode` — requires Terraform `>= 1.8`), and `hashicorp/random`.
- Discovers `apps/*/infra/proxmox.yml`, filters against `enabled=true` in `config/global-config.toml`, deploys 4 tiered `vm-tier` modules (`order_tier` `0..3`), and uploads 3 cloud-init snippets per VM:
  - `user-data.tpl.yml`: `hostname`, `admin`/`automation` (wheel + NOPASSWD sudo + random 20-char passwords + SSH pubkeys), `app` (locked), `resolv_conf`.
  - `vendor-data.tpl.yml`: installs `docker`/`docker-cli-compose` (if `docker: true`) and `nfs-utils`/`nfs-utils-openrc` (if `nas` non-empty), writes `/etc/nftables.d/firewall.nft`, `/etc/init.d/routes`, `/root/init_script.sh`, enables services, mounts NFS in `/etc/fstab`, runs & deletes `/root/init_script.sh`.
  - `network-data.tpl.yml`: conditional Netplan v2 config for trunked VMs.

---

## 7. Jump & App VM Deployment (`iac/ansible/playbooks/{jump,vm}/`)

- **Jump (`jump/setup.playbook.yml`)**: Connects to `192.168.1.200:2222`, clones repo to `/home/admin/homelab`, copies `global-config*.toml` + `users-config.toml`, runs `./generate_env.sh --auto` on Jump (`1.refresh-config.playbook.yml`), syncs `config/ssh/` (`2.refresh-ssh.playbook.yml`).
- **App VMs (`apps/jump/ansible_vm.sh` -> `iac/5.setup_vm.sh`)**:
  - `vm/networking.playbook.yml`: updates `/etc/nftables.d/firewall.nft`, reloads `nft`, restarts `docker`.
  - `vm/setup.playbook.yml`: shallow-clones repo to `/tmp/app-deploy-<app>`, copies `src/app-bootstrap/`, `apps/<app>/`, and all apps' `proxmox.yml` + `networking.env*`/`proxmox.env` + target `.env*` to `/home/app/homelab`, syncs NTP (`ntpd -q -p pool.ntp.org`), runs `./compose.sh --proxmox down --remove-orphans` + `up -d --wait` (5x retry/rescue), and on first init (no `/root/.init`) waits 60s and repeats `down`/`up`, then touches `/root/.init`.
