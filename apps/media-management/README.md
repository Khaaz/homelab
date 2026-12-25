# media-management

## Context

### Overview

Automates downloads and organizes the media library. This stack combines qBittorrent for torrenting, Prowlarr for indexer management, Radarr and Sonarr for movies and series, plus supporting services like Bazarr, FlareSolverr, Homarr, Maintainerr, Gluetun (VPN), and Portainer.

### Services

- **qBittorrent**: Handles downloads
- **Prowlarr**: Manages indexers
- **Radarr/Radarr4K**: Movie organization
- **Sonarr/Sonarr4K**: Series organization
- **Bazarr/Bazarr4K**: Subtitle management
- **FlareSolverr**: Bypasses Cloudflare checks
- **Homarr**: Dashboard for quick links
- **Maintainerr**: Health overview
- **Gluetun**: Optional VPN tunnel
- **Portainer**: Container management UI

## Architecture

### Schema

(To be added)

### Features

- Multi-container deployment: All services run in dedicated containers on an isolated Docker network for security and reliability.
- Configuration templates: Initial configuration is applied from the `_setup` directory on first start.
- Reverse proxy integration: Designed to work with a reverse proxy for secure external access and custom domains.
- VPN support: Gluetun provides optional VPN connectivity for privacy.
- Extensible: Add functionality with integrations, add-ons, and custom scripts.

### File structure

- `apps/`: Contains all apps for this stack.
  - `bazarr/`, `bazarr4k/`, `gluetun/`, `homarr/`, `maintainerr/`, `prowlarr/`, `qbittorrent/`, `radarr/`, `radarr4k/`, `sabnzbd/`, `sonarr/`, `sonarr4k/`, `tdarr/`, `unpackerr/`, etc.
- `src/`: Docker Compose file and configuration templates for media-management.
  - `docker-compose.yaml`
  - `config/`: Stores environment files and configuration templates.
- `compose.sh`: main script to start the stack

### _setup directory

A `_setup` directory can be added in each app in the stack to help automating the setup of the app.

Configuration templates stored in `_setup` are automatically applied the first time the container is started, ensuring a consistent initial setup.

- SQL files in `_setup/sql` are executed against the database (if any)
- Template files in `_setup/templates` are parsed and filled with environment variable values.

These operations are handled via the `post_start` hook in the Docker Compose configuration, using scripts located in `src/app-bootstrap` at the root of the monorepo.

A setup directory look like this:

- `_setup/`: Initial configuration templates applied on first container start.
  - `_setup/sql/`: SQL files to be executed against the database (if any).
  - `_setup/templates/`: Template files parsed and filled with environment variable values.

## Setup

### Initial setup

1. Copy the networking environment template:

   ```bash
   cp src/config/networking.env.template src/config/networking.env
   ```

   Adjust the environment variables, see next section.
2. Copy the main environment template:

   ```bash
   cp src/config/.env.template src/config/.env
   ```

   Adjust the environment variables, see next section.

### Environment files

**networking.env**: Used to configure network settings for the stack (see `networking.env.template`).

| Variable                  | Description                                 | Example         |
|---------------------------|---------------------------------------------|-----------------|
| MEDIA_MANAGEMENT_HOST_IP  | IP of the machine that hosts this stack     | 192.168.1.102   |

**.env**: Used to override values from `.env.default` if needed (see `.env.template`).

| Variable                  | Description                                 | Example            |
|---------------------------|---------------------------------------------|--------------------|
| INTERNAL_DOMAIN           | Internal domain                             | l.ab               |
| VPN_SERVICE_PROVIDER      | VPN provider name (e.g., nordvpn, protonvpn)| protonvpn          |
| VPN_TYPE                  | VPN protocol (`wireguard` or `openvpn`)     | wireguard          |
| WIREGUARD_PRIVATE_KEY     | WireGuard private key (when `VPN_TYPE=wireguard`) | base64-key   |
| VPN_USERNAME              | OpenVPN username (only for `VPN_TYPE=openvpn`) | user            |
| VPN_PASSWORD              | OpenVPN password (only for `VPN_TYPE=openvpn`) | pass            |
| API_KEY_PROWLARR          | API key for Prowlarr                        | randomstring       |
| API_KEY_BAZARR            | API key for Bazarr                          | randomstring       |
| API_KEY_BAZARR4K          | API key for Bazarr4K                        | randomstring       |
| API_KEY_RADARR            | API key for Radarr                          | randomstring       |
| API_KEY_RADARR4K          | API key for Radarr4K                        | randomstring       |
| API_KEY_SONARR            | API key for Sonarr                          | randomstring       |
| API_KEY_SONARR4K          | API key for Sonarr4K                        | randomstring       |
| API_KEY_MAINTAINERR       | API key for Maintainerr                     | randomstring       |
| API_KEY_OVERSEERR         | API key for Overseerr                       | randomstring       |
| PLEX_CLAIM                | Plex claim token (<https://plex.tv/claim>)    | claim-xxxx         |
| PLEX_FRIENDLY_NAME        | Name of the Plex server (default: media-server) | media-server       |
| OPENSUBTITLE_USERNAME     | OpenSubtitles username (optional)            | user               |
| OPENSUBTITLE_PASSWORD     | OpenSubtitles password (optional)            | pass               |

You may override any other environment variable as needed in either file.

### Running service

Start the stack with:

```bash
./compose.sh up -d
```

This will launch all containers and apply configuration templates from `_setup` on first start.

### Accessing service

- **URL:** Service URLs depend on your reverse proxy and port configuration.

## Details

### Services and ports

- qBittorrent - `8080`
- Prowlarr - `9696`
- Radarr - `7878`
- Radarr4k - `7879`
- Sonarr - `8989`
- Sonarr4k - `8988`
- Bazarr - `6767`
- Bazarr4k - `6768`
- Homarr - `7575`
- Maintainerr - `8081`
- Gluetun - internal only

### Use cases

- Automated downloads and organization of media
- Subtitle management
- Health monitoring
- VPN privacy for downloads

### Documentation

- [qBittorrent](https://www.qbittorrent.org/)
- [Prowlarr](https://wiki.servarr.com/prowlarr)
- [Radarr](https://wiki.servarr.com/radarr)
- [Sonarr](https://wiki.servarr.com/sonarr)
- [Bazarr](https://wiki.servarr.com/bazarr)
- [Bazarr](https://www.bazarr.media/)
- [Homarr](https://github.com/ajnart/homarr)
- [Maintainerr](https://github.com/jorenn92/maintainerr)
- [Qbittorrent](https://www.qbittorrent.org/)
- [Flaresolverr](https://github.com/FlareSolverr/FlareSolverr)
- [Gluetun](https://github.com/qdm12/gluetun)
- <https://trash-guides.info>
- <https://MediaStack.Guide>

### Additional links

- <https://fmhy.net/downloadpiracyguide>
- torrent:
  - <https://fmhy.net/videopiracyguide#torrent-sites>
- usenet:
  - <https://fmhy.net/downloadpiracyguide#usenet>
  - <https://docs.google.com/document/d/1TwUrRj982WlWUhrxvMadq6gdH0mPW0CGtHsTOFWprCo/mobilebasic>

## VPN Setup (Gluetun / WireGuard)

### Generic WireGuard Configuration

1. Under `[media-management]` in `config/global-config.toml`, set:

   ```toml
   VPN_SERVICE_PROVIDER="protonvpn"
   VPN_TYPE="wireguard"
   WIREGUARD_PRIVATE_KEY="<your_private_key>"
   ```

2. Regenerate environment files (e.g., `./environment/homelab init` or `./environment/init/initialise.sh`).
3. Optional WireGuard variables (`WIREGUARD_PUBLIC_KEY`, `WIREGUARD_PRESHARED_KEY`, `WIREGUARD_ADDRESSES`) remain blank for providers supported natively by Gluetun and are only required for providers that assign per-account IPs or for custom WireGuard endpoints. See the [Gluetun provider setup docs](https://github.com/qdm12/gluetun-wiki/tree/main/setup/providers).
4. Gluetun selects servers dynamically using `SERVER_COUNTRIES` and `PORT_FORWARD_ONLY=on`. With `VPN_PORT_FORWARDING=on`, `VPN_PORT_FORWARDING_UP_COMMAND` pushes the assigned port automatically to qBittorrent via `http://127.0.0.1:${PORT_UI_QBITTORRENT}/api/v2/app/setPreferences`.
5. To fall back to OpenVPN, set `VPN_TYPE="openvpn"` and populate `VPN_USERNAME` and `VPN_PASSWORD`.

### ProtonVPN WireGuard Key Generation

1. Sign in to the ProtonVPN dashboard and open **Downloads -> WireGuard configuration**.
2. Set the options:
   - **Platform**: `Router`
   - **NAT-PMP (Port Forwarding)**: `ON`
   - **Moderate NAT**: `OFF` (incompatible with NAT-PMP)
   - **NetShield**: `Off` (avoids blocking torrent tracker domains; LAN DNS filtering is handled by AdGuard Home)
   - **VPN Accelerator**: `ON` (optional)
3. Select any P2P server and generate the configuration file.
4. Copy only the `PrivateKey` value from the `[Interface]` section into `WIREGUARD_PRIVATE_KEY`. Leave `WIREGUARD_PUBLIC_KEY`, `WIREGUARD_PRESHARED_KEY`, and `WIREGUARD_ADDRESSES` empty—Gluetun ignores the generated endpoint and selects servers dynamically via `SERVER_COUNTRIES`.

### Verification

After upgrading or changing Gluetun configuration, remove any stale cached server list and recreate the containers:

```sh
rm -f apps/gluetun/servers.json
./compose.sh --proxmox up -d --force-recreate gluetun qbittorrent

# Confirm tunnel, forwarded port, and qBittorrent port sync
docker logs --tail 35 gluetun

# Confirm outbound VPN IP and DNS resolution
docker exec gluetun wget -qO- --timeout=5 https://ipinfo.io/json
```

## cross-seed Operations

`cross-seed` caches indexer failure/capability states and per-torrent `first_searched` / `last_searched` timestamps in `/config/cross-seed.db`. After fixing broken Prowlarr indexers or adding a new private tracker, clear the cache and trigger a full rescan:

```sh
# 1. Clear cached indexer failures and capabilities
docker exec cross-seed cross-seed clear-indexer-failures

# 2. Reset excludeOlder / excludeRecentSearch timestamps without re-snatching existing matches
docker exec cross-seed cross-seed clear-cache

# 3. Trigger an immediate full search across all torrents (or wait for the scheduled run)
docker exec cross-seed cross-seed search --no-exclude-older --no-exclude-recent-search
```

Monitor progress with `docker logs -f cross-seed`. Searches are rate-limited (~1 torrent per 30 seconds) to protect tracker API quotas, so a library of ~268 torrents takes roughly 2 hours to finish.

### Troubleshooting

- Check container logs with `docker logs <container_name>`
- Review configuration files in `src/config/`
- For network issues, verify your reverse proxy and DNS settings

Each service provides templates and SQL files in its `_setup` folder which are
applied on first launch.

notes:

Voila le process que je propose:
dans qbit quand tu dl manuellement, tu utilise le tag "prowlarr". Ca va DL dans "unsorted"
si tu DL direct depuis prowlarr, ca va auto applique le tag prowlarr et ca va faire pareil
dans radarr / sonarr, tu ajoute la serie comme d'habitude, mais tu lance pas de recherche
dans radarr / sonarr, tu va dans "wanted". La tu vois la liste des episodes / films que tu veux (basé sur ce que tu as mis comme films / series).
ensuite la tu fais le manual import, tu change le path pour dire que tu veux manual import depuis /data/torrents/unsorted
tu choisis hardlink en bas a gauche. Faut faire les matchings a la mains si ca ne match pas, mais en general ca fonctionne bien. Parfois il y a besoin de fere des actions manuelles.
tu import et ca fait les matchings tout seul et boum ca te fait les links et ca te les met dans ta libraire normalement

Du coup:
aucune action manuelle a faire sur le disque
pour un truc automatique sonarr/radarr c'est dans /torrents/series /torrents/movies puis dans /media/series /media/movies
pour un truc manuel (prowlarr ou qbit direct), c'est dans /torrents/unsorted puis dans /media/series /media/movies
