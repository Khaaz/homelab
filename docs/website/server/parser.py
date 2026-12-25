#!/usr/bin/env python3
"""Top-level orchestrator collecting structured homelab documentation data.

Never reads secret or generated files (.env, .env.generated, local.env,
global-config.toml, global-config.generated.toml, users-config.toml).
"""
from __future__ import annotations

import datetime
import json
import sys
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

SERVER_DIR = Path(__file__).resolve().parent
if str(SERVER_DIR) not in sys.path:
    sys.path.insert(0, str(SERVER_DIR))

from parsers.compose import (  # noqa: E402
    _classify_role,
    _classify_vm_type,
    _clean_vm_description,
    _extract_restore_hooks,
    _infer_repo_url,
    _resolve_icon_url,
    _split_image,
    parse_compose_file,
)
from parsers.infra import (  # noqa: E402
    _resolve_net_label,
    parse_global_config,
    parse_nftables,
    parse_proxmox_interfaces,
    parse_proxmox_yml,
)
from parsers.network import (  # noqa: E402
    parse_authelia_oidc_clients,
    parse_dns_aliases,
    parse_homer_icons,
    parse_swag_routes,
)
from parsers.storage import (  # noqa: E402
    _read_markdown_file,
    _read_vm_docs,
    parse_backup_cron,
    parse_nas_exports,
)
from parsers.utils import (  # noqa: E402
    BRIDGE_TO_ZONE,
    SKIP_APP_DIRS,
    parse_env_file,
)

def collect_homelab_data(repo_root: Path) -> Dict[str, Any]:
    repo_root = Path(repo_root).resolve()
    apps_dir = repo_root / "apps"

    global_cfg = parse_global_config(repo_root)
    global_section = global_cfg.get("global", {})
    infra_section = global_cfg.get("infra", {})

    internal_domain = str(global_section.get("INTERNAL_DOMAIN", "l.ab"))
    external_domain = str(global_section.get("EXTERNAL_DOMAIN", "example.com"))
    host_lan_ip = str(infra_section.get("IP_SERVER", "192.168.1.200"))

    # Pre-merge global safe defaults for interpolation across templates
    global_env: Dict[str, str] = {
        "INTERNAL_DOMAIN": internal_domain,
        "EXTERNAL_DOMAIN": external_domain,
        "HOST_LAN_IP": host_lan_ip,
    }
    vm_env_maps: Dict[str, Dict[str, str]] = {}
    # Also keep local.env.default separate so local dev ports never override Proxmox 7007
    vm_local_env_maps: Dict[str, Dict[str, str]] = {}
    for d in sorted(apps_dir.iterdir()):
        if not d.is_dir() or d.name in SKIP_APP_DIRS or d.name.startswith("."):
            continue
        merged: Dict[str, str] = {}
        for fname in ("networking.env.default", ".env.default"):
            merged.update(parse_env_file(d / "config" / fname))
        vm_env_maps[d.name] = merged
        vm_local_env_maps[d.name] = parse_env_file(d / "config" / "local.env.default")
        for k, v in merged.items():
            if k.startswith(("PORT_", "LOCAL_SUBNET")) or k.endswith("_DOCKER_SUBNET"):
                global_env.setdefault(k, v)
    global_env.setdefault("DOZZLE_AGENT_PORT", "7007")

    proxmox_net = parse_proxmox_interfaces(repo_root)
    homer_icons = parse_homer_icons(repo_root)
    dns_aliases = parse_dns_aliases(repo_root)
    swag_routes, swag_disabled = parse_swag_routes(repo_root, global_env, dns_aliases)
    authelia_oidc = parse_authelia_oidc_clients(repo_root)

    # Pass 1: discover all VMs from apps/*/infra/proxmox.yml and build IP map
    raw_vms: Dict[str, Dict[str, Any]] = {}
    ip_to_vm: Dict[str, str] = {host_lan_ip: "proxmox-host"}
    vm_primary_ip: Dict[str, str] = {}

    for d in sorted(apps_dir.iterdir()):
        if not d.is_dir() or d.name in SKIP_APP_DIRS or d.name.startswith("."):
            continue
        pm_path = d / "infra" / "proxmox.yml"
        if not pm_path.is_file():
            continue
        pm = parse_proxmox_yml(pm_path)
        vm_name = d.name
        raw_vms[vm_name] = pm

        all_ips: List[Dict[str, Any]] = []
        for nic in pm["nics"]:
            bridge = nic.get("bridge", "")
            if nic.get("trunks"):
                for tr in nic["trunks"]:
                    ipv4 = tr.get("ipv4") or ""
                    ip_only = ipv4.split("/")[0] if ipv4 else ""
                    vid = tr.get("id")
                    zone = proxmox_net["vlans"].get(vid, f"vlan-{vid}")
                    if ip_only:
                        ip_to_vm.setdefault(ip_only, vm_name)
                    all_ips.append({
                        "bridge": bridge,
                        "vlan": vid,
                        "zone": zone,
                        "ipv4": ipv4,
                        "ip": ip_only,
                        "gateway": tr.get("gateway"),
                    })
            else:
                ipv4 = nic.get("ipv4") or ""
                ip_only = ipv4.split("/")[0] if ipv4 else ""
                vid = nic.get("vlan")
                zone = proxmox_net["vlans"].get(vid, f"vlan-{vid}") if vid else BRIDGE_TO_ZONE.get(bridge, bridge)
                if ip_only:
                    ip_to_vm.setdefault(ip_only, vm_name)
                all_ips.append({
                    "bridge": bridge,
                    "vlan": vid,
                    "zone": zone,
                    "ipv4": ipv4,
                    "ip": ip_only,
                    "gateway": nic.get("gateway"),
                })
        pm["_flat_ips"] = all_ips
        if all_ips and all_ips[0]["ip"]:
            vm_primary_ip[vm_name] = all_ips[0]["ip"]

    # Parse host DNAT target labels
    for dr in proxmox_net["dnat_rules"]:
        target_ip = dr["destination"].split(":")[0]
        dr["target_vm"] = ip_to_vm.get(target_ip, target_ip)

    # Parse router firewalls (firewall-gw, firewall-mgmt, firewall-srv)
    router_firewalls: Dict[str, Dict[str, Any]] = {}
    for fw_name in ("firewall-gw", "firewall-mgmt", "firewall-srv"):
        fw_path = apps_dir / fw_name / "infra" / "nftable.conf"
        router_firewalls[fw_name] = parse_nftables(fw_path, ip_to_vm)

    # Build lookup of LAN/External DNAT rules forwarded by firewall-gw to (vm, port)
    gw_dnat_lookup: Dict[Tuple[str, str], List[Dict[str, Any]]] = {}
    for dr in router_firewalls.get("firewall-gw", {}).get("dnat_rules", []):
        to_ip, _, to_port = dr["dnat_to"].partition(":")
        target_vm = ip_to_vm.get(to_ip)
        if not target_vm:
            continue
        for p in dr["ports"]:
            if not to_port and "-" in p:
                gw_dnat_lookup.setdefault((target_vm, p), []).append(dr)
            else:
                gw_dnat_lookup.setdefault((target_vm, to_port or p), []).append(dr)

    # Cross-VM forward lookup from firewall-srv & firewall-mgmt
    cross_vm_ports: Dict[Tuple[str, str], List[Dict[str, str]]] = {}
    for fw_name in ("firewall-srv", "firewall-mgmt"):
        for fr in router_firewalls.get(fw_name, {}).get("forward_rules", []):
            if fr["action"] != "accept":
                continue
            for d_lbl in fr["dest_labels"]:
                for p in fr["ports"]:
                    if p == "all":
                        continue
                    cross_vm_ports.setdefault((d_lbl, p), []).append({
                        "firewall": fw_name,
                        "sources": ", ".join(fr["source_labels"]),
                        "proto": fr["proto"],
                        "comment": fr["comment"],
                    })

    # Parse NAS exports
    nas_exports = parse_nas_exports(repo_root, ip_to_vm)

    # Pass 2: assemble complete VM records
    vms: List[Dict[str, Any]] = []
    all_backup_jobs: List[Dict[str, Any]] = []
    all_nas_mounts: List[Dict[str, Any]] = []

    for vm_name, pm in sorted(raw_vms.items(), key=lambda kv: (kv[1]["order_tier"], kv[1]["vm_id"] or 999, kv[0])):
        vm_dir = apps_dir / vm_name
        vm_cfg = global_cfg.get(vm_name, {})
        enabled = bool(vm_cfg.get("enabled", False))
        backup_enabled = vm_cfg.get("BACKUP_ENABLED")
        if isinstance(backup_enabled, str):
            backup_enabled = backup_enabled.lower() == "true"

        vm_env = dict(global_env)
        vm_env.update(vm_env_maps.get(vm_name, {}))
        vm_env.setdefault("INTERNAL_DOMAIN", internal_domain)
        vm_env.setdefault("EXTERNAL_DOMAIN", external_domain)

        doc_meta = _read_vm_docs(vm_dir)
        vm_readme_raw = _read_markdown_file(
            vm_dir / "README.md", f"apps/{vm_name}/README.md", vm_name
        )
        vm_readme: Optional[Dict[str, Any]] = None
        if vm_readme_raw:
            raw_txt = vm_readme_raw["content"]
            vm_readme = {
                **vm_readme_raw,
                "bytes": len(raw_txt.encode("utf-8")),
                "is_stub": len(raw_txt.strip()) < 150,
            }
        nft = parse_nftables(vm_dir / "infra" / "nftable.conf", ip_to_vm)

        # Parse docker compose files
        compose_dir = vm_dir / "src" / "docker-compose"
        docker_networks: List[Dict[str, Any]] = []
        raw_services: Dict[str, Dict[str, Any]] = {}
        disabled_compose: List[str] = []

        if compose_dir.is_dir():
            for cf in sorted(compose_dir.iterdir()):
                if cf.name.endswith(".disabled"):
                    disabled_compose.append(cf.name)
                elif cf.name.endswith(".yml"):
                    nets, svcs = parse_compose_file(cf, vm_env, is_override=False)
                    for n in nets:
                        if n not in docker_networks:
                            docker_networks.append(n)
                    raw_services.update(svcs)
            for cf in sorted(compose_dir.iterdir()):
                if cf.name.endswith(".yml.override"):
                    _, ov_svcs = parse_compose_file(cf, vm_env, is_override=True)
                    for sname, ov in ov_svcs.items():
                        if sname in raw_services:
                            for dev in ov.get("devices", []):
                                if dev not in raw_services[sname]["devices"]:
                                    raw_services[sname]["devices"].append(dev)
                            for p in ov.get("ports", []):
                                raw_services[sname]["ports"].append(p)

        # Collect restore hooks & parent service ports (e.g. gluetun -> qbittorrent)
        restore_hooks: List[Dict[str, str]] = []
        for sname, svc in raw_services.items():
            restore_hooks.extend(_extract_restore_hooks(svc.get("_command_text", "")))
            if svc.get("network_mode", "") and svc["network_mode"].startswith("service:"):
                parent = svc["network_mode"].split(":", 1)[1].strip()
                if parent in raw_services:
                    svc["shared_net_parent"] = parent
                    parent_ip = raw_services[parent].get("docker_ip")
                    svc["docker_ip"] = f"via {parent} ({parent_ip})" if parent_ip else f"via {parent}"
                    # Move matching UI port onto child service reference
                    for p in raw_services[parent]["ports"]:
                        ev = (p.get("env_var") or "").lower()
                        if sname.lower() in ev or sname.lower() in (p.get("comment") or "").lower():
                            p_copy = dict(p)
                            p_copy["via_container"] = parent
                            svc["ports"].append(p_copy)
                            p["forwarded_for"] = sname

        # Build enriched service objects
        services_out: List[Dict[str, Any]] = []
        vm_routes = [r for r in swag_routes if r["target_vm"] == vm_name]
        vm_has_persistent_data = False
        vm_devices: List[str] = []

        for sname, svc in raw_services.items():
            img = svc.get("image") or ""
            reg, img_name, tag = _split_image(img)
            meta = svc["meta"]
            display_name = meta.get("name") or sname.replace("-", " ").title()
            role = _classify_role(sname, img, meta.get("role"), bool(svc["build"]))
            repo_url = meta.get("repo") or _infer_repo_url(img)
            icon_url = _resolve_icon_url(meta.get("icon"), sname, display_name, homer_icons)

            for dev in svc["devices"]:
                if dev not in vm_devices:
                    vm_devices.append(dev)
            for vol in svc["volumes"]:
                if "/mnt/data" in vol or "${DATA_FOLDER}" in vol:
                    vm_has_persistent_data = True

            # Match SWAG routes by upstream port, container port + matching name, or service name
            matched_routes: List[Dict[str, Any]] = []
            host_ports = [str(p["host_port"]) for p in svc["ports"] if p.get("host_port")]
            container_ports = [str(p["container_port"]) for p in svc["ports"] if p.get("container_port")]
            forwarded_ports = [str(p["host_port"]) for p in svc["ports"] if p.get("forwarded_for")]
            for r in vm_routes:
                if r["upstream_app"] and r["upstream_app"] == sname:
                    matched_routes.append(r)
                elif r["upstream_port"] and r["upstream_port"] in host_ports and r["upstream_port"] not in forwarded_ports:
                    matched_routes.append(r)
                elif r["upstream_port"] and r["upstream_port"] in container_ports and r["upstream_app"] == sname:
                    matched_routes.append(r)
                elif sname == "traefik" and r["file"].startswith("sandbox."):
                    matched_routes.append(r)

            # Match direct LAN/external DNAT rules on firewall-gw
            direct_dnat: List[Dict[str, Any]] = []
            for p in svc["ports"]:
                hp = str(p.get("host_port") or "")
                if hp and (vm_name, hp) in gw_dnat_lookup:
                    for dr in gw_dnat_lookup[(vm_name, hp)]:
                        direct_dnat.append({
                            "port": hp,
                            "proto": p["protocol"],
                            "sources": dr["source_labels"],
                            "raw_sources": dr["sources"],
                            "comment": dr["comment"],
                        })
                # Also detect range DNATs like 32410-32414
                if hp == "8096":
                    pass

            # Match cross-VM firewall allows (firewall-srv / firewall-mgmt)
            cross_allows: List[Dict[str, str]] = []
            for hp in host_ports:
                if (vm_name, hp) in cross_vm_ports:
                    cross_allows.extend(cross_vm_ports[(vm_name, hp)])

            # Compute Auth Gate
            oidc_key = sname.lower()
            if oidc_key == "immich-server":
                oidc_key = "immich"
            has_oidc = oidc_key in authelia_oidc
            has_fwd_auth = any(r["forward_auth"] for r in matched_routes)
            if sname == "authelia":
                auth_gate = "Authelia Portal"
            elif has_oidc and has_fwd_auth:
                auth_gate = "OIDC + ForwardAuth"
            elif has_oidc:
                auth_gate = "Native OIDC"
            elif has_fwd_auth:
                auth_gate = "Authelia ForwardAuth"
            elif sname == "adguard":
                auth_gate = "ForwardAuth (DNS open)"
            elif sname == "traefik":
                auth_gate = "Via SWAG ForwardAuth"
            elif role in ("agent",):
                auth_gate = "Internal Only (mgmt)"
            elif matched_routes:
                auth_gate = "No Auth Gate"
            else:
                auth_gate = "Internal Only"

            # Compute domain lists & scope (internal / external / both / none)
            internal_domains = sorted({h for r in matched_routes if r["scope"] == "internal" for h in r["hostnames"]})
            external_domains = sorted({h for r in matched_routes if r["scope"] == "external" for h in r["hostnames"]})
            if internal_domains and external_domains:
                domain_scope = "both"
            elif external_domains:
                domain_scope = "external"
            elif internal_domains:
                domain_scope = "internal"
            else:
                domain_scope = "none"

            has_ui = (
                bool(matched_routes)
                or any(
                    str(p.get("env_var") or "").startswith("PORT_UI_") and not p.get("forwarded_for")
                    for p in svc["ports"]
                )
                or sname in ("dashboard", "traefik", "adguard", "authelia", "ddns-updater")
            )

            # Compute Exposure Level (highest exposure wins)
            has_ext_route = bool(external_domains)
            has_int_route = bool(internal_domains)
            has_lan_dnat = any("lan" in d["sources"] or "192.168.1.0/24" in d["raw_sources"] for d in direct_dnat)
            has_ext_dnat = any(
                s in ("eth0", "any") or s.startswith("!")
                for d in direct_dnat
                for s in d["raw_sources"]
            )

            if has_ext_route or has_ext_dnat:
                exposure = "external"
            elif has_lan_dnat:
                exposure = "lan"
            elif has_int_route:
                exposure = "internal_https"
            elif cross_allows:
                exposure = "cross_vm"
            else:
                exposure = "docker_only"

            services_out.append({
                "service": sname,
                "name": display_name,
                "container_name": svc["container_name"],
                "description": meta.get("description") or "",
                "category": meta.get("category") or "",
                "role": role,
                "has_ui": has_ui,
                "repo_url": repo_url,
                "icon_url": icon_url,
                "image": img,
                "image_registry": reg,
                "image_name": img_name,
                "image_tag": tag,
                "build": svc["build"],
                "source_file": svc["source_file"],
                "network_mode": svc.get("network_mode"),
                "networks": svc["networks"],
                "docker_ip": svc.get("docker_ip"),
                "ports": svc["ports"],
                "devices": svc["devices"],
                "cap_add": svc["cap_add"],
                "depends_on": svc["depends_on"],
                "routes": matched_routes,
                "domains": {"internal": internal_domains, "external": external_domains},
                "domain_scope": domain_scope,
                "direct_dnat": direct_dnat,
                "cross_vm_allows": cross_allows,
                "has_oidc": has_oidc,
                "auth_gate": auth_gate,
                "exposure": exposure,
            })

        # Sort services: apps first, then databases, backup, sidecar, agent, build, init
        role_order = {"app": 0, "database": 1, "backup": 2, "sidecar": 3, "agent": 4, "build": 5, "init": 6}
        services_out.sort(key=lambda s: (role_order.get(s["role"], 9), s["name"].lower()))

        # Parse backup jobs for this VM
        cron_path = vm_dir / "apps" / "backup" / "_setup" / "bash" / "start_cron.sh"
        vm_backup_jobs = parse_backup_cron(cron_path)
        backup_container = next((s["container_name"] for s in services_out if s["role"] == "backup"), None)

        # Cross-reference restore hooks (covers stacks like media-server where start_cron.sh isn't committed)
        existing_apps = {j["app"] for j in vm_backup_jobs}
        for rh in restore_hooks:
            if rh["app"] not in existing_apps:
                vm_backup_jobs.append({
                    "app": rh["app"],
                    "type": rh["type"],
                    "source": rh["source"],
                    "schedule": "configured in backup container",
                    "cadence": "Scheduled (cron)",
                    "retention": 4,
                    "comment": f"Auto-restore hook in compose ({rh['type']})",
                    "from_cron": False,
                })
                existing_apps.add(rh["app"])

        for bj in vm_backup_jobs:
            bj["vm"] = vm_name
            bj["vm_enabled"] = enabled
            bj["backup_container"] = backup_container
            bj["backup_enabled"] = True if backup_enabled is None and backup_container else bool(backup_enabled)
            bj["has_restore_hook"] = any(rh["app"] == bj["app"] for rh in restore_hooks)
            bj["destination"] = next(
                (m["mount_path"] + "/" + bj["app"] for m in pm["nas"] if "backup" in str(m.get("nfs_export", ""))),
                f"/mnt/backups/{bj['app']}",
            )
            all_backup_jobs.append(bj)

        # Collect NAS mounts
        for m in pm["nas"]:
            all_nas_mounts.append({
                "vm": vm_name,
                "vm_enabled": enabled,
                "server_ip": m.get("ip"),
                "server_vm": ip_to_vm.get(m.get("ip", ""), m.get("ip")),
                "nfs_export": m.get("nfs_export"),
                "mount_path": m.get("mount_path"),
            })

        # Compute persistence tiers
        tiers: List[str] = ["A"]
        if any("backup" not in str(m.get("nfs_export", "")) for m in pm["nas"]) or vm_has_persistent_data:
            tiers.append("B")
        if vm_name == "nas":
            tiers = ["B"]
        if vm_backup_jobs or backup_container:
            tiers.append("C")

        # Enrich routes with resolved destination labels
        enriched_routes: List[Dict[str, Any]] = []
        for rt in pm["config"]["routes"]:
            net = rt.get("network", "")
            via = rt.get("via", "")
            enriched_routes.append({
                "network": net,
                "network_label": _resolve_net_label(net, ip_to_vm),
                "via": via,
                "via_vm": ip_to_vm.get(via, via),
                "comment": rt.get("comment") or "",
            })

        # Enrich infra components from docs/meta.json for non-Docker VMs
        infra_components: List[Dict[str, Any]] = []
        for comp in doc_meta.get("components", []):
            icon_spec = comp.get("icon")
            infra_components.append({
                "name": comp.get("name", ""),
                "description": comp.get("description", ""),
                "category": comp.get("category", ""),
                "repo_url": comp.get("repo"),
                "icon_url": _resolve_icon_url(icon_spec, comp.get("name", ""), comp.get("name", ""), homer_icons),
            })

        primary_zone = pm["_flat_ips"][0]["zone"] if pm["_flat_ips"] else ""
        primary_bridge = pm["_flat_ips"][0]["bridge"] if pm["_flat_ips"] else ""
        vm_bridges: List[str] = []
        for nic_i in pm["_flat_ips"]:
            bname = nic_i.get("bridge")
            if bname and bname not in vm_bridges:
                vm_bridges.append(bname)
        vm_type = _classify_vm_type(vm_name, pm, doc_meta)
        vm_description = _clean_vm_description(vm_name, doc_meta, vm_readme, services_out)

        vms.append({
            "name": vm_name,
            "vm_id": pm["vm_id"],
            "order_tier": pm["order_tier"],
            "vm_type": vm_type,
            "bridges": vm_bridges,
            "enabled": enabled,
            "kernel": pm["kernel"],
            "docker": pm["config"]["docker"],
            "router": pm["config"]["router"],
            "specs": pm["specs"],
            "description": vm_description,
            "category": doc_meta.get("category", "Infrastructure" if not pm["config"]["docker"] else "Applications"),
            "icon_url": _resolve_icon_url(doc_meta.get("icon"), vm_name, vm_name, homer_icons),
            "primary_ip": vm_primary_ip.get(vm_name),
            "primary_zone": primary_zone,
            "primary_bridge": primary_bridge,
            "interfaces": pm["_flat_ips"],
            "routes": enriched_routes,
            "dns_servers": pm["config"]["dns_servers"],
            "docker_networks": docker_networks,
            "services": services_out,
            "infra_components": infra_components,
            "swag_routes": vm_routes,
            "disabled_compose": disabled_compose,
            "nftables": nft,
            "nas_mounts": pm["nas"],
            "backup_enabled": bool(backup_enabled) if backup_enabled is not None else bool(backup_container),
            "backup_container": backup_container,
            "backup_jobs": vm_backup_jobs,
            "persistence_tiers": sorted(set(tiers)),
            "devices": vm_devices,
            "pci_devices": [d.get("mapping") or d.get("id") for d in pm["specs"].get("pci_devices", []) if isinstance(d, dict)],
            "local_agent_port": vm_local_env_maps.get(vm_name, {}).get("DOZZLE_AGENT_PORT"),
            "readme": vm_readme,
        })

    # Attach active mounts to NAS exports
    for exp in nas_exports["nfs"]:
        exp["mounted_by"] = [
            {"vm": m["vm"], "mount_path": m["mount_path"], "vm_enabled": m["vm_enabled"]}
            for m in all_nas_mounts
            if m["nfs_export"] == exp["relative_export"]
        ]

    # Build consolidated inter-VM firewall traffic list
    firewall_traffic: List[Dict[str, Any]] = []
    for fw_name, fw in router_firewalls.items():
        for dr in fw["dnat_rules"]:
            firewall_traffic.append({
                "firewall": fw_name,
                "type": "DNAT",
                "action": "dnat",
                "sources": dr["source_labels"],
                "raw_sources": dr["sources"],
                "dests": [dr["target_vm"]],
                "raw_dests": [dr["dnat_to"]],
                "proto": dr["proto"],
                "ports": dr["ports"],
                "comment": dr["comment"],
            })
        for fr in fw["forward_rules"]:
            firewall_traffic.append({
                "firewall": fw_name,
                "type": "FORWARD",
                "action": fr["action"],
                "sources": fr["source_labels"],
                "raw_sources": fr["sources"],
                "dests": fr["dest_labels"],
                "raw_dests": fr["dests"],
                "proto": fr["proto"],
                "ports": fr["ports"],
                "comment": fr["comment"],
            })

    # Parse root README.md and all docs/*.md guides
    root_readme = _read_markdown_file(repo_root / "README.md", "README.md", "Homelab")
    docs_dir = repo_root / "docs"
    docs_pages: List[Dict[str, Any]] = []
    if docs_dir.is_dir():
        for md_path in sorted(docs_dir.glob("*.md")):
            if not md_path.is_file():
                continue
            parsed = _read_markdown_file(
                md_path, f"docs/{md_path.name}", md_path.stem.replace("-", " ").title()
            )
            if parsed:
                docs_pages.append({
                    "slug": md_path.stem,
                    "filename": md_path.name,
                    **parsed,
                })

    # Summary stats
    active_vms = [v for v in vms if v["enabled"]]
    active_app_services = [
        s for v in active_vms for s in v["services"] if s["role"] == "app"
    ]
    external_services = [
        s for v in active_vms for s in v["services"] if s["exposure"] == "external"
    ]

    return {
        "generated_at": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "repo_url": "https://github.com/Khaaz/homelab",
        "domains": {
            "internal": internal_domain,
            "external": external_domain,
            "host_lan_ip": host_lan_ip,
        },
        "summary": {
            "total_vms": len(vms),
            "active_vms": len(active_vms),
            "planned_vms": len(vms) - len(active_vms),
            "active_vcpu": sum(v["specs"]["cores"] for v in active_vms),
            "active_ram_mb": sum(v["specs"]["ram_size"] for v in active_vms),
            "active_disk_gb": sum(v["specs"]["disk_size"] for v in active_vms),
            "active_services": len(active_app_services),
            "total_containers": sum(len(v["services"]) for v in active_vms),
            "external_services": len(external_services),
            "swag_routes": len(swag_routes),
            "nas_exports": len(nas_exports["nfs"]) + len(nas_exports["samba"]),
            "backup_jobs": len(all_backup_jobs),
            "docs_pages": len(docs_pages),
        },
        "readme": root_readme,
        "docs_pages": docs_pages,
        "proxmox": proxmox_net,
        "vms": vms,
        "swag_routes": swag_routes,
        "swag_disabled": swag_disabled,
        "authelia_oidc": authelia_oidc,
        "firewall_traffic": firewall_traffic,
        "nas_exports": nas_exports,
        "nas_mounts": all_nas_mounts,
        "backup_jobs": all_backup_jobs,
    }


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[3]
    print(json.dumps(collect_homelab_data(root), indent=2))
