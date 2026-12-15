# Phase 4A: Tailscale VPN Setup (`apps/vpn`)

**Goal**: Turn `apps/vpn` into a fully automated, tag-owned **Tailscale Subnet Router** (and optional Exit Node) using an OAuth client secret so bare-metal reinstalls rejoin the tailnet automatically with Split DNS to internal services.

---

## 1. Host & Network Prerequisites

1. **Fix `apps/vpn/infra/init.sh`**:
   - Add missing `#!/bin/sh` shebang on line 1.
   - Keep `modprobe tun` + `/etc/modules` persistence and ensure `net.ipv4.ip_forward = 1` (and `net.ipv6.conf.all.forwarding = 1` if IPv6 routing is used) is persisted in `/etc/sysctl.d/99-tailscale.conf`.
2. **Firewall & Normal Local-LAN Entry Flow (`apps/vpn/infra/nftable.conf`, `firewall-gw`, `firewall-srv`, `firewall-mgmt`)**:
   - `vpn` sits on `vmbr4` (`10.10.4.0/24`).
   - **Locked Rule — Preserve Local-LAN Flow (No Bypassing VLAN Firewalls)**: Remote Tailscale clients MUST follow the **exact same routing, authorization, and firewall flow** as if on the home LAN:
     - Allow outbound WireGuard/DERP traffic from `vpn` VM (`41641/udp`, `443/tcp`).
     - Forward Tailscale client traffic **only** to the normal LAN-facing entry points:
       1. **`jump` (`SSH:22`)** for admin SSH (and then from `jump` into VMs/Proxmox using your normal admin keys/rules).
       2. **`dns` (`AdGuard DNS:53`)** for `*.l.ab` resolution -> **`reverse-proxy` (SWAG `443`)** + Authelia SSO/ForwardAuth.
     - Do **NOT** allow Tailscale clients to bypass VLAN firewalls directly into internal VM ports or Proxmox host ports.

---

## 2. Container & Automated OAuth Configuration (`apps/vpn/src/docker-compose/tailscale.yml`)

1. **Image & Mode**:
   - Image: `tailscale/tailscale:v1.106.5` (pinned latest).
   - Switch to `network_mode: host` (recommended by Tailscale for kernel-space subnet routing without double-NAT issues).
   - Capabilities & Devices: `cap_add: [NET_ADMIN, NET_RAW]`, `devices: [/dev/net/tun:/dev/net/tun]`.
   - Persistent volume: `${APPS_FOLDER:?err}/tailscale/state:/var/lib/tailscale` (`TS_STATE_DIR=/var/lib/tailscale`).
2. **Automated OAuth Secret (Zero Manual Re-Auth)**:
   - Add `TAILSCALE_OAUTH_CLIENT_SECRET="not_implemented()"` (or `""` when `enabled=false`) and `TAILSCALE_ROUTES` / `TAILSCALE_EXTRA_ARGS` to `config/global-config.default.toml` (`[vpn]`) and `apps/vpn/config/app-config.template.toml`.
   - Set environment variables in `tailscale.yml`:
     - `TS_AUTHKEY=${TAILSCALE_OAUTH_CLIENT_SECRET:?err}`
     - `TS_USERSPACE=false`
     - `TS_ROUTES=${TAILSCALE_ROUTES:?err}` (only the LAN-entry CIDRs / entry IPs needed for `jump`, `dns`, and `reverse-proxy`, e.g., DNS + DMZ + `jump` — preserving the local-LAN entry flow)
     - `TS_ACCEPT_DNS=true`
     - `TS_EXTRA_ARGS=--advertise-tags=tag:homelab-router` *(note: OAuth clients **require** `--advertise-tags`; optionally add `--advertise-exit-node`)*

---

## 3. One-Time Tailscale Admin Console Setup (External Prerequisite)

Document in `apps/vpn/README.md` so fresh reinstalls remain 100% zero-touch:
1. Create an **OAuth Client** in Tailscale Admin Console with **`auth_keys` (Write)** scope scoped to `tag:homelab-router`.
2. Add **`autoApprovers.routes`** in Tailscale ACL policy for `tag:homelab-router` covering your `TS_ROUTES` CIDRs (and `exitNode` if enabled) so advertised routes are approved automatically after a server wipe/reinstall!
3. Configure **Split DNS** in Tailscale Admin Console pointing `${INTERNAL_DOMAIN}` (`l.ab`) to your internal DNS IP (routed over the subnet router) so mobile/laptop Tailscale clients resolve `*.l.ab` seamlessly.

---

## 4. Safe-HDD Persistence & Full-Reset Alignment

- **Tier A — 100% Auto-Rejoinable**: With an OAuth client secret + `autoApprovers.routes` in Tailscale ACLs, a full bare-metal reinstall automatically registers and authorizes the subnet router with zero manual steps. *(Optionally back up `/var/lib/tailscale` to `/mnt/apps-data/vpn/` if you want to preserve the exact tailnet node ID/IP across wipes).*
