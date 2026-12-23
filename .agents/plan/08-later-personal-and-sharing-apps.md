# 08 (For After): `apps/personal` & `apps/sharing`

> **Status**: **For After** — Deferred until testing/rollout ([01](01-testing-and-rollout.md)), documentation/site ([02](02-documentation-and-architecture-site.md)), and the `sbx` / `ops` / `management` / `harness` / homogenization wave ([03](03-sandbox-sbx-cli.md)–[07](07-homogenization-audit-and-final-bump.md)) are complete.

All candidates must satisfy: (1) Safe HDD / 3-Tier Persistence, (2) Strict Authelia Single-Gate Auth (native OIDC or auth-disabled/ForwardAuth), and (3) 100% Config-as-Code. Open picks (`Q11`–`Q16`) are tracked in [questions-and-decisions.md](questions-and-decisions.md).

---

## 1. `apps/personal` — Personal Productivity (`EXTERN` VLAN `31`, behind Authelia)

### 1.1 Notes & Todo (`Q11`)
| Option | Storage / Stack | Persistence Tier | Auth / OIDC | Automation |
|---|---|---|---|---|
| **SilverBullet** | Plain `.md` files (zero DB, Space Lua, backlinks, checklists) | Tier B (`/data/apps/extern/notes`) | Disable auth + ForwardAuth | 100% Config-as-Code |
| **Memos** | Single container + SQLite | Tier C (SQLite `.backup`) | Native OIDC (Authelia) | Env vars + `MEMOS_CONFIG_DIR` YAML |
| **Outline** | Postgres + Redis + MinIO/S3 | Tier C (heavy) | Native OIDC (`OIDC_*`) | Env-var config |
| **Flatnotes** / **BookStack** / **TriliumNext** | `.md` / MariaDB / SQLite | Tier B (`Flatnotes`) / Tier C | Auth-disabled or OIDC | Env-var config |
| **Companion Todo: Vikunja** | Single container + SQLite/Postgres (Kanban, lists, due dates, reminders) | Tier C | Native OIDC (`VIKUNJA_AUTH_OPENID_*`, local disabled) | Env-var config |

### 1.2 Bookmarks & Links to Follow (`Q12`)
| Option | Core Capabilities | Persistence Tier | Auth / OIDC | Automation |
|---|---|---|---|---|
| **Karakeep** *(ex-Hoarder)* | Visual bookmarks, snapshots, optional AI tagging | Tier C (SQLite + assets) | Native OIDC (`OAUTH_*`, password disabled) | Env vars + Meilisearch |
| **Linkwarden** | Collaborative collections, PDF/HTML archives | Tier C (Postgres + archives) | Native OIDC (`AUTHELIA_*`) | Env vars |
| **Linkding** | Ultra-light tagged bookmarks, REST API | Tier C (light SQLite) | ForwardAuth (`LD_ENABLE_AUTH_PROXY=True`) | Env vars |
| **Readeck** | Read-it-later article archive | Tier C (light SQLite) | Native OIDC (`READECK_AUTH_OIDC_PROVIDERS_0_*`) | Env/TOML |
| **Companion RSS: Miniflux** / **FreshRSS** | Ongoing blogs/feeds | Tier A/C (OPML or DB) | Native OIDC / `Remote-User` | Env/CLI |

### 1.3 Recipes & Shopping List (`Q13`)
| Option | Core Capabilities | Persistence Tier | Auth / OIDC | Automation | Verdict |
|---|---|---|---|---|---|
| **Mealie (`ghcr.io/mealie-recipes/mealie`)** | URL recipe importer, meal planner, mobile shopping lists | Tier C (light SQLite) | Native OIDC (`OIDC_AUTH_ENABLED=true`, `ALLOW_PASSWORD_LOGIN=false`) | 100% env vars | **Recommended** |
| **Tandoor Recipes** | Recipes, meal planning, shopping lists | Tier C (Postgres) | `django-allauth` OIDC | Heavier wiring | Alternative |

### 1.4 Whiteboard (`Q14`)
| Option | Persistence Tier | Auth / OIDC | Automation | Verdict |
|---|---|---|---|---|
| **Excalidraw (`excalidraw/excalidraw`)** | Tier A (stateless, zero DB) | No auth + ForwardAuth | Stateless container | **Recommended** |

---

## 2. `apps/sharing` — Public Link & Media Sharing (`EXTERN` VLAN `31`)

Kept separate from `apps/personal` because public download/redirect links are unauthenticated for external visitors while upload/admin UIs stay gated by Authelia.

### 2.1 Media / File Transfer — SwissTransfer-Like (`Q15`)
| Option | Core Capabilities | Persistence Tier | Auth / SSO | Automation | Verdict |
|---|---|---|---|---|---|
| **Pingvin Share** | Expiring public links, password protection, upload limits, reverse shares | Tier B/C (temp files + SQLite) | Native OIDC for sender/admin; public download tokens | Env vars + SQLite/OIDC seed | **Recommended** |
| **Gokapi** | Minimalist encrypted expiring file drop, S3/local storage | Tier B/C (SQLite + files) | Native OAuth2/OIDC for admin; public links | Declarative JSON/env | Lightweight alternative |
| **transfer.zip** | Zero-storage P2P WebRTC streaming (both peers must be online) | Tier A (stateless) | ForwardAuth for sender UI | Single container | Zero-disk alternative |

### 2.2 URL Shortener / Link Sharing (`Q16`)
| Option | Core Capabilities | Persistence Tier | Auth / SSO | Automation | Verdict |
|---|---|---|---|---|---|
| **Shlink + `shlink-web-client`** | REST API, custom slugs, QR codes, tags, visit analytics | Tier C (SQLite/Postgres) | ForwardAuth admin UI; public redirects | Env vars (`INITIAL_API_KEY`) + templated `servers.json` | **Recommended** |
| **Chhoto URL** | Ultra-minimal single-container Rust shortener | Tier C (light SQLite) | ForwardAuth admin; public redirects | Pure env vars | Minimal alternative |
