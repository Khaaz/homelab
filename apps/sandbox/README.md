# sandbox

Isolated app playground & mini-PaaS VM (`EXTERN` VLAN `31`, `nas: null`).

## Overview

`apps/sandbox` hosts **Traefik v3** (`*.sandbox.<domain>`) and experimental/custom container deployments isolated on `EXTERN` VLAN `31` with zero access to the 8 TB Safe NAS HDD (`nas: null`).

## Services & Features

| Component | Purpose | Auth / Routing | Persistence Tier | Status |
|---|---|---|---|---|
| **Traefik v3** (`traefik.yml`) | Docker-label reverse proxy for `*.sandbox.<domain>` | Behind SWAG (`*.sandbox.<INTERNAL_DOMAIN>` & `*.sandbox.<EXTERNAL_DOMAIN>`) | **Tier A** (stateless) | **Active** (upgraded in Phase 1) |
| **`sandbox1` / `sandbox2`** (`sandbox.yml`) | Example `nginx:alpine` test containers (`sb1`, `sb2`) | Traefik host rules | **Tier A** (stateless) | **Active** |
| **`sbx` CLI** (mini-PaaS) | Deploy/manage ad-hoc apps via CLI flags or `--config <file.toml>` + `--env-file <.env>` | Traefik auto-routing + opt-in `--public` / `--auth` (Dozzle used for logs/restarts) | **Tier A** (ephemeral) | **Planned** (Phase 4F) |

## File Structure

- `src/docker-compose/`: `_base.yml`, `traefik.yml`, `sandbox.yml`.
- `config/`: `.env.*`, `networking.env.*`, `local.env.default`.
- `infra/`: `proxmox.yml` (`EXTERN` VLAN 31, `nas: null`), `nftable.conf`, `local.env.*`.
- `compose.sh`: Standard stack compose wrapper (`--proxmox` for VM execution).
