# 04: `apps/ops` — Private Registry & Signed Webhook Redeploy

**Goal**: Enable **`apps/ops`** (Tier 2 sub-management VM) so `jump` stays strictly human-admin-only, hosting a **`zot` private Docker registry** (external + internal, Tier A ephemeral without backups) and a **signed HMAC-SHA256 webhook redeploy gateway** for allowlisted apps.

---

## 1. Security Boundary: `jump` vs `management` vs `ops`

| VM | Purpose | Allowed Keys / Access |
|---|---|---|
| `jump` | Human full admin only | Full admin SSH keys + human `environment/homelab` ops CLI across all VMs. Never called by webhooks, watchers, or agents. |
| `management` | Observability, watchers & alerts | Dozzle (+ MCP), Homarr, central notification hub, Gatus/Beszel, release/security watchers. Zero deploy keys. |
| `ops` | Automation, artifacts & restricted redeploys | `zot` private registry + `redeploy-allowlisted.sh` forced-command SSH keys scoped only to allowlisted user apps (`sandbox/*`, custom self-coded stacks). Can never touch `authelia`, `swag`, `dns`, `firewall-*`, `nas`, or `jump`. |

---

## 2. Private Docker Registry (`apps/ops/apps/zot/`)

- **Engine**: `ghcr.io/project-zot/zot` — single Go OCI registry binary with automatic garbage collection (`gc`) and minimal optional UI.
- **Config-as-Code**: Declarative templated `config.json` + generated `htpasswd` credentials from `config/global-config.toml`.
- **Ingress & Auth**: Exposed internally (`https://registry.${INTERNAL_DOMAIN}`) and externally (`https://registry.${EXTERNAL_DOMAIN}`) behind SWAG TLS + generated `htpasswd`/bearer credentials (CI pushes externally; homelab VMs pull internally).
- **Storage**: **Tier A Ephemeral** — local VM NVMe (`${APPS_FOLDER}/zot`), **zero NAS backups** (images can always be rebuilt/re-pushed from CI/git).

---

## 3. Signed Webhook Redeploy Gateway (`apps/ops/apps/redeploy-gateway/`)

1. **Human-Admin CLI**: Remains on `jump` via `environment/homelab` (`redeploy` / `redeploy_app.sh <vm> [service]`).
2. **Restricted Allowlisted Script (`redeploy-allowlisted.sh`)**:
   - Installed via SSH `authorized_keys` forced command (`command="/usr/local/bin/redeploy-allowlisted.sh",no-port-forwarding,no-pty`) on allowlisted app VMs (`sandbox`, `personal`, etc. — never core infra VMs).
   - Validates `<vm>/<service>` against a git-managed allowlist (including expected image/registry), pulls the updated image from `zot`/GHCR, and runs `compose.sh --proxmox pull && up -d` (or `sbx update <app>` on `sandbox`).
3. **SWAG Signed Webhook Endpoint**:
   - Expose one path on SWAG (`https://hooks.${EXTERNAL_DOMAIN}/redeploy/<app>`) forwarding to a lightweight **HMAC-SHA256 webhook receiver** inside `apps/ops` (no direct public ports on `ops`).
   - Valid signed requests trigger `redeploy-allowlisted.sh` for that single allowlisted app and send completion/failure events to the centralized notification hub on `apps/management` ([05-management-monitoring-and-notifications.md](05-management-monitoring-and-notifications.md)).

---

## 4. VM Sizing & Persistence (`apps/ops/infra/proxmox.yml`)

- **Specs**: `order_tier: 2`, `kernel: "virt"`, `2` cores, `2048` MB RAM, `25` GB local NVMe disk.
- **Persistence**: **Tier A** — registry auth, allowlists, and webhook config are 100% reseeded from git + `global-config.toml`.
