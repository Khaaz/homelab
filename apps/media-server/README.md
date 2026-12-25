# media-server

## Context

### Overview

Media streaming stack running Plex with Overseerr for managing user requests. This stack provides centralized media streaming and request management for movies and TV shows.

### Services

- **Plex**: Media server for streaming content
- **Overseerr**: Request management for users

## Architecture

### Schema

(To be added)

### Features

- Multi-container deployment: Plex and Overseerr run in dedicated containers on an isolated Docker network for security and reliability.
- Configuration templates: Initial configuration is applied from the `_setup` directory on first start.
- Reverse proxy integration: Designed to work with a reverse proxy for secure external access and custom domains.
- Extensible: Add functionality with integrations, add-ons, and custom scripts.

### File structure

- `apps/`: Contains all apps for this stack.
  - `plex/`, `overseerr/`
- `src/`: Docker Compose file and configuration templates for media-server.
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

| Variable              | Description                                      | Example           |
|-----------------------|--------------------------------------------------|-------------------|
| MEDIA_SERVER_HOST_IP  | IP of the machine that hosts this stack          | 192.168.1.103     |

**.env**: Used to override values from `.env.default` if needed (see `.env.template`).

| Variable                   | Description                                                         | Example                |
|----------------------------|---------------------------------------------------------------------|------------------------|
| EXTERNAL_DOMAIN            | External domain (reverse proxy)                                     | example.com            |
| INTERNAL_DOMAIN            | Internal domain (reverse proxy)                                     | l.ab            |
| PLEX_CLAIM                 | Plex claim token (from <https://plex.tv/claim> or Preferences.xml)    | claim-xxxx             |
| PLEX_MACHINE_IDENTIFIER    | Plex server machine identifier (Preferences.xml)                    | xxxxxxxx               |
| PLEX_USERNAME              | Plex account username                                               | user                   |
| PLEX_EMAIL                 | Plex account email                                                  | <user@email.com>         |
| PLEX_FRIENDLY_NAME         | Name of your Plex server in the UI (default: media-server)          | media-server           |
| API_KEY_OVERSEERR          | API key for Overseerr to access Plex                                | randomstring           |
| WEBHOOK_OVERSEERR_DISCORD  | Discord webhook URL for Overseerr notifications (optional)          | webhook-url            |
| API_KEY_RADARR4K           | API key for Radarr4K (shared with media-management stack)           | randomstring           |
| API_KEY_RADARR             | API key for Radarr (shared with media-management stack)             | randomstring           |
| API_KEY_SONARR             | API key for Sonarr (shared with media-management stack)             | randomstring           |
| API_KEY_SONARR4K           | API key for Sonarr4K (shared with media-management stack)           | randomstring           |

You may override any other environment variable as needed in either file.

### Running service

Start the stack with:

```bash
./compose.sh up -d
```

This will launch Plex and Overseerr containers and apply configuration templates from `_setup` on first start.

### Accessing service

- **URL:** `http://127.0.0.1:32400` (Plex) and `http://127.0.0.1:5055` (Overseerr), or via your reverse proxy domain.
- **Default ports:** Plex - `32400`, Overseerr - `5055`

## Details

### Services and ports

- Plex - `32400`
- Overseerr - `5055`

### Use cases

- Centralized media streaming
- User request management

### Documentation

- [Plex Main Site](https://www.plex.tv/)
- [Overseerr](https://overseerr.dev/)
- <https://github.com/plexinc/pms-docker>
- <https://github.com/sct/overseerr>
- <https://support.plex.tv/articles/>
- <https://docs.overseerr.dev/>

### Troubleshooting

- Check container logs with `docker logs <container_name>`
- Review configuration files in `src/config/`
- For network issues, verify your reverse proxy and DNS settings

Notes:

For transcoding (testing everything works)

```bash
ls -la /dev/dri
sudo apk add eudev
sudo udevadm info --query=all --name=/dev/dri/renderD128
sudo udevadm info --query=all --name=/dev/dri/renderD128
lspci -k | grep -A3 -E 'VGA|3D'

cd /tmp
wget https://www.learningcontainer.com/wp-content/uploads/2020/05/sample-mp4-file.mp4 -O test720p.mp4

ffmpeg -hwaccel vaapi -vaapi_device /dev/dri/renderD129 -i test720p.mp4 -vf 'format=nv12,hwupload' -c:v h264_vaapi -b:v 1M -c:a aac test720p_transcoded.mp4
```

## Smart TV Clients (Moonfin)

The **Moonbase** server plugin is installed automatically on Jellyfin. Stock Jellyfin Web remains at `https://jellyfin.<domain>/`, while the Moonfin web interface is served side-by-side at `https://jellyfin.<domain>/Moonfin/Web/`. Seerr integration (`http://172.20.1.21:5055`) and cross-device settings sync are preconfigured server-side, so TV clients require no separate Seerr configuration.

For upstream updates and device-specific notes, see the [Moonfin Smart-TV Wiki](https://github.com/Moonfin-Client/Smart-TV/wiki/Installation-and-Sideloading).

### LG webOS (2016+, webOS 3.0+)

Samsung and LG do not list Moonfin in their official TV stores, so it is installed via **Developer Mode** (no root required).

1. **Create an LG Developer Account**: Register at <https://developer.lge.com/>.
2. **Enable Developer Mode on the TV**:
   - Open **LG Content Store** on the TV, search for **Developer Mode**, and install it.
   - Launch **Developer Mode**, sign in with your LG Developer account, toggle **Dev Mode Status** to **ON**, and reboot the TV when prompted.
   - Re-open **Developer Mode**, toggle **Key Server** to **ON**, and note the **IP Address** and **Passphrase** shown on screen.
3. **Install Dev Manager Desktop on your PC**:
   - Download the installer for your OS (`.msi`, `.dmg`, `.AppImage`, or `.deb`) from [webosbrew/dev-manager-desktop Releases](https://github.com/webosbrew/dev-manager-desktop/releases).
   - Open **webOS Dev Manager**, click **Add Device** -> **Developer Mode**, and enter the TV IP address and passphrase.
4. **Install Moonfin (pick one method)**:
   - **Option A — Homebrew Channel (Recommended, includes in-app updates)**:
     1. In **webOS Dev Manager** -> **Apps** -> **Available**, install **Homebrew Channel**.
     2. Open **Homebrew Channel** on the TV, locate **Moonfin**, and install it.
   - **Option B — Direct `.ipk` Sideload**:
     1. Download `Moonfin_webOS_v*.ipk` from [Moonfin-Client/Smart-TV Releases](https://github.com/Moonfin-Client/Smart-TV/releases).
     2. In **webOS Dev Manager**, click **Install** (or drag and drop the `.ipk` file), or push from CLI with `ares-install -d <device> Moonfin_webOS_v*.ipk`.
5. **Prevent Developer Mode Session Expiry**:
   - LG Developer Mode resets after its session timer (wiped sideloaded apps unless renewed). Enable automatic session renewal inside **webOS Dev Manager** / **Homebrew Channel** (**Auto Dev Token Refresh**) so the developer token renews automatically.

### Samsung Tizen (2017+, Tizen 3.0+)

1. Download the `.wgt` package from [Moonfin-Client/Smart-TV Releases](https://github.com/Moonfin-Client/Smart-TV/releases):
   - `Moonfin_Tizen_Regular_v*.wgt` (square launcher icon)
   - `Moonfin_Tizen_Oblong_v*.wgt` (oblong launcher icon)
2. On the TV, open **Apps**, press **`12345`** on the remote, toggle **Developer Mode** to **ON**, enter your PC's LAN IP address, and reboot the TV.
3. Sign and push the `.wgt` to the TV from your PC using [Apps2Samsung](https://github.com/Apps2Samsung/Apps2Samsung) (or Tizen Studio `tizen install`).

### Other Platforms

- **Browser / Desktop**: `https://jellyfin.<domain>/Moonfin/Web/` (or `https://jellyfin.<domain>/` for stock Jellyfin).
- **Android TV / Google TV**: Google Play Store or APK releases under [Moonfin-Client](https://github.com/Moonfin-Client).
- **Fire TV (Vega OS)**: [Amazon Appstore](https://www.amazon.com/Moonfin/dp/B0H76BG3DW) or `Moonfin_Vega_v*.vpkg` via `vega device install-app`.
- **Xbox**: [Microsoft Store](https://apps.microsoft.com/detail/9plb327dd51d) or `Moonfin_Xbox_v*.zip` via Xbox Device Portal in Developer Mode.

### First Launch & TV Sign-In

1. **Server URL**:
   - **Recommended**: Enter `https://jellyfin.<EXTERNAL_DOMAIN>` (uses SWAG's public Let's Encrypt certificate, trusted by TVs without installing the internal `minica` root CA).
   - **LAN Direct Alternative**: Enter `http://<HOST_LAN_IP>:8096` when inside the home LAN (`firewall-gw` forwards port `8096` directly to `media-server`).
2. **Quick Connect Sign-In**:
   - Select **Quick Connect** on the TV to display a 6-digit code.
   - From a phone or PC, log in to `https://jellyfin.<EXTERNAL_DOMAIN>` (or `/Moonfin/Web/`) through Authelia SSO.
   - Open **User -> Quick Connect** and authorize the code shown on the TV.

## Media Compatibility & Playback Guidelines

### Recommended Universal Formats (Direct Play)

These formats Direct Play across LG webOS, Samsung Tizen, desktop browsers, and mobile clients without transcoding:

| Layer | Recommended Format | Notes |
|---|---|---|
| **Container** | `.mkv` (HDR10 / SDR), `.mp4` (if native DV is required on LG webOS) | `.mkv` is universally supported for HDR10 and SDR. |
| **Video / HDR** | `H.265 / HEVC` 10-bit (`HDR10` or `HDR10+`), `H.264` (SDR) | `HDR10+` falls back cleanly to `HDR10` on displays without `HDR10+`. |
| **Audio** | `EAC3` (`DD+` / `DD+ Atmos`), `AC3` (`DD`), `AAC` | Supported natively by both LG webOS and Samsung Tizen apps. |
| **Subtitles** | `SRT` (text) | Avoids video burn-in transcoding. |

### Formats to Avoid on Built-In Smart TV Apps

- **Dolby Vision without HDR10 fallback (Profile 5)**: Fails or renders incorrect colors on non-DV displays (including Samsung TVs) unless tone-mapped server-side.
- **Dolby Vision inside `.mkv` on LG webOS**: LG webOS does not Direct Play DV in `.mkv`, forcing HLS remuxing/transcoding.
- **Dolby TrueHD / TrueHD Atmos**: Unsupported by built-in LG webOS and Samsung Tizen apps, forcing audio transcoding or HLS remuxing.
- **DTS / DTS-HD / DTS:X**: Unsupported by Samsung Tizen TVs.
- **Image subtitles (`PGS` / `VOBSUB`)**: Frequently trigger 4K video burn-in transcoding on Smart TV clients.

The `Multi VO*` and `Multi VF*` quality profiles in `radarr`, `radarr4k`, `sonarr`, and `sonarr4k` enforce these preferences (favoring `HDR10+`/`HDR10` and `DD+`/`DD+ Atmos`/`AC3`/`AAC`, scoring hybrid `DV+HDR10` and `TrueHD`/`DTS` neutral at `0` so they remain available as fallbacks without blocking releases, penalizing `DV HLG`/`DV SDR`, and rejecting DV-only Profile 5 releases).

### Client & Server Best Practices

- **Smart TV clients (LG webOS)**: Enable **Prefer fMP4-HLS Media Container** in playback settings so HLS remuxes remain compatible with HEVC/DV streams. This setting is unused during Direct Play.
- **Reverse proxy & transcoding**: Keep `proxy_buffering off;` on Jellyfin Nginx routes, enable transcode throttling and segment deletion, and use OpenCL HDR/DV tone-mapping (`EnableTonemapping=true`, `EnableVppTonemapping=false`, `TonemappingAlgorithm=bt2390`). On Intel iGPU VMs running Alpine Linux, install `linux-firmware-i915` with `options i915 enable_guc=3` to initialize GuC/HuC firmware for QSV.
- **Dedicated streaming hardware**: If native Dolby Vision `.mkv` and lossless `TrueHD`/`DTS-HD` Direct Play are required, use an external HDMI streaming device (e.g., Apple TV 4K, Nvidia Shield, or Android TV/CoreELEC box) instead of built-in Smart TV apps.
