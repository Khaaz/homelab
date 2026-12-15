# Architecture and Networking Reference

Load this context when working on Proxmox host networking, VLANs, VM tiers, Terraform network templates, DNS, SWAG reverse proxy, Authelia SSO, internal CA, or NAS mounts.

---

## 1. Proxmox Host Bridges & Firewall (`iac/ansible/playbooks/proxmox/templates/interfaces.j2`)

| Bridge | Subnet / IP | Purpose | Key Host Rules (`iptables`) |
|---|---|---|---|
| `vmbr0` | Host LAN (`192.168.1.200/24`) | Physical NIC bridge to home router/LAN (`192.168.1.0/24`) | **INPUT**: allow established, loopback, ICMP, LAN->22/8006, RP (`10.10.1.2`)->8006, DROP rest. **DNAT** -> `10.10.1.2`: public `53` (TCP/UDP), `443`, `2222`; LAN-only Plex (`32400`, `32410:32414`), Jellyfin (`8096`, `7359/udp`), NAS (`2049`, `445`). |
| `vmbr1` | `10.10.1.0/24` (`10.10.1.1/32` GW) | Gateway transit bridge (`firewall-gw` <-> host) | **SNAT** MASQUERADE `10.10.1.0/24 -> vmbr0`. **FORWARD**: allow DNS to `IP_NAMESERVER`, DROP `vmbr1 -> 192.168.1.0/24`, allow `10.10.1.0/24 -> vmbr0`, DROP rest. |
| `vmbr2` | `10.10.2.0/24` | Management LAN (`firewall-mgmt`, `jump`, management interfaces) | Internal L2 bridge (`manual`). |
| `vmbr3` | `10.10.3.0/24` (VLAN-aware, VIDs `30-33`) | Services LAN (`firewall-srv` + app VMs) | VLAN `30` = DMZ, `31` = EXTERN, `32` = INTERN, `33` = JAIL. |
| `vmbr4` | `10.10.4.0/24` | VPN LAN (`vpn` / Tailscale) | Internal L2 bridge (`manual`). |

---

## 2. VM Tiers, IDs & Networking Strategy (`iac/terraform/`)

### 2.1 Deployment & Boot Tiers (`order_tier`)
Terraform (`iac/terraform/main.tf`) chains 4 sequential `vm-tier` modules via `depends_on` and configures Proxmox startup order + a 30s `up_delay`/`down_delay` on the last VM in each tier:
- **Tier 0**: `firewall-gw`
- **Tier 1**: `dns`, `firewall-mgmt`, `firewall-srv`
- **Tier 2**: `jump`, `management`, `nas`, `reverse-proxy`, `vpn`
- **Tier 3**: `cloud`, `home-automation`, `immich`, `media-management`, `media-server`, `notes`, `sandbox`, `vault`, `vscode-server`, `whiteboard`

> **VMID Assignment Warning**: `iac/terraform/main.tf` computes VMIDs dynamically as `100 + index(sort(keys(enabled_vms_to_infra_config)), name)`. Enabling or disabling a VM alphabetically shifts subsequent VMIDs and triggers replacement.

### 2.2 Dual Cloud-Init Networking (`iac/terraform/modules/vm/`)
- Deterministic MACs are generated via `02:69:<md5("${vm_name}-${idx}")>` (`locals.tf`).
- **Access-port VMs** (`trunks` empty): use Proxmox `initialization.ip_config` blocks (`network_data_file_id = null`).
- **Trunked VMs** (`firewall-gw`, `firewall-mgmt`, `firewall-srv`, `reverse-proxy`): omit `ip_config` and upload a Netplan v2 cloud-init snippet (`cloud-init/network-data.tpl.yml`) matching NICs by MAC (`set-name: ethN`, `dhcp4: false`) and configuring `vlans` subinterfaces (`ethN.<id>`).
- **Note**: `modules/vm/main.tf` currently sets `lifecycle { ignore_changes = [network_device] }`, which prevents Terraform from reconciling NIC/VLAN edits after creation.

### 2.3 Hardware Passthrough & Templates
- **Templates**: `9000` (`virt` kernel) for all VMs except `media-server`, which uses `9001` (`standard` kernel for Intel iGPU/QSV modules).
- **PCI Resource Mappings** (created by `iac/ansible/playbooks/proxmox/4.prepare-resource-mapping.playbook.yml` via `pvesh`):
  - `pci_igpu_mapping` -> `media-server` (`/dev/dri/renderD129` passed into `jellyfin` via `jellyfin.yml.override`).
  - `pci_sata_mapping` -> `nas` (8 TB HDD auto-formatted/mounted at `/data` by `apps/nas/infra/init.sh`).

---

## 3. DNS, Reverse Proxy, Internal CA & SSO

### 3.1 Split-Horizon DNS (`apps/dns/`)
- **AdGuard Home** listens on `:53` and `:80` (`apps/dns/apps/adguard/_setup/templates/conf.yml`), forwarding upstream queries to **Unbound** (`${DNS_DOCKER_SUBNET}.11`).
- **Unbound** (`apps/dns/apps/unbound/_setup/templates/unbound.conf`) exports all 19 VM IPs via `apps/dns/src/source_apps_ip.sh` and defines split-horizon `access-control-view` zones: `host`, `lan`, `rp`, `mgmt`, and `internal`, forwarding external lookups to Cloudflare/Google DNS.

### 3.2 SWAG & Internal `minica` CA (`apps/reverse-proxy/`)
- **External ingress**: SWAG terminates TLS via Let's Encrypt DNS-01 (`cloudflare` or `duckdns` INI templated into `/config/dns-conf/`).
- **Internal ingress**: `minica` (custom Go build at `apps/reverse-proxy/apps/ca/`) generates a root CA (`root.crt`, served at `https://${INTERNAL_DOMAIN}/ca` on ports 443 and 5000) and wildcard leaf cert (`$DOMAIN,*.$DOMAIN,*.sandbox.$DOMAIN`).
- **Container CA Trust**: Services needing internal HTTPS trust run `/scripts/trust_certificate.sh "${INTERNAL_DOMAIN}"` in `post_start` (`homarr`, `portainer`, `jellyfin`, `yamtrack`).

### 3.3 Authelia SSO & OIDC (`apps/reverse-proxy/apps/authelia/_setup/templates/configuration.yml`)
- Listens at `tcp://:9091/authelia` (subpath `/authelia`) with SQLite storage (`/config/db.sqlite3`) and file backend (`/config/users_database.yml` + `init_users.sh`).
- **ForwardAuth**: SWAG protects internal/external proxy confs via `authelia-server.conf` (`auth_request /internal/authelia/authz`) and `authelia-location.conf`.
- **OIDC Clients** (6 configured): `homarr`, `portainer`, `jellyfin`, `jellyfin-external`, `yamtrack`, `yamtrack-external` (RS256 JWKS from `AUTHELIA_OIDC_JWKS_KEY`).

---

## 4. Storage & NFS (`apps/nas/`)

- `apps/nas/infra/init.sh` formats the passthrough disk as `ext4`, mounts it at `/data` via UUID in `/etc/fstab`, and exports `/data/{apps,media,cloud,share}` (`all_squash,anonuid=65534,anongid=65533`) over **NFSv4/4.1/4.2 only** (`10.10.31.0/24`, `10.10.32.0/24`, `192.168.1.0/24`) plus guest Samba (`[share]`, `[media]`).
- Consumer VMs declare `nas` mounts in `apps/<app>/infra/proxmox.yml`, which Terraform `vendor-data.tpl.yml` installs (`nfs-utils`, `nfs-utils-openrc`), enables (`nfsmount`), and writes to `/etc/fstab`.
