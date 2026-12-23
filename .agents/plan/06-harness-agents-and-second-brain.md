# 06: `apps/harness` — Agent Gateway, Long-Lasting Agents & Second Brain

**Goal**: Enable **`apps/harness`** (`4c / 8GB / 40GB`, `JAIL` VLAN `33`) in three stages: start with a strictly isolated read-only **Agent Gateway** (Dozzle MCP + `homelab-debug`), evolve into **long-lasting autonomous agents**, and later add a persistent **"second brain"** knowledge store and personal assistant.

---

## 1. VM & Directory Structure (`apps/harness/`)

- `apps/harness/infra/proxmox.yml`: `order_tier: 3`, `kernel: "virt"`, `docker: true`, `vmbr3` VLAN `33` (`JAIL`), `4` cores, `8192` MB RAM, `40` GB disk.
- `apps/harness/src/docker-compose/_base.yml`: `harness` bridge network + `dozzle-agent` (`:7007`).
- `apps/harness/src/docker-compose/gateway.yml`: Read-only MCP/auth gateway forwarding `/api/mcp` from authorized clients to Dozzle on `management`, plus optional read-only repo worktree mount for context.
- `apps/harness/infra/init.sh`: Create restricted `agent-ro` account, install `/usr/local/bin/homelab-debug` (`ps`, `logs`, `stats`, `health`), and apply sysctl/inotify limits.
- `apps/harness/config/`: `app-config.template.toml` (generating `HARNESS_AGENT_SSH_PUBKEY` and optional gateway auth token), `.env.*`, `local.env.*`, `networking.env.*`.
- `apps/harness/infra/`: `app-infra.template.toml`, `local.env.*`.
- `apps/harness/README.md`: Security boundaries plus local IDE connection instructions (MCP URL / SSH config).
- Register `HRS_IP` across `config/global-config.*.toml`, `source_apps_ip.sh`, `source_vms_ip.sh`, `management/compose.sh`, `reverse-proxy/compose.sh`, `unbound.conf`, and VM setup scripts.

---

## 2. Strict JAIL Security Boundary (`apps/harness/infra/nftable.conf`)

- **Allow Inbound**:
  - SSH (`22`) from `jump` (human admin) and from approved LAN/Tailscale IDE client (to `agent-ro` forced command only).
  - Monitoring (`7007`) from `management`.
  - SWAG DMZ (`10.10.31.10`) if exposing `/api/mcp` internally behind auth.
- **Allow Outbound**:
  - Dozzle MCP on `management` only (`<management>:<dozzle_port>`).
  - DNS (`53`) and HTTPS (`443`) to internet (LLM APIs, GitHub, package registries).
  - Optional webhook POST to `management` central notification hub ([05-management-monitoring-and-notifications.md](05-management-monitoring-and-notifications.md)).
- **Explicitly Block**: `jump`, Proxmox host (`192.168.1.200`), LAN (`192.168.1.0/24`), `MGMT` admin ports (`10.10.2.0/24`), `nas` (NFS/SMB), `media-*`, `cloud`, `home-automation`, and `reverse-proxy` admin surfaces.

---

## 3. Three-Stage Evolution

### Stage 1 — Read-Only Agent & Debug Gateway (Tier A, `nas: null`)
- **Dozzle Native MCP (`DOZZLE_ENABLE_MCP=true`)**: `management` restricts `/api/mcp` solely to `apps/harness`, exposing read-only tools (`list_hosts`, `list_containers`, `get_container_logs`, `search_container_logs`, `get_container_stats`).
- **SSH Forced-Command Debug CLI (`agent-ro`)**: `authorized_keys` uses `command="/usr/local/bin/homelab-debug",no-port-forwarding,no-pty` (no interactive shell, no `docker exec`, no reading `.env`/secrets, no restarts). Accessed over **Tailscale** by local IDE agents (e.g., Antigravity).

### Stage 2 — Long-Lasting Autonomous Agents
- Host always-on / scheduled autonomous agent runtime (e.g., `OpenCode` or similar) inside the same `JAIL` boundary.
- Primary jobs: continuous log/health triage via Dozzle MCP + `homelab-debug`, anomaly summaries, and proactive alerts routed to the centralized notification hub (`Q8`).
- Keep write/deploy access separated (`jump` stays human-only; `ops` handles only allowlisted redeploys).

### Stage 3 — Persistent "Second Brain" & Personal Assistant *(Later)*
- Extend `apps/harness` to host a persistent knowledge base ("second brain") and long-term personal assistant capabilities integrated with notifications, tasks, notes, and homelab context.
- **Persistence decision deferred to Stage 3**: Stage 1 starts stateless (**Tier A**, `nas: null`). Before introducing persistent second-brain data, explicitly define the scoped Tier B/C storage and backup boundary (keeping `JAIL` isolated from unrelated NAS exports).
