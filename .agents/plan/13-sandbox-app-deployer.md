# Phase 4F: `sbx` CLI Deployer (`apps/sandbox`)

**Goal**: Add a dead-simple custom CLI mini-PaaS (**`sbx`**) inside `apps/sandbox` (`EXTERN` VLAN `31`) for spinning up arbitrary Docker images or Compose stacks via CLI flags or `--config <file.toml>` + `--env-file <.env>`, wired to zero-config Traefik wildcard routing (`*.sandbox.<domain>`). *(Automated/allowlisted redeploys and the `zot` Private Docker Registry live in dedicated [15-ops-redeploy-and-registry.md](15-ops-redeploy-and-registry.md).)*

---

## 1. Existing `apps/sandbox` Foundation

- **`apps/sandbox`** (`10.10.31.14`, VLAN `31` `EXTERN`, `nas: null`) already runs **Traefik v3** (`apps/sandbox/src/docker-compose/traefik.yml`, bumped to `v3.8.2` in Phase 1) on port `80` with `--providers.docker=true` and `--providers.docker.exposedbydefault=false`.
- **SWAG Wildcard Routing Already Exists**:
  - `apps/reverse-proxy/apps/swag/_setup/templates/nginx/proxy-confs/sandbox.internal.subdomain.conf` -> `sandbox.${INTERNAL_DOMAIN}` and `*.sandbox.${INTERNAL_DOMAIN}`
  - `apps/reverse-proxy/apps/swag/_setup/templates/nginx/proxy-confs/sandbox.external.subdomain.conf` -> `sandbox.${EXTERNAL_DOMAIN}` and `*.sandbox.${EXTERNAL_DOMAIN}`
  - Both forward directly to `http://sbx.srv.${INTERNAL_DOMAIN}:80`.
- **Security Caveat**: Neither wildcard SWAG proxy-conf currently includes `authelia-location.conf` (useful when you want to test an unauthenticated public endpoint on `*.sandbox.<EXTERNAL_DOMAIN>`). Therefore, the **deployer UI itself MUST NOT be routed on the unprotected external wildcard** — give it a dedicated internal SWAG proxy-conf gated by Authelia ForwardAuth (or native OIDC).

---

## 2. Candidate Evaluation (Dec 2026)

| Tool | Deploy UX (Single Image / Compose / Git) | Traefik Integration | Reset / Persistence Tier | Auth & Config-as-Code Status | Verdict |
|---|---|---|---|---|---|
| **Dockhand (`fnsys/dockhand`)** | GUI form to run single Docker images (image, ports, env, volumes, labels — no YAML required) **plus** Compose stacks, terminal, logs, and image cleanup | Reuses existing `traefik` | **Tier A** (ephemeral sandbox) or tiny SQLite | **100% Zero-UI Config-as-Code** in default auth-disabled mode behind Authelia ForwardAuth (zero setup wizard!). *Caveat: native OIDC settings are UI-configured, so use ForwardAuth mode for zero-UI resets.* | **Top Recommendation (Zero-UI ForwardAuth)** *(Best UX for quick single-image & Compose testing)* |
| **Arcane** | Modern lightweight Docker container, image, and Compose manager | Reuses existing `traefik` | **Tier A** (ephemeral) or small DB | **100% Config-as-Code (Native OIDC)** — native Authelia OIDC configured entirely via `ARCANE_OIDC_*` env vars (zero UI setup!) | **Top Recommendation (Native OIDC)** *(Best if you prefer native OIDC over ForwardAuth)* |
| **Dockge (`louislam/dockge`)** | Paste any `docker run` command -> auto-converts to `compose.yaml`; clean Compose editor + live logs | Reuses existing `traefik` | **Tier A/B** (plain `compose.yaml` files in `/opt/stacks`) | **Requires SQLite Seed** — forces a first-boot admin wizard in UI unless `disableAuth=true` is pre-seeded in `dockge.db` via `execute_sql.sh` + Authelia ForwardAuth | **Runner-Up** *(Good if you paste `docker run` snippets)* |
| **Coolify (`v4.3+`)** | Full self-hosted PaaS (Docker images, Compose, Git repos, 100+ 1-click templates, auto preview URLs) | Bundles its own Traefik (replaces `traefik.yml`) | **Tier C (Heavy)** (Postgres + Redis + Soketi) | **Poor Config-as-Code Fit (Penalized)** — OIDC is free, **but** initial admin, server registration, and OIDC provider settings are UI-driven in Postgres (needs DB restore or manual re-clicking after a wipe) | Penalized (too heavy & UI-driven setup) |
| **Dokploy** | Full PaaS (Docker/Compose/Git) | Bundles Traefik | Tier C (Heavy) | **DISQUALIFIED** — Native OIDC/SSO requires a paid **Enterprise license** + UI-driven setup | **Disqualified** |

> **Selection Locked**: Plan steps below use the **`sbx` CLI only** for now (using **Dozzle** for visual logs/start/stop/restart; Dockhand/Arcane remain optional future additions, and `unregistry` can optionally serve as a future local-dev `docker pussh` shortcut).

---

## 3. Custom `sbx` CLI Specification (Cloud-Run / App-Runner Style Mini-PaaS)

Store the `sbx` CLI script in the repository (e.g., `environment/sbx.sh` or `apps/sandbox/bin/sbx`) invoking `apps/sandbox` via `jump` SSH (and inspectable from Dozzle on `management`):

### 3.1 Supported Commands
- `sbx deploy <name> [--image <img>] [--port <port>] [--domain <sub>] [--env K=V]... [--env-file <.env>] [--config <file.sbx.toml>] [--public] [--auth]`
  - Generates `/opt/sandbox-apps/<name>/docker-compose.yml` + copies `.env` securely -> attaches to the `sandbox` bridge network with Traefik v3 labels -> runs `docker compose -p sbx-<name> up -d --pull always`.
- `sbx ls` — Lists all deployed sandbox apps, container health, image tags, and URLs.
- `sbx logs <name> [-f] [--tail N]` — Streams container logs.
- `sbx update <name>` — Pulls latest image tag (from GHCR or your Private Registry) and recreates only that app (`docker compose pull && up -d`).
- `sbx restart <name>` — Restarts the app stack.
- `sbx rm <name> [--volumes]` — Stops and removes `/opt/sandbox-apps/<name>/`.

### 3.2 Declarative Config File Format (`--config myapp.sbx.toml` + `--env-file .env`)
```toml
name = "myapp"
image = "ghcr.io/you/myapp:latest" # or registry.l.ab/myapp:latest
port = 8080
domain = "myapp"        # -> https://myapp.sandbox.l.ab
public = false          # true -> also exposes https://myapp.sandbox.<EXTERNAL_DOMAIN>
auth = true             # true -> enforce Authelia ForwardAuth middleware (default safe when public=true)
volumes = ["./data:/app/data"]
[env]
NODE_ENV = "production"
```

### 3.3 Zero-Config Traefik Auto-Routing (`apps/sandbox/src/docker-compose/traefik.yml`)
- Add `--providers.docker.network=sandbox` and `--providers.docker.defaultRule=Host(\`{{ normalize .Name }}.sandbox.${INTERNAL_DOMAIN:?err}\`)` while keeping `--providers.docker.exposedbydefault=false`.
- Keep external exposure (`*.sandbox.<EXTERNAL_DOMAIN>`) **opt-in** (`--public` / `public = true`) so ad-hoc test containers are never accidentally exposed to the internet; when `auth = true`, attach Authelia ForwardAuth at SWAG/Traefik.
- **No Separate Web GUI**: Keep `sbx` **CLI-only** for now and rely on **Dozzle** (`management`) for visual container logs, stats, and restarts.
- **VM Sizing (`apps/sandbox/infra/proxmox.yml`)**: Bump from `1` core / `2048` MB RAM / `10` GB disk -> **`2`–`4` cores, `4096` MB RAM, `30`–`40` GB disk** (keeping `nas: null`).

---

## 4. Integration with `redeploy_app.sh` & `apps/ops` (`zot` Registry + Webhook)

- **Human-Admin `redeploy_app.sh`** (installed on `jump` in Phase 1) and the **restricted auto-redeploy gateway (`redeploy-allowlisted.sh`) + Private Docker Registry** inside `apps/ops` are specified in **[15-ops-redeploy-and-registry.md](15-ops-redeploy-and-registry.md)** (Phase 4C).
- `sbx update <name>` can pull directly from either public GHCR or `apps/ops`'s `registry.${INTERNAL_DOMAIN}`.

---

## 5. Safe-HDD Persistence & Full-Reset Alignment

- **Tier A — Ephemeral Playground (Recommended)**: Keep `nas: null` in `apps/sandbox/infra/proxmox.yml`. Because `sandbox` sits on VLAN `31` (`EXTERN`) and runs untrusted/experimental images, isolating it from the 8 TB Safe NAS HDD prevents test containers from ever touching durable data.
- On a full server reset, `apps/sandbox` (Traefik + deployer UI + `sandbox1`/`sandbox2` examples) reseeds cleanly from git. Whenever a tested app proves useful long-term, graduate it into a proper declarative `apps/<stack>/` directory in git rather than keeping permanent production workloads in `sandbox`.
