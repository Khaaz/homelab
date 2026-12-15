# harness

Isolated Agent Gateway & future autonomous agent VM (`JAIL` VLAN `33`, `enabled=false` until Phase 4B).

## Overview

`apps/harness` runs in the isolated `JAIL` zone (VLAN `33`, `nas: null`, `4` cores / `8` GB RAM / `40` GB disk) as the single read-only gateway for local IDE agents (and future Phase 6 autonomous agents such as `OpenCode`), keeping `jump` strictly reserved for human admins.

## Architecture & Security Boundary

- **Stage 1 (Phase 4B)**: Exposes **Dozzle native MCP (`/api/mcp`)** + built-in read-only **`homelab-debug`** CLI over **Tailscale + SSH forced-command (`agent-ro`)**.
- **Stage 2 (Phase 6 — Future)**: Autonomous health-check agents inside `harness` using the same read-only MCP/CLI boundary + notification alerts.
- **Default-Deny Lateral Movement**: Cannot reach `jump`, Proxmox host, LAN, MGMT admin interfaces, `nas`, `media-*`, or `reverse-proxy` admin surfaces.
- **Persistence**: **Tier A** (stateless, reseeded from git; `nas: null`).

## File Structure

- `apps/gateway/`: Gateway `_setup/` placeholder.
- `src/docker-compose/`: `_base.yml` and Phase 4B gateway compose files.
- `config/`: `app-config.template.toml`, `.env.*`, `networking.env.*`, `local.env.default`.
- `infra/`: `proxmox.yml` (`JAIL` VLAN 33, `4c / 8GB / 40GB`, `nas: null`), `nftable.conf`, `init.sh`, `local.env.*`.
- `compose.sh`: Standard stack compose wrapper (`--proxmox` for VM execution).
