# Phase 4C: Sub-Management Ops-Deploy Gateway & Private Registry (`apps/ops`)

**Goal**: Deploy **`apps/ops`** (Tier 2 sub-management VM — the *"jump for unsafe / automation"*) so **`jump` stays 100% human-admin-only**, hosting a **`zot` Private Docker Registry** (external + internal, Tier A ephemeral without backups) and a **signed HMAC-SHA256 webhook redeploy gateway** that triggers targeted image re-fetch & redeploys for allowlisted apps without exposing `apps/ops` directly to the internet.

---

## 1. Security Boundary: `jump` vs `management` vs `ops`

| VM | Purpose | Allowed Keys / Access |
|---|---|---|
| **`jump`** | Human full admin ONLY | Full admin SSH keys + human `redeploy_app.sh` across all VMs. Never called by webhooks, watchers, or agents. |
| **`management`** | Observability, Watchers & Alerts | **Dozzle (+ MCP)**, **Homarr**, **Gatus**, optional **Beszel**, Release/Security Watchers, Notifications. Zero deploy keys. |
| **`ops`** | Automation, Artifacts & Restricted Redeploys | Private Registry + `redeploy-allowlisted.sh` forced-command SSH keys scoped **only** to allowlisted user apps (`sandbox/*`, custom self-coded stacks). Can **never** touch `authelia`, `swag`, `dns`, `firewall-*`, `nas`, or `jump`. |

---

## 2. Private Docker Registry (`apps/ops/apps/zot/` — Locked)

- **Engine (`ghcr.io/project-zot/zot`)**:
  - Single Go OCI registry binary with built-in automatic garbage collection (`gc`) and minimal optional UI, configured declaratively via templated `config.json` + generated `htpasswd` credentials from `config/global-config.toml`.
- **Ingress & Auth**:
  - Exposed both internally (`https://registry.${INTERNAL_DOMAIN}`) and externally (`https://registry.${EXTERNAL_DOMAIN}`) behind SWAG TLS + strong generated `htpasswd`/bearer credentials so GitHub Actions / CI can push images directly and homelab VMs pull internally.
- **Storage (Locked — No Backups)**:
  - **Tier A Ephemeral**: Store registry blobs on local VM NVMe (`${APPS_FOLDER}/zot`) with **zero NAS backups** — pushed images can always be rebuilt/re-pushed from CI/git.

---

## 3. Universal `redeploy_app.sh` & Signed Webhook Redeploy Gateway (`apps/ops/apps/redeploy-gateway/`)

1. **Human-Admin Script on `jump` (`environment/redeploy_app.sh`, built in Phase 1)**:
   - Fast per-app pull-and-recreate command: `redeploy_app.sh <vm> [service]` -> SSHes to `<vm>` and runs `./compose.sh --proxmox pull [service] && ./compose.sh --proxmox up -d [service]` (outside `sbx`, which stays dedicated to `apps/sandbox`).
2. **Restricted Allowlisted Script on `apps/ops` (`redeploy-allowlisted.sh`)**:
   - Installed via SSH `authorized_keys` forced command (`command="/usr/local/bin/redeploy-allowlisted.sh",no-port-forwarding,no-pty`) on target app VMs (`sandbox`, `personal`, etc. — **never** core infra VMs).
   - Validates `<vm>/<service>` against a git-managed allowlist (including target image/registry) before re-fetching the updated image from the configured registry (`zot` / GHCR) and running `compose.sh pull && up -d` (or `sbx update <app>` on `sandbox`).
3. **Signed Webhook Trigger via SWAG (Locked)**:
   - Expose **one single path** on SWAG (`https://hooks.${EXTERNAL_DOMAIN}/redeploy/<app>`) forwarding to a lightweight **HMAC-SHA256 webhook receiver** inside `apps/ops` (while `apps/ops` itself stays isolated behind SWAG with zero direct public ports).
   - On a valid signed request, the receiver validates `<app>` against the allowlist and invokes `redeploy-allowlisted.sh` to re-fetch only that app's associated image from `zot` (or the specified allowlisted registry) and recreate the container.

---

## 4. VM Sizing & Safe-HDD Persistence (`apps/ops/infra/proxmox.yml`)

- **Specs**: `order_tier: 2`, `kernel: "virt"`, `2` cores, `2048` MB RAM, `25` GB disk (room for Docker registry layers if stored locally).
- **Safe-HDD Alignment**: **Tier A** — registry auth, allowlists, and poller/webhook config are 100% reseeded from git + `global-config.toml`.
