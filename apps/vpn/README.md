# vpn

## Context

The `vpn` stack (`vm_id: 115`, `10.10.4.10/24` on `vmbr4`) runs an automated **Tailscale** Subnet Router (`tailscale/tailscale:v1.106.6`) with optional Exit Node support. It allows remote Tailscale clients to reach internal homelab services through the exact same entry points and firewall boundaries as a physical LAN client.

### Services

- **`tailscale`**: Tailscale daemon in `network_mode: host` with kernel-space routing (`TS_USERSPACE=false`) and `/dev/net/tun`.
- **`vpn-dozzle-agent`**: Remote Docker log/action agent exposed internally on `7007/tcp` (`10.10.4.9` only).

---

## Architecture & Traffic Flow

Remote Tailscale clients do not bypass VLAN firewalls or connect directly to internal VM subnets (`10.10.0.0/16`) or Proxmox host ports (`:8006`, `:22`, `:2049`, `:445`). Instead, `tailscale` advertises only `192.168.1.200/32` (`IP_SERVER`) with `--snat-subnet-routes=false`, preserving each client's real `100.64.0.0/10` IP end-to-end (identical to how LAN `192.168.1.0/24` clients are handled). `firewall-gw` (`10.10.4.1`) pins `100.64.0.0/10` strictly to `eth3` (`vmbr4`) to prevent spoofing and routes return traffic via `100.64.0.0/10 via 10.10.4.10`:

1. **DNS (`53/tcp,udp`)**: `100.x.y.z -> 192.168.1.200:53` (`iifname "eth3"`) is DNATed by `firewall-gw` to `dns` (`10.10.1.200:5300`, AdGuard Home -> Unbound `lan` view), resolving `*.<INTERNAL_DOMAIN>` to `192.168.1.200`.
2. **HTTPS (`443/tcp`)**: `100.x.y.z -> 192.168.1.200:443` (`iifname "eth3"`) is DNATed by `firewall-gw` to `reverse-proxy` (`10.10.30.10:443`, SWAG + Authelia SSO/ForwardAuth). No special exception is needed on `reverse-proxy`, and `100.64.0.0/10` is listed in Authelia's `internal` network.
3. **Admin SSH (`2222/tcp`)**: `100.x.y.z -> 192.168.1.200:2222` (`iifname "eth3"`) is DNATed by `firewall-gw` to `jump` (`10.10.2.10:22`) with no SNAT required.
4. **Isolation & Anti-Spoofing**: `apps/vpn/infra/nftable.conf` drops all `tailscale0` traffic targeting `10.10.0.0/16`, `192.168.1.0/24` (other than `192.168.1.200:{53,443,2222}`), and `172.16.0.0/12`, while masquerading only non-`192.168.1.200` `oifname "eth0"` exit-node egress as `10.10.4.10`. `apps/firewall-gw/infra/nftable.conf` drops `100.64.0.0/10` arriving on any interface other than `eth3` and drops un-DNATed `100.64.0.0/10` or `10.10.4.0/24` traffic targeting `192.168.1.0/24`.

---

## Setup

### 1. One-Time Tailscale Admin Console Setup

Configure your Tailnet once so bare-metal reinstalls rejoin automatically with zero manual approval:

1. **ACL Policy (`Access Controls`)**:
   Add `tagOwners` and `autoApprovers` for `tag:homelab-router` (replace `group:admin` or `autogroup:admin` with your Tailnet owner/admin group, and include `exitNode` if using `--advertise-exit-node`):

   ```json
   {
     "tagOwners": {
       "tag:homelab-router": ["autogroup:admin"]
     },
     "autoApprovers": {
       "routes": {
         "192.168.1.200/32": ["tag:homelab-router"]
       },
       "exitNode": ["tag:homelab-router"]
     }
   }
   ```

2. **OAuth Client (`Settings -> OAuth clients`)**:
   - Generate an OAuth client with **`auth_keys` (Write)** scope scoped to `tag:homelab-router`.
   - Copy the client secret into `config/global-config.toml` under `[vpn]`:
     - Ephemeral-on-disconnect (default for OAuth): `TAILSCALE_OAUTH_CLIENT_SECRET="tskey-client-..."`
     - Persistent node identity across restarts: `TAILSCALE_OAUTH_CLIENT_SECRET="tskey-client-...?ephemeral=false&preauthorized=true"`

3. **Global DNS (`DNS -> Nameservers`)**:
   - Add **`192.168.1.200`** as a **Global Nameserver** and enable **Override DNS servers**. All DNS queries from Tailscale clients will route through AdGuard Home -> Unbound (`*.<INTERNAL_DOMAIN>` resolution + network-wide ad-blocking).
   - **Fallback if homelab is offline**: Disconnect Tailscale or temporarily toggle off **Use Tailscale DNS** on the client device (or switch temporarily to `1.1.1.1` in the Tailscale Admin Console).
   - **Optional alternative (Split DNS)**: Add a **Restricted Nameserver** for `<INTERNAL_DOMAIN>` (default `l.ab`) -> `192.168.1.200` instead, if you only want internal domains routed through the homelab.

### 2. Configuration Variables (`config/global-config.toml` -> `[vpn]`)

| Variable | Default | Purpose |
|---|---|---|
| `TAILSCALE_OAUTH_CLIENT_SECRET` | `not_implemented()` | OAuth client secret or reusable `tskey-auth-...` key (`TS_AUTHKEY`) |
| `TAILSCALE_HOSTNAME` | `homelab-vpn` | Node hostname in Tailscale (`TS_HOSTNAME`) |
| `TAILSCALE_ROUTES` | `192.168.1.200/32` | Advertised subnet routes (`TS_ROUTES`) |
| `TAILSCALE_EXTRA_ARGS` | `--advertise-tags=tag:homelab-router --snat-subnet-routes=false` | Extra `tailscale up` flags (`TS_EXTRA_ARGS`; append `--advertise-exit-node` for exit node) |

### 3. Deployment & Persistence

- **Persistence Tier**: **Tier A** (ephemeral NVMe state at `${APPS_FOLDER}/tailscale/state`; on full server reset, `TAILSCALE_OAUTH_CLIENT_SECRET` + `autoApprovers` re-register and approve the node automatically).
- **VM Bootstrap**: `apps/vpn/infra/init.sh` loads `tun` and persists `net.ipv4.ip_forward = 1` and `net.ipv6.conf.all.forwarding = 1` in `/etc/sysctl.d/99-tailscale.conf`.
- **Manual Compose**: `./compose.sh --proxmox up -d` (or `./compose.sh up -d` locally).

---

## Verification

From a remote Tailscale client:

```sh
tailscale status
dig @192.168.1.200 auth.l.ab
curl -I https://auth.l.ab
ssh -p 2222 homelab@192.168.1.200
```

Direct access to Proxmox (`https://192.168.1.200:8006`), NAS (`2049`/`445`), or internal VM IPs (`10.10.x.x`) must time out / be dropped.

---

## Documentation

- [Tailscale Docker Container Guide](https://tailscale.com/kb/1282/docker)
- [Tailscale OAuth Clients](https://tailscale.com/kb/1215/oauth-clients)
- [Tailscale Subnet Routers](https://tailscale.com/kb/1019/subnets)
