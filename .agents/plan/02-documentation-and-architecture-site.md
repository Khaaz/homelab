# 02: Documentation Overhaul & Interactive Architecture Site

**Goal**: Standardize documentation across the repository using a unified per-app README template, align root/sub-READMEs and `docs/*.md` with the current implementation, and build a **local interactive homelab architecture website** that dynamically generates network, VM, firewall, and Docker Compose schemas directly from repository config files.

---

## 1. Per-App README Template & Overhaul (`Q1`)

1. Wait for / apply the preferred README layout template ([questions-and-decisions.md](questions-and-decisions.md) `Q1`).
2. Standardize every `apps/*/README.md` (`dns`, `reverse-proxy`, `management`, `vpn`, `nas`, `media-management`, `media-server`, `cloud`, `home-automation`, `sandbox`, `ops`, `harness`, `personal`, `sharing`, `jump`, `firewall-gw`, `firewall-mgmt`, `firewall-srv`).
3. Ensure each README covers all current additions accurately:
   - Purpose, activation status (`Active` / `Next` / `For After`), VM tier, zone/VLAN, and IP.
   - Auth mode (`Authelia OIDC` / `ForwardAuth` / internal-only / none) and persistence tier (`Tier A/B/C` + backup schedule & NAS path).
   - Services & key additions: Euro-Office + Immich (`cloud`), `hass-oidc-auth` + LAN allowlist (`home-automation`), Jellyfin `12.4` + Moonfin + Smart TV guide (`media-server`), Dozzle + MCP (`management`), 4K Arr + `cross-seed` + `trackers.json` (`media-management`), `madnuttah/unbound` + AdGuard `v1.0.2` (`dns`), Tailscale (`vpn`), `infra/init/create_dirs.sh`, and `environment/homelab` ops commands.
   - Verify every command, flag, path, and port directly against the live code (`Code Over Docs`).
   - **Specific carried-over README notes**:
     - `apps/dns/README.md`: Router/LAN verification (ensure IPv4 DHCP + IPv6 RDNSS hand out **only** the AdGuard IP, no `8.8.8.8`/`1.1.1.1` secondary DNS leak, optional drop/redirect of rogue LAN `53/853` egress), query-log audit workflow (promoting verified domains into `_setup/templates/user_rules.txt`), and the first-party video ad boundary (YouTube/Twitch require client-side blockers).
     - `apps/vpn/README.md`: One-time Tailscale Admin Console setup (OAuth Client `auth_keys` Write scoped to `tag:homelab-router`, `autoApprovers.routes`, Global Nameserver `192.168.1.200`, offline DNS fallback, and optional Split DNS).

---

## 2. General Documentation Overhaul

| File | Required Updates |
|---|---|
| `README.md` (root) | Replace legacy Plex/Portainer/Overseerr references with Proxmox VE `9`, Debian `13.8`, Jellyfin `12.4`/Moonfin, Dozzle + MCP, `apps/cloud`, `apps/home-automation`, and link all `docs/*.md` files. |
| `preseed/README.md` | Align with Debian `13.8.0 (trixie)`, updated preseed template, and control-container workflow. |
| `iac/README.md` | Align with Proxmox VE `9` playbooks, Packer Alpine `3.25.0` templates (`9000`/`9001`), Terraform explicit `vm_id` + `init_scripts`, and `environment/homelab` CLI. |
| `src/README.md` | Align with `src/app-bootstrap/` (`backup_restore.sh`, `execute_sql.sh`, `parse_file.sh`, `parse_folder.sh`, `trust_certificate.sh`), `src/environment/`, and `src/utils/`. |
| `docs/*.md` | Audit and update `network-and-ports.md`, `authentication-and-sso.md`, `dns-and-tls.md`, `persistence-and-backups.md`, `bootstrap-and-recovery.md`, and `local-testing.md` to match current key points, including the repeatable Debian `13.8` Preseed + Proxmox VE `9` Vagrant walkthrough and Config-as-Code seeding conventions. |

- Keep all documentation professional, concise, factual, LF-encoded, and free of hype or filler.

---

## 3. Interactive Local Architecture Website (Config-Driven)

**Goal**: Build a local static interactive web application (HTML/JS/CSS + a single generator script outputting JSON from the repository files) runnable locally with one command and no backend database. All diagrams update dynamically when config files change.

### 3.1 Dynamic Config Sources Parsed
- `config/global-config.default.toml` — VM `enabled` flags, domains, port maps, zones.
- `apps/*/infra/proxmox.yml` — VM IDs, tiers (`0`–`3`), CPU/RAM/disk, kernel, bridges (`vmbr0`–`vmbr4`), VLANs (`30`–`33`), static IPs, static routes, PCI mappings, NAS NFS mounts.
- `apps/*/infra/nftable.conf` & `iac/ansible/playbooks/proxmox/templates/interfaces.j2` — ingress/egress/forward firewall rules, DNAT/SNAT, allowed and blocked paths.
- `apps/*/src/docker-compose/*.yml` & `apps/*/config/networking.env*` — extracted services/containers per VM, images/tags, Docker subnets/static container IPs, exposed ports, `depends_on`, volumes, `network_mode: service:*`.
- `apps/reverse-proxy/apps/swag/_setup/templates/nginx/proxy-confs/*` & `apps/dns/apps/unbound/_setup/templates/unbound.conf` — DNS hostnames, internal/external exposure, and Authelia ForwardAuth vs OIDC routing.

### 3.2 Interactive Schemas & Views
1. **Global VM & Network Map**:
   - All VMs grouped by tier (`0`–`3`) and network zone (`Core`, `MGMT`, `DMZ`, `EXTERN` VLAN `31`, `INTERN` VLAN `32`, `JAIL` VLAN `33`, `VPN` `vmbr4`).
   - Filters for enabled/disabled VMs, tier, zone, and search.
2. **VM Detail & Stack Inspector**:
   - Per-VM detail panel/page showing IPs, VLANs/bridges, routes, hardware specs, PCI passthrough, NAS mounts, persistence tier, DNS/SWAG entrypoints, and every extracted Docker Compose service (image, ports, volumes, env-referenced endpoints).
3. **Inter-VM Communication & Firewall Reachability Schema**:
   - Interactive graph and matrix showing VM-to-VM routes, allowed ports/protocols, and explicitly blocked paths.
   - Select any source (WAN, LAN, Tailscale, or any VM) to highlight reachable destinations, firewall hops (`firewall-gw` / `firewall-mgmt` / `firewall-srv`), and denied zones.
4. **Intra-VM Service Communication Schema** *(best-effort / stretch)*:
   - Per-VM container diagram showing Docker networks, `depends_on` boot order (`pre-start` -> service -> sidecars/backups), shared network stacks (e.g., `qbittorrent` via `gluetun`), and inferred service-to-service links (from env vars, compose service names, Docker subnet IPs, and proxy/upstream templates).
   - Optional lightweight metadata overrides where static inference is ambiguous.

### 3.3 Implementation Constraints
- Keep generator script pure/deterministic (e.g., Python 3 stdlib `tomllib` + YAML/regex or small dependency set) reading repository files read-only and never reading gitignored secret files (`.env`, `global-config.toml`, `users-config.toml`, private keys).
- Re-runnable locally whenever `proxmox.yml`, `nftable.conf`, or Docker Compose files change.
