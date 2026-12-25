# Bootstrap, Deployment & Recovery

Full lifecycle from bare-metal Debian preseed to running Docker stacks, plus day-2 redeploys and full-reset recovery.

> **Sources**: `preseed/`, `environment/`, `iac/`, `src/environment/`, and `iac/ansible/playbooks/`.

---

## 1. Provisioning Pipeline Order

Run inside the Debian `13.8-slim` control container (`./environment/homelab dev up` or `./environment/homelab init`):

| Stage | Wrapper Script (`environment/`) | Underlying Engine (`preseed/` or `iac/`) | Output / Effect |
|---|---|---|---|
| **0. Init Config & Keys** | `init/initialise.sh` -> `init/generate_env.sh`, `init/generate_ssh_keys.sh` | `src/environment/` | Renders `config/global-config.generated.toml`, per-app `.env.generated`, Terraform/Packer `.env`, and SSH keypairs in `config/ssh/` |
| **1. Preseed ISO** | `0.create_preseed_iso.sh` | `preseed/create_preseed_iso.sh` | Downloads Debian `13.8.0` netinst ISO (SHA-512 verified) and injects unattended `preseed.cfg` |
| **2. Proxmox Host** | `1.setup_proxmox.sh` | `iac/1.setup_proxmox.sh` (`proxmox/*.playbook.yml`) | Configures `/etc/hosts`, PVE 9 `no-subscription` deb822 repos, kernel `6.12*-pve`, PCI mappings (`pci_igpu_mapping`, `pci_sata_mapping`), bridges (`vmbr0`–`vmbr4`), `PackerRole`/`TerraformRole`, and SSH hardening |
| **3. VM Templates** | `2.create_proxmox_vm_template.sh` | `iac/2.create_proxmox_vm_template.sh` (Packer + Ansible) | Builds Alpine `3.25.0` cloud-init templates: `virt` (`9000`) and `standard` (`9001` for `media-server` QSV) |
| **4. Provision VMs** | `3.manage_proxmox_vms.sh` | `iac/3.manage_proxmox_vms.sh` (Terraform `bpg/proxmox`) | Provisions VMs strictly by `order_tier` (`0 -> 1 -> 2 -> 3`) using explicit `vm_id`s (`100`–`130`) |
| **5. Setup Jump** | `provision/4-1.setup_vm_jump.sh` | `iac/4.setup_vm_jump.sh` (`jump/setup.playbook.yml`) | Clones repo to `jump` (`10.10.2.10`) and copies VM SSH keys so `jump` can orchestrate all VMs |
| **6. Deploy Apps** | `provision/4.setup_all_vms.sh` / `provision/4-2.setup_vm.sh <vm>` | `iac/5.setup_vm.sh` (`vm/setup.playbook.yml`) | Clones tracked repo files on `<vm>`, copies `.env*` secrets from `jump`, runs `infra/init.sh`, loads `nftable.conf`, and starts Docker Compose |

---

## 2. Configuration & Secret Generation

1. **Master config (`config/`)**:
   - `config/global-config.default.toml` (tracked defaults and token generators: `generate_password()`, `generate_token()`, `generate_hex()`, `generate_rsa()`, `password_*()`, `hash_argon()`)
   - `config/global-config.toml` (gitignored user overrides)
   - `config/users-config.toml` (gitignored Authelia users JSON)
2. **Generation (`environment/init/generate_env.sh --auto`)**:
   - Merges defaults + overrides -> `config/global-config.generated.toml`
   - Renders every `apps/<stack>/config/app-config.template.toml` -> `.env.generated`
   - Renders `iac/config/{packer,terraform}.env`
3. **SSH key generation (`environment/init/generate_ssh_keys.sh`)**:
   - Generates ed25519 keys for `proxmox`, `jump` (`admin_key`, `automation_key`), and each VM (`automation_key`).
   - Passing `--reset` rotates VM and `jump` keys while intentionally **skipping** Proxmox host keys so host access stays intact.

---

## 3. VM First-Boot Double Cycle (`vm/setup.playbook.yml`)

Many services create their SQLite database or config directories only during container startup, meaning `post_start` seeds (`execute_sql.sh`, API scripts, `parse_file.sh`) run after the app first initialized defaults:

1. On initial VM deployment (when `/root/.init` does not exist):
   - Ansible runs `./compose.sh --proxmox up -d --wait` (creates DBs/dirs and executes `post_start` seeds).
   - Pauses **60 seconds** for background setup scripts (e.g., Jellyfin wizard/plugins) to settle.
   - Runs `./compose.sh --proxmox down` followed by `./compose.sh --proxmox up -d --wait`.
   - Creates `/root/.init` so subsequent deploys perform a single `up -d` without wiping runtime state.

---

## 4. Day-2 Operations & Full Recovery

### Fast Single-VM / Service Redeploy

Without running the full Ansible playbook:

- **Full setup (with secrets & `jump` sync)**: `./environment/homelab setup [--skip-jump] <vm>` (`provision/4-2.setup_vm.sh` -> `vm/setup.playbook.yml`).
- **App-only Ansible redeploy (no `jump` sync, no `.env*` secrets)**: `./environment/homelab redeploy <vm> [service]` (`environment/ops/redeploy_app.sh` -> `apps/jump/redeploy_app.sh` -> `vm/redeploy.playbook.yml`). Pulls tracked repo files (`apps/<vm>/`, `src/app-bootstrap/`, `src/compose/`), pulls Docker image(s), and force-recreates `[service]` (or the full stack).
- **Simple container restart (no Ansible, no git pull, no secrets)**: `./environment/homelab restart <vm> [service]` (`environment/ops/restart_app.sh` -> `apps/jump/restart_app.sh`). Runs `compose.sh --proxmox restart [service]`.

### Useful Container Inspection Commands

```sh
# Compact container status table without wide PORTS wrapping (e.g., gluetun)
docker ps -a --format "table {{.Names}}\t{{.Status}}\t{{.Image}}"
```

### Full Bare-Metal Wipe & Recovery

1. Wipe or boot the Debian `13.8.0` preseed ISO (or reset USB boot via `/root/bin/reset_server.sh`).
2. Re-run stages `1 -> 6` from Section 1.
3. Because `apps/nas/infra/init.sh` skips `mkfs.ext4` when `blkid` detects an existing filesystem, `/data` on the 8 TB HDD (`/data/{apps,media,cloud,backups,share}`) remains intact and is re-exported immediately after `nas` provisions.
4. Tier A apps reseed automatically; Tier C apps restore from `/data/backups/{extern,intern}/` when `BACKUP_ENABLED=true`.
