# Homelab Documentation Website

Zero-dependency interactive documentation website generated directly from the repository (`README.md`, `docs/*.md`, `apps/*/README.md`, `apps/*/infra/proxmox.yml`, compose files, `config/global-config.default.toml`, and `iac/ansible/playbooks/proxmox/templates/interfaces.j2`).

## Built vs. Static Files

- **Built (generated, committed for `file://` use):**
  - `docs/website/build/data.js` — Snapshot JSON payload (`window.HOMELAB_DATA`) produced by `./docs/website/scripts/build.sh`.
- **Static (hand-maintained, no build step needed):**
  - `docs/index.html` — Entry point opened directly in a browser or served via HTTP.
  - `docs/website/src/` — Frontend CSS and vanilla JS read directly by the browser.
  - `docs/website/server/` — Python 3.9+ stdlib parser and live HTTP server that generates `build/data.js` or serves `/api/data.json`.
  - `docs/website/scripts/` — Convenience shell wrappers (`build.sh`, `serve.sh`).

## Folder Structure

```text
docs/
├── index.html
└── website/
    ├── README.md
    ├── build/
    │   └── data.js
    ├── scripts/
    │   ├── build.sh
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

Open `docs/index.html` directly in a browser. It loads `docs/website/build/data.js` and resolves images via `../assets/`.

### 2. Rebuild Static Snapshot

```bash
./docs/website/scripts/build.sh
```

Regenerates `docs/website/build/data.js` for `file://` viewing.

### 3. Run Live Dynamic Server

```bash
./docs/website/scripts/serve.sh
```

Serves `http://127.0.0.1:8088/`, serves repository images at `/assets/`, and exposes `GET /api/data.json`, which rescans the repository on every request. Extra flags are forwarded to `server.py` (e.g., `--port 9000 --no-open`).

### 4. Stage Static Bundle (GitHub Pages)

```bash
./docs/website/scripts/build.sh --pages-dir _site
```

Outputs a self-contained static bundle into `_site/` (`index.html`, `website/src/`, `website/build/data.js`, `assets/`, and `.nojekyll`).

## GitHub Pages & CI Workflows

- `.github/workflows/deploy-docs.yml`: Runs `./docs/website/scripts/build.sh --pages-dir _site` on every push to `main` (and validates on PRs) and deploys directly to GitHub Pages without committing generated files back to the branch.
- `.github/workflows/update-docs-snapshot.yml`: Manual (`workflow_dispatch`) workflow that runs `./docs/website/scripts/build.sh` and commits `docs/website/build/data.js` with `git pull --rebase` and `[skip ci]`.

To enable GitHub Pages: open **Repository Settings → Pages → Source** and select **GitHub Actions**.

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
