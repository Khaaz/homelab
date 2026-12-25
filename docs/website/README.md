# Homelab Documentation Website

Zero-dependency interactive documentation website generated directly from the repository (`README.md`, `docs/*.md`, `apps/*/README.md`, `apps/*/infra/proxmox.yml`, compose files, `config/global-config.default.toml`, and `iac/ansible/playbooks/proxmox/templates/interfaces.j2`).

## Built vs. Static Files

- **Built (generated, committed for `file://` use):**
  - `docs/website/build/data.js` — Snapshot JSON payload (`window.HOMELAB_DATA`) produced by `./docs/website/scripts/build.sh`.
- **Static (hand-maintained, no build step needed):**
  - `docs/index.html` — Entry point opened directly in a browser or served via HTTP.
  - `docs/website/src/` — Frontend CSS and vanilla JS read directly by the browser.
  - `docs/website/server/` — Python 3.9+ stdlib parser and live HTTP server that generates `build/data.js` or serves `/api/data.json`.
  - `docs/website/scripts/` — Convenience shell wrappers (`build.sh`, `lint.sh`, `serve.sh`).

## Folder Structure

```text
docs/
├── .nojekyll
├── index.html
├── assets/
└── website/
    ├── README.md
    ├── build/
    │   └── data.js
    ├── scripts/
    │   ├── build.sh
    │   ├── lint.sh
    │   └── serve.sh
    ├── server/
    │   ├── server.py
    │   ├── parser.py
    │   └── parsers/
    │       ├── __init__.py
    │       ├── utils.py
    │       ├── infra.py
    │       ├── compose.py
    │       ├── network.py
    │       └── storage.py
    └── src/
        ├── styles/
        │   ├── base.css
        │   ├── components.css
        │   └── markdown.css
        └── js/
            ├── core.js
            ├── markdown.js
            └── pages/
                ├── home.js
                ├── vms.js
                ├── stacks.js
                ├── proxmox.js
                └── system.js
```

## Usage

### 1. Open Static Snapshot (No Server Required)

Open `docs/index.html` directly in a browser. It loads `docs/website/build/data.js` and resolves images from `docs/assets/` (`assets/`).

### 2. Rebuild Static Snapshot

```bash
./docs/website/scripts/build.sh
```

Regenerates `docs/website/build/data.js` for `file://` viewing.

### 3. Run Live Dynamic Server

```bash
./docs/website/scripts/serve.sh
```

Serves `http://127.0.0.1:8088/` (including `docs/assets/` at `/assets/`), and exposes `GET /api/data.json`, which rescans the repository on every request. Extra flags are forwarded to `server.py` (e.g., `--port 9000 --no-open`).

### 4. Check Docs Data & Lint Website

```bash
./docs/website/scripts/build.sh --check   # Content-based check (ignores generated_at)
./docs/website/scripts/lint.sh            # Up-to-date check + Python (py_compile / ruff) + JS (node --check / eslint)
```

Configs live at `docs/website/server/ruff.toml` and `docs/website/src/eslint.config.mjs`.

## GitHub Pages & CI Workflows

GitHub Pages serves `docs/` directly from `main` with no build/deploy workflow (an empty `docs/.nojekyll` disables Jekyll processing).

To enable GitHub Pages: open **Repository Settings → Pages → Build and deployment → Source**, select **Deploy from a branch**, and set **Branch** to `main` / `/docs`.

- `.github/workflows/website.yml`: Runs two jobs — `lint-python` (`py_compile` + `ruff`) and `lint-js` (`node --check` + `eslint`).
- `.github/workflows/docs-check.yml`: Runs `docs-up-to-date` (`build.sh --check` ignoring `generated_at`, warning-only / non-blocking, + blocking secret hygiene check on `data.js`).
- `.github/workflows/lint.yml`: Runs one job per check — `line-endings` (LF), `shell-syntax` (`sh -n` / `bash -n`), `shellcheck`, `yamllint`, `docker-compose`, `json` (`jq`), and `markdownlint`.
- `.github/workflows/labels.yml`: Syncs repository labels from `.github/labels.yml` on push to `main` or manual dispatch.
- `.github/workflows/labeler.yml`: Auto-labels pull requests based on changed paths defined in `.github/labeler.yml`.
- `.github/renovate.json`: Mend Renovate configuration (Docker Compose, Terraform, Packer plugins, GitHub Actions) grouping patch/digest updates into one PR (`update:patch`) and opening separate PRs for minor (`update:minor`) and major (`update:major`, `risk:breaking`) updates.

## Adding Metadata

Place optional `# @doc.*` comments directly above a service definition in `apps/<stack>/src/docker-compose/*.yml`:

```yaml
  # @doc.name: Jellyfin
  # @doc.description: Open-source media server with Intel Quick Sync hardware transcoding
  # @doc.repo: https://github.com/jellyfin/jellyfin
  # @doc.icon: jellyfin
  # @doc.category: Media
  jellyfin:
    image: jellyfin/jellyfin:12.4
```

For non-Docker infrastructure VMs (`firewall-gw`, `firewall-mgmt`, `firewall-srv`, `jump`, `nas`), add `apps/<vm>/docs/meta.json` with `description`, `category`, `icon`, `components`, and optional `type`.

## Security

The parser only reads git-tracked documentation, `.default`/`.template` configuration files, `proxmox.yml`, compose files, nginx/Authelia/Unbound templates, `nftable.conf`, `init.sh`, and `start_cron.sh`. It never reads `.env`, `.env.generated`, `local.env`, `config/global-config.toml`, `config/global-config.generated.toml`, or `config/users-config.toml`.
