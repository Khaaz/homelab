# 03: `sbx` CLI Deployer (`apps/sandbox`)

**Goal**: Build and test the CLI-only mini-PaaS (**`sbx`**) inside `apps/sandbox` (`EXTERN` VLAN `31`) to spin up ad-hoc Docker images or Compose stacks via CLI flags or `--config <file.toml>` + `--env-file <.env>`, wired to zero-config Traefik wildcard routing (`*.sandbox.<domain>`).

> **Locked Choice**: **`sbx` CLI only** (no separate deployer Web GUI; **Dozzle** on `management` handles visual logs, stats, and restarts; Dockhand/Arcane and `unregistry` local-dev `docker pussh` remain optional future additions). Automated/allowlisted redeploys and the `zot` private Docker registry live in [04-ops-registry-and-redeploy.md](04-ops-registry-and-redeploy.md).

---

## 1. Existing `apps/sandbox` Foundation

- `apps/sandbox` (`10.10.31.14`, VLAN `31` `EXTERN`, `nas: null`) already runs **Traefik v3** (`apps/sandbox/src/docker-compose/traefik.yml`, `v3.8.2`) on port `80` with `--providers.docker=true` and `--providers.docker.exposedbydefault=false`.
- SWAG wildcard routing already exists (`sandbox.{internal,external}.subdomain.conf` -> `http://sbx.srv.${INTERNAL_DOMAIN}:80`).
- **Security caveat**: Neither SWAG wildcard currently includes `authelia-location.conf` (allowing unauthenticated public test endpoints when explicitly requested). External exposure must therefore remain strictly opt-in (`--public` / `public = true`), with Authelia ForwardAuth enforced when `auth = true`.

---

## 2. `sbx` CLI Specification

Store the script in the repository (e.g., `environment/sbx.sh` or `apps/sandbox/bin/sbx`), invoking `apps/sandbox` via `jump` SSH:

### 2.1 Commands
- `sbx deploy <name> [--image <img>] [--port <port>] [--domain <sub>] [--env K=V]... [--env-file <.env>] [--config <file.sbx.toml>] [--public] [--auth]`
  - Generates `/opt/sandbox-apps/<name>/docker-compose.yml` + copies `.env` securely -> attaches to the `sandbox` bridge network with Traefik v3 labels -> runs `docker compose -p sbx-<name> up -d --pull always`.
- `sbx ls` — Lists deployed sandbox apps, container health, image tags, and URLs.
- `sbx logs <name> [-f] [--tail N]` — Streams container logs.
- `sbx update <name>` — Pulls latest image tag (from GHCR or `apps/ops` `zot` registry) and recreates only that app (`docker compose pull && up -d`).
- `sbx restart <name>` — Restarts the app stack.
- `sbx rm <name> [--volumes]` — Stops and removes `/opt/sandbox-apps/<name>/`.

### 2.2 Declarative Config Format (`--config myapp.sbx.toml` + `--env-file .env`)
```toml
name = "myapp"
image = "ghcr.io/you/myapp:latest" # or registry.l.ab/myapp:latest
port = 8080
domain = "myapp"        # -> https://myapp.sandbox.l.ab
public = false          # true -> also exposes https://myapp.sandbox.<EXTERNAL_DOMAIN>
auth = true             # true -> enforce Authelia ForwardAuth middleware (safe default when public=true)
volumes = ["./data:/app/data"]
[env]
NODE_ENV = "production"
```

### 2.3 Traefik Auto-Routing & VM Sizing
- `apps/sandbox/src/docker-compose/traefik.yml`: Add `--providers.docker.network=sandbox` and `--providers.docker.defaultRule=Host(\`{{ normalize .Name }}.sandbox.${INTERNAL_DOMAIN:?err}\`)`, keeping `--providers.docker.exposedbydefault=false`.
- `apps/sandbox/infra/proxmox.yml`: Bump to `2`–`4` cores, `4096` MB RAM, `30`–`40` GB disk, keeping **`nas: null`**.

---

## 3. Persistence & Ops Integration

- **Tier A (Ephemeral Playground)**: `nas: null` isolates experimental/untrusted containers from the 8 TB Safe NAS HDD. Graduate long-lived apps into proper declarative `apps/<stack>/` directories in git.
- **Registry Integration**: `sbx update <name>` works seamlessly with both public GHCR and `apps/ops`'s `registry.${INTERNAL_DOMAIN}` (`zot`).
- **Redeploy Automation**: Allowlisted automated triggers (`redeploy-allowlisted.sh`) are handled by [04-ops-registry-and-redeploy.md](04-ops-registry-and-redeploy.md).
