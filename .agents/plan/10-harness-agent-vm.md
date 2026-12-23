# Phase 4B: Agent Gateway & Future Autonomous Harness VM (`apps/harness`)

**Goal**: Enable `apps/harness` right away as an isolated **Agent Gateway** (VLAN `33` `JAIL`) that safely exposes read-only observability (**Dozzle native MCP `/api/mcp`** + built-in `homelab-debug` read-only CLI) to local IDE agents (e.g., Antigravity) today, while hosting autonomous monitoring/debugging agents in the future — strictly keeping `jump` reserved for human admins only.

---

## 1. Directory & Compose Architecture (`apps/harness/`)

Mirror `apps/_template/` and existing active VMs:
- `apps/harness/README.md` — Document purpose (Agent Gateway + autonomous agent runtime), security boundaries, and local IDE connection instructions (MCP URL / SSH config).
- `apps/harness/compose.sh` — Standard compose wrapper (`_base.yml` + `*.yml`).
- `apps/harness/apps/.gitignore`
- `apps/harness/src/docker-compose/_base.yml` — Network (`harness` bridge) + `dozzle-agent` (`:7007`).
- `apps/harness/src/docker-compose/gateway.yml` — Lightweight read-only MCP/auth reverse proxy (or tiny debug gateway container) forwarding `/api/mcp` requests from authenticated local IDE clients to Dozzle on `management`, plus mounting a read-only copy/worktree of the homelab repository for context.
- `apps/harness/config/`:
  - `app-config.template.toml` (generates `HARNESS_AGENT_SSH_PUBKEY`, gateway auth token if needed, etc.)
  - `.env.default`, `.env.template`, `local.env.default`, `networking.env.default`, `networking.env.template`
- `apps/harness/infra/`:
  - `proxmox.yml` — `order_tier: 3`, `kernel: "virt"`, `docker: true`, NIC on `vmbr3` **VLAN 33 (`JAIL`)**, specs `cores: 4`, `ram_size: 8192` MB, `disk_size: 40` GB.
  - `nftable.conf` — Strict JAIL isolation rules (see Section 3).
  - `init.sh` — Host bootstrap: create restricted `agent-ro` account, install built-in read-only debug CLI (`/usr/local/bin/homelab-debug` supporting `ps`, `logs`, `stats`, `health`), and apply sysctl/inotify limits.
  - `app-infra.template.toml`, `local.env.default`, `local.env.template`.

---

## 2. Global Config & Script Registration

- `config/global-config.default.toml` & `config/global-config.template.toml`: Add `[harness]` section with **`enabled=true`** (locked).
- `apps/dns/src/source_apps_ip.sh` (and `apps/jump/src/source_vms_ip.sh`, `apps/management/compose.sh`, `apps/reverse-proxy/compose.sh`): Register `HRS_IP` (`harness`).
- `environment/4-3.setup_vms.sh`: Add `harness` to the VM setup loop.
- `apps/dns/apps/unbound/_setup/templates/unbound.conf`: Add `harness` / `mcp` internal DNS entry.

---

## 3. Security, Dozzle MCP & Built-In Local IDE Debug Flow

1. **Dozzle Native Read-Only MCP (`DOZZLE_ENABLE_MCP=true`)**:
   - Central Dozzle on `management` exposes `/api/mcp` over Streamable HTTP with strictly read-only tools (`list_hosts`, `list_containers`, `get_container_logs`, `search_container_logs`, `get_container_stats`).
   - `apps/harness` acts as the **sole allowed client** (via `management/infra/nftable.conf` allowlist on the Dozzle MCP port) and fronts `/api/mcp` over internal HTTPS/SWAG or Tailscale so your local IDE (Antigravity, etc.) connects to `harness` without ever reaching `management` directly.
2. **Built-In Read-Only Debug CLI (`homelab-debug` via `agent-ro` SSH forced command)**:
   - Configure an `agent-ro` user/SSH key on `harness` restricted via `authorized_keys` `command="/usr/local/bin/homelab-debug",no-port-forwarding,no-pty` (no interactive shell, no `docker exec`, no reading `.env` files/secrets, no restarts).
   - Queries Dozzle API / read-only VM health endpoints so a local IDE agent can run `homelab-debug ps`, `homelab-debug logs <vm> <container>`, or `homelab-debug df` cleanly.
3. **Default-Deny Lateral Movement (`apps/harness/infra/nftable.conf`)**:
   - **Allow Inbound**: SSH (`22`) from `jump` (human admin) and from approved local LAN/Tailscale IDE client (to `agent-ro` only); monitoring (`7007`) from `management`; SWAG DMZ (`10.10.31.10`) if exposing `/api/mcp` behind Authelia/bearer token.
   - **Allow Outbound**: Only Dozzle MCP (`management:<dozzle_port>`), DNS (`53`), and HTTPS (`443`) to internet (LLM APIs, GitHub, package registries).
   - **Explicitly Block**: `jump`, Proxmox host (`192.168.1.200`), LAN (`192.168.1.0/24`), MGMT admin interfaces (`10.10.2.0/24`), `nas` (`nfs`/`smb`), `vault`, `media-*`, and `reverse-proxy` admin surfaces.
4. **Two-Stage Evolution (Post-Reinstall Wave — Detailed Plan Deferred)**:
   - Scheduled for the **post-reinstall `ops` / `management` / `harness` wave** once the core server reinstall is stable; the detailed plan will be refined at that time.
   - **Stage 1 (Initial Rollout)**: Gateway + `DOZZLE_ENABLE_MCP=true` + `homelab-debug` accessed by local IDE agents over **Tailscale + SSH forced-command (`agent-ro`)** *(locked)*.
   - **Stage 2 (Planned Evolution)**: Make `harness` evolvable to host **continuous/autonomous agents** (tentatively **`OpenCode`** or similar) and hold **persistent knowledge / "second brain" data** alongside the same read-only MCP/CLI boundary + webhook alerts.
   - **Persistence Note**: Stage 1 starts **Tier A (Stateless, `nas: null`)**; when adding persistent "second brain" data in Stage 2, revisit the `nas: null` vs scoped Tier B/C storage boundary in the dedicated post-reinstall plan.
