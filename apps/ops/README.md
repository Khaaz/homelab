# ops

Sub-management automation, Private Docker Registry, and allowlisted redeploy gateway (`MGMT` Tier 2, `enabled=false` until Phase 4C).

## Security Boundary

| VM | Role |
|---|---|
| `jump` | Human full admin ONLY (`redeploy_app.sh`). Never called by webhooks, watchers, or agents. |
| `management` | Observability, monitoring, watchers & notifications. Zero deploy keys. |
| `ops` | Automation, `zot` registry, and strictly allowlisted redeploys (`redeploy-allowlisted.sh`) scoped only to user apps (`sandbox`, `personal`, etc.). Can never touch `authelia`, `swag`, `dns`, `firewall-*`, `nas`, or `jump`. |

## Planned Services (Phase 4C)

| App Folder | Purpose | Auth / Exposure | Persistence Tier | Status |
|---|---|---|---|---|
| `apps/zot/` | `zot` Private OCI Registry | SWAG TLS + generated `htpasswd` (`registry.<INTERNAL_DOMAIN>` & `registry.<EXTERNAL_DOMAIN>`) | **Tier A** (ephemeral local NVMe, no backups) | Planned (Phase 4C) |
| `apps/redeploy-gateway/` | Signed HMAC-SHA256 webhook receiver + `redeploy-allowlisted.sh` | SWAG `https://hooks.<EXTERNAL_DOMAIN>/redeploy/<app>` (HMAC-SHA256 + allowlist) | **Tier A** (100% Config-as-Code) | Planned (Phase 4C) |

## File Structure

- `apps/`: Per-service `_setup/` directories (`zot/`, `redeploy-gateway/`).
- `src/docker-compose/`: `_base.yml` and Phase 4C service compose files.
- `config/`: `app-config.template.toml`, `.env.*`, `networking.env.*`, `local.env.default`.
- `infra/`: `proxmox.yml` (`MGMT` `vmbr2`, `order_tier: 2`), `nftable.conf`, `init.sh`, `local.env.*`.
- `compose.sh`: Standard stack compose wrapper (`--proxmox` for VM execution).
