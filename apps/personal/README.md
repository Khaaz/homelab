# personal

Personal productivity VM (`EXTERN` VLAN `31`, `enabled=false` until Phase 5B).

## Overview

`apps/personal` hosts personal productivity web apps exposed via SWAG and strictly gated behind Authelia (native OIDC or ForwardAuth only).

## Planned Services (Phase 5B)

| App Folder | Purpose | Auth Mode | Persistence Tier | Status |
|---|---|---|---|---|
| `apps/notes-todo/` | Notes & Todo List (`Q11`) | Native OIDC / ForwardAuth | `[TBD]` (Tier B / C) | Planned (Phase 5B) |
| `apps/bookmarks/` | Bookmarks & Links to Follow (`Q12`) | Native OIDC / ForwardAuth | `[TBD]` (Tier C) | Planned (Phase 5B) |
| `apps/recipes-shopping/` | Recipes & Shopping List (`Q13`) | Native OIDC | `[TBD]` (Tier C) | Planned (Phase 5B) |
| `apps/whiteboard/` | Collaborative Whiteboard (`Q14`) | ForwardAuth | `[TBD]` (Tier A) | Planned (Phase 5B) |

## File Structure

- `apps/`: Per-service `_setup/` directories (`notes-todo/`, `bookmarks/`, `recipes-shopping/`, `whiteboard/`).
- `src/docker-compose/`: `_base.yml` and Phase 5B service compose files.
- `config/`: `app-config.template.toml`, `.env.*`, `networking.env.*`, `local.env.default`.
- `infra/`: `proxmox.yml` (`EXTERN` VLAN 31), `nftable.conf`, `init.sh`, `local.env.*`.
- `compose.sh`: Standard stack compose wrapper (`--proxmox` for VM execution).
