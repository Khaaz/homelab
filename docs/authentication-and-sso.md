# Authentication, SSO & Access Control

Single authentication gate via SWAG (`reverse-proxy`) and Authelia (`4.39.28`) for HTTP/HTTPS traffic, combined with key-only SSH via `jump`.

> **Sources**: `apps/reverse-proxy/apps/authelia/_setup/`, `apps/reverse-proxy/apps/swag/_setup/`, `config/users-config.template.toml`, and `apps/jump/`.

---

## 1. Request Authentication Flow

Every web-facing service uses one of two patterns:

1. **Native OIDC** with Authelia (`homarr`, `jellyfin`, `yamtrack`).
2. **Authelia ForwardAuth** (`auth_request`) with built-in app authentication disabled (`dozzle`, `adguard`, `*arr`, `seerr`, `maintainerr`, `qbittorrent`, `ddns-updater`, `sandbox`).

```mermaid
flowchart LR
  C["Client"] -->|"HTTPS 443 / 5000"| SWAG["SWAG (nginx)"]
  SWAG -->|"ForwardAuth /internal/authelia/authz"| AUTH["Authelia (:9091)"]
  SWAG -->|"Allowed: Proxy + Remote-* headers"| FWD["ForwardAuth Apps"]
  C <-->|"OIDC Authorize / Token (RS256)"| AUTH
  C -->|"ID Token + UserInfo"| OIDC["OIDC Apps (Homarr, Jellyfin, Yamtrack)"]
```

- **Internal traffic (`*.${INTERNAL_DOMAIN}`)**: Port `5000` (DNAT from `443`) using `minica` TLS certificates.
- **External traffic (`*.${EXTERNAL_DOMAIN}`)**: Port `443` using Let's Encrypt TLS certificates.
- **Session cookies**: Two separate `authelia_session` cookies scoped to `${INTERNAL_DOMAIN}` and `${EXTERNAL_DOMAIN}` (`inactivity: 5m`, `expiration: 1h`, `remember_me: 1M`), signed with `AUTHELIA_SESSION_SECRET`.

---

## 2. User Backend & Group Access Policy

Users are declared in `config/global-config.toml` / `config/users-config.toml` and rendered into `/config/users_database.yml` (`argon2id`, 64 MB memory, 3 iterations, parallelism 4) by `authelia-pre-start-users` running `apps/reverse-proxy/apps/authelia/_setup/bash/init_users.sh`.

| Group | Allowed Domains | Policy | Network Scope |
|---|---|---|---|
| `admin` | `*.${INTERNAL_DOMAIN}`, `*.${EXTERNAL_DOMAIN}` | `one_factor` | Any |
| `family` | `*.${EXTERNAL_DOMAIN}`, `auth.*`, `{seerr,request}.*`, `{jellyfin,media}.*`, `{yamtrack,tracker}.*` on `${INTERNAL_DOMAIN}` | `one_factor` | Any |
| `user` | `auth.*`, `{seerr,request}.*`, `{jellyfin,media}.*`, `{yamtrack,tracker}.*` on `${EXTERNAL_DOMAIN}` | `one_factor` | Any |
| `guest` | `${INTERNAL_DOMAIN}` root (Homer dashboard) | `one_factor` | `internal` (`192.168.1.0/24`, `10.10.0.0/16`) |
| *(everyone)* | `${INTERNAL_DOMAIN}`, `${EXTERNAL_DOMAIN}` root | `one_factor` | Any |
| *(default)* | All other hosts | `deny` | — |

---

## 3. OIDC Configuration (`identity_providers.oidc`)

Signed using a 4096-bit `RS256` JWKS private key (`AUTHELIA_OIDC_JWKS_KEY`) and HMAC secret (`AUTHELIA_OIDC_HMAC_SECRET`). Client secrets are stored as Argon2id hashes (`hash_argon(...)`) via `apps/reverse-proxy/config/.env.generated`.

Because Authelia `4.39` excludes custom claims from ID tokens by default, `claims_policies.default_id_token` explicitly includes `['email', 'name', 'groups', 'preferred_username']` for every OIDC client:

| Client ID | Callback URI | Claims Policy | Group / Auth Mapping |
|---|---|---|---|
| `homarr` | `https://homarr.<INTERNAL>/api/auth/callback/oidc` | `default_id_token` | `AUTH_OIDC_FORCE_USERINFO=true`, `AUTH_OIDC_AUTO_LOGIN=true` |
| `jellyfin` | `https://jellyfin.<INTERNAL>/sso/OID/redirect/authelia` | `default_id_token` | `Buco7854/jellyfin-plugin-sso` (`admin` -> AdminRoles; `admin`/`family`/`user` -> Roles) |
| `jellyfin-external` | `https://jellyfin.<EXTERNAL>/sso/OID/redirect/authelia-external` | `default_id_token` | Same role mapping on external domain |
| `yamtrack` | `https://yamtrack.<INTERNAL>/accounts/oidc/authelia/login/callback/` | `default_id_token` | `SOCIALACCOUNT_ONLY=True`, `REDIRECT_LOGIN_TO_SSO=True` |
| `yamtrack-external` | `https://yamtrack.<EXTERNAL>/accounts/oidc/authelia-external/login/callback/` | `default_id_token` | Same OIDC config on external domain |
| `seerr` *(pre-seeded)* | `https://{seerr,request}.<INTERNAL>/api/v1/auth/oidc/callback` | `default_id_token` | Pre-seeded for upcoming `seerr-team/seerr#2715` |
| `seerr-external` *(pre-seeded)* | `https://{seerr,request}.<EXTERNAL>/api/v1/auth/oidc/callback` | `default_id_token` | Pre-seeded for upcoming `seerr-team/seerr#2715` |

---

## 4. Per-Service Auth Gate Summary

| Service | Auth Mechanism | App-Side Configuration | Notes |
|---|---|---|---|
| `dozzle` | Authelia ForwardAuth | `DOZZLE_AUTH_PROVIDER=forward-proxy` (`Remote-User`, `Remote-Email`, `Remote-Name`) | No unauthenticated `/api` bypass |
| `adguard` | Authelia ForwardAuth (`/`, `/control`) | Internal auth disabled (`users: []`) | Only `/dns-query` bypasses ForwardAuth for DoH |
| `homarr` | Native OIDC + ForwardAuth | `AUTH_PROVIDERS=oidc` | `admin_default` seeded in `init.sql` (`provider='oidc'`) |
| `jellyfin` | Native OIDC + ForwardAuth | `SSO-Auth.xml` + `EnableAuthorization=true` + `Moonfin.Server.xml` | API key (`HomelabAutomation`) seeded; `/Moonfin/` proxied directly for TV/mobile clients |
| `seerr` | Authelia ForwardAuth + Jellyfin auth | `settings.json` (`trustProxy: true`, `mediaServerType: 2`) | Authelia `seerr*` OIDC clients pre-seeded awaiting `seerr-team/seerr#2715` |
| `yamtrack` | Native OIDC + ForwardAuth | Django `allauth` JSON via `SOCIALACCOUNT_PROVIDERS` | Local password login disabled |
| `prowlarr`, `radarr*`, `sonarr*` | Authelia ForwardAuth (`/`) | `<AuthenticationMethod>External</AuthenticationMethod>` | `/api` locations bypass ForwardAuth for internal `X-Api-Key` calls |
| `bazarr`, `maintainerr`, `ddns-updater` | Authelia ForwardAuth (`/`, `ddns /api`) | App auth disabled (`auth.type: null` in Bazarr) | Bazarr/Maintainerr bypass `/api` for internal calls; `ddns-updater` requires ForwardAuth everywhere |
| `qbittorrent` | Authelia ForwardAuth (`/`) | `WebUI\AuthSubnetWhitelistEnabled=true`, `WebUI\LocalHostAuth=false` | Internal subnet bypasses app login |
| `homer`, `/ca`, `proxmox` | Internal (`${INTERNAL_DOMAIN}` / `proxmox.*`) | No ForwardAuth on `/`, `/ca`, or `proxmox` | Proxmox keeps native PVE PAM/PVE auth |
| `sandbox` (`*.sandbox.*`) | Authelia ForwardAuth | Traefik routes behind SWAG wildcard `*.sandbox.*` | Public on `<EXTERNAL>` (`admin`/`family`) or internal |

---

## 5. SSH Access Control

- Password authentication, root SSH login, keyboard-interactive auth, and empty passwords are disabled in `/etc/ssh/sshd_config` across Proxmox and all VMs.
- **Human access (`admin` user)**: `ssh -p 2222 admin@<PROXMOX_LAN_IP>` (`firewall-gw` DNAT `2222 -> 10.10.2.10:22`) using `config/ssh/jump/admin_key`, or via `./environment/homelab ssh jump` (`environment/ops/ssh_jump.sh`).
- **Automation (`automation` user)**: Key-only access (`config/ssh/<vm>/automation_key`) routed from `jump` through `firewall-mgmt` (`.9` per subnet) to VM port `22`.
