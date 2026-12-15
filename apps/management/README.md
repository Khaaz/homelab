# management

Observability, Monitoring, Watchers & Notifications VM (`MGMT` `vmbr2`, `order_tier: 2`).

## Overview

`apps/management` is the central visibility hub for the homelab: container logs/stats, service dashboards, uptime/resource monitoring, release & security feed watchers, and Discord alerting.

> **Boundary**: `jump` is human-admin-only, `ops` handles private registry & allowlisted automation, and `management` handles observability & alerting with zero deploy keys.

## Services & Roadmap

| Component | Purpose | Auth Mode | Persistence Tier | Status |
|---|---|---|---|---|
| **Portainer CE** | Legacy container management UI *(to be replaced by Dozzle in Phase 1C)* | Native Authelia OIDC | **Tier A** (API-seeded) | **Active** *(retiring in Phase 1C)* |
| **Dozzle + `dozzle agent` (+ MCP `/api/mcp`)** | Real-time container logs, stats, basic actions & read-only MCP | Authelia ForwardAuth (MCP gated via `apps/harness`) | **Tier A** (stateless) | **Planned** (Phase 1C) |
| **Homarr v2** | Homelab service dashboard | Native Authelia OIDC | **Tier A** (SQLite-seeded) | **Active** (upgrading to v2 in Phase 1C) |
| **Uptime & Resource Observability** (`Q7`: Gatus + Beszel) | HTTP/DNS/TLS checks + VM/container CPU/RAM/disk alerts | Authelia ForwardAuth / OIDC | **Tier A** (YAML Config-as-Code) | **Planned** (Phase 5A) |
| **Notification Hub** (`Q8`) | Central Discord alert routing | Internal / ForwardAuth | **Tier A** | **Planned** (Phase 5A) |
| **Simple Release Watcher** (`Q9`) | Repo/container release tracking -> Discord / webhook | Authelia ForwardAuth | **Tier A** (YAML Config-as-Code) | **Planned** (Phase 5A) |
| **Simple Security Feed Watcher** (`Q10`) | OSV/GHSA/KEV/CERT-FR watchlist alerts -> Discord | Headless / ForwardAuth | **Tier A** (YAML Config-as-Code) | **Planned** (Phase 5A) |

## File Structure

- `apps/`: Per-service `_setup/` directories (`homarr/`, `portainer/` -> `dozzle/` in Phase 1C).
- `src/docker-compose/`: `_base.yml`, `homarr.yml`, `portainer.yml` *(replaced by `dozzle.yml` in Phase 1C)*.
- `config/`: `app-config.template.toml`, `.env.*`, `networking.env.*`, `local.env.default`.
- `infra/`: `proxmox.yml` (`MGMT` `vmbr2`), `nftable.conf`, `local.env.*`.
- `compose.sh`: Standard stack compose wrapper (`--proxmox` for VM execution).
