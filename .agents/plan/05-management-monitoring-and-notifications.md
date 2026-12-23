# 05: `apps/management` — Monitoring, Dozzle & Centralized Notifications

**Goal**: Complete observability on **`apps/management`** around a **single centralized notification hub** (Discord initially, extensible to other backends such as SMS later), full **Dozzle** monitoring/alerting + MCP agent boundary, uptime/resource alerting, a software release watcher, and a security vulnerability feed watcher.

> **Compliance Rules**: Every service must satisfy (1) Safe HDD / 3-Tier Persistence, (2) Strict Authelia single-gate auth (native OIDC or auth-disabled/ForwardAuth), and (3) 100% Config-as-Code. Open tool choices (`Q7`–`Q10`) are tracked in [questions-and-decisions.md](questions-and-decisions.md).

---

## 1. Centralized Notification Hub (`Q8` — Core Priority)

Every notification producer in the homelab should post to **one single centralized endpoint** rather than embedding raw Discord webhooks in each app. Changing destinations or adding channels later (e.g., **SMS**, email, push) happens in one declarative config file.

### Events to Route Through the Hub
- **Tier C Backups**: `BACKUP_WEBHOOK_URL` in `src/app-bootstrap/backup_restore.sh` and `apps/media-server/src/docker-compose/backup.yml` (plus `cloud` and `home-automation`).
- **Redeploys & Restarts**: `environment/homelab` redeploy CLI and `apps/ops` webhook gateway completions/failures ([04-ops-registry-and-redeploy.md](04-ops-registry-and-redeploy.md)).
- **Container Up/Down & Health**: Crash, stop/die, OOM, restart loops, and unhealthy states across all VMs (e.g., via **Dozzle** + `Q7`).
- **Media Requests**: **Seerr** request notifications.
- **Uptime, Metrics, Releases & CVEs**: Alerts from `Q7`, `Q9`, and `Q10`.

### Candidate Options
| Option | How It Works | Auth / SSO | Seeding & Automation | Verdict |
|---|---|---|---|---|
| **Apprise API (`caronc/apprise-api`)** | Stateless HTTP microservice (`POST /notify/<tag>`) translating payloads to 140+ backends (Discord, SMS gateways, email, etc.). | No auth by default (internal / Authelia ForwardAuth) | **100% declarative**: render `/config/apprise.yml` via `parse_file.sh` with named tags (`infra`, `backups`, `updates`, `cve`, `media`). | **Recommended** |
| **ntfy (`binwiederhier/ntfy`)** | Self-hosted pub-sub topics with native mobile push + web UI (requires bridge if Discord is primary). | ForwardAuth for UI; mobile push uses tokens (no native OIDC) | `server.yml` + HTTP POST | Consider if phone push is required |
| **Direct Discord Webhooks + Script** | Per-service webhooks + `notify_discord.sh` for cron jobs. | Headless | Zero extra container, harder to rotate/extend later | Fallback only |

---

## 2. Dozzle Live Monitoring, Alerting & Agent Read Access

Dozzle `v11.6.3` + `dozzle-agent` (`:7007`) is already deployed in code. Next steps on `apps/management`:
1. Confirm live multi-VM log streaming and container actions (`DOZZLE_ENABLE_ACTIONS=true`) behind Authelia ForwardAuth (`DOZZLE_AUTH_PROVIDER=forward-proxy`). Ensure `management`'s own containers appear (via `dozzle-agent` in `apps/management/src/docker-compose/_base.yml` or read-only Docker socket). *(Operational note: restarting `authelia` or `swag` via Dozzle briefly interrupts ForwardAuth sessions until the container comes back up.)*
2. Wire container status/up-down/unhealthy/crash notifications (via Dozzle or lightweight Docker event forwarder) into the centralized notification hub (`Q8`).
3. Enforce strict firewall allowlist on `management/infra/nftable.conf` so **`apps/harness`** is the sole remote client allowed to reach **`/api/mcp`** (`DOZZLE_ENABLE_MCP=true`), giving agents strictly read-only container/log/stats access (`list_hosts`, `list_containers`, `get_container_logs`, `search_container_logs`, `get_container_stats`). See [06-harness-agents-and-second-brain.md](06-harness-agents-and-second-brain.md).

---

## 3. Uptime & Host Resource Observability (`Q7`)

| Option | Purpose | Persistence Tier | Auth / SSO | Automation | Verdict |
|---|---|---|---|---|---|
| **Gatus (`twinproduction/gatus`)** | HTTP/TCP/DNS/TLS uptime checks for `*.l.ab` & external endpoints + status page + webhook/Discord alerts. | Tier A (declarative) | No auth / Authelia ForwardAuth | **100% YAML Config-as-Code** (`config.yaml` generated via `parse_file.sh`) | **Recommended (uptime)** |
| **Beszel (`henrygd/beszel`)** | Lightweight (~30 MB RAM) multi-VM CPU, RAM, disk, and container metrics + threshold alerts. | Tier A/C (tiny PocketBase) | Native OIDC (Authelia) | `beszel-agent` on VMs + hub on `management` | **Recommended (metrics)** |
| **Prometheus + Alertmanager + Grafana** | Full metrics stack. | Tier C (heavy) | Native OIDC | Heavier provisioning | Overkill unless needed |

---

## 4. Software / Repo Release Watcher (`Q9`)

| Option | How It Works | Auth / SSO | Automation | Verdict |
|---|---|---|---|---|
| **Release-Argus (`release-argus/Argus`)** | Tracks GitHub repos, GHCR/Docker tags, or URLs; flags major/minor/patch semver updates; sends alerts/webhooks (incl. `apps/ops`). | No auth / ForwardAuth | **100% declarative `config.yml`** via `parse_file.sh` | **Recommended** |
| **WUD / Diun** | Auto-scans running containers for newer image tags. | WUD: ForwardAuth; Diun: headless | Env/YAML config | Good companion for live images |
| **Renovate** | Opens PRs on this git repo with changelogs. | Headless / Git PRs | `renovate.json` | Good DevOps companion |
| **ChangeDetection.io** | Arbitrary webpage / visual diffs. | ForwardAuth | UI-driven unless API-scripted | Only if Playwright diffs needed |

---

## 5. Security Vulnerability Feed Watcher (`Q10`)

| Option | How It Works | Persistence Tier | Auth / SSO | Automation | Verdict |
|---|---|---|---|---|---|
| **Lightweight Ecosystem Feed Aggregator** | Small cron/container polling **OSV.dev** (`Packagist/PHP`, `npm/JS`, `Debian`, `PyPI`, `Go`), **GHSA**, **CISA KEV**, and **CERT-FR** filtered by `watchlist.yml` (themes + repos + severity) -> central notification hub + feed. | Tier A | Headless (or optional RSS reader) | **100% Config-as-Code** (`watchlist.yml` in git) | **Recommended** |
| **Trivy** (scheduled cron) | Scans deployed homelab Docker images for HIGH/CRITICAL CVEs -> hub alert. | Tier A | Headless CLI/cron | Lightweight cron | Good companion |
| **OpenCVE v2** | Full CVE web platform (Postgres + Redis + Airflow). | Tier C (heavy) | Requires custom `django-allauth` OIDC | Heavy API/settings seeding | Overkill vs feed aggregator |
