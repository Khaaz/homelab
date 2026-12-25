# DNS & TLS Architecture

Split-horizon internal/LAN DNS resolution (`dns` VM) and dual-domain TLS certificate management (`reverse-proxy` VM).

> **Sources**: `apps/dns/`, `apps/reverse-proxy/apps/{ca,swag,ddns-updater}/`, `apps/firewall-gw/infra/nftable.conf`, and `src/app-bootstrap/trust_certificate.sh`. For local workstation testing without Unbound, see [local-testing.md](local-testing.md).

---

## 1. Split-Horizon DNS Flow

All internal DNS runs on the `dns` VM (`10.10.1.200`), combining **AdGuard Home** (`v1.0.2`, filtering) and **Unbound** (`madnuttah/unbound:1.26.3-0`, recursive resolver + split-horizon views).

```mermaid
flowchart LR
  LAN["LAN Clients (192.168.1.0/24)"] -->|"UDP/TCP 53 (DNAT -> 5300)"| ADG["AdGuard Home (:5300)"]
  ADG -->|"upstream ${UNBOUND_IP}:5335"| UNB["Unbound (:5335 / host :53)"]
  VMS["Internal VMs / RP / Jump (10.10.0.0/16)"] -->|"Direct UDP/TCP 53"| UNB
  UNB -->|"Forward unresolved ."| EXT["1.1.1.1 / 8.8.8.8"]
```

---

## 2. Unbound Split-Horizon Views

`apps/dns/apps/unbound/_setup/templates/unbound.conf` listens on unprivileged port `5335` inside the container (`chroot: ""`, `directory: "/usr/local/unbound"`), published on host port `53`. Responses vary by caller IP:

| View Name | Matched Source IP / CIDR | Served Zones & Records |
|---|---|---|
| `host` | `${HOST_LAN_IP}/32` | `${INTERNAL_DOMAIN}` -> `HOST_LAN_IP`; `*.srv.${INTERNAL_DOMAIN}` -> direct VM LAN/bridge IPs |
| `lan` | `${ADGUARD_IP}/32` (`172.18.1.12`) | `${INTERNAL_DOMAIN}` -> `HOST_LAN_IP` (LAN clients reach SWAG via `firewall-gw` port `443` NAT) |
| `rp` | `${RP_IP}/32` (`10.10.30.10`) | `*.srv.${INTERNAL_DOMAIN}` (`dns`, `mgmt`, `mm`, `ms`, `sbx`) -> backend VM IPs for Nginx `proxy_pass` |
| `internal` | `10.10.0.0/16` (default internal fallback) | `${INTERNAL_DOMAIN}`, `auth.${INTERNAL_DOMAIN}` -> `10.10.30.10` (`reverse-proxy`); `*.srv.${INTERNAL_DOMAIN}` -> service VMs |
| `mgmt` | `${JMP_IP}/32` (`10.10.2.10`) | `*.mgmt.${INTERNAL_DOMAIN}` -> every infrastructure & app VM IP for SSH administration |

Queries outside local zones are forwarded to Cloudflare (`1.1.1.1`, `2606:4700:4700::1111`) and Google (`8.8.8.8`, `2001:4860:4860::8888`).

---

## 3. AdGuard Home (`v1.0.2`)

Configured declaratively via `apps/dns/apps/adguard/_setup/templates/conf.yml` (`schema_version: 31`) and `apps/dns/apps/adguard/_setup/bash/render_config.sh`:

- **Upstream & Bootstrap**: Points directly to `${UNBOUND_IP}:5335`.
- **Caching**: `cache_optimistic: true` enabled for fast repeat lookups with asynchronous stale-entry refresh.
- **Web UI & DoH**: Exposed on host port `5301` (`adguard.<INTERNAL_DOMAIN>` behind Authelia ForwardAuth).
- **Custom Rules (`_setup/templates/user_rules.txt`)**: Rendered into `user_rules` on every start, including DoH/Private Relay canary domains (`use-application-dns.net`, `mask.icloud.com`, `mask-h2.icloud.com`).
- **Filter Lists** (11 enabled lists, updated every `12h`):
  1. AdGuard DNS filter (`filter_1.txt`)
  2. HaGeZi Multi PRO (`pro.txt`)
  3. HaGeZi Threat Intelligence Feeds (`tif.txt`)
  4. OISD Blocklist Big (`https://big.oisd.nl`)
  5. AdGuard DNS Popup Hosts filter (`filter_59.txt`)
  6. HaGeZi Encrypted DNS/VPN/TOR/Proxy Bypass (`doh-vpn-proxy-bypass.txt`)
  7. Perflyst and Dandelion Sprout Smart-TV Blocklist (`filter_7.txt`)
  8. HaGeZi Native Telemetry — Windows/Office (`native.winoffice.txt`)
  9. HaGeZi Native Telemetry — Apple (`native.apple.txt`)
  10. HaGeZi Native Telemetry — Samsung (`native.samsung.txt`)
  11. HaGeZi Native Telemetry — LG webOS (`native.lgwebos.txt`)

---

## 4. TLS Certificates & DDNS (`reverse-proxy`)

### Internal Domain (`${INTERNAL_DOMAIN}`) — `minica` Go CA

- Built by `minica` (`apps/reverse-proxy/apps/ca/Dockerfile`, Go `1.26` multi-stage Alpine `3.25`).
- Generates a self-signed root CA (`root.crt` / `root.key`) and leaf certificate covering:
  `${INTERNAL_DOMAIN}`, `*.${INTERNAL_DOMAIN}`, `*.sandbox.${INTERNAL_DOMAIN}`.
- Outputs:
  - `/swag/keys-private/cert.{crt,key}` -> loaded by SWAG (`ssl-private.conf`).
  - `/swag/www/root.crt` -> served at `https://${INTERNAL_DOMAIN}/ca` (ports `443` and internal `5000`).
- Containers requiring internal HTTPS verification (such as `homarr`, `jellyfin`, `yamtrack` connecting to Authelia OIDC) install `root.crt` into their trust store at startup via `src/app-bootstrap/trust_certificate.sh`.

### External Domain (`${EXTERNAL_DOMAIN}`) — SWAG Certbot + DDNS

- **Certbot (`lscr.io/linuxserver/swag:5.11.0`)**: Issues Let's Encrypt wildcard certificates via DNS-01 (`cloudflare` or `duckdns`) for `${EXTERNAL_DOMAIN}`, `*.${EXTERNAL_DOMAIN}`, and `*.sandbox.${EXTERNAL_DOMAIN}` (`EXTRA_DOMAINS`).
- **DDNS (`qmcgaw/ddns-updater:v2.10.0`)**: Updates DNS A/AAAA records for `${EXTERNAL_DOMAIN}` every `5m` (`config.<DNS_PROVIDER>.json`), exposed internally at `ddns.${INTERNAL_DOMAIN}`.
