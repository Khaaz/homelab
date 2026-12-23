# Phase 5: Observability, Watchers, Notifications (`management`), Personal (`apps/personal`) & Sharing (`apps/sharing`)

**Goal**: Evaluate options and design automated, zero-touch setups in priority order across three tracks:
- **Phase 5A — Observability, Watchers & Notifications (`apps/management`)**: Uptime/threshold alerting (`Q7`: `Gatus`, `Beszel`), **Central Notification Hub** (`Q8`), **Simple Repo Release Watcher** (`Q9`), and **Simple Security Vulnerability Feed Watcher** (`Q10`).
- **Phase 5B — Personal Productivity (`apps/personal`, `EXTERN` VLAN `31` behind Authelia)**: **Notes & Todo** (`Q11`), **Bookmarks & Links** (`Q12`), **Recipes & Shopping List** (`Q13`), and **Whiteboard** (`Q14`).
- **Phase 5C — Public Link & Media Sharing (`apps/sharing`, `EXTERN` VLAN `31` + Authelia Admin)**: **Media / File Transfer** (`Q15`, SwissTransfer-like) and **URL Shortener / Link Sharing** (`Q16`).

> **Note**: Every candidate below must satisfy **all three core rules**:
> 1. **"Safe HDD + Reseed Everything Else"** (**Tier A** stateless/declarative, **Tier B** file-native on NAS HDD, or **Tier C** with opt-in NAS backup/restore).
> 2. **Strict Authelia Single-Gate Auth** (**Native OIDC** or **Disable-Auth / ForwardAuth** only — any software forcing its own non-OIDC login is disqualified).
> 3. **Config-as-Code / Zero Manual UI Setup** (all settings, OIDC/auth, integrations, and watchlists driven by env vars, config files, CLI, or clean `_setup/` seeds — never manual UI clicks after a reset).
> Final picks are tracked in [questions-and-decisions.md](questions-and-decisions.md) (`Q7`–`Q16`).

---

## Track 5A: Observability, Watchers & Notifications (`apps/management`)

### 1. Uptime & Threshold Observability (`Q7` — Alongside Dozzle + MCP)

| Option | Purpose | Reset / Persistence Tier | Auth / SSO Mode | Config-as-Code Automation | Verdict |
|---|---|---|---|---|---|
| **Gatus (`twinproduction/gatus`)** | Automated HTTP/TCP/DNS/TLS health checks for all `*.l.ab` & external services + status page + native **Discord** alerts on downtime or expiring certs. | **Tier A (Declarative)** (optional SQLite history or pure stateless) | **Compliant** — No auth by default + Authelia ForwardAuth | **100% YAML Config-as-Code** (`config.yaml` generated via `parse_file.sh` from active VM list — far cleaner than UI-driven Uptime Kuma!) | **Top Recommendation (Uptime -> Discord)** |
| **Beszel (`henrygd/beszel`)** | Ultra-lightweight (~30 MB RAM) multi-VM CPU, RAM, disk, and Docker container metrics + threshold alerts -> Discord/webhooks ("disk > 85%", "VM down"). | **Tier A/C** (tiny PocketBase config; auto-seedable) | **Compliant** — Native OIDC (Authelia) | Binary/container `beszel-agent` on VMs + hub on `management`; replaces heavy Prometheus+Grafana stack. | **Top Recommendation (Metrics & Disk Alerts)** |

### 2. Central Notification Hub (`Q8` — Open)

| Option | How It Works | Auth / SSO Mode | Seeding & Automation | Verdict |
|---|---|---|---|---|
| **Apprise API (`caronc/apprise-api`)** | Stateless HTTP microservice (`POST /notify/homelab`) translating payloads to **140+ backends** (Discord webhooks, ntfy, email, Telegram, etc.) via tagged configs. | **Compliant** — No auth by default (internal network / Authelia ForwardAuth) | **100% declarative**: template `/config/apprise.yml` via `parse_file.sh` with `discord://${DISCORD_WEBHOOK_ID}/${DISCORD_WEBHOOK_TOKEN}` (and named tags like `security`, `updates`, `infra`). | **Top Recommendation** |
| **ntfy (`binwiederhier/ntfy`)** | Self-hosted pub-sub topic server with native Android/iOS push + web UI. Needs a Discord bridge/webhook script if Discord is primary. | **Caveat** — No auth by default (ForwardAuth for Web UI), but mobile push clients require ntfy tokens/Basic Auth (no native OIDC) | Config file `server.yml` + `curl -d "..."`. | Best if you also want phone push notifications alongside Discord. |
| **Discord Webhooks Direct + Shared Script** | Apps (`Arr`, `Seerr`, `Release-Argus`, `Gatus`, `Beszel`) post to Discord webhooks directly; add a small `notify_discord.sh` helper for cron scripts. | **Compliant** — Headless (no UI) | Zero extra container, though rotating/splitting Discord channels later requires updating each app individually. | Simplest if deferred (`Q8`). |

> **Integration Note (Post-Reinstall Wave — Detailed Plan Deferred)**: `management` monitoring and webhook routing are paired with `ops` + `harness` in the post-reinstall wave (dedicated plan to be written after the full bare-metal reinstall). Keep all webhook/notification emitters pointing to a single central hub endpoint (forwarding to **Discord** initially, with pluggable outputs such as **SMS** added later in config only) covering:
> - **Tier C Backups**: `BACKUP_WEBHOOK_URL` in `src/app-bootstrap/backup_restore.sh` and `apps/media-server/src/docker-compose/backup.yml` (plus future Tier C stacks).
> - **Redeploys & Restarts**: `redeploy` CLI / `apps/ops` webhook gateway completions on every app redeploy.
> - **Container Up/Down & Health**: Container crash/die/OOM/restart/unhealthy/up-down alerts across VMs (e.g., via **Dozzle** alongside `Q7` `Gatus`/`Beszel`), `Q9`, and `Q10`.
> - **Media Requests**: **Seerr / Overseerr** request notifications.

### 3. Simple Software Update Watcher (`Q9` — Custom Repo/Release List)

| Option | How It Works | Auth / SSO Mode | Notifications & Webhooks | Config-as-Code Automation | Verdict |
|---|---|---|---|---|---|
| **Release-Argus (`release-argus/Argus`)** | Plug in any **GitHub repo**, Docker Hub/GHCR image, or web URL; lists latest releases, flags **major / minor / patch** semver updates, and triggers **Discord + webhooks** (e.g., to `apps/ops`). | **Compliant** — No auth by default + Authelia ForwardAuth | Native **Discord** + custom HTTP webhooks! | **100% declarative `config.yml`** rendered via `parse_file.sh` — version-controlled list of every repo/image you follow. | **Top Recommendation** |
| **WUD (What's Up Docker)** / **Diun** | Auto-scans running Docker sockets/agents for newer image tags. | **Compliant** — WUD: ForwardAuth; Diun: headless | Discord / webhooks | Env/YAML config; complements Argus for live deployed containers. | Best *companion* for live Docker containers. |
| **ChangeDetection.io** | Monitors arbitrary web pages, changelogs, or JSON/RSS diffs with Playwright/visual diffing. | **Compliant** — ForwardAuth | Discord / webhooks | **Poor Config-as-Code fit** — watches & notification rules are UI-driven unless scripted via API | Use only if Playwright diffs are essential. |
| **Renovate** (self-hosted or GitHub App) | Scans this homelab Git repo and opens PRs with changelogs. | **Compliant** — Headless CLI / Git PRs | PRs / GitHub notifications | `renovate.json` in repo root. | Great DevOps companion alongside Argus. |

### 4. Simple Security Vulnerability Feed Watcher (`Q10` — Themes & Repos -> Discord + Feed)

| Option | How It Works | Reset / Persistence Tier | Auth / SSO Mode | Noise Control & Discord | Config-as-Code & Footprint | Verdict |
|---|---|---|---|---|---|---|
| **Lightweight Ecosystem Feed Aggregator** *(small Python/cron container or Miniflux + webhook)* | Polls **OSV.dev** (`Packagist/PHP`, `npm/JS`, `Debian`, `PyPI`, `Go`), **GitHub Security Advisories (GHSA)**, **CISA KEV**, and **CERT-FR** filtered by your curated `watchlist.yml` (**themes** like `php`/`js` + **specific repos**) + severity -> outputs **feed + formatted Discord notifications**. | **Tier A (100% Declarative)** (tiny seen-CVE state or clean reseed from git) | **Compliant** — Headless (or optional RSS feed reader) | Complete control over format, threshold (`CVSS >= 7.0`), & zero irrelevant CVEs. | **100% Config-as-Code** — tiny script/container + declarative `watchlist.yml` in git, zero UI clicks! | **Top Recommendation** |
| **OpenCVE v2** | Full CVE platform subscribing to products/vendors (`php`, `nodejs`, `npm`, `nginx`, `jellyfin`, etc.) with `CVSS >= 7.0/8.0` Automations -> Discord. | **Tier C (Heavy)** (Postgres + Redis + Airflow) | **Caveat** — No "disable auth" toggle & SAML is Enterprise-only; requires custom `django-allauth` OIDC in `opencve/conf/settings.py` | Automations -> Discord webhook | **Heavy Config-as-Code** (Django `settings.py` OIDC + API v2 seeding scripts). | High effort; overkill vs simple feed watcher. |
| **Trivy** (scheduled cron) | Scans deployed homelab Docker images for HIGH/CRITICAL CVEs -> posts summary to Discord. | **Tier A (Stateless)** | **Compliant** — Headless CLI/cron | Alerts only on CVEs present in running containers. | Lightweight CLI + cron. | Good companion for homelab images. |

---

## Track 5B: Personal Productivity VM (`apps/personal` — `EXTERN` VLAN `31`)

### 1. Notes & Todo (`Q11`)

| Option | Storage / Stack | Reset / Persistence Tier | Auth / OIDC | Config-as-Code Automation | Best Fit If... |
|---|---|---|---|---|---|
| **SilverBullet** | Plain `.md` files on disk (zero DB) | **Tier B (File-Native on NAS HDD)** | **Compliant** — Disable auth (`SB_USER` unset) + Authelia ForwardAuth | **100% Config-as-Code** — mount NAS `/apps/extern` -> `/mnt/apps-data` (create `/mnt/apps-data/notes` in `apps/personal/infra/init.sh`); zero DB backup/restore needed. Space Lua, backlinks, checklists. | You like Markdown, local-first files, Obsidian-style links, and effortless resets. |
| **Memos** | Single container + SQLite | **Tier C** (opt-in SQLite `.backup` to `/backups/extern/personal`) | **Compliant** — Native OIDC (Authelia) | **Config-as-Code** via `MEMOS_*` env vars + declarative YAML in `MEMOS_CONFIG_DIR=/etc/memos/config` for Authelia OIDC + first-boot SQLite restore. | You want fast timeline quick-capture notes & snippets. |
| **Outline** | Postgres + Redis + MinIO/S3 | **Tier C (Heavy)** | **Compliant** — Native OIDC (`OIDC_*` env vars — required) | **100% Env-Var Config-as-Code**, heavier 3-container stack needing DB + S3 backup/restore. | You want a Notion-like structured wiki with rich formatting. |
| **Flatnotes** / **BookStack** / **TriliumNext** | `.md` / MariaDB / SQLite | **Tier B** (`Flatnotes`) / **Tier C** | **Compliant** — `FLATNOTES_AUTH_TYPE=none`, BookStack `OIDC_*`, TriliumNext auth-disabled OR OIDC env | **100% Env-Var Config-as-Code**. | You want minimal Markdown (`Flatnotes`), structured books (`BookStack`), or hierarchical trees (`TriliumNext`). |
| **Companion Todo: Vikunja** | Single container + SQLite/Postgres | **Tier C** (SQLite/DB backup) | **Compliant** — Native Authelia OIDC (`VIKUNJA_AUTH_OPENID_*` env vars) + `VIKUNJA_AUTH_LOCAL_ENABLED=false` | **100% Env-Var Config-as-Code** — Kanban, lists, due dates, reminders. | You want a dedicated Todo/Task app alongside Notes. |

### 2. Bookmarking & Links to Follow (`Q12`)

| Option | Core Capabilities | Reset / Persistence Tier | Auth / OIDC | Config-as-Code Automation | Best Fit If... |
|---|---|---|---|---|---|
| **Karakeep** *(formerly Hoarder)* | Bookmarks, notes, images, PDFs, snapshots, optional AI auto-tagging, extensions & mobile apps. | **Tier C** (SQLite + assets backup) | **Compliant** — Native OIDC (`OAUTH_*` + `DISABLE_PASSWORD_AUTH=true`) | **100% Env-Var Config-as-Code** + Meilisearch (re-indexable!) + Chrome headless. | You want a visual "save everything" inbox with auto-tagging & archiving. |
| **Linkwarden** | Collaborative bookmark collections, permanent PDF/screenshot/HTML archives. | **Tier C** (Postgres + archives) | **Compliant** — Native OIDC (`AUTHELIA_*`) | **100% Env-Var Config-as-Code** + Postgres + Meilisearch + worker. | You want structured collections & permanent web archiving. |
| **Linkding** | Fast, ultra-lightweight bookmarking with tags, HTML snapshots, REST API. | **Tier C (Light)** (tiny SQLite backup) | **Compliant** — ForwardAuth (`LD_ENABLE_AUTH_PROXY=True`) | **100% Env-Var Config-as-Code** — single lightweight container. | You want speed, minimal RAM, and simple tagged bookmarks. |
| **Readeck** | Clean read-it-later article extractor & archive. | **Tier C (Light)** | **Compliant** — Native OIDC (`READECK_AUTH_OIDC_PROVIDERS_0_*` in `v0.23+`) | **100% Env-Var / TOML Config-as-Code** — single Go binary + SQLite. | Your links to follow are mostly articles to read later. |
| **Companion RSS: Miniflux** / **FreshRSS** | RSS/Atom reader (blogs, GitHub releases, security feeds). | **Tier A/C** (declarative OPML reseed or DB backup) | **Compliant** — Native OIDC / `Remote-User` header | **100% Env-Var / CLI Config-as-Code**. | You follow ongoing RSS/Atom blogs & feeds. |

### 3. Recipes & Shopping List (`Q13`)

| Option | Capabilities | Reset / Persistence Tier | Auth / OIDC | Config-as-Code Automation | Verdict |
|---|---|---|---|---|---|
| **Mealie (`ghcr.io/mealie-recipes/mealie`)** | Recipe importer (URL scraping), meal planner, and **integrated mobile-friendly shopping lists**. | **Tier C (Light)** (SQLite `.backup` to `/backups/extern/personal`) | **Compliant** — Native Authelia OIDC (`OIDC_AUTH_ENABLED=true`, `ALLOW_PASSWORD_LOGIN=false`, group claim RBAC) | **100% Env-Var Config-as-Code** — single container, zero UI auth clicks needed. | **Top Recommendation** |
| **Tandoor Recipes** | Recipes, meal planning, and shopping lists. | **Tier C** (Postgres) | **Compliant** — Native OIDC via `django-allauth` | Needs Postgres + `django-allauth` JSON/env wiring (slightly heavier than Mealie). | Good alternative if you prefer Django/Postgres. |

### 4. Whiteboard (`Q14`)

| Option | Capabilities | Reset / Persistence Tier | Auth / OIDC | Config-as-Code Automation | Verdict |
|---|---|---|---|---|---|
| **Excalidraw (`excalidraw/excalidraw`)** | Fast hand-drawn architecture diagrams & collaborative sketching. | **Tier A (100% Stateless)** (zero DB; export/save `.excalidraw` files to Nextcloud or local disk) | **Compliant** — No built-in auth + Authelia ForwardAuth | **100% Stateless Container** — zero seeding, zero backups needed. | **Top Recommendation** |

---

## Track 5C: Public Sharing VM (`apps/sharing` — `EXTERN` VLAN `31`)

> **Why Separate `apps/sharing` from `apps/personal`?**
> `apps/sharing` generates **public unauthenticated download/redirect links** for external people (`share.<EXTERNAL_DOMAIN>/<id>`, `go.<EXTERNAL_DOMAIN>/<slug>`), so keeping it in its own isolated `EXTERN` VM prevents untrusted external visitors from ever touching your private Notes, Recipes, or Bookmarks — while its **Admin / Upload UIs remain strictly gated by Authelia**!

### 1. Media / File Transfer (SwissTransfer-Like, `Q15`)

| Option | Capabilities | Reset / Persistence Tier | Auth / SSO Mode | Config-as-Code Automation | Verdict |
|---|---|---|---|---|---|
| **Pingvin Share** | True SwissTransfer/WeTransfer clone: public expiring download links, password protection, upload limits, and **reverse shares** (others upload to you). | **Tier B/C** (temp transfer files + SQLite `.backup`) | **Compliant** — Native OIDC (Authelia) for uploading/admin + public download tokens | Configured via env vars + SQLite/OIDC config (`_setup/`); zero local accounts needed. | **Top Recommendation (SwissTransfer Clone)** |
| **Gokapi** | Minimalist Go expiring file drop with optional end-to-end encryption & S3/local storage. | **Tier B/C** (SQLite + files) | **Compliant** — Native OAuth2/OIDC (Authelia) for admin + public download links | Single lightweight binary + declarative JSON/env config. | Best lightweight / privacy-first alternative. |
| **transfer.zip (`robinkarlberg/transfer.zip-web`)** | Zero-storage P2P WebRTC file transfer (mentioned in root `README.md`) — files stream browser-to-browser without touching server disk. | **Tier A (100% Stateless)** | **Compliant** — No auth + Authelia ForwardAuth for sender UI | Single stateless container + WebSocket proxy; **caveat**: both sender & receiver must be online simultaneously (unlike SwissTransfer). | Best if you specifically want zero-disk P2P streaming. |

### 2. URL Shortener / Link Sharing (`Q16`)

| Option | Capabilities | Reset / Persistence Tier | Auth / SSO Mode | Config-as-Code Automation | Verdict |
|---|---|---|---|---|---|
| **Shlink + `shlink-web-client`** | Full-featured URL shortener with API, custom slugs, QR codes, tags, and visit analytics. | **Tier C** (SQLite/Postgres backup to `/backups/extern/sharing`) | **Compliant** — No web UI auth on `shlink-web-client` -> gate admin UI behind Authelia ForwardAuth (`api.shlink` key injected via `servers.json` template); short-link redirects stay public | **100% Env-Var + Templated `servers.json`** (`INITIAL_API_KEY` env var on Shlink!). | **Top Recommendation (Feature-Rich)** |
| **Chhoto URL** | Ultra-lightweight Rust single-container URL shortener + SQLite. | **Tier C (Light)** (tiny SQLite backup) | **Compliant** — `disable_frontend` / `password` unset or public redirect + Authelia ForwardAuth on admin routes | Tiny footprint, pure env vars. | Best minimal alternative. |
