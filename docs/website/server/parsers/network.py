"""Parsers for Homer icons, Unbound DNS aliases, SWAG routes, and Authelia OIDC clients."""
from __future__ import annotations

import re
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

from .utils import _interpolate, _read_text, _strip_quotes

def parse_homer_icons(repo_root: Path) -> Dict[str, str]:
    path = repo_root / "apps" / "reverse-proxy" / "apps" / "homer" / "_setup" / "templates" / "config.yml"
    icons: Dict[str, str] = {}
    if not path.is_file():
        return icons
    cur_name = ""
    cur_logo = ""
    cur_sub = ""
    for raw in _read_text(path).splitlines():
        stripped = raw.strip()
        if stripped.startswith("#"):
            continue
        m_n = re.match(r"^-\s*name:\s*(.+)$", stripped)
        if m_n:
            if cur_logo:
                for key in (cur_name, cur_sub):
                    if key:
                        icons[key.lower()] = cur_logo
            cur_name = _strip_quotes(m_n.group(1))
            cur_logo = ""
            cur_sub = ""
        elif stripped.startswith("logo:"):
            cur_logo = _strip_quotes(stripped.split(":", 1)[1])
        elif stripped.startswith("subtitle:"):
            cur_sub = _strip_quotes(stripped.split(":", 1)[1])
    if cur_logo:
        for key in (cur_name, cur_sub):
            if key:
                icons[key.lower()] = cur_logo
    return icons


def parse_dns_aliases(repo_root: Path) -> Dict[str, str]:
    """Return mapping like {'ms.srv': 'media-server', 'mm.srv': 'media-management'}."""
    source_sh = repo_root / "apps" / "dns" / "src" / "source_apps_ip.sh"
    var_to_vm: Dict[str, str] = {}
    if source_sh.is_file():
        for m in re.finditer(r"source_app_ip\s+([a-z0-9-]+)\s+", _read_text(source_sh)):
            vm = m.group(1)
            var_to_vm[vm.upper().replace("-", "_") + "_IP"] = vm

    # Short aliases used in unbound.conf
    short_vars = {
        "CLD_IP": "cloud",
        "DNS_IP": "dns",
        "FW_GW_IP": "firewall-gw",
        "FW_MGMT_IP": "firewall-mgmt",
        "FW_SRV_IP": "firewall-srv",
        "HA_IP": "home-automation",
        "HRS_IP": "harness",
        "JMP_IP": "jump",
        "MGMT_IP": "management",
        "MM_IP": "media-management",
        "MS_IP": "media-server",
        "NAS_IP": "nas",
        "OPS_IP": "ops",
        "PRS_IP": "personal",
        "RP_IP": "reverse-proxy",
        "SBX_IP": "sandbox",
        "SHR_IP": "sharing",
        "VPN_IP": "vpn",
    }
    var_to_vm.update(short_vars)

    aliases: Dict[str, str] = {
        "dashboard": "reverse-proxy",
    }
    unbound_path = repo_root / "apps" / "dns" / "apps" / "unbound" / "_setup" / "templates" / "unbound.conf"
    if unbound_path.is_file():
        for raw in _read_text(unbound_path).splitlines():
            stripped = raw.strip()
            if stripped.startswith("#"):
                continue
            m = re.search(
                r'local-data:\s*"([a-z0-9.-]+)\.\$\{INTERNAL_DOMAIN\}\.\s+IN\s+A\s+\$\{([A-Z0-9_]+)\}"',
                stripped,
            )
            if m and m.group(2) in var_to_vm:
                aliases[m.group(1)] = var_to_vm[m.group(2)]
    return aliases


def parse_swag_routes(
    repo_root: Path,
    global_env: Dict[str, str],
    dns_aliases: Dict[str, str],
) -> Tuple[List[Dict[str, Any]], List[str]]:
    routes: List[Dict[str, Any]] = []
    disabled: List[str] = []
    proxy_dir = repo_root / "apps" / "reverse-proxy" / "apps" / "swag" / "_setup" / "templates" / "nginx" / "proxy-confs"
    if not proxy_dir.is_dir():
        return routes, disabled

    def resolve_upstream_vm(raw_app: str) -> Optional[str]:
        if raw_app == "${HOST_LAN_IP}":
            return "proxmox-host"
        m = re.match(r"^([a-z0-9.-]+)\.\$\{INTERNAL_DOMAIN\}$", raw_app)
        if m:
            prefix = m.group(1)
            if prefix in dns_aliases:
                return dns_aliases[prefix]
        if raw_app in dns_aliases:
            return dns_aliases[raw_app]
        if raw_app.startswith("127.0.0.1") or raw_app in ("authelia", "dashboard", "ddns-updater"):
            return "reverse-proxy"
        return None

    for conf in sorted(proxy_dir.iterdir()):
        if conf.name.endswith(".disabled"):
            disabled.append(conf.name)
            continue
        if not conf.name.endswith(".conf"):
            continue
        text = _read_text(conf)
        scope = "external" if ".external." in conf.name else "internal"
        m_sn = re.search(r"server_name\s+([^;]+);", text)
        hostnames: List[str] = []
        if m_sn:
            for h in m_sn.group(1).split():
                hostnames.append(_interpolate(h.strip(), global_env))

        m_app = re.search(r"set\s+\$upstream_app\s+([^;]+);", text)
        m_port = re.search(r"set\s+\$upstream_port\s+([^;]+);", text)
        m_proto = re.search(r"set\s+\$upstream_proto\s+([^;]+);", text)
        raw_app = m_app.group(1).strip() if m_app else ""
        raw_port = m_port.group(1).strip() if m_port else ""
        resolved_port = _interpolate(raw_port, global_env)
        upstream_proto = m_proto.group(1).strip() if m_proto else "http"
        target_vm = resolve_upstream_vm(raw_app)
        if conf.name.startswith(("authelia.", "ddns-updater.")):
            target_vm = "reverse-proxy"
        forward_auth = "authelia-location.conf" in text and "authelia-server.conf" in text
        has_api_bypass = bool(re.search(r"location\s+~.*(/api|/control|/dns-query)", text))
        routes.append({
            "file": conf.name,
            "scope": scope,
            "hostnames": hostnames,
            "upstream_app": _interpolate(raw_app, global_env),
            "upstream_app_raw": raw_app,
            "target_vm": target_vm,
            "upstream_port": resolved_port,
            "upstream_port_var": raw_port if "${" in raw_port else None,
            "upstream_proto": upstream_proto,
            "forward_auth": forward_auth,
            "api_bypass": has_api_bypass,
        })

    # Include Homer root site route from site-confs/internal.conf
    internal_site = repo_root / "apps" / "reverse-proxy" / "apps" / "swag" / "_setup" / "templates" / "nginx" / "site-confs" / "internal.conf"
    if internal_site.is_file():
        text = _read_text(internal_site)
        internal_domain = global_env.get("INTERNAL_DOMAIN", "l.ab")
        has_auth = bool(re.search(r"^\s*include\s+/config/authelia/authelia-location\.conf;", text, re.M))
        routes.append({
            "file": "site-confs/internal.conf",
            "scope": "internal",
            "hostnames": [internal_domain],
            "upstream_app": "dashboard",
            "upstream_app_raw": "dashboard",
            "target_vm": "reverse-proxy",
            "upstream_port": "8080",
            "upstream_port_var": None,
            "upstream_proto": "http",
            "forward_auth": has_auth,
            "api_bypass": False,
        })

    return routes, disabled


def parse_authelia_oidc_clients(repo_root: Path) -> Dict[str, Dict[str, Any]]:
    path = repo_root / "apps" / "reverse-proxy" / "apps" / "authelia" / "_setup" / "templates" / "configuration.yml"
    clients: Dict[str, Dict[str, Any]] = {}
    if not path.is_file():
        return clients
    cur_id: Optional[str] = None
    for raw in _read_text(path).splitlines():
        stripped = raw.strip()
        m_id = re.match(r"^-\s*client_id:\s*['\"]?([^'\"\s]+)['\"]?", stripped)
        if m_id:
            cur_id = m_id.group(1)
            base = cur_id[:-9] if cur_id.endswith("-external") else cur_id
            scope = "external" if cur_id.endswith("-external") else "internal"
            entry = clients.setdefault(base, {"clients": [], "scopes": []})
            entry["clients"].append(cur_id)
            if scope not in entry["scopes"]:
                entry["scopes"].append(scope)
    return clients
