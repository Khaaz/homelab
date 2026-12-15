# sharing

Public sharing & link utilities VM (`EXTERN` VLAN `31`, `enabled=false` until Phase 5C).

## Overview

`apps/sharing` hosts external-facing sharing services where public recipients can download/follow shared links without login, while **sender and admin interfaces are strictly gated by Authelia** (native OIDC or ForwardAuth).

## Planned Services (Phase 5C)

| App Folder | Purpose | Auth Mode | Persistence Tier | Status |
|---|---|---|---|---|
| `apps/file-transfer/` | Media / File Transfer (`Q15`, SwissTransfer-like) | Native Authelia OIDC / ForwardAuth for senders; expiring public download links | `[TBD]` (Tier B / C) | Planned (Phase 5C) |
| `apps/url-shortener/` | URL Shortener (`Q16`) | ForwardAuth admin UI; public short-link redirects | `[TBD]` (Tier A / C) | Planned (Phase 5C) |

## File Structure

- `apps/`: Per-service `_setup/` directories (`file-transfer/`, `url-shortener/`).
- `src/docker-compose/`: `_base.yml` and Phase 5C service compose files.
- `config/`: `app-config.template.toml`, `.env.*`, `networking.env.*`, `local.env.default`.
- `infra/`: `proxmox.yml` (`EXTERN` VLAN 31), `nftable.conf`, `init.sh`, `local.env.*`.
- `compose.sh`: Standard stack compose wrapper (`--proxmox` for VM execution).
