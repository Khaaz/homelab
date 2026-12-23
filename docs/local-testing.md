# Local Multi-Stack Testing Guide

How to run and test multiple homelab stacks simultaneously on a workstation (e.g., Docker Desktop on Windows) with full `*.lab.local` HTTPS, real `apps/dns` (Unbound + AdGuard), `minica` CA trust, and Authelia OIDC — without affecting Proxmox deployments.

> **Sources**: `src/compose/run_compose.sh`, `apps/dns/src/docker-compose/local.override`, `apps/*/src/docker-compose/local.override`, `apps/*/config/local.env.default`, `apps/_data/`.

---

## 1. Local vs Proxmox Compose Overrides

`src/compose/run_compose.sh` separates environment-specific Compose overrides by filename:

| Mode | Command | Loaded Overrides | Ignored Overrides |
|---|---|---|---|
| **Local** (default) | `./compose.sh up -d` | `local.override` (and `*.local.override`) | `*.override` |
| **Proxmox** | `./compose.sh --proxmox up -d` | `*.override` | `local.override` (and `*.local.override`) |

`local.env.default` also assigns each stack a unique host `DOZZLE_AGENT_PORT` (e.g., `cloud`: `7002`, `dns`: `7003`, `home-automation`: `7004`, `management`: `7006`, `media-management`: `7007`, `media-server`: `7008`, `reverse-proxy`: `7010`) so multiple stacks run side by side without port collisions.

---

## 2. How Cross-Container DNS Works Locally (Real `apps/dns`)

Locally there are no Proxmox VMs or VLANs — stacks run on separate Docker bridge networks and publish ports on the host. Rather than duplicating a mock DNS server, **`apps/dns` itself** runs locally with a lightweight [local.override](../apps/dns/src/docker-compose/local.override):

- **`apps/dns/src/docker-compose/local.override`**:
  - Maps `HOST_LAN_IP` and `*.srv.${INTERNAL_DOMAIN}` to `host.docker.internal` (the Docker host IP where every stack publishes its ports).
  - Configures Unbound to listen on both port `5335` (for AdGuard) and port `53` (for container `dns:` resolvers), and adds Docker subnets (`172.16.0.0/12`, `192.168.65.0/24`) to `view: host`.
  - Publishes Unbound on host port `PORT_DNS_UNBOUND=5354` (set in `apps/dns/config/local.env.default`, overridable in `config/local.env`) to avoid conflicting with Windows port `53` / mDNS `5353`.
- **Every stack that needs internal DNS (`reverse-proxy`, `cloud`, `home-automation`, `media-server`, `management`)**:
  - Sets `LOCAL_DNS_IP=172.18.1.11` in `config/local.env.default` (overridable in `config/local.env`).
  - Has a `local.override` that attaches the relevant containers to the external `dns` network and sets `dns: !override ["${LOCAL_DNS_IP:-172.18.1.11}"]` so Compose does not merge external resolvers ahead of it.
  - `media-management` needs no override (no CA fetch or Authelia OIDC calls).

---

## 3. Local Shared Storage (`apps/_data/`)

`apps/_data/` mirrors the exact Proxmox NAS HDD (`/data/`) layout exported by [apps/nas/infra/init.sh](../apps/nas/infra/init.sh):

```text
apps/_data/
  apps/{extern,intern}/
  backups/
    extern/{jellyfin,seerr,yamtrack}/
    intern/{nextcloud-db,immich-db,home-assistant,home-assistant-storage}/
  cloud/{nextcloud,immich}/
  media/{media/*,torrents/*,transcode}/
  share/
```

`apps/_data/.gitignore` ignores all runtime data while preserving the directory skeleton via `.gitkeep` files.

---

## 4. `*.lab.local` Domains, TLS & OIDC in a Browser

### Windows Hosts File
Add entries to `C:\Windows\System32\drivers\etc\hosts` (run editor as Administrator):

```text
127.0.0.1 lab.local auth.lab.local
127.0.0.1 cloud.lab.local nextcloud.lab.local office.lab.local photos.lab.local immich.lab.local
127.0.0.1 home-assistant.lab.local ha.lab.local
127.0.0.1 jellyfin.lab.local seerr.lab.local yamtrack.lab.local
127.0.0.1 homarr.lab.local dozzle.lab.local
```

> Do **not** point your Wi-Fi DNS at `127.0.0.1` unless you are running the `dns` stack on host port `53`. Using the hosts file keeps normal internet DNS untouched.

### Trust the Internal Root CA (`minica`)
Import `apps/reverse-proxy/apps/swag/www/root.crt` into **Trusted Root Certification Authorities** (`certutil -user -addstore Root apps\reverse-proxy\apps\swag\www\root.crt`), or download it from `https://lab.local/ca`.

---

## 5. Quick Start & Verification

Start `dns` first, then `reverse-proxy`, then any app stack(s):

```sh
# 1. Regenerate .env.generated after config/global-config.toml changes
./src/environment/generate_env.sh

# 2. Start dns (Unbound + AdGuard)
(cd apps/dns && ./compose.sh up -d --wait)

# 3. Start reverse-proxy (SWAG + Authelia + minica)
(cd apps/reverse-proxy && ./compose.sh up -d --wait)

# 4. Start any app stack(s) you want to test
(cd apps/cloud && ./compose.sh up -d --wait)
(cd apps/home-automation && ./compose.sh up -d --wait)
(cd apps/media-server && ./compose.sh up -d --wait)
(cd apps/media-management && ./compose.sh up -d --wait)
(cd apps/management && ./compose.sh up -d --wait)
```

Smoke-test via SWAG without editing the hosts file using `curl --resolve`:

```sh
curl -sk --resolve auth.lab.local:443:127.0.0.1 https://auth.lab.local/.well-known/openid-configuration | head -c 200
curl -sk --resolve office.lab.local:443:127.0.0.1 https://office.lab.local/healthcheck
curl -sk --resolve photos.lab.local:443:127.0.0.1 https://photos.lab.local/api/server/ping
```
