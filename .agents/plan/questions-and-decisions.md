# Open Questions & Tech Choices Tracker

This file tracks **only unanswered questions**. All locked decisions live in [README.md](README.md#3-confirmed-decisions-log).

Once an item is decided, remove it from here (or move it to `README.md` Confirmed Decisions) and update the target plan.

---

## Documentation ([02-documentation-and-architecture-site.md](02-documentation-and-architecture-site.md))

### `Q1` — Preferred Per-App README Layout / Template
- **Context**: Root `README.md`, sub-READMEs (`preseed/`, `iac/`, `src/`), and all `apps/*/README.md` files will be standardized once the template is provided.
- **Decision**: `[Deferred until documentation pass — user will provide template file]`

---

## Next Steps: `apps/management` Observability, Notifications & Watchers ([05-management-monitoring-and-notifications.md](05-management-monitoring-and-notifications.md))

### `Q7` — Uptime & Resource Observability (Alongside Dozzle + MCP)
- **Options**:
  1. **(Recommended)** **Gatus** (100% YAML Config-as-Code HTTP/DNS/TLS checks + alerts) **+ Beszel** (~30 MB Go VM/container CPU, RAM, disk threshold alerts, native Authelia OIDC).
  2. **Gatus only** (skip host metrics for now).
  3. **Prometheus + Alertmanager + Grafana** (heavier).
- **Decision**: `[TBD]`

### `Q8` — Centralized Notification Hub (Discord First, Extensible Later)
- **Requirements**: Single centralized endpoint receiving events from **backups**, **every app redeploy**, **container restarts & up/down/crash/unhealthy states** (e.g., via Dozzle), **Seerr requests**, uptime/metrics (`Q7`), releases (`Q9`), and CVEs (`Q10`) — routing to **Discord initially** and extensible later (e.g., **SMS**) without modifying producers.
- **Options**:
  1. **(Recommended)** **Apprise API (`caronc/apprise-api`)** — declarative `apprise.yml` routing named tags (`updates`, `cve`, `infra`, `media`, `backups`) to Discord now and SMS/other backends later.
  2. **ntfy** (if mobile push is also wanted alongside Discord; push clients use tokens, no native OIDC).
  3. **Direct Discord webhooks** per service + `notify_discord.sh` script.
- **Decision**: `[TBD]`

### `Q9` — Software / Repo Release Watcher
- **Options**:
  1. **(Recommended)** **Release-Argus (`release-argus/Argus`)** — declarative `config.yml` watching GitHub repos / Docker tags / URLs with semver alerts & webhooks (`apps/ops`).
  2. Minimal custom YAML-driven GitHub/GHCR release checker script.
  3. Optional companions: **WUD / Diun** (running containers) or **Renovate** (git PRs).
- **Decision**: `[TBD]`

### `Q10` — Security Vulnerability Feed Watcher (PHP, JS & Major Apps)
- **Options**:
  1. **(Recommended)** **Lightweight Ecosystem Feed Aggregator** — declarative `watchlist.yml` polling **OSV.dev** (`Packagist/PHP`, `npm/JS`, `Debian`, `PyPI`, `Go`), **GHSA**, **CISA KEV**, and **CERT-FR** filtered by themes and repos -> central notification hub + feed.
  2. **OpenCVE v2** (heavy Postgres + Redis + Airflow; requires custom `django-allauth` OIDC).
  3. Optional companion: scheduled **Trivy** scans of deployed Docker images.
- **Decision**: `[TBD]`

---

## For After: `apps/personal` & `apps/sharing` ([08-later-personal-and-sharing-apps.md](08-later-personal-and-sharing-apps.md))

### `Q11` — Notes & Todo List (`apps/personal`)
- **Options**:
  1. **Notes**: **SilverBullet** (`.md` on Safe HDD, ForwardAuth), **Memos** (SQLite + OIDC), **Outline** (heavy + OIDC), or **Flatnotes** / **BookStack** / **TriliumNext**.
  2. **Todo**: Standalone **Vikunja** (`VIKUNJA_AUTH_OPENID_*`, local disabled) vs inside Notes / Nextcloud Tasks.
- **Decision**: `[TBD]`

### `Q12` — Bookmarks & Links to Follow (`apps/personal`)
- **Options**: **Karakeep** (visual + snapshots + OIDC), **Linkwarden** (archives + OIDC), **Linkding** (lightweight + ForwardAuth), **Readeck** (read-it-later + OIDC); optional companion RSS (**Miniflux** / **FreshRSS**).
- **Decision**: `[TBD]`

### `Q13` — Recipes & Shopping List (`apps/personal`)
- **Options**: **(Recommended) Mealie** (env-var Authelia OIDC, light SQLite) vs **Tandoor Recipes** (Postgres + `django-allauth`).
- **Decision**: `[TBD]`

### `Q14` — Whiteboard (`apps/personal`)
- **Options**: **(Recommended) Excalidraw** (Tier A stateless, ForwardAuth) vs persistent collaborative whiteboard.
- **Decision**: `[TBD]`

### `Q15` — Media / File Transfer (`apps/sharing`)
- **Options**: **(Recommended) Pingvin Share** (SwissTransfer-like, native OIDC admin + public links), **Gokapi** (lightweight encrypted drop + OIDC), or **transfer.zip** (stateless P2P WebRTC).
- **Decision**: `[TBD]`

### `Q16` — URL Shortener / Link Sharing (`apps/sharing`)
- **Options**: **(Recommended) Shlink + `shlink-web-client`** (env vars + `servers.json`, ForwardAuth admin) vs **Chhoto URL** (minimal Rust + SQLite).
- **Decision**: `[TBD]`
