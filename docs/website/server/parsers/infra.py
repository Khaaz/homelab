"""Parsers for global-config.default.toml, interfaces.j2, proxmox.yml, and nftables."""
from __future__ import annotations

import re
from pathlib import Path
from typing import Any, Dict, List, Optional

from .utils import (
    BRIDGE_TO_ZONE,
    VLAN_TO_ZONE,
    ZONE_LABELS,
    _parse_scalar,
    _read_text,
    _split_yaml_comment,
    _strip_quotes,
)

def parse_global_config(repo_root: Path) -> Dict[str, Any]:
    path = repo_root / "config" / "global-config.default.toml"
    sections: Dict[str, Dict[str, Any]] = {}
    current = "root"
    sections[current] = {}
    if not path.is_file():
        return sections

    for raw in _read_text(path).splitlines():
        code, _ = _split_yaml_comment(raw)
        stripped = code.strip()
        if not stripped:
            continue
        m_sec = re.match(r"^\[([^\]]+)\]$", stripped)
        if m_sec:
            current = m_sec.group(1).strip()
            sections.setdefault(current, {})
            continue
        m_kv = re.match(r"^([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.+)$", stripped)
        if m_kv:
            k, v = m_kv.group(1), m_kv.group(2).strip()
            # Keep only safe structural keys (skip secret generators)
            val_str = _strip_quotes(v)
            if any(tok in val_str for tok in ("generate_", "not_implemented()")):
                continue
            sections[current][k] = _parse_scalar(v)
    return sections


def parse_proxmox_interfaces(repo_root: Path) -> Dict[str, Any]:
    path = repo_root / "iac" / "ansible" / "playbooks" / "proxmox" / "templates" / "interfaces.j2"
    bridges: List[Dict[str, Any]] = []
    input_rules: List[Dict[str, Any]] = []
    dnat_rules: List[Dict[str, Any]] = []
    vlan_names: Dict[int, str] = dict(VLAN_TO_ZONE)

    if not path.is_file():
        return {
            "bridges": bridges,
            "vlans": vlan_names,
            "input_rules": input_rules,
            "dnat_rules": dnat_rules,
        }

    lines = _read_text(path).splitlines()
    cur_bridge: Optional[Dict[str, Any]] = None
    for raw in lines:
        stripped = raw.strip()
        m_vlan_comment = re.match(r"^#\s*(\d+)\s*:\s*([A-Za-z0-9_-]+)", stripped)
        if m_vlan_comment:
            vid = int(m_vlan_comment.group(1))
            vlan_names[vid] = m_vlan_comment.group(2).lower()

        m_iface = re.match(r"^iface\s+(vmbr\d+)\s+inet\s+(\w+)", stripped)
        if m_iface:
            if cur_bridge:
                bridges.append(cur_bridge)
            name = m_iface.group(1)
            cur_bridge = {
                "name": name,
                "mode": m_iface.group(2),
                "address": None,
                "subnet": None,
                "gateway": None,
                "comment": "",
                "vlan_aware": False,
                "vids": [],
                "zone": BRIDGE_TO_ZONE.get(name, name),
                "masquerade": False,
            }
            continue

        if cur_bridge is None:
            continue

        if stripped.startswith("address "):
            addr = stripped.split()[1]
            if "{{ ansible_default_ipv4.address }}" in addr:
                cur_bridge["address"] = "${HOST_LAN_IP}"
            else:
                cur_bridge["address"] = addr
        elif stripped.startswith("comment "):
            cur_bridge["comment"] = _strip_quotes(stripped[len("comment "):])
        elif stripped.startswith("bridge-vlan-aware"):
            cur_bridge["vlan_aware"] = "yes" in stripped.lower()
        elif stripped.startswith("bridge-vids"):
            raw_vids = stripped.split()[1]
            vids: List[int] = []
            for part in raw_vids.split(","):
                if "-" in part:
                    a, b = part.split("-", 1)
                    if a.isdigit() and b.isdigit():
                        vids.extend(range(int(a), int(b) + 1))
                elif part.isdigit():
                    vids.append(int(part))
            cur_bridge["vids"] = vids
        elif stripped.startswith("post-up "):
            cmd = stripped[len("post-up "):].strip()
            m_route = re.search(r"ip route add\s+(\d+\.\d+\.\d+\.\d+/\d+)\s+dev\s+(\S+)", cmd)
            if m_route and m_route.group(2) == cur_bridge["name"]:
                cur_bridge["subnet"] = m_route.group(1)
            if "MASQUERADE" in cmd:
                cur_bridge["masquerade"] = True
            if "iptables" in cmd and " -A INPUT " in cmd:
                if "-p tcp" in cmd or "-p udp" in cmd:
                    proto = "tcp" if "-p tcp" in cmd else "udp"
                    m_s = re.search(r"-s\s+(\S+)", cmd)
                    m_d = re.search(r"--dport\s+(\S+)", cmd)
                    input_rules.append({
                        "bridge": cur_bridge["name"],
                        "source": m_s.group(1) if m_s else "any",
                        "proto": proto,
                        "port": m_d.group(1) if m_d else "any",
                        "action": "ACCEPT" if "-j ACCEPT" in cmd else "DROP",
                    })
            if "iptables -t nat -A PREROUTING" in cmd and "-j DNAT" in cmd:
                m_p = re.search(r"-p\s+(tcp|udp)", cmd)
                m_s = re.search(r"-s\s+(\S+)", cmd)
                m_dp = re.search(r"--dport\s+(\S+)", cmd)
                m_to = re.search(r"--to-destination\s+(\S+)", cmd)
                source = m_s.group(1) if m_s else "any"
                dnat_rules.append({
                    "bridge": cur_bridge["name"],
                    "proto": m_p.group(1) if m_p else "tcp",
                    "source": source,
                    "scope": "lan" if source == "192.168.1.0/24" else "external",
                    "dport": m_dp.group(1) if m_dp else "",
                    "destination": m_to.group(1) if m_to else "",
                })
        elif stripped.startswith("auto ") and not stripped.endswith(cur_bridge["name"]):
            bridges.append(cur_bridge)
            cur_bridge = None

    if cur_bridge:
        bridges.append(cur_bridge)

    # Derive canonical subnets from comments if missing
    for br in bridges:
        if not br["subnet"]:
            m_sub = re.search(r"(\d+\.\d+\.\d+\.\d+/\d+)", br["comment"])
            if m_sub:
                br["subnet"] = m_sub.group(1)
        if br["name"] == "vmbr0":
            br["subnet"] = "192.168.1.0/24"
        elif br["name"] == "vmbr1" and not br["subnet"]:
            br["subnet"] = "10.10.1.0/24"
        elif br["name"] == "vmbr2" and not br["subnet"]:
            br["subnet"] = "10.10.2.0/24"
        elif br["name"] == "vmbr3" and not br["subnet"]:
            br["subnet"] = "10.10.30-33.0/24"
        elif br["name"] == "vmbr4" and not br["subnet"]:
            br["subnet"] = "10.10.4.0/24"

    return {
        "bridges": bridges,
        "vlans": vlan_names,
        "input_rules": input_rules,
        "dnat_rules": dnat_rules,
    }


def parse_proxmox_yml(path: Path) -> Dict[str, Any]:
    lines = _read_text(path).splitlines()
    result: Dict[str, Any] = {
        "vm_id": None,
        "kernel": "virt",
        "order_tier": 3,
        "specs": {
            "cores": 1,
            "ram_size": 0,
            "disk_size": 0,
            "additional_disks": [],
            "pci_devices": [],
        },
        "config": {
            "docker": False,
            "router": False,
            "routes": [],
            "dns_servers": [],
        },
        "nics": [],
        "nas": [],
    }

    section: Optional[str] = None
    subsection: Optional[str] = None
    cur_nic: Optional[Dict[str, Any]] = None
    cur_trunk: Optional[Dict[str, Any]] = None
    cur_route: Optional[Dict[str, Any]] = None
    cur_nas: Optional[Dict[str, Any]] = None
    cur_pci: Optional[Dict[str, Any]] = None
    in_trunks = False

    def flush_trunk() -> None:
        nonlocal cur_trunk
        if cur_trunk and cur_nic is not None:
            cur_nic["trunks"].append(cur_trunk)
            cur_trunk = None

    def flush_nic() -> None:
        nonlocal cur_nic, in_trunks
        flush_trunk()
        if cur_nic:
            result["nics"].append(cur_nic)
            cur_nic = None
        in_trunks = False

    def flush_route() -> None:
        nonlocal cur_route
        if cur_route:
            result["config"]["routes"].append(cur_route)
            cur_route = None

    def flush_nas() -> None:
        nonlocal cur_nas
        if cur_nas:
            result["nas"].append(cur_nas)
            cur_nas = None

    def flush_pci() -> None:
        nonlocal cur_pci
        if cur_pci:
            result["specs"]["pci_devices"].append(cur_pci)
            cur_pci = None

    for raw in lines:
        code, comment = _split_yaml_comment(raw)
        if not code.strip():
            continue
        indent = len(code) - len(code.lstrip(" "))
        stripped = code.strip()

        if indent == 0:
            flush_nic()
            flush_route()
            flush_nas()
            flush_pci()
            subsection = None
            in_trunks = False
            if ":" in stripped:
                k, v = stripped.split(":", 1)
                k = k.strip()
                v = v.strip()
                section = k
                if k in ("vm_id", "order_tier") and v:
                    result[k] = _parse_scalar(v)
                elif k == "kernel" and v:
                    result[k] = _parse_scalar(v)
                elif k == "nas" and v in ("null", "[]"):
                    result["nas"] = []
            continue

        if section == "specs":
            if indent == 2 and ":" in stripped:
                flush_pci()
                k, v = stripped.split(":", 1)
                k, v = k.strip(), v.strip()
                subsection = k
                if k in ("cores", "ram_size", "disk_size") and v:
                    result["specs"][k] = _parse_scalar(v)
                elif k in ("additional_disks", "pci_devices") and v == "[]":
                    result["specs"][k] = []
            elif subsection == "pci_devices" and indent >= 4:
                if stripped.startswith("- "):
                    flush_pci()
                    item = stripped[2:].strip()
                    if ":" in item:
                        k, v = item.split(":", 1)
                        cur_pci = {k.strip(): _parse_scalar(v)}
                elif cur_pci and ":" in stripped:
                    k, v = stripped.split(":", 1)
                    cur_pci[k.strip()] = _parse_scalar(v)

        elif section == "config":
            if indent == 2 and ":" in stripped:
                flush_route()
                k, v = stripped.split(":", 1)
                k, v = k.strip(), v.strip()
                subsection = k
                if k in ("docker", "router") and v:
                    result["config"][k] = bool(_parse_scalar(v))
                elif k == "dns_servers" and v:
                    result["config"]["dns_servers"] = [str(x) for x in (_parse_scalar(v) or [])]
                elif k == "routes" and v == "[]":
                    result["config"]["routes"] = []
            elif subsection == "routes" and indent >= 4:
                if stripped.startswith("- "):
                    flush_route()
                    item = stripped[2:].strip()
                    if ":" in item:
                        k, v = item.split(":", 1)
                        cur_route = {k.strip(): _parse_scalar(v), "comment": comment}
                elif cur_route and ":" in stripped:
                    k, v = stripped.split(":", 1)
                    cur_route[k.strip()] = _parse_scalar(v)
                    if comment:
                        cur_route["via_comment"] = comment

        elif section == "nics":
            if indent == 2 and stripped.startswith("- "):
                flush_nic()
                item = stripped[2:].strip()
                cur_nic = {"bridge": "", "vlan": None, "ipv4": None, "gateway": None, "trunks": [], "comment": comment}
                if ":" in item:
                    k, v = item.split(":", 1)
                    cur_nic[k.strip()] = _parse_scalar(v)
            elif cur_nic is not None:
                if indent == 4 and ":" in stripped:
                    flush_trunk()
                    k, v = stripped.split(":", 1)
                    k, v = k.strip(), v.strip()
                    if k == "trunks":
                        in_trunks = True
                        if v == "[]":
                            in_trunks = False
                    else:
                        in_trunks = False
                        cur_nic[k] = _parse_scalar(v)
                        if k == "vlan" and comment:
                            cur_nic["vlan_comment"] = comment
                elif in_trunks and indent == 6 and stripped.startswith("- "):
                    flush_trunk()
                    item = stripped[2:].strip()
                    cur_trunk = {"id": None, "ipv4": None, "gateway": None, "comment": comment}
                    if ":" in item:
                        k, v = item.split(":", 1)
                        cur_trunk[k.strip()] = _parse_scalar(v)
                elif in_trunks and cur_trunk is not None and indent >= 8 and ":" in stripped:
                    k, v = stripped.split(":", 1)
                    cur_trunk[k.strip()] = _parse_scalar(v)

        elif section == "nas":
            if indent == 2 and stripped.startswith("- "):
                flush_nas()
                item = stripped[2:].strip()
                cur_nas = {}
                if ":" in item:
                    k, v = item.split(":", 1)
                    cur_nas[k.strip()] = _parse_scalar(v)
            elif cur_nas is not None and indent >= 4 and ":" in stripped:
                k, v = stripped.split(":", 1)
                cur_nas[k.strip()] = _parse_scalar(v)

    flush_nic()
    flush_route()
    flush_nas()
    flush_pci()
    return result


def _resolve_net_label(token: str, ip_to_vm: Dict[str, str]) -> str:
    token = token.strip()
    if token.startswith("!"):
        inner = token[1:].strip()
        if inner == "10.10.0.0/16":
            return "External / LAN (!internal)"
        return f"!{_resolve_net_label(inner, ip_to_vm)}"
    if token in ip_to_vm:
        return ip_to_vm[token]
    if token in ZONE_LABELS:
        return ZONE_LABELS[token]
    if token.endswith("/32") and token[:-3] in ip_to_vm:
        return ip_to_vm[token[:-3]]
    return token


def _expand_nft_list(val: str) -> List[str]:
    val = val.strip()
    if val.startswith("{") and val.endswith("}"):
        return [p.strip() for p in val[1:-1].split(",") if p.strip()]
    return [val]


def parse_nftables(path: Path, ip_to_vm: Dict[str, str]) -> Dict[str, Any]:
    data: Dict[str, Any] = {
        "ssh_allowed": [],
        "dozzle_allowed": [],
        "input_rules": [],
        "forward_rules": [],
        "dnat_rules": [],
    }
    if not path.is_file():
        return data

    cur_table = ""
    cur_chain = ""
    for raw in _read_text(path).splitlines():
        code, comment = _split_yaml_comment(raw)
        stripped = code.strip()
        if not stripped:
            continue
        m_t = re.match(r"^table\s+\S+\s+(\S+)\s*\{", stripped)
        if m_t:
            cur_table = m_t.group(1)
            continue
        m_c = re.match(r"^chain\s+(\S+)\s*\{", stripped)
        if m_c:
            cur_chain = m_c.group(1)
            continue
        if stripped == "}":
            if cur_chain:
                cur_chain = ""
            else:
                cur_table = ""
            continue
        if stripped.startswith(("type ", "policy ", "ct state ", "iifname lo", "iifname \"lo\"", "ip protocol icmp", "ip6 nexthdr icmpv6")):
            continue

        # Parse common selectors
        m_s = re.search(r"ip\s+saddr\s+(!=\s*)?(\{[^}]+\}|\S+)", stripped)
        m_d = re.search(r"ip\s+daddr\s+(\{[^}]+\}|\S+)", stripped)
        m_iif = re.search(r'iifname\s+(!=\s*)?"([^"]+)"', stripped)
        m_oif = re.search(r'oifname\s+"([^"]+)"', stripped)
        m_proto_p = re.search(r"\b(tcp|udp)\s+dport\s+(\{[^}]+\}|\S+)", stripped)
        m_dnat = re.search(r"dnat\s+to\s+(\S+)", stripped)

        action = "accept"
        if re.search(r"\bdrop\b", stripped):
            action = "drop"
        elif m_dnat:
            action = "dnat"
        elif "masquerade" in stripped:
            action = "masquerade"

        sources = _expand_nft_list(m_s.group(2)) if m_s else []
        if m_s and m_s.group(1):
            sources = [f"!{s}" for s in sources]
        dests = _expand_nft_list(m_d.group(1)) if m_d else []
        proto = m_proto_p.group(1) if m_proto_p else None
        ports = _expand_nft_list(m_proto_p.group(2)) if m_proto_p else []

        if cur_table == "nat" and cur_chain == "prerouting" and m_dnat:
            dnat_to = m_dnat.group(1)
            to_ip = dnat_to.split(":", 1)[0]
            data["dnat_rules"].append({
                "sources": sources or (["any"] if not m_iif else [f"iif:{m_iif.group(2)}"]),
                "source_labels": [_resolve_net_label(s, ip_to_vm) for s in sources] if sources else [m_iif.group(2) if m_iif else "any"],
                "proto": proto or "any",
                "ports": ports,
                "dnat_to": dnat_to,
                "target_vm": ip_to_vm.get(to_ip, to_ip),
                "comment": comment,
                "raw": stripped,
            })
            continue

        if cur_chain == "input" and action in ("accept", "drop"):
            # Skip generic "tcp dport 22 drop" noise when recording allowed lists
            if ports == ["22"] and action == "accept":
                for s in sources:
                    data["ssh_allowed"].append(f"{_resolve_net_label(s, ip_to_vm)} ({s})")
            elif ports == ["7007"] and action == "accept":
                for s in sources:
                    data["dozzle_allowed"].append(f"{_resolve_net_label(s, ip_to_vm)} ({s})")
            elif not (ports in (["22"], ["7007"]) and action == "drop" and not sources):
                data["input_rules"].append({
                    "sources": sources or ["any"],
                    "source_labels": [_resolve_net_label(s, ip_to_vm) for s in sources] if sources else ["any"],
                    "proto": proto or "any",
                    "ports": ports or ["all"],
                    "action": action,
                    "comment": comment,
                })
            continue

        if cur_chain == "forward" and action in ("accept", "drop"):
            if "172.17.0.0/12" in stripped:
                continue
            if ports == ["7007"] and not sources and action == "drop":
                continue
            dest_labels = [_resolve_net_label(d, ip_to_vm) for d in dests] if dests else []
            if not dest_labels and m_oif:
                dest_labels = [f"egress:{m_oif.group(1)}"]
            data["forward_rules"].append({
                "sources": sources or ([f"iif:{m_iif.group(2)}"] if m_iif else ["any"]),
                "source_labels": [_resolve_net_label(s, ip_to_vm) for s in sources] if sources else [m_iif.group(2) if m_iif else "any"],
                "dests": dests or ([f"oif:{m_oif.group(1)}"] if m_oif else ["any"]),
                "dest_labels": dest_labels or ["any"],
                "proto": proto or "any",
                "ports": ports or ["all"],
                "action": action,
                "comment": comment,
                "iif": m_iif.group(2) if m_iif else None,
                "oif": m_oif.group(1) if m_oif else None,
            })

    return data
