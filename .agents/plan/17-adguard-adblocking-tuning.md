# Track 17: AdGuard Home Ad-Blocking Tuning & Bypass Prevention (`Phase 3C`)

> **Status**: **Done** *(implementation complete; live runtime verification in Phase 1D)*

**Goal**: Significantly improve AdGuard Home (`apps/dns`) ad, tracker, telemetry, and malware catch rates—automatically and 100% Config-as-Code—while preventing browsers/OSes/TVs from bypassing AdGuard DNS.

### Implemented Files
- `apps/dns/apps/adguard/_setup/templates/conf.yml`: Enabled `cache_optimistic: true`, set `filters_update_interval: 12`, and configured 11 blocklists (`AdGuard DNS filter`, `HaGeZi Multi PRO`, `HaGeZi TIF`, `OISD Blocklist Big`, `AdGuard DNS Popup Hosts filter`, `HaGeZi DoH/VPN/Proxy Bypass`, `Perflyst/Dandelion Sprout Smart-TV`, plus 4 `HaGeZi Native Telemetry` lists for Windows/Office, Apple, Samsung, and LG webOS).
- `apps/dns/apps/adguard/_setup/templates/user_rules.txt`, `_setup/bash/render_config.sh`, `src/docker-compose/adguard.yml`: Added declarative `user_rules` templating blocking DoH/Private Relay canary domains (`use-application-dns.net`, `mask.icloud.com`, `mask-h2.icloud.com`) rendered by `adguard-pre-start`.

---

## 1. Why DNS Ad-Blocking Misses Ads Today (Root Causes)

Even when AdGuard Home is running, devices often still show ads for four common reasons:
1. **Encrypted DNS / Private Relay Bypasses**: Chrome/Edge/Firefox (DoH) and Apple iCloud Private Relay silently bypass LAN DNS unless canary/DoH-bootstrap domains are blocked.
2. **Router IPv6 / Secondary DNS Leaks**: If the ISP router hands out a secondary DNS (or advertises its own IPv6 RDNSS), clients fall back around AdGuard.
3. **Dated / Overlapping Filter Lists**: Several default lists overlap heavily while missing modern ad-tech, regional French ad domains, and native Smart TV / OS telemetry.
4. **First-Party Video Ads (Honest Boundary)**: Server-side stitched/first-party ads (YouTube, Twitch, some streaming platforms) come from the same hostnames as video segments DNS cannot split cleanly and still need client-side blockers (uBlock Origin, SmartTube, SponsorBlock).

---

## 2. Planned Improvements (`apps/dns/apps/adguard/_setup/`)

1. **Upgrade & Consolidate Auto-Updating Blocklists (`conf.yml`)**
   - Lower `filtering.filters_update_interval` from `24` hours to `12` hours so AdGuard Home automatically pulls upstream list updates twice daily.
   - Replace/augment the legacy filter set with curated, low-false-positive, regularly maintained lists:
     - **HaGeZi Multi PRO** (broad ads/tracking/metrics/telemetry with low breakage)
     - **HaGeZi Threat Intelligence Feeds (TIF)** (malware/phishing/scam protection)
     - **OISD Big** (`https://big.oisd.nl` — already fixed in Phase 1C)
     - **AdGuard DNS filter** + **Regional / French filter** (e.g. AdGuard French / Liste FR)
     - **Native OS / Smart TV Telemetry lists** (HaGeZi Windows/Apple/Samsung/LG telemetry lists as needed)
2. **Automatic Bypass Prevention**
   - Add **HaGeZi DoH/DoT/VPN/Proxy Bypass** filter list so devices cannot bootstrap encrypted DNS around AdGuard.
   - Add AdGuard `user_rules` (or dedicated `_setup/` rules file) for canary domains:
     - `||use-application-dns.net^` (signals Firefox to disable DoH)
     - `||mask.icloud.com^` & `||mask-h2.icloud.com^` (signals Apple devices to bypass iCloud Private Relay)
   - Document router/LAN verification steps in `apps/dns/README.md` (ensure IPv4 DHCP + IPv6 RDNSS hand out **only** the AdGuard IP, with no `8.8.8.8`/`1.1.1.1` secondary DNS leak). Optionally redirect/drop rogue LAN `53/853` egress if routed through the homelab gateway.
3. **Declarative Custom Rules & Allowlist (`_setup/`)**
   - Instead of editing allow/block exceptions manually in the AdGuard Web UI (which gets wiped on reseed), store custom `user_rules` (e.g. `apps/dns/apps/adguard/_setup/templates/user_rules.txt` or a clean structured list rendered into `AdGuardHome.yaml`) so adding/removing an exception is a 1-line git change.
4. **Cache & Response Tuning (`conf.yml`)**
   - Enable `dns.cache_optimistic: true` for faster repeat lookups while stale entries refresh asynchronously.
   - Document a quick query-log audit workflow (check top allowed/unblocked domains per noisy client such as Smart TVs/phones and promote verified domains into `_setup/`).
