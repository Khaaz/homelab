"""Docker Compose parser (+ overrides, @doc.* comments, role/type/layer helpers)."""
from __future__ import annotations

import re
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

from .utils import (
    SELFHST_CDN,
    _interpolate,
    _read_text,
    _split_yaml_comment,
    _strip_quotes,
)

def _split_image(image: str) -> Tuple[str, str, str]:
    if not image:
        return ("", "", "")
    # Split tag carefully (avoid port colon in registry)
    last_slash = image.rfind("/")
    last_colon = image.rfind(":")
    if last_colon > last_slash:
        repo_part = image[:last_colon]
        tag = image[last_colon + 1 :]
    else:
        repo_part = image
        tag = "latest"
    first_seg = repo_part.split("/")[0] if "/" in repo_part else ""
    if first_seg and ("." in first_seg or first_seg == "localhost"):
        registry = first_seg
        name = repo_part[len(first_seg) + 1 :]
    else:
        registry = "docker.io"
        name = repo_part
    return (registry, name, tag)


def _infer_repo_url(image: str) -> Optional[str]:
    registry, name, _ = _split_image(image)
    if registry == "ghcr.io" and "/" in name:
        parts = name.split("/")
        return f"https://github.com/{parts[0]}/{parts[1]}"
    return None


def _resolve_icon_url(icon_spec: Optional[str], service_name: str, display_name: str, homer_icons: Dict[str, str]) -> Optional[str]:
    if icon_spec:
        if icon_spec.startswith("http://") or icon_spec.startswith("https://"):
            return icon_spec
        return f"{SELFHST_CDN}/{icon_spec}.svg"
    for candidate in (display_name, service_name, service_name.replace("-", " ")):
        key = candidate.lower()
        if key in homer_icons:
            return homer_icons[key]
    return None


def _classify_role(service_name: str, image: str, meta_role: Optional[str], is_build: bool = False) -> str:
    if meta_role:
        return meta_role
    lower = service_name.lower()
    img_lower = (image or "").lower()
    if lower == "dozzle-agent" or lower.endswith("-dozzle-agent"):
        return "agent"
    if lower.endswith("-backup") or lower == "backup":
        return "backup"
    if "pre-start" in lower or lower == "prowlarr-sync":
        return "init"
    if is_build and not image:
        return "build"
    if lower.endswith("-cron"):
        return "sidecar"
    if any(tok in lower for tok in ("-db", "-redis", "-postgres", "mariadb")) or any(
        tok in img_lower for tok in ("mariadb:", "postgres:", "valkey:", "redis:")
    ):
        return "database"
    return "app"


def _classify_vm_type(vm_name: str, pm: Dict[str, Any], doc_meta: Dict[str, Any]) -> str:
    if doc_meta.get("type") in ("router", "infra", "management", "services"):
        return str(doc_meta["type"])
    if pm["config"]["router"] and not pm["config"]["docker"]:
        return "router"
    if vm_name in ("management", "ops"):
        return "management"
    if pm["order_tier"] <= 2:
        return "infra"
    return "services"


def _clean_vm_description(vm_name: str, doc_meta: Dict[str, Any], vm_readme: Optional[Dict[str, Any]], services_out: List[Dict[str, Any]]) -> str:
    if doc_meta.get("description"):
        return str(doc_meta["description"])
    if vm_readme and not vm_readme.get("is_stub"):
        r_title = (vm_readme.get("title") or "").lower()
        r_summary = (vm_readme.get("summary") or "").strip()
        # Guard against drifted READMEs whose title or intro contradicts the actual stack
        looks_drifted = (
            (vm_name == "dns" and "reverse-proxy" in r_title)
            or (vm_name == "media-server" and "plex" in r_summary.lower())
        )
        if r_summary and not looks_drifted:
            return r_summary
    app_names = [s["name"] for s in services_out if s["role"] == "app"]
    if app_names:
        if len(app_names) <= 4:
            return "Runs " + ", ".join(app_names) + "."
        return "Runs " + ", ".join(app_names[:4]) + f" (+{len(app_names) - 4} more)."
    return ""


def _parse_port_entry(raw_port: str, comment: str, env: Dict[str, str]) -> Dict[str, Any]:
    raw_port = _strip_quotes(raw_port)
    env_vars = re.findall(r"\$\{([A-Za-z_][A-Za-z0-9_]*)", raw_port)
    resolved = _interpolate(raw_port, env)

    proto = "tcp"
    body = resolved
    if "/" in body:
        body, proto = body.rsplit("/", 1)
        proto = proto.lower()

    host_ip = None
    host_port = None
    container_port = body
    parts = body.split(":")
    if len(parts) == 3:
        host_ip, host_port, container_port = parts
    elif len(parts) == 2:
        host_port, container_port = parts

    return {
        "raw": raw_port,
        "host_ip": host_ip,
        "host_port": host_port,
        "container_port": container_port,
        "protocol": proto,
        "env_var": env_vars[0] if env_vars else None,
        "comment": comment,
    }


def _extract_restore_hooks(command_text: str) -> List[Dict[str, str]]:
    hooks: List[Dict[str, str]] = []
    if not command_text:
        return hooks
    for m in re.finditer(r"backup_restore\.sh\s+([^\n\"']+)", command_text):
        args = m.group(1)
        m_mode = re.search(r"--mode\s+(\S+)", args)
        m_type = re.search(r"--type\s+(\S+)", args)
        m_app = re.search(r"--app\s+(\S+)", args)
        m_src = re.search(r"--source\s+(\S+)", args)
        if m_mode and m_mode.group(1) == "restore" and m_app:
            hooks.append({
                "type": m_type.group(1) if m_type else "unknown",
                "app": m_app.group(1),
                "source": m_src.group(1) if m_src else "",
            })
    return hooks


def parse_compose_file(path: Path, env: Dict[str, str], is_override: bool = False) -> Tuple[List[Dict[str, Any]], Dict[str, Dict[str, Any]]]:
    networks: List[Dict[str, Any]] = []
    services: Dict[str, Dict[str, Any]] = {}

    lines = _read_text(path).splitlines()
    top_section: Optional[str] = None
    pending_comments: List[str] = []

    cur_net: Optional[Dict[str, Any]] = None
    cur_svc: Optional[Dict[str, Any]] = None
    cur_svc_name: Optional[str] = None
    svc_sub: Optional[str] = None
    svc_net_name: Optional[str] = None
    cmd_buf: List[str] = []

    def flush_net() -> None:
        nonlocal cur_net
        if cur_net:
            networks.append(cur_net)
            cur_net = None

    def flush_svc() -> None:
        nonlocal cur_svc, cur_svc_name, svc_sub, svc_net_name
        if cur_svc and cur_svc_name:
            cur_svc["_command_text"] = "\n".join(cmd_buf)
            services[cur_svc_name] = cur_svc
        cur_svc = None
        cur_svc_name = None
        svc_sub = None
        svc_net_name = None
        cmd_buf.clear()

    def build_doc_meta(comments: List[str], svc_name: str) -> Dict[str, Optional[str]]:
        meta: Dict[str, Optional[str]] = {
            "name": None,
            "description": None,
            "repo": None,
            "icon": None,
            "category": None,
            "role": None,
        }
        plain_comments: List[str] = []
        for c in comments:
            m_tag = re.match(r"^@doc\.([a-zA-Z_]+)\s*:\s*(.+)$", c)
            if m_tag:
                key = m_tag.group(1).lower()
                if key in meta:
                    meta[key] = m_tag.group(2).strip()
            else:
                if not set(c).issubset({"#", " ", "-"}):
                    plain_comments.append(c)
        if not meta["description"] and plain_comments:
            # Prefer "Title - Description" style comment
            first = plain_comments[0]
            if " - " in first:
                title, desc = first.split(" - ", 1)
                if not meta["name"] and len(title) <= 32:
                    meta["name"] = title.strip()
                meta["description"] = desc.strip()
            else:
                meta["description"] = first
        return meta

    for raw in lines:
        stripped_full = raw.strip()
        if not stripped_full:
            if not is_override and top_section == "services" and cur_svc is None:
                pending_comments.clear()
            continue

        if stripped_full.startswith("#"):
            c_text = stripped_full.lstrip("#").strip()
            indent_c = len(raw) - len(raw.lstrip(" "))
            if top_section == "services" and indent_c == 2:
                # Only treat non-commented-out YAML lines as doc comments
                if not re.match(r"^[a-zA-Z0-9_-]+:\s*$", c_text) and not re.match(
                    r"^(image|container_name|networks|ports|volumes|environment|depends_on|restart|network_mode|command|cap_add|devices|dns|healthcheck|post_start|build):",
                    c_text,
                ):
                    pending_comments.append(c_text)
            continue

        code, inline_comment = _split_yaml_comment(raw)
        if not code.strip():
            continue
        indent = len(code) - len(code.lstrip(" "))
        stripped = code.strip()

        if indent == 0:
            flush_net()
            flush_svc()
            pending_comments.clear()
            if stripped.endswith(":"):
                top_section = stripped[:-1].strip()
            else:
                top_section = None
            continue

        if top_section == "networks":
            if indent == 2 and stripped.endswith(":"):
                flush_net()
                cur_net = {
                    "name": stripped[:-1].strip(),
                    "subnet": None,
                    "gateway": None,
                }
            elif cur_net is not None:
                if stripped.startswith("name:"):
                    cur_net["name"] = _interpolate(_strip_quotes(stripped.split(":", 1)[1]), env)
                elif stripped.startswith("- subnet:") or stripped.startswith("subnet:"):
                    val = stripped.split("subnet:", 1)[1].strip()
                    cur_net["subnet"] = _interpolate(_strip_quotes(val), env)
                elif stripped.startswith("gateway:"):
                    val = stripped.split("gateway:", 1)[1].strip()
                    cur_net["gateway"] = _interpolate(_strip_quotes(val), env)

        elif top_section == "services":
            if indent == 2 and stripped.endswith(":"):
                flush_svc()
                svc_name = stripped[:-1].strip()
                cur_svc_name = svc_name
                meta = build_doc_meta(pending_comments, svc_name)
                pending_comments.clear()
                cur_svc = {
                    "service": svc_name,
                    "container_name": svc_name,
                    "source_file": path.name,
                    "image": None,
                    "build": False,
                    "network_mode": None,
                    "networks": [],
                    "docker_ip": None,
                    "ports": [],
                    "volumes": [],
                    "devices": [],
                    "cap_add": [],
                    "depends_on": [],
                    "meta": meta,
                }
                svc_sub = None
                svc_net_name = None
                continue

            if cur_svc is None:
                continue

            if indent == 4:
                svc_net_name = None
                if ":" in stripped:
                    k, v = stripped.split(":", 1)
                    k, v = k.strip(), v.strip()
                    svc_sub = k
                    if k == "image" and v:
                        cur_svc["image"] = _interpolate(_strip_quotes(v), env)
                    elif k == "container_name" and v:
                        cur_svc["container_name"] = _interpolate(_strip_quotes(v), env)
                    elif k == "network_mode" and v:
                        cur_svc["network_mode"] = _interpolate(_strip_quotes(v), env)
                    elif k == "build":
                        cur_svc["build"] = True
                    elif k == "command" and v:
                        cmd_buf.append(v)
                else:
                    svc_sub = None
            elif indent >= 6:
                if svc_sub == "networks":
                    if indent == 6 and stripped.endswith(":"):
                        svc_net_name = stripped[:-1].strip()
                        if svc_net_name not in cur_svc["networks"]:
                            cur_svc["networks"].append(svc_net_name)
                    elif indent == 6 and stripped.startswith("- "):
                        nname = _strip_quotes(stripped[2:].strip())
                        if nname not in cur_svc["networks"]:
                            cur_svc["networks"].append(nname)
                    elif stripped.startswith("ipv4_address:"):
                        ip_val = _interpolate(_strip_quotes(stripped.split(":", 1)[1]), env)
                        cur_svc["docker_ip"] = ip_val
                elif svc_sub == "ports" and stripped.startswith("- "):
                    port_str = stripped[2:].strip()
                    cur_svc["ports"].append(_parse_port_entry(port_str, inline_comment, env))
                elif svc_sub == "volumes" and stripped.startswith("- "):
                    vol_str = _interpolate(_strip_quotes(stripped[2:].strip()), env)
                    cur_svc["volumes"].append(vol_str)
                elif svc_sub == "devices" and stripped.startswith("- "):
                    dev_str = _interpolate(_strip_quotes(stripped[2:].strip()), env)
                    cur_svc["devices"].append(dev_str)
                elif svc_sub == "cap_add" and stripped.startswith("- "):
                    cur_svc["cap_add"].append(_strip_quotes(stripped[2:].strip()))
                elif svc_sub == "depends_on":
                    if indent == 6:
                        if stripped.startswith("- "):
                            cur_svc["depends_on"].append(_strip_quotes(stripped[2:].strip()))
                        elif stripped.endswith(":"):
                            cur_svc["depends_on"].append(stripped[:-1].strip())
                elif svc_sub in ("command", "post_start"):
                    cmd_buf.append(stripped)

    flush_net()
    flush_svc()
    return networks, services
