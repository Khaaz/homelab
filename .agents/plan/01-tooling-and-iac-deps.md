# Phase 1A: Tooling, IaC Dependencies & Alpine VM Template Upgrade

> **Status**: **Completed** *(static files, pins, scripts, `vm_id`s, and bug fixes applied & syntax-checked; Docker/Packer/Terraform runtime execution verified during Phase 1B/1D)*

**Goal**: Upgrade all control-plane packages, Python libraries, Ansible/Terraform/Packer dependencies, Go CA build, and Alpine VM templates (`3.22.2 -> 3.25.0`), while fixing blocking IaC bugs uncovered during the audit.

---

## 1. Dependency Inventory & Target Versions

| Component | Location | Current | Target (Dec 2026) | Upgrade Type & Notes |
|---|---|---|---|---|
| **Control Docker Base** | `environment/docker/Dockerfile:1` | `FROM debian:latest` | `FROM debian:13.8-slim` (or `trixie-slim`) | Pin explicitly to Debian 13 Trixie to prevent silent base drift. |
| **APT Packages (Control)** | `environment/docker/packages.txt` | Unpinned | Latest Debian Trixie packages | Verify `xorriso`, `argon2`, `apache2-utils`, `sqlite3`, `jq`, `netcat-openbsd`, `dnsutils` (transitional -> `bind9-dnsutils` in Trixie). |
| **Python `proxmoxer`** | `environment/docker/requirement.txt:1` | `proxmoxer==2.*` *(not installed!)* | `proxmoxer>=2.3.0,<3` | Latest `2.3.0`. Fix filename mismatch (`requirements.txt` vs `requirement.txt`) and expose to Ansible! |
| **Python `requests`** | `environment/docker/requirement.txt:2` | `requests>=2.32,<3` *(not installed!)* | `requests>=2.32.3,<3` | Install alongside `proxmoxer` inside both `/venv` and Ansible's `pipx` env. |
| **Ansible** | `environment/docker/Dockerfile:48` | `pipx install --include-deps ansible` (unpinned) | Pin `ansible` / `ansible-core` (latest stable compatible with Python 3.13) | Inject `proxmoxer` + `requests` via `pipx inject ansible -r ${ENV_PATH}/requirements.txt` so `community.proxmox` modules work. |
| **Ansible `community.general`** | `environment/docker/ansible-galaxy.yml:3-4` | `>=11.2.1` | `>=14.1.0,<15.0.0` | Latest `14.1.0`. Verify `deb822_repository`, `authorized_key`, `lineinfile`, `apt_repository` usage. |
| **Ansible `community.proxmox`** | `environment/docker/ansible-galaxy.yml:5-6` | `>=1.3.0` | `>=2.1.0,<3.0.0` | Latest `2.1.0` (Proxmox modules moved here from `community.general`). |
| **HashiCorp APT Repo** | `environment/docker/Dockerfile:61-62` | `$(lsb_release -cs) main` | `trixie main` (explicit or `lsb_release -cs` on Trixie) | Officially supported by `apt.releases.hashicorp.com`. |
| **Packer CLI** | `environment/docker/Dockerfile:66` | Unpinned | Latest stable from HashiCorp Trixie repo | Pin minor/version or log version during Docker build. |
| **Terraform CLI** | `environment/docker/Dockerfile:69` & `iac/terraform/terraform.tf` | Unpinned, no `required_version` | Latest `>= 1.8.0` (add `required_version = ">= 1.8.0"`) | `provider::toml::decode(...)` in `iac/terraform/main.tf` requires Terraform `>= 1.8.0`. |
| **Packer `proxmox` plugin** | `iac/packer/template.pkr.hcl:4-5` | `1.2.3` | `1.2.4` (`"~> 1.2"`) | Latest `1.2.4`. Verify Proxmox VE 9.x API compatibility (watch for PVE 9.2+ endpoint routing issues). |
| **Packer `ansible` plugin** | `iac/packer/template.pkr.hcl:8-9` | `1.1.4` | `1.1.6` | Latest `1.1.6`. |
| **Terraform `bpg/proxmox`** | `iac/terraform/terraform.tf:5-6`, `modules/vm/terraform.tf:4-5`, `.terraform.lock.hcl` | `>= 0.83.0` (locked `0.87.0`) | `~> 0.125.2` | **CRITICAL**: `0.125.2` targets **Proxmox VE 9** and drops obsolete `VM.Monitor` requirement. |
| **Terraform `hashicorp/random`** | `iac/terraform/terraform.tf:13-14`, `modules/random-string/terraform.tf`, `.terraform.lock.hcl` | `>= 3.7.2` (locked `3.7.2`) | `~> 3.9.1` | Latest `3.9.1`. Add explicit version constraint to `modules/random-string/terraform.tf`. |
| **Terraform `Tobotimus/toml`** | `iac/terraform/terraform.tf:9-10`, `.terraform.lock.hcl` | `~> 0.3` (locked `0.3.0`) | `~> 0.3.0` | Latest is `0.3.0` (no newer release). |
| **Go & `minica` CA** | `apps/reverse-proxy/apps/ca/Dockerfile` & `minica/go.mod` | `golang:latest` / `go 1.15` | `golang:1.27-alpine3.25` multi-stage -> `alpine:3.25` / `go 1.26` | Pin base image and use multi-stage build keeping runtime image minimal. |
| **Alpine VM ISOs & Templates** | `iac/ansible/playbooks/proxmox/5.additional-setup.playbook.yml`, `iac/packer/source.pkr.hcl` | `3.22.2` (`virt` & `standard`) | `3.25.0` (`virt` & `standard`) | Released Dec 3, 2026: Linux 7.3 LTS kernel, GRUB 2.16, Docker 29.10, `cdn.alpinelinux.org/v3.25`. |

---

## 2. Detailed Upgrade Actions & Migration Checks

### 2.1 Control Container (`environment/docker/`)
1. Pin `FROM debian:13.8-slim` (or `trixie-slim`) in `environment/docker/Dockerfile`.
2. Fix the `requirement.txt` vs `requirements.txt` mismatch (rename file to `requirements.txt` and update `Dockerfile`) AND inject `proxmoxer` + `requests` into the `pipx` Ansible environment:
   ```dockerfile
   RUN pipx install --include-deps ansible && \
       pipx inject ansible -r ${ENV_PATH}/requirements.txt
   ```
3. Pin `ansible-galaxy.yml` versions (`community.general: ">=14.1.0,<15.0.0"`, `community.proxmox: ">=2.1.0,<3.0.0"`).
4. Verify `xorriso` and `mount -o loop` inside the rebuilt container on Debian Trixie.

### 2.2 Terraform Provider Upgrade (`0.87.0 -> 0.125.2`)
Jumping ~40 minor releases in `bpg/proxmox` introduces cumulative schema tightening:
1. **Staged Lockfile Upgrade** (recommended if existing state exists):
   - Step through `~> 0.100.0` -> `~> 0.115.0` -> `~> 0.125.2` using `terraform init -upgrade` and `terraform plan` at each checkpoint.
2. **Breaking Changes to Check Against Our Modules (`iac/terraform/modules/vm/`)**:
   - **Stricter file IDs & disk serials**: Verify `proxmox_virtual_environment_file` (`userdata`, `vendordata`, `networkdata`) and `disk` blocks pass validation without unexpected diffs.
   - **Collision guards on create/clone**: Cloning onto an existing VMID now fails fast during plan/apply.
   - **Hot-moving disks**: Changing `datastore_id` on running VMs behaves differently; verify no spurious disk diffs occur.
   - **Fix existing Terraform bugs first**:
     - `iac/terraform/modules/vm/main.tf:43,66`: Change `try(var.vm_cfg.specs.additional_disks, [])` and `try(var.vm_cfg.specs.pci_devices, [])` to `coalesce(..., [])` so VMs omitting them (e.g., VMs without extra disks/PCI devices) do not crash `for_each`.
     - `iac/terraform/main.tf:50,63,78,93`: Replace `local.vms_by_tier[0..3]` with `lookup(local.vms_by_tier, <n>, {})` so empty tiers do not crash.
     - `iac/terraform/main.tf:30-33`: **[Locked]** Replace alphabetical VMID indexing (`100 + index(...)`) with an explicit `vm_id` field in each `apps/<app>/infra/proxmox.yml` so toggling an app never renumbers existing VMs.
     - `iac/terraform/modules/vm/main.tf:79-83`: Evaluate removing `lifecycle { ignore_changes = [network_device] }` (MACs are deterministic MD5, so ignoring changes hides real VLAN/NIC edits).
     - **Note on `portainer/agent` (Locked)**: Swap `portainer/agent` across all `apps/*/_base.yml` directly to **`dozzle-agent` (`:7007`, RW socket)** during Phase 1 (no transient Portainer upgrade; see [07-portainer-replacement.md](07-portainer-replacement.md)).
     - Add `required_version = ">= 1.8.0"` in `iac/terraform/terraform.tf`.

### 2.3 Alpine Linux `3.22.2 -> 3.25.0` VM Templates (`iac/packer/`)
Alpine 3.25.0 (Dec 2026) ships **Linux 7.3 LTS**, **GRUB 2.16**, **Docker 29.10**, and uses `https://cdn.alpinelinux.org/v3.25`.
1. **Update ISO URLs & SHA-256 Checksums**:
   - `iac/ansible/playbooks/proxmox/5.additional-setup.playbook.yml:38-51`: Fetch `alpine-virt-3.25.0-x86_64.iso` and `alpine-standard-3.25.0-x86_64.iso` from `https://dl-cdn.alpinelinux.org/alpine/v3.25/releases/x86_64/` (or `cdn.alpinelinux.org/v3.25/...`) with verified SHA-256 checksums, and change `force: yes` -> `force: no`.
   - `iac/packer/source.pkr.hcl:75`: Update `iso_file` to `alpine-${var.proxmox_vm_template_type}-3.25.0-x86_64.iso`.
2. **Verify `setup-alpine` & Disk Partitioning**:
   - Confirm `USE_EFI=1 setup-alpine -f /root/answers` still partitions `/dev/sda1` (EFI), `/dev/sda2` (swap), `/dev/sda3` (root) so `mount /dev/sda3 /mnt` in `iac/packer/config/post_install.sh:16` succeeds. (Note Alpine 3.25 requires `/` and `/usr` on the same filesystem—which `-m sys` satisfies.)
   - Remove C-style `//` comments in `iac/packer/config/answers.pkrtpl.hcl:29,39` (replace with `#`).
3. **Verify Cloud-Init & Kernel Modules on Linux 7.3**:
   - Confirm `/etc/modules-load.d/iso9660.conf` (`iso9660`), `cloud-init`, `qemu-guest-agent`, `cloud-utils-growpart`, and `e2fsprogs-extra` install cleanly and mount Proxmox ConfigDrive/NoCloud ISOs on first boot.
   - Verify `docker` 29.10 + `docker-cli-compose` from Alpine 3.25 `community` repo supports Compose `post_start` lifecycle hooks used across all stacks!
   - Verify `linux-firmware-intel`, `intel-media-driver`, and `libva-utils` for `media-server` (`standard` kernel) on Linux 7.3, plus `nftables`, `nfs-utils`, and `samba`.
4. **Fix Packer Build & VM Init Bugs**:
   - `iac/packer/build.pkr.hcl:34`: Change `"reset machine-id"` to `"# reset machine-id"`.
   - `iac/packer/ansible/setup.playbook.yml:87-93`: Replace `ChallengeResponseAuthentication no` with `KbdInteractiveAuthentication no`. Move `PermitRootLogin no` reload to the final shell cleanup (or skip `sshd` reload inside Ansible before the remaining root shell provisioners).
   - `apps/vpn/infra/init.sh:1`: Add `#!/bin/sh` shebang.
   - `apps/media-server/infra/init.sh:7-8`: Replace `gpasswd --add <user> video` with Alpine's `addgroup <user> video`.
   - `apps/media-server/infra/proxmox.yml:34`: Fix second NAS IP `10.10.32.31` -> `10.10.32.30`.
   - `apps/jump/infra/init.sh`: Verify `ansible` package on Alpine 3.25 works with `iac/ansible/playbooks/vm/`.
   - Add **`environment/redeploy_app.sh <vm> [service]`** (and `apps/jump/redeploy_app.sh`) for fast human-admin pull & recreate outside `sandbox`, and update `apps/nas/infra/init.sh` to create zone-isolated `/data/{apps,backups}/{extern,intern}` exports (with per-app `<app>` subfolders managed by each app stack), scope `/media` (`media-server`, `media-management`, LAN) and `/cloud` (`cloud` VM only), and keep `/share` as the LAN NAS share (updating `apps/media-server/infra/proxmox.yml` to `/apps/extern`).

### 2.4 Go & `minica` CA (`apps/reverse-proxy/apps/ca/`)
1. Pin `apps/reverse-proxy/apps/ca/Dockerfile` as a multi-stage `FROM golang:1.27-alpine3.25 AS builder` -> `FROM alpine:3.25` build.
2. Bump `apps/reverse-proxy/apps/ca/minica/go.mod` from `go 1.15` to `go 1.26` and modernize `io/ioutil` -> `os.ReadFile` in `minica/main.go`.
3. Verify `entrypoint.sh` runs cleanly on Alpine 3.25 and produces `/swag/www/root.crt` + `/swag/keys-private/cert.{crt,key}`.
