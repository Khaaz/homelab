# Environment

Orchestration scripts and local dev tooling for the homelab. Use `./environment/homelab` from the repo root (or `./homelab` inside `environment/` / the control container):

```sh
./environment/homelab --help
./environment/homelab provision --help
```

## Layout

- `homelab` — CLI entrypoint dispatching into the four folders below.
- `init/` — Prerequisites and config/key generation (`initialise.sh`, `pull_config.sh`, `generate_env.sh`, `generate_ssh_keys.sh`).
- `dev/` — Control-plane Docker container (`docker/`), local Vagrant Proxmox VM (`vagrant/`), and launchers (`local_env.sh`, `local_vm.sh`, `src/`).
- `provision/` — Ordered bare-metal -> Proxmox -> VM lifecycle scripts (`0.create_preseed_iso.sh` through `4.setup_all_vms.sh`, `4-1..4-3`).
- `ops/` — Day-to-day VM operations (`redeploy_app.sh`, `restart_app.sh`, `ssh_*.sh`, `exec_command_*.sh`).
- `config/` — Environment configuration files (`.env*`).

## VM Operations Comparison

| Command | Engine | Syncs `jump`? | Copies `.env*` secrets? | Pulls git files? | Docker action |
|---|---|---|---|---|---|
| `setup [--skip-jump] <vm>` (`provision 4-2`) | Ansible (`vm/setup`) | Yes (unless `--skip-jump`) | Yes (`--refresh-config`) | Yes (via `tasks/sync-app-files.yml`) | `down --remove-orphans` + `up -d --wait` |
| `redeploy <vm> [service]` | Ansible (`vm/redeploy`) | No | No | Yes (via `tasks/sync-app-files.yml`) | `pull` + `up -d --force-recreate` |
| `restart <vm> [service]` | SSH only | No | No | No | `restart [service]` |

## Dev tools / Setup container

Docker container providing the control-plane tools (`ansible`, `packer`, `terraform`, etc.):

```sh
./environment/homelab dev up --packer
# or directly:
./environment/dev/local_env.sh up --packer
```

## VM virtualisation (`dev/vagrant/`)

### Boxes

To create a VirtualBox base box:
1. Create a VM with the preseed ISO, skip VirtualBox unattended install, and enable EFI mode.
2. Switch adapter 1 to bridged with promiscuous mode set to allow all.
3. Boot and let the unattended installation complete, then export:
   ```sh
   vagrant package --base "template" --output boxes/virtualbox.box
   ```

Manage the local dev VM:

```sh
./environment/homelab dev-vm up -p virtualbox
./environment/homelab dev-vm reload
./environment/homelab dev-vm down
```
