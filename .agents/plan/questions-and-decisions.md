# Open Questions & Tech Choices Tracker

This file tracks **only unanswered questions** (primarily deferred README template and Phase 5 software choices). All **locked decisions** live in [README.md](README.md#2-confirmed-decisions-log) and their respective sub-plans.

Once an item is decided, remove it from here (or move it to `README.md` Confirmed Decisions) and update the target sub-plan.

---

## Phase 2: Documentation ([14-documentation-and-readmes.md](14-documentation-and-readmes.md))

### `Q1` — Preferred README Layout / Template
- **Context**: Root `README.md` and sub-READMEs (`preseed/`, `iac/`, `src/`, `apps/*/README.md`) will be rewritten in Phase 2 right after folder cleanup (Phase 0) and dependency/Proxmox upgrades (Phase 1).
- **Action Needed**: User will provide a README layout template file when reaching Phase 2.
- **Decision**: `[Deferred until Phase 2 — user will provide template file]`

---

## Phase 5A: Observability, Watchers & Discord Alerts on `apps/management` ([11-notes-bookmarks-watchers-notifs.md](11-notes-bookmarks-watchers-notifs.md#track-5a-observability-watchers--notifications-appsmanagement))

### `Q7` — Uptime & Resource Observability (Alongside Dozzle + MCP)
- **Options** *(both 100% Config-as-Code & Authelia-compliant)*:
  1. **(Recommended)** **Gatus** (`100% YAML Config-as-Code` HTTP/DNS/TLS uptime checks + native Discord alerts — replaces UI-driven Uptime Kuma) **+ Beszel** (~30 MB Go VM/container CPU, RAM, and disk threshold alerts -> Discord, native Authelia OIDC).
  2. **Gatus only** (skip host CPU/RAM/disk metrics for now).
  3. Full **Prometheus + Alertmanager + Grafana** stack *(heavier)*.
- **Decision**: `[TBD]`

### `Q8` — Central Notification Hub (Discord Routing)
- **Requirements (Captured — Post-Reinstall Wave, Plan Deferred)**: Paired with `ops` + `harness` in the post-reinstall wave (detailed plan to be written after full server reinstall). Single centralized service receiving webhooks/events across the homelab—**backups**, **every app redeploy**, **container restarts**, **container up/down & crash/unhealthy states** (e.g., via **Dozzle**), and **Seerr / Overseerr requests** (in addition to `Q7` uptime/metrics, `Q9` releases, and `Q10` CVEs)—routing to **Discord initially** and extensible later to other channels (e.g., **SMS**) without modifying upstream producers.
- **Options**:
  1. **(Recommended)** **Apprise API (`caronc/apprise-api`)** — 100% declarative `apprise.yml` routing named tags (`updates`, `cve`, `infra`, `media`, `backups`) to Discord webhooks now and SMS/other backends later, stateless + ForwardAuth compliant.
  2. **ntfy** (if you also want mobile phone push notifications alongside Discord; *note: push clients use tokens, no native OIDC*).
  3. **Direct Discord webhooks** per service without a central hub (with a small `notify_discord.sh` script for cron jobs).
- **Decision**: `[TBD — technical choice deferred to Phase 5A]`

### `Q9` — Simple Software / Repo Release Watcher
- **Options**:
  1. **(Recommended)** **Release-Argus (`release-argus/Argus`)** — 100% declarative `config.yml`: plug in GitHub repos / Docker tags / URLs, lists latest releases, flags major/minor/patch semver updates, sends **Discord alerts + webhooks** (`apps/ops`).
  2. Minimal custom YAML-driven GitHub/GHCR release checker script.
  3. Also pair with **WUD / Diun** (auto-watches running Docker containers) or **Renovate** (`renovate.json` opening Git PRs on this repo)?
- **Decision**: `[TBD]`

### `Q10` — Simple Security Vulnerability Feed Watcher (PHP, JS & Major Apps)
- **Options**:
  1. **(Recommended)** **Lightweight Ecosystem Feed Aggregator** — small 100% declarative `watchlist.yml` container/cron polling **OSV.dev** (`Packagist/PHP`, `npm/JS`, `Debian`, `PyPI`, `Go`), **GHSA**, **CISA KEV**, and **CERT-FR** filtered by **themes** (`php`, `js`) and **specific repos** -> Discord + feed (headless/Tier A).
  2. **OpenCVE v2** — full CVE web platform *(heavy Postgres + Redis + Airflow stack, no disable-auth toggle, requires custom `django-allauth` OIDC in `settings.py` + API v2 seeding scripts)*.
  3. Also add scheduled **Trivy** scans of deployed homelab Docker images?
- **Decision**: `[TBD]`

---

## Phase 5B: Personal Productivity on `apps/personal` — `EXTERN` VLAN `31` ([11-notes-bookmarks-watchers-notifs.md](11-notes-bookmarks-watchers-notifs.md#track-5b-personal-productivity-vm-appspersonal--extern-vlan-31))

### `Q11` — Notes & Todo List
- **Options** *(all Authelia-compliant & Config-as-Code)*:
  1. **Notes**:
     - **SilverBullet** (plain `.md` files on Safe HDD `/data/apps/extern/notes`, zero DB, Obsidian-style links, Space Lua, ForwardAuth).
     - **Memos** (timeline quick-capture, SQLite, declarative `MEMOS_CONFIG_DIR` YAML for Authelia OIDC).
     - **Outline** (Notion-like wiki, `OIDC_*` env vars, heavier Postgres + Redis + MinIO).
     - **Flatnotes** (`FLATNOTES_AUTH_TYPE=none` + ForwardAuth) / **BookStack** (`OIDC_*`) / **TriliumNext** (auth-disabled env OR OIDC env) / custom self-coded app.
  2. **Todo List**: Deploy standalone **Vikunja** (`VIKUNJA_AUTH_OPENID_*` native Authelia OIDC, `VIKUNJA_AUTH_LOCAL_ENABLED=false`) vs keeping todos inside your Notes app / Nextcloud Tasks?
- **Decision**: `[TBD]`

### `Q12` — Bookmarks & Links to Follow
- **Options** *(all Authelia-compliant & Config-as-Code)*:
  1. **Karakeep** *(ex-Hoarder)* — visual bookmarks, full-page snapshots, optional AI tagging, native OIDC (`OAUTH_*` + `DISABLE_PASSWORD_AUTH=true`).
  2. **Linkwarden** — collaborative collections, permanent PDF/HTML archives, native OIDC (`AUTHELIA_*`).
  3. **Linkding** — ultra-lightweight tagged bookmarks + SQLite + ForwardAuth (`LD_ENABLE_AUTH_PROXY=True`).
  4. **Readeck** — read-it-later article archive + native OIDC (`READECK_AUTH_OIDC_PROVIDERS_0_*`).
  5. **Companion RSS Reader**: Also add **Miniflux** (`OAUTH2_PROVIDER=oidc`) or **FreshRSS** (`HTTP_AUTH` / OIDC) for ongoing feeds/blogs?
- **Decision**: `[TBD]`

### `Q13` — Recipes & Shopping List
- **Options**:
  1. **(Recommended)** **Mealie (`ghcr.io/mealie-recipes/mealie`)** — URL recipe importer, meal planner, integrated mobile shopping list, **100% env-var Authelia OIDC** (`OIDC_AUTH_ENABLED=true`, `ALLOW_PASSWORD_LOGIN=false`), Tier C SQLite backup.
  2. **Tandoor Recipes** — Django/Postgres + `django-allauth` OIDC.
- **Decision**: `[TBD]`

### `Q14` — Whiteboard
- **Options**:
  1. **(Recommended)** **Excalidraw (`excalidraw/excalidraw`)** — 100% stateless Tier A container, zero DB, Authelia ForwardAuth.
  2. Other collaborative drawing tool (if persistent rooms/storage on NAS are needed).
- **Decision**: `[TBD]`

---

## Phase 5C: Public Sharing on `apps/sharing` — `EXTERN` VLAN `31` ([11-notes-bookmarks-watchers-notifs.md](11-notes-bookmarks-watchers-notifs.md#track-5c-public-sharing-vm-appssharing--extern-vlan-31))

### `Q15` — Media / File Transfer (SwissTransfer-Like)
- **Options**:
  1. **(Recommended)** **Pingvin Share** — expiring public links, password protection, upload size limits, reverse upload shares, native Authelia OIDC for sender/admin.
  2. **Gokapi** — minimalist encrypted expiring file drop + native OAuth2/OIDC.
  3. **transfer.zip** — zero-disk P2P WebRTC browser-to-browser transfer + ForwardAuth *(requires sender & receiver online simultaneously)*.
- **Decision**: `[TBD]`

### `Q16` — URL Shortener / Link Sharing
- **Options**:
  1. **(Recommended)** **Shlink + `shlink-web-client`** — REST API, custom slugs, QR codes, analytics, env-var + templated `servers.json` Config-as-Code, ForwardAuth admin UI, public short-link redirects.
  2. **Chhoto URL** — ultra-minimal single-container Rust shortener + SQLite + ForwardAuth admin.
- **Decision**: `[TBD]`
