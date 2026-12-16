# Phase 2: Documentation & README Overhaul

**Goal**: Run directly **after Phase 0 (folder cleanup) and Phase 1 (dependency bumps, Debian 13.8 + Proxmox 9 clean reinstall, Dozzle swap)** to rewrite the root `README.md` and every drifted sub-README so documentation matches the real upgraded architecture using the layout/template you provide.

---

## 1. Documentation Targets & Audited Drift Checklist

| File | Known Drift / Updates Required |
|---|---|
| `README.md` (root) | Replace legacy Plex/Portainer/Overserr references and old TODOs with the real Proxmox 9 + Debian 13.8 + Jellyfin 12.4 + Dozzle + `apps/cloud` + Phase 3–6 architecture using your target layout, and link the `docs/` architecture docs ([network-and-ports.md](../../docs/network-and-ports.md), [authentication-and-sso.md](../../docs/authentication-and-sso.md), [persistence-and-backups.md](../../docs/persistence-and-backups.md), [bootstrap-and-recovery.md](../../docs/bootstrap-and-recovery.md), [dns-and-tls.md](../../docs/dns-and-tls.md)). |
| `preseed/README.md` | Align with Debian `13.8.0 (trixie)`, updated preseed template, and control-container workflow. |
| `iac/README.md` | Align with Proxmox VE 9 playbooks, Packer Alpine `3.25.0` templates (`9000` / `9001`), Terraform explicit `vm_id`, and `4-3.setup_vms.sh` flow. |
| `src/README.md` | Align with actual `src/app-bootstrap/` (`backup_restore.sh`, `execute_sql.sh`, `parse_file.sh`, `trust_certificate.sh`), `src/environment/`, and `src/utils/` helpers. |
| `apps/dns/README.md` | Update Unbound docs from `mvance/unbound` to **`madnuttah/unbound-docker`** + AdGuard Home v1.0.2. |
| `apps/management/README.md` | Replace Portainer docs with **Dozzle (+ MCP)** + Homarr v2 + Phase 5 observability/watchers roadmap. |
| `apps/media-server/README.md` | Update Jellyfin 12.4 + `Buco7854/jellyfin-plugin-sso` + Seerr v3.5.2 + Yamtrack + frozen Plex note *(and add the **Smart TV Moonfin install guide** placeholder/section finished in Phase 3A)*. |
| `apps/cloud/README.md` | Document unified `apps/cloud` (`INTERN` VLAN 32): Nextcloud 35 + Collabora Online + Immich v3.4.2 + `/data/backups/intern/cloud`. |
| `apps/{vpn,home-automation,harness,ops,sandbox,personal,sharing,nas}/README.md` | Standardize setup, auth mode (`Authelia OIDC` / `ForwardAuth`), persistence tier (`Tier A/B/C`), and activation status (`Active` / `Planned` / `Future`). |

---

## 2. Execution Notes

1. Wait for your preferred **README layout/template** ([questions-and-decisions.md](questions-and-decisions.md) `Q1`) before generating the rewritten docs.
2. Verify every documented command, file path, script flag, and port matches the live Phase 1 codebase (`Code Over Docs` check).
3. Ensure all updated Markdown files keep LF line endings and valid relative links.
4. **Documentation Style**: Maintain a professional, concise, factual tone across all docs (`README.md`, `docs/*.md`, sub-READMEs); avoid conversational filler, hype adjectives, and marketing catchphrases.
