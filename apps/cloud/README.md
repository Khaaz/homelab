# cloud

Unified private cloud & photo platform (`INTERN` VLAN `32`, `enabled=false` until Phase 4E).

## Overview

`apps/cloud` consolidates personal cloud storage, collaborative document editing, and photo management onto a single isolated `INTERN` VM behind SWAG and native Authelia OIDC.

## Services

| Service | Domain | Auth Mode | Persistence Tier | Status |
|---|---|---|---|---|
| **Nextcloud 35** (+ MariaDB, Redis, cron) | `cloud.<domain>` | Native Authelia OIDC (`user_oidc`, password login disabled) | **Tier B** (`/data/cloud/nextcloud/data`) + **Tier C** (local NVMe MariaDB + daily NAS dump) | Planned (Phase 4E) |
| **Collabora Online** (Docs / Sheets / Slides) | `cloud.<domain>` (`/browser/`, `/cool/`) | WOPI token via Nextcloud | **Tier A** (stateless) | Planned (Phase 4E) |
| **Immich v3.4.2** (+ Postgres/VectorChord, Valkey) | `photos.<domain>` | Native Authelia OIDC (`passwordLogin: false`) | **Tier B** (`/data/cloud/immich`) + **Tier C** (local NVMe Postgres + daily NAS dump) | Planned (Phase 4E, ML omitted) |

> **Note**: `immich-machine-learning` is omitted for now to keep `apps/cloud` lightweight.

## File Structure

- `apps/`: Per-service `_setup/` and runtime dirs (`nextcloud/`, `mariadb/`, `redis/`, `collabora/`, `immich/`, `immich-postgres/`).
- `src/docker-compose/`: `_base.yml`, `nextcloud.yml`, `immich.yml` *(plus `collabora.yml` in Phase 4E)*.
- `config/`: `app-config.template.toml`, `.env.*`, `networking.env.*`, `local.env.default`.
- `infra/`: `proxmox.yml` (`INTERN` VLAN 32), `nftable.conf`, `local.env.*`.
- `compose.sh`: Standard stack compose wrapper (`--proxmox` for VM execution).
