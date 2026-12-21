# Phase 4A: Tailscale VPN Setup (`apps/vpn`)

**Goal**: Turn `apps/vpn` into a fully automated, tag-owned **Tailscale Subnet Router** (and optional Exit Node) using an OAuth client secret so bare-metal reinstalls rejoin the tailnet automatically with Split DNS to internal services.

---

## 1. Host & Network Prerequisites

1. **Fix `apps/vpn/infra/proxmox.yml` & `apps/vpn/infra/init.sh`**:
   - Set `router: true` in `apps/vpn/infra/proxmox.yml` so cloud-init enables `net.ipv4.ip_forward=1`.
   - Keep `#!/bin/sh` shebang with `set -eu`, idempotently persist `tun` in `/etc/modules`, and write `net.ipv4.ip_forward = 1` + `net.ipv6.conf.all.forwarding = 1` to `/etc/sysctl.d/99-tailscale.conf`.
2. **Firewall & Normal Local-LAN Entry Flow (`apps/vpn`, `firewall-gw`, `jump`, Authelia)**:
   - `vpn` sits on `vmbr4` (`10.10.4.0/24`, `10.10.4.10`).
   - **Locked Rule — Preserve Local-LAN Flow (No Bypassing VLAN Firewalls)**: Remote Tailscale clients keep their real `100.64.0.0/10` source IPs (`--snat-subnet-routes=false`) and follow the **exact same routing, authorization, and firewall flow** as LAN (`192.168.1.0/24`):
     - `apps/vpn/infra/nftable.conf`: allow `41641/udp` inbound; allow `tailscale0` forwarding strictly to `192.168.1.200:{53/udp,53/tcp,443/tcp,2222/tcp}`, drop all other `10.10.0.0/16`, `192.168.1.0/24`, and `172.16.0.0/12`, allow `oifname "eth0"` for optional exit-node internet egress, and SNAT only non-`192.168.1.200` `tailscale0 -> eth0` traffic to `10.10.4.10`.
     - `apps/firewall-gw/infra/proxmox.yml`: static return route `100.64.0.0/10 via 10.10.4.10`.
     - `apps/firewall-gw/infra/nftable.conf`: drop `100.64.0.0/10` arriving on `iifname != "eth3"` (anti-spoofing), drop un-DNATed `100.64.0.0/10` and `10.10.4.0/24` targeting `192.168.1.0/24`, DNAT `eth3` `100.64.0.0/10 -> 192.168.1.200:{53->10.10.1.200:5300, 443->10.10.30.10:443, 2222->10.10.2.10:22}`, pin `eth0` `443` DNAT, and allow `eth3` `100.64.0.0/10 -> 10.10.2.10:22` (no SNAT hack needed).
     - `apps/reverse-proxy/infra/nftable.conf`: untouched (`100.64.0.0/10` is outside `10.10.0.0/16`).
     - `apps/jump/infra/nftable.conf`: allow `100.64.0.0/10` alongside `192.168.1.0/24` to `22/tcp`.
     - `apps/reverse-proxy/apps/authelia/_setup/templates/configuration.yml`: include `'100.64.0.0/10'` in `access_control.networks` (`internal`).
     - Do **NOT** allow Tailscale clients to bypass VLAN firewalls directly into internal VM ports or Proxmox host ports.

---

## 2. Container & Automated OAuth Configuration (`apps/vpn/src/docker-compose/tailscale.yml`)

1. **Image & Mode**:
   - Image: `tailscale/tailscale:v1.106.6` (pinned latest).
   - Switch to `network_mode: host` (recommended by Tailscale for kernel-space subnet routing without double-NAT issues; omit service-level `hostname:` and use `TS_HOSTNAME`).
   - Capabilities & Devices: `cap_add: [NET_ADMIN, NET_RAW]`, `devices: [/dev/net/tun:/dev/net/tun]`.
   - Persistent volume: `${APPS_FOLDER:?err}/tailscale/state:/var/lib/tailscale` (`TS_STATE_DIR=/var/lib/tailscale`).
2. **Automated OAuth Configuration (`config/global-config.default.toml`, `apps/vpn/config/app-config.template.toml`)**:
   - Add `TAILSCALE_OAUTH_CLIENT_SECRET="not_implemented()"`, `TAILSCALE_HOSTNAME="homelab-vpn"`, `TAILSCALE_ROUTES="192.168.1.200/32"`, and `TAILSCALE_EXTRA_ARGS="--advertise-tags=tag:homelab-router --snat-subnet-routes=false"` to `[vpn]` and `app-config.template.toml`.
   - Set environment variables in `tailscale.yml`:
     - `TS_AUTHKEY=${TAILSCALE_OAUTH_CLIENT_SECRET:?err}`
     - `TS_HOSTNAME=${TAILSCALE_HOSTNAME:-homelab-vpn}`
     - `TS_STATE_DIR=/var/lib/tailscale`
     - `TS_USERSPACE=false`
     - `TS_ROUTES=${TAILSCALE_ROUTES:?err}`
     - `TS_ACCEPT_DNS=false` (prevents `containerboot` from overwriting the VM's `/etc/resolv.conf` with `100.100.100.100` and causing DNS loops)
     - `TS_EXTRA_ARGS=${TAILSCALE_EXTRA_ARGS:---advertise-tags=tag:homelab-router --snat-subnet-routes=false}` *(OAuth clients **require** `--advertise-tags`; `--snat-subnet-routes=false` preserves `100.64.0.0/10` client IPs; optionally append `--advertise-exit-node`)*

---

## 3. One-Time Tailscale Admin Console Setup (External Prerequisite)

Document in `apps/vpn/README.md` so fresh reinstalls remain 100% zero-touch:
1. Create an **OAuth Client** in Tailscale Admin Console with **`auth_keys` (Write)** scope scoped to `tag:homelab-router`.
2. Add **`autoApprovers.routes`** in Tailscale ACL policy for `tag:homelab-router` covering your `TS_ROUTES` CIDRs (and `exitNode` if enabled) so advertised routes are approved automatically after a server wipe/reinstall!
3. Configure **Global Nameserver** in Tailscale Admin Console pointing to `192.168.1.200` with **Override DNS servers** enabled so all DNS queries from Tailscale clients route through AdGuard Home -> Unbound (`*.l.ab` resolution + ad-blocking). If the homelab goes offline, disconnect Tailscale or toggle off **Use Tailscale DNS** on the client (or temporarily point Tailscale DNS to `1.1.1.1`). *(Split DNS restricted to `${INTERNAL_DOMAIN}` remains an optional alternative.)*

---

## 4. Safe-HDD Persistence & Full-Reset Alignment

- **Tier A — 100% Auto-Rejoinable**: With an OAuth client secret + `autoApprovers.routes` in Tailscale ACLs, a full bare-metal reinstall automatically registers and authorizes the subnet router with zero manual steps (no NAS mount needed).
