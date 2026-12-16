# Phase 1C (Addendum): Replace Portainer with Dozzle (`amir20/dozzle`) + MCP

> **Status**: **Done (Executed in Phase 1C — `amir20/dozzle:v11.6.3`)**

**Goal**: Ditch `portainer-ce` and `portainer/agent` across all VMs in favor of a minimal, stateless, zero-brittle-seeding alternative that provides **agent-per-VM container log reading** and **start / stop / restart** controls from `management`.

---

## 1. Requirements Checklist

1. Lightweight agent running in each sub-VM (`_base.yml`).
2. Central web UI on the `management` VM aggregating all sub-VMs.
3. Core features: **real-time log reading/filtering** + **start / stop / restart** containers.
4. Must strictly comply with the Authelia single-gate auth standard: native OIDC or ForwardAuth/auth-disabled only (ideally ForwardAuth so no complex OIDC/user/team/endpoint API scripting is needed).
5. Easy to automate declaratively via Docker Compose / env vars (eliminating `apps/management/apps/portainer/_setup/bash/*.sh`).

---

## 2. Candidate Evaluation (Dec 2026)

| Tool | Multi-VM Agent | Logs | Start / Stop / Restart | Auth / SSO | Seeding / Complexity | Verdict |
|---|---|---|---|---|---|---|
| **Dozzle (`amir20/dozzle`)** | Yes (`dozzle agent` on `:7007`, optional mTLS) | Best-in-class streaming, search, multi-container | Yes (`DOZZLE_ENABLE_ACTIONS=true`) | Compliant — Native `forward-proxy` (Authelia ForwardAuth) or no-auth | **100% Config-as-Code** — pure env vars (`DOZZLE_ENABLE_ACTIONS`, `DOZZLE_AUTH_PROVIDER`, `DOZZLE_REMOTE_AGENT`); zero DB, zero UI setup | **Top Recommendation** |
| **Dockhand** | Yes (multi-host agent/socket) | Yes | Yes (+ Compose/metrics) | Compliant — Zero-UI ForwardAuth (auth disabled by default) OR native OIDC (`DISABLE_LOCAL_LOGIN=true`) | **Zero-UI ForwardAuth** default (no setup wizard); *note: native OIDC settings are UI-configured, so use ForwardAuth mode to stay Config-as-Code* | Strong runner-up if you want extra container metrics |
| **Arcane** | Yes (agent mode) | Yes | Yes (+ stacks/images) | Compliant — Native OIDC (`ARCANE_OIDC_*` env vars -> Authelia) | **100% Config-as-Code** — native Authelia OIDC configured entirely via env vars (`ARCANE_OIDC_ENABLED`, `ISSUER_URL`, `CLIENT_ID`, `CLIENT_SECRET`, `GROUPS_CLAIM`) | Best alternative if you want native OIDC + container UI |
| **Komodo (`moghtech/komodo`)** | Yes (Periphery agent) | Yes | Yes + GitOps builds | Compliant — Native OIDC (env vars) | **100% Config-as-Code** (env-var OIDC + TOML `resource sync`), but requires MongoDB/FerretDB + Periphery keys — overkill for logs + actions | Too heavy for goal |
| **Dockge (`louislam/dockge`)** | Yes (multi-agent) | Basic | Compose up/down/restart | Compliant — Built-in "Disable Auth" mode + Authelia ForwardAuth | **Needs SQLite seed** — forces a first-boot UI admin wizard unless `disableAuth=true` is pre-seeded in `dockge.db` via `execute_sql.sh` | Less suited for log-first workflow |

> **Selection Locked**: Replace Portainer directly during **Phase 1** using **Dozzle (`amir20/dozzle`) + `dozzle agent` (`:7007`)** with `DOZZLE_ENABLE_ACTIONS=true`, `DOZZLE_AUTH_PROVIDER=forward-proxy`, and **`DOZZLE_ENABLE_MCP=true`**.
>
> **Note**: For ad-hoc single-image / Compose testing deployments in `apps/sandbox`, see [13-sandbox-app-deployer.md](13-sandbox-app-deployer.md) (keeping `management` limited to logs/restart across production VMs while `sandbox` handles ad-hoc deploys via the custom `sbx` CLI).

---

## 3. Migration Plan (Assuming Dozzle)

### 3.1 Replace Agent Across All Sub-VMs (`apps/*/_base.yml`)
In all 14 `apps/<stack>/src/docker-compose/_base.yml` files currently declaring `portainer-agent`:
- Replace `portainer/agent` (port `19001`) with `amir20/dozzle:<latest-pinned>`:
  ```yaml
  services:
    dozzle-agent:
      image: amir20/dozzle:<latest-pinned>
      container_name: dozzle-agent
      command: agent
      restart: unless-stopped
      ports:
        - 7007:7007
      volumes:
        - /var/run/docker.sock:/var/run/docker.sock # RW required for DOZZLE_ENABLE_ACTIONS (Start/Stop/Restart)
      environment:
        - TZ=${TIMEZONE:?err}
  ```
- Optional hardening: mount shared mTLS certs if desired, or enforce VM-level firewalling via `nftable.conf`.
- Note: Also add `dozzle-agent` to `apps/management/src/docker-compose/_base.yml` (or bind `/var/run/docker.sock:ro` directly on the `management` hub so `management` containers appear too!).

### 3.2 Update VM Firewalls (`apps/*/infra/nftable.conf`)
- Replace port `19001` allow rules with **`7007`** (TCP, source restricted to `management` VM IP / MGMT subnet).

### 3.3 Replace Portainer Hub (`apps/management/`)
1. Remove `apps/management/src/docker-compose/portainer.yml` and `apps/management/apps/portainer/_setup/bash/` (entire fragile JWT/team/endpoint API seeding pipeline goes away!).
2. Create `apps/management/src/docker-compose/dozzle.yml`:
   - `DOZZLE_ENABLE_ACTIONS=true` (enables Start / Stop / Restart across VMs; central Dozzle connects outbound to sub-VM agents so sub-VMs cannot initiate connections back into `management`)
   - `DOZZLE_AUTH_PROVIDER=forward-proxy`
   - **`DOZZLE_ENABLE_MCP=true`** (exposes Dozzle's built-in, strictly read-only MCP endpoint at `/api/mcp` with `list_hosts`, `list_containers`, `get_container_logs`, `search_container_logs`, and `get_container_stats` for `apps/harness` / local IDE debugging — see [10-harness-agent-vm.md](10-harness-agent-vm.md))
   - `DOZZLE_REMOTE_AGENT` dynamically built in `apps/management/compose.sh` (using `source_apps_ip.sh` for all active Docker VMs: `${DNS_IP}:7007,${RP_IP}:7007,${MM_IP}:7007,${MS_IP}:7007,${SBX_IP}:7007,${VPN_IP}:7007,...` — filtered by enabled stacks!).
3. Update `apps/management/config/app-config.template.toml` (`PORT_UI_DOZZLE` replacing/alongside `PORT_UI_PORTAINER`, remove `PORTAINER_ADMIN_PASSWORD*`).

### 3.4 Update Reverse Proxy, SSO, DNS & Dashboard
- **Authelia**: Remove `portainer` OIDC client from `apps/reverse-proxy/apps/authelia/_setup/templates/configuration.yml` and `PORTAINER_OIDC_CLIENT_SECRET` from `config/global-config.default.toml` (Dozzle uses ForwardAuth via `authelia-location.conf`, zero OIDC config needed!).
- **SWAG**: Replace `portainer.internal.subdomain.conf` with `logs.internal.subdomain.conf` (or `dozzle.internal.subdomain.conf`) with WebSocket/SSE buffering disabled (`proxy_buffering off;` for live log streaming) + `authelia-location.conf`.
  - *Operational Note*: Restarting `authelia` or `swag` via the container UI will briefly interrupt ForwardAuth sessions until the container finishes restarting (safe — expect a brief page reload).
- **Unbound & Homer**: Update DNS record (`logs` / `dozzle`) in `apps/dns/apps/unbound/_setup/templates/unbound.conf` and dashboard entry in `apps/reverse-proxy/apps/homer/_setup/templates/config.yml`.

---

## 4. Safe-HDD Persistence & Full-Reset Alignment

- **Tier A — 100% Stateless & Reseedable**: Dozzle and `dozzle agent` require zero database, zero persistent volume, and zero HDD backups. A fresh server reinstall rebuilds everything purely from compose + `source_apps_ip.sh`.
