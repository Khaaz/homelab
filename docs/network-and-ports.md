# Homelab Network, IP, Port & Firewall Reference

Complete source-of-truth map of Proxmox bridges/VLANs, VM IPs, Docker container subnets/ports, SWAG reverse-proxy endpoints, and `nftables` firewall rules across the entire homelab.

> **Sources**: `apps/*/infra/{proxmox.yml,nftable.conf}`, `apps/*/config/{networking.env.default,local.env.default}`, `apps/*/src/docker-compose/*.yml`, and `apps/reverse-proxy/apps/swag/_setup/templates/nginx/proxy-confs/*.conf`.

---

## 1. Network Architecture & Segmentation

```mermaid
flowchart LR
  INET["Internet / LAN (192.168.1.0/24)"] --> FWGW["firewall-gw (vm_id 100)<br/>vmbr1 10.10.1.2"]

  FWGW -->|"vmbr1 (GW)"| DNS["dns (103)<br/>10.10.1.200"]
  FWGW -->|"vmbr4 (VPN)"| VPN["vpn / Tailscale (115)<br/>10.10.4.10"]
  FWGW -->|"vmbr2 (MGMT)"| FWMGMT["firewall-mgmt (101)<br/>10.10.2.2"]
  FWGW -->|"vmbr3 VLAN 30 (DMZ)"| RP["reverse-proxy (113)<br/>10.10.30.10 / .31.10 / .32.10"]
  FWGW -->|"vmbr3 VLAN 33 (JAIL)"| JAIL["harness (130)<br/>10.10.33.10"]

  FWMGMT --> JMP["jump (110) 10.10.2.10<br/>management (111) 10.10.2.11<br/>ops (112) 10.10.2.12"]
  FWMGMT -. "SSH 22 & Dozzle 7007 (NAT .9)" .-> FWGW

  RP -->|"VLAN 31 (EXTERN)"| EXTERN["media-server (121) 10.10.31.11<br/>sandbox (122) 10.10.31.14<br/>personal (125) 10.10.31.13<br/>sharing (126) 10.10.31.15"]
  RP -->|"VLAN 32 (INTERN)"| INTERN["media-management (120) 10.10.32.11<br/>cloud (123) 10.10.32.12<br/>home-automation (124) 10.10.32.13<br/>nas (114) 10.10.32.30"]

  EXTERN <-->|"firewall-srv (102)<br/>10.10.31.2 / 10.10.32.2"| INTERN
```

### Proxmox Bridges & VLANs

| Bridge / VLAN | Zone Name | Subnet | Gateway | Purpose |
|---|---|---|---|---|
| `vmbr0` *(LAN)* | `lan` | `192.168.1.0/24` | `192.168.1.254` | Physical LAN, Proxmox host (`192.168.1.200`), LAN NAS/Jellyfin/SSH access |
| `vmbr1` | `gw` | `10.10.1.0/24` | `10.10.1.1` *(Host)* / `10.10.1.2` *(`firewall-gw`)* | Perimeter firewall & internal DNS (`dns`) |
| `vmbr2` | `mgmt` | `10.10.2.0/24` | `10.10.2.1` *(`firewall-gw`)* | Bastion (`jump`), observability (`management`), automation/registry (`ops`) |
| `vmbr3` VLAN `30` | `dmz` | `10.10.30.0/24` | `10.10.30.1` *(`firewall-gw`)* | HTTPS ingress (`reverse-proxy`: SWAG + Authelia + `minica`) |
| `vmbr3` VLAN `31` | `extern` | `10.10.31.0/24` | `10.10.31.1` *(`firewall-gw`)* | User/Internet-facing app VMs (`media-server`, `sandbox`, `personal`, `sharing`) |
| `vmbr3` VLAN `32` | `intern` | `10.10.32.0/24` | `10.10.32.1` *(`firewall-gw`)* | Internal/privileged app & storage VMs (`media-management`, `cloud`, `home-automation`, `nas`) |
| `vmbr3` VLAN `33` | `jail` | `10.10.33.0/24` | `10.10.33.1` *(`firewall-gw`)* | Isolated agent VM (`harness`) |
| `vmbr4` | `vpn` | `10.10.4.0/24` | `10.10.4.1` *(`firewall-gw`)* | Remote VPN overlay gateway (`vpn` / Tailscale) |

> **Firewall Management Source IPs**: `firewall-mgmt` (`10.10.2.2`) holds a `.9` interface on `vmbr1` (`10.10.1.9`), `dmz` (`10.10.30.9`), `extern` (`10.10.31.9`), `intern` (`10.10.32.9`), and `vpn` (`10.10.4.9`), masquerading `jump` (`10.10.2.10`) SSH `22` and `management` (`10.10.2.11`) Dozzle `7007` through `.9`.

---

## 2. Complete VM Inventory

*(Proxmox host itself runs at LAN `192.168.1.200:8006`; Packer Alpine templates use VMIDs `9000` [`virt`] and `9001` [`standard`].)*

| VM Name | `vm_id` | Tier | Status | Bridge / VLAN | VM IP(s) | Docker Subnet(s) | Static Routes / Special Config |
|---|---|---|---|---|---|---|---|
| `firewall-gw` | `100` | `0` | Active | `vmbr1`, `vmbr2`, `vmbr3` (`30–33`), `vmbr4` | `10.10.1.2`, `10.10.2.1`, `10.10.30.1`, `10.10.31.1`, `10.10.32.1`, `10.10.33.1`, `10.10.4.1` | *No Docker* | Kernel router + NAT/SNAT perimeter; routes `100.64.0.0/10` via `10.10.4.10` |
| `firewall-mgmt` | `101` | `1` | Active | `vmbr2`, `vmbr1`, `vmbr3` (`30–32`), `vmbr4` | `10.10.2.2`, `10.10.1.9`, `10.10.30.9`, `10.10.31.9`, `10.10.32.9`, `10.10.4.9` | *No Docker* | Kernel router for `jump` & `management` |
| `firewall-srv` | `102` | `1` | Active | `vmbr3` (`31`, `32`) | `10.10.31.2`, `10.10.32.2` | *No Docker* | Kernel router between `extern` (31) & `intern` (32) |
| `dns` | `103` | `1` | Active | `vmbr1` | `10.10.1.200` | `172.18.1.0/24` | Split-horizon DNS (Unbound + AdGuard) |
| `jump` | `110` | `2` | Active | `vmbr2` | `10.10.2.10` | *No Docker* | Routes all subnets via `10.10.2.2`; SSH bastion |
| `management` | `111` | `2` | Active | `vmbr2` | `10.10.2.11` | `172.18.4.0/24` | Routes `1, 30, 31, 32, 4` via `10.10.2.2` |
| `ops` | `112` | `2` | Planned *(Phase 4C)* | `vmbr2` | `10.10.2.12` | `172.18.5.0/24` | Routes all subnets via `10.10.2.2`; Zot + webhook |
| `reverse-proxy` | `113` | `2` | Active | `vmbr3` (`30`, `31`, `32`) | `10.10.30.10` *(GW `.1`)*, `10.10.31.10`, `10.10.32.10` | `172.18.2.0/24` | Route `10.10.2.0/24` via `10.10.30.9` |
| `nas` | `114` | `2` | Active | `vmbr3` (`32`) | `10.10.32.30` | *No Docker* | `pci_sata_mapping` (8 TB HDD); routes `31` via `10.10.32.2` |
| `vpn` | `115` | `2` | Active *(Phase 4A)* | `vmbr4` | `10.10.4.10` | `172.18.3.0/24` | `router: true`, `/dev/net/tun`, `network_mode: host` Tailscale subnet router (`192.168.1.200/32`) |
| `media-management` | `120` | `3` | Active | `vmbr3` (`32`) | `10.10.32.11` | `172.19.10.0/24`, `172.19.11.0/24` | NAS `/media -> /mnt/data`; routes `31` via `10.10.32.2` |
| `media-server` | `121` | `3` | Active | `vmbr3` (`31`) | `10.10.31.11` | `172.20.1.0/24` | `kernel: standard`, `pci_igpu_mapping`; NAS `/media` + `/backups/extern`; routes `32` via `10.10.31.2` |
| `sandbox` | `122` | `3` | Active | `vmbr3` (`31`) | `10.10.31.14` | `172.30.4.0/24` | Isolated from `intern` (`routes: []`) |
| `cloud` | `123` | `3` | Planned *(Phase 4E)* | `vmbr3` (`32`) | `10.10.32.12` | `172.30.1.0/24` | Routes `31` via `10.10.32.2` *(NAS `/cloud` + `/backups/intern`)* |
| `home-automation` | `124` | `3` | Planned *(Phase 4D)* | `vmbr3` (`32`) | `10.10.32.13` | `172.21.1.0/24` | Routes `31` via `10.10.32.2` |
| `personal` | `125` | `3` | Planned *(Phase 5B)* | `vmbr3` (`31`) | `10.10.31.13` | `172.30.3.0/24` | Routes `32` via `10.10.31.2` |
| `sharing` | `126` | `3` | Planned *(Phase 5C)* | `vmbr3` (`31`) | `10.10.31.15` | `172.30.8.0/24` | Routes `32` via `10.10.31.2` |
| `harness` | `130` | `3` | Planned *(Phase 4B)* | `vmbr3` (`33`) | `10.10.33.10` | `172.30.9.0/24` | `4c / 8GB / 40GB`, `nas: null`, isolated agent VM |
| `_template` | `199` | `3` | Blueprint | `vmbr3` (`32`) | `10.10.32.10` *(placeholder)* | `172.30.10.0/24` | Blueprint template (never deployed) |

---

## 3. Port & Service Map (Per Stack)

> **Domain variables**: `INTERNAL` = `${INTERNAL_DOMAIN}` (default `l.ab`), `EXTERNAL` = `${EXTERNAL_DOMAIN}`.
> **Local dev agent ports**: Every Docker VM (except `management`) exposes `dozzle-agent` on host port `7007` in Proxmox, or a stack-unique `DOZZLE_AGENT_PORT` in `--local` dev mode (`config/local.env.default`).

### `dns` (`10.10.1.200` | Docker `172.18.1.0/24` | Local agent `7003`)

| Service / Container | Docker IP | Host -> Container Port | Env Variable | SWAG Hostname(s) | Auth Gate |
|---|---|---|---|---|---|
| `dns-dozzle-agent` | `172.18.1.9` | `7007:7007/tcp` | `DOZZLE_AGENT_PORT` | — | Internal only (`mgmt`) |
| `unbound` *(pre-start `.21`)* | `172.18.1.11` | `53:5335/tcp,udp` | `PORT_DNS_UNBOUND=53` | — | Internal DNS |
| `adguard` *(pre-start `.22`)* | `172.18.1.12` | `5300:53/tcp,udp` | `PORT_DNS_ADGUARD=5300` | — | LAN DNS (DNAT `53 -> 5300`) |
| `adguard` Web UI / DoH | `172.18.1.12` | `5301:80/tcp` | `PORT_UI_ADGUARD=5301` | `adguard.<INTERNAL>` | ForwardAuth (`/`, open `/control` & `/dns-query`) |

### `reverse-proxy` (`10.10.30.10` / `.31.10` / `.32.10` | Docker `172.18.2.0/24` | Local agent `7010`)

| Service / Container | Docker IP | Host -> Container Port | Env Variable | SWAG Hostname(s) | Auth Gate |
|---|---|---|---|---|---|
| `rp-dozzle-agent` | `172.18.2.9` | `7007:7007/tcp` | `DOZZLE_AGENT_PORT` | — | Internal only (`mgmt`) |
| `swag` *(+ `minica` `.31`)* | `172.18.2.11` | `80:80`, `443:443`, `5000:5000` | *(static)* | `<INTERNAL>` (`/ca` + Homer), `<EXTERNAL>`, `proxmox.<INTERNAL>` (`-> 192.168.1.200:8006`) | Public TLS (`443`) + Internal TLS (`5000`) |
| `authelia` *(pre-start `.32`, `.33`)* | `172.18.2.12` | `9091:9091/tcp` | `PORT_UI_AUTHELIA=9091` | `{authelia,auth}.<INTERNAL>`, `{authelia,auth}.<EXTERNAL>` | Authelia Portal |
| `homer` | `172.18.2.21` | `8080:8080/tcp` | *(internal upstream `8080`)* | `<INTERNAL>` | Authelia ForwardAuth (`internal.conf`) |
| `ddns-updater` *(pre-start `.34`)* | `172.18.2.22` | `8001:8000/tcp` | `PORT_UI_DDNS_UPDATER=8001` | `{ddns-updater,ddns}.<INTERNAL>` | Authelia ForwardAuth |

### `management` (`10.10.2.11` | Docker `172.18.4.0/24` | Local agent `7006`)

| Service / Container | Docker IP | Host -> Container Port | Env Variable | SWAG Hostname(s) | Auth Gate |
|---|---|---|---|---|---|
| `homarr` | `172.18.4.11` | `7575:7575/tcp` | `PORT_UI_HOMARR=7575` | `{homarr,dashboard}.<INTERNAL>` | Native Authelia OIDC (+ ForwardAuth) |
| `dozzle` | `172.18.4.12` | `8080:8080/tcp` | `PORT_UI_DOZZLE=8080` | `{dozzle,docker,logs,containers}.<INTERNAL>` | Authelia ForwardAuth (`forward-proxy` headers) |

### `media-management` (`10.10.32.11` | Docker `172.19.10.0/24` & VPN `172.19.11.0/24` | Local agent `7007`)

| Service / Container | Docker IP | Host -> Container Port | Env Variable | SWAG Hostname(s) | Auth Gate |
|---|---|---|---|---|---|
| `mm-dozzle-agent` | `172.19.10.9` | `7007:7007/tcp` | `DOZZLE_AGENT_PORT` | — | Internal only (`mgmt`) |
| `gluetun` *(VPN)* | `172.19.10.10` | `8320:8320`, `8888:8888/tcp`, `8388:8388/tcp,udp` | `PORT_SERVICE_GLUETUN=8320` | — | Internal VPN gateway (`FIREWALL_OUTBOUND_SUBNETS` includes Docker `.0/24`) |
| `qbittorrent` *(via `gluetun`, pre-start `.42`)* | `service:gluetun` | `8200:8200/tcp` | `PORT_UI_QBITTORRENT=8200` | `{qbittorrent,qbit,torrents}.<INTERNAL>` | Authelia ForwardAuth (UI bypass on local subnet) |
| `prowlarr` | `172.19.10.15` | `9696:9696/tcp` | `PORT_UI_PROWLARR=9696` | `{prowlarr,indexers}.<INTERNAL>` | Authelia ForwardAuth (`External` auth disabled) |
| `flaresolverr` | `172.19.10.16` | `8191/tcp` *(internal)* | — | — | Internal only |
| `cross-seed` *(pre-start `.47`)* | `172.19.10.17` | `2468/tcp` *(internal)* | — | — | Internal only (`API_KEY_CROSS_SEED` webhook from qBittorrent) |
| `bazarr` | `172.19.10.21` | `6767:6767/tcp` | `PORT_UI_BAZARR=6767` | `{bazarr,subtitles}.<INTERNAL>` | Authelia ForwardAuth |
| `bazarr4k` | `172.19.10.26` | `6768:6767/tcp` | `PORT_UI_BAZARR4K=6768` | `{bazarr4k,subtitles4k}.<INTERNAL>` | Authelia ForwardAuth |
| `radarr` | `172.19.10.22` | `7878:7878/tcp` | `PORT_UI_RADARR=7878` | `{radarr,movies}.<INTERNAL>` | Authelia ForwardAuth (`External` auth disabled) |
| `radarr4k` | `172.19.10.23` | `7879:7878/tcp` | `PORT_UI_RADARR4K=7879` | `{radarr4k,movies4k}.<INTERNAL>` | Authelia ForwardAuth (`External` auth disabled) |
| `sonarr` | `172.19.10.24` | `8989:8989/tcp` | `PORT_UI_SONARR=8989` | `{sonarr,series}.<INTERNAL>` | Authelia ForwardAuth (`External` auth disabled) |
| `sonarr4k` | `172.19.10.25` | `8988:8989/tcp` | `PORT_UI_SONARR4K=8988` | `{sonarr4k,series4k}.<INTERNAL>` | Authelia ForwardAuth (`External` auth disabled) |
| `maintainerr` | `172.19.10.32` | `6246:6246/tcp` | `PORT_UI_MAINTAINERR=6246` | `maintainerr.<INTERNAL>` | Authelia ForwardAuth |

### `media-server` (`10.10.31.11` | Docker `172.20.1.0/24` | Local agent `7008`)

| Service / Container | Docker IP | Host -> Container Port | Env Variable | SWAG Hostname(s) | Auth Gate |
|---|---|---|---|---|---|
| `ms-dozzle-agent` | `172.20.1.9` | `7007:7007/tcp` | `DOZZLE_AGENT_PORT` | — | Internal only (`mgmt`) |
| `jellyfin` *(pre-start `.41`)* | `172.20.1.11` | `8096:8096/tcp`, `7359:7359/udp` | `PORT_UI_JELLYFIN=8096` | `{jellyfin,jelly,media}.<INTERNAL>`, `{jellyfin,jelly,media}.<EXTERNAL>` | Native Authelia OIDC (`Buco7854/jellyfin-plugin-sso`) |
| `seerr` *(pre-start `.42`)* | `172.20.1.21` | `5056:5055/tcp` | `PORT_UI_SEERR=5056` | `{seerr,request}.<INTERNAL>`, `{seerr,request}.<EXTERNAL>` | Authelia ForwardAuth + Jellyfin auth *(OIDC clients pre-seeded)* |
| `yamtrack` *(pre-start `.43`, redis `.32`)* | `172.20.1.22` | `8090:8000/tcp` | `PORT_UI_YAMTRACK=8090` | `{yamtrack,tracker}.<INTERNAL>`, `{yamtrack,tracker}.<EXTERNAL>` | Native Authelia OIDC (`SOCIALACCOUNT_ONLY=True`) |
| `media-server-backup` *(cron sidecar)* | `172.20.1.49` | — | — | — | Tier C scheduled SQLite backups (`yamtrack`, `jellyfin`, `seerr`) |
| `plex` *(frozen `.disabled`)* | `172.20.1.10` | `32400/tcp`, `32410–32414/udp` | `PORT_UI_PLEX=32400` | `*.plex.*.disabled` | Frozen reference only |

### `sandbox` (`10.10.31.14` | Docker `172.30.4.0/24` | Local agent `7011`)

| Service / Container | Docker IP | Host -> Container Port | Env Variable | SWAG Hostname(s) | Auth Gate |
|---|---|---|---|---|---|
| `sbx-dozzle-agent` | `172.30.4.9` | `7007:7007/tcp` | `DOZZLE_AGENT_PORT` | — | Internal only (`mgmt`) |
| `traefik` | `172.30.4.10` | `80:80/tcp` | `PORT_UI_SANDBOX_TRAEFIK=80` | `{sandbox,*.sandbox}.<INTERNAL>`, `{sandbox,*.sandbox}.<EXTERNAL>` | Authelia ForwardAuth (`*.sandbox` wildcard) |
| `sandbox1` / `sandbox2` | `172.30.4.21` / `.22` | `80` *(Traefik routed)* | — | `sb1.sandbox.*`, `sb2.sandbox.<INTERNAL>` | Via Traefik |

### Infrastructure & Non-Docker VMs (`jump`, `nas`, `vpn`)

| VM / Service | VM IP | Ports | Notes |
|---|---|---|---|
| `jump` (`10.10.2.10`) | `10.10.2.10` | `22/tcp` *(DNAT from LAN `2222`)* | Human SSH bastion only (`redeploy_app.sh`) |
| `nas` (`10.10.32.30`) | `10.10.32.30` | `22/tcp` *(jump)*, `2049/tcp` *(NFSv4)*, `445/tcp` *(Samba)* | Zone-isolated exports (`/apps/{extern,intern}`, `/backups/{extern,intern}`, `/media`, `/cloud`, `/share`) |
| `vpn` (`10.10.4.10`) | `10.10.4.10` | `7007/tcp` (`vpn-dozzle-agent`), `41641/udp` (Tailscale WireGuard) | Local agent `7013`; Tailscale subnet router (`192.168.1.200/32`) |

### Planned Stacks (Scaffolded — `enabled=false`)

| VM | Docker Subnet | Planned Services & Defined Ports | Local Agent Port | SWAG Routes Already Reserved |
|---|---|---|---|---|
| `ops` (`10.10.2.12`) | `172.18.5.0/24` | `zot` (`PORT_UI_ZOT=5000`), `redeploy-gateway` (`PORT_UI_REDEPLOY_GATEWAY=8080`) | `7016` | Phase 4C (`registry.*`, `hooks.*`) |
| `cloud` (`10.10.32.12`) | `172.30.1.0/24` | `nextcloud` (`8081:80`, `.10`), `nextcloud_post_processing` (`.20`), `mariadb` (`.31`), `redis` (`.32`), `immich-server` (`2283:2283`, `.40`), `immich-redis` (`.41`), `immich-postgres` (`.42`) | `7002` | `{nextcloud,cloud}.<INTERNAL>`, `{immich,photos}.<INTERNAL>` |
| `home-automation` (`10.10.32.13`) | `172.21.1.0/24` | `home-assistant` (`PORT_UI_HOME_ASSISTANT=8123`, `.10`) | `7004` | Phase 4D |
| `personal` (`10.10.31.13`) | `172.30.3.0/24` | Notes/Todo, Bookmarks, Recipes/Shopping, Whiteboard *(Phase 5B)* | `7014` | Phase 5B |
| `sharing` (`10.10.31.15`) | `172.30.8.0/24` | File transfer, URL shortener *(Phase 5C)* | `7015` | Phase 5C |
| `harness` (`10.10.33.10`) | `172.30.9.0/24` | Agent Gateway (`hrs-dozzle-agent` `.9` + Phase 4B Tailscale `agent-ro`) | `7017` | None (`JAIL` isolated) |

---

## 4. Firewall Rules & Traffic Matrix

All routers and VMs enforce `policy drop` on `input` and `forward` chains (`loopback`, `ct state established,related`, and ICMP v4/v6 permitted).

> **Packet-Path Behavior**:
>
> 1. On `firewall-gw`, `eth0` is attached to `vmbr1` (`10.10.1.0/24`), so the egress forward rule `oifname "eth0" accept` also forwards traffic toward `dns` (`10.10.1.200`), including SWAG -> AdGuard UI (`5301/tcp`).
> 2. On Docker VMs, Docker publishes container ports via `PREROUTING` DNAT directly through `chain forward` (`ip daddr 172.17.0.0/12 accept`), bypassing host `chain input`. Cross-zone filtering for Docker ports is enforced on the router VMs (`firewall-gw`, `firewall-mgmt`, `firewall-srv`), while every Docker VM `chain forward` explicitly restricts `7007/tcp` (`dozzle-agent`) to `<subnet>.9` (`management`) before accepting container bridge traffic, and VM `chain input` filters host services (`22`, `2049`, `445`).

### 4.1 Perimeter Router (`firewall-gw` — `vm_id 100`)

| Direction / Type | Source | Destination | Port(s) | Action |
|---|---|---|---|---|
| **DNAT** *(Internet/External)* | `eth0`, `!= 10.10.0.0/16` | `reverse-proxy` (`10.10.30.10`) | `443/tcp` | `dnat to 10.10.30.10:443` |
| **DNAT** *(VPN LAN-Entry Flow)* | `eth3`, `100.64.0.0/10` -> `192.168.1.200` | `dns` (`10.10.1.200`), `reverse-proxy` (`10.10.30.10`), `jump` (`10.10.2.10`) | `53->5300/tcp,udp`, `443->443/tcp`, `2222->22/tcp` | No SNAT (real `100.x.y.z` preserved); `100.64.0.0/10` dropped on `!= eth3`; non-DNAT `192.168.1.0/24` dropped |
| **DNAT** *(Internal HTTPS)* | `10.10.0.0/16` | `reverse-proxy` (`10.10.30.10`) | `443/tcp` | `dnat to 10.10.30.10:5000` *(+ SNAT masquerade)* |
| **DNAT** *(LAN Bastion)* | `192.168.1.0/24` | `jump` (`10.10.2.10`) | `2222 -> 22/tcp` | `dnat to 10.10.2.10:22` |
| **DNAT** *(LAN DNS)* | `192.168.1.0/24` | `dns` (`10.10.1.200`) | `53 -> 5300/tcp,udp` | `dnat to 10.10.1.200:5300` *(AdGuard)* |
| **DNAT** *(LAN Direct Apps)* | `192.168.1.0/24` | `media-server` (`10.10.31.11`) | `8096/tcp`, `7359/udp`, `32400/tcp`, `32410–32414/udp` | Forwarded directly for local discovery/playback |
| **DNAT** *(LAN Direct NAS)* | `192.168.1.0/24` | `nas` (`10.10.32.30`) | `2049/tcp` *(NFS)*, `445/tcp` *(Samba)* | Direct LAN file share |
| **Forward** *(DNS)* | Any | `dns` (`10.10.1.200`) | `53/tcp,udp`, `5300/tcp,udp` | `accept` |
| **Forward** *(Egress)* | All internal subnets (`1, 2, 30, 31, 32, 33, 4`) | `eth0` *(Internet / `vmbr1`)* | Any | `accept` + `masquerade` *(excluding `.1.200`, `.30.10`)* |

### 4.2 Management Router (`firewall-mgmt` — `vm_id 101`)

| Source | Destination | Port(s) | NAT / Notes |
|---|---|---|---|
| `jump` (`10.10.2.10`) | Subnets `1, 30, 31, 32, 33, 4` | `22/tcp` | `masquerade` as `.9` in target subnet |
| `management` (`10.10.2.11`) | Subnets `1, 30, 31, 32, 33, 4` | `7007/tcp` *(Dozzle agent)* | `masquerade` as `.9` in target subnet |
| `reverse-proxy` (`10.10.30.10`) | `management` (`10.10.2.11`) | `8080/tcp` *(Dozzle)*, `7575/tcp` *(Homarr)* | — |
| `10.10.2.0/24` | `reverse-proxy` (`10.10.30.10`) | `443 -> 5000/tcp` | DNAT to internal SWAG port `5000` |
| Any | `dns` (`10.10.1.200`) | `53/tcp,udp` | DNS lookups |

### 4.3 Service East-West Router (`firewall-srv` — `vm_id 102`)

| Source | Destination | Port(s) | Purpose |
|---|---|---|---|
| `media-server` (`10.10.31.11`) | `media-management` (`10.10.32.11`) | `7878, 7879, 8988, 8989/tcp` | Seerr -> Radarr, Radarr 4K, Sonarr 4K, Sonarr |
| `media-management` (`10.10.32.11`) | `media-server` (`10.10.31.11`) | `8096, 5056/tcp` | Maintainerr -> Jellyfin & Seerr |
| `extern` / approved `intern` VMs *(excluding `sandbox`)* | `nas` (`10.10.32.30`) | `2049/tcp` | NFSv4 mounts (`10.10.31.{11,13,15}`, `10.10.32.{11,12,13}`) |
| `extern` <-> `intern` | Each other | ICMP | Diagnostics/ping |

### 4.4 Per-VM Host `nftables` Rules (`apps/*/infra/nftable.conf`)

*(Every Docker VM also permits Docker bridge traffic `172.17.0.0/12` in `chain forward`.)*

| VM Group | Allowed SSH (`22/tcp`) | Allowed Dozzle (`7007/tcp`) | Application Ingress Rules |
|---|---|---|---|
| `firewall-gw`, `firewall-mgmt`, `firewall-srv` | `<subnet>.9` *(`firewall-mgmt`)* | — *(no Docker)* | Router forwarding only |
| `jump` (`10.10.2.10`) | `192.168.1.0/24`, `100.64.0.0/10` *(Tailscale via `firewall-gw`, explicit drop others)* | — *(no Docker)* | Bastion only |
| `dns` (`10.10.1.200`) | `10.10.1.9` *(explicit drop)* | `10.10.1.9` *(explicit drop)* | `53/tcp,udp`, `5300/tcp,udp` host rules; `5301/tcp` Docker forward *(restricted by DMZ/RP)* |
| `reverse-proxy` (`10.10.30.10`) | `10.10.30.9` *(explicit drop)* | `10.10.30.9` *(explicit drop)* | `443/tcp` from `!= 10.10.0.0/16`; `5000/tcp` from `10.10.0.0/16` |
| `management` (`10.10.2.11`), `ops` (`10.10.2.12`) | `10.10.2.10` *(explicit drop)* | `ops`: `10.10.2.11` *(explicit drop)* | All ports from `10.10.30.10` *(RP; filtered in `firewall-mgmt`)* |
| `nas` (`10.10.32.30`) | `10.10.32.9` *(explicit drop)* | — *(no Docker)* | `2049/tcp` from `31, 32, LAN`; `445/tcp` from `LAN` |
| `vpn` (`10.10.4.10`) | `10.10.4.9` *(explicit drop)* | `10.10.4.9` *(explicit drop)* | `41641/udp` WireGuard; `tailscale0` forward limited to `192.168.1.200:{53,443,2222}` (no SNAT) + optional exit-node `eth0` (+ SNAT) |
| `media-server` (`10.10.31.11`) | `10.10.31.9` *(explicit drop)* | `10.10.31.9` *(explicit drop)* | All from RP (`10.10.31.10`) & `intern`; LAN `8096/tcp`, `7359/udp`, `32400/tcp`, `32410–32414/udp` |
| `sandbox` (`10.10.31.14`) | `10.10.31.9` *(explicit drop)* | `10.10.31.9` *(explicit drop)* | All from RP (`10.10.31.10`) |
| `personal` (`10.10.31.13`), `sharing` (`10.10.31.15`) | `10.10.31.9` *(explicit drop)* | `10.10.31.9` *(explicit drop)* | All from RP (`10.10.31.10`) & `intern` (`10.10.32.0/24`, filtered at `firewall-srv`) |
| `media-management` (`10.10.32.11`), `cloud` (`10.10.32.12`), `home-automation` (`10.10.32.13`) | `10.10.32.9` *(explicit drop)* | `10.10.32.9` *(explicit drop)* | All from RP (`10.10.32.10`) & `extern` (`10.10.31.0/24`, filtered at `firewall-srv`) |
| `harness` (`10.10.33.10`) | `10.10.2.10` *(Phase 4B Tailscale)* | `10.10.33.9` *(Phase 4B VLAN 33)* | Zero lateral ingress (`JAIL` isolated) |
