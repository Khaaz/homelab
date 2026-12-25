"""Shared constants, scalar/YAML helpers, and env interpolation utilities."""
from __future__ import annotations

import re
from pathlib import Path
from typing import Any, Dict, List, Tuple

SKIP_APP_DIRS = {"_template", "_data"}

ZONE_LABELS = {
    "10.10.1.0/24": "gw",
    "10.10.2.0/24": "mgmt",
    "10.10.30.0/24": "dmz",
    "10.10.31.0/24": "extern",
    "10.10.32.0/24": "intern",
    "10.10.33.0/24": "jail",
    "10.10.4.0/24": "vpn",
    "192.168.1.0/24": "lan",
    "100.64.0.0/10": "tailscale",
    "10.10.0.0/16": "internal-all",
    "172.17.0.0/12": "docker-all",
    "172.16.0.0/12": "docker-all",
}

BRIDGE_TO_ZONE = {
    "vmbr0": "lan",
    "vmbr1": "gw",
    "vmbr2": "mgmt",
    "vmbr4": "vpn",
}

VLAN_TO_ZONE = {
    30: "dmz",
    31: "extern",
    32: "intern",
    33: "jail",
}

SELFHST_CDN = "https://cdn.jsdelivr.net/gh/selfhst/icons/svg"


def _strip_quotes(val: str) -> str:
    val = val.strip()
    if len(val) >= 2 and val[0] == val[-1] and val[0] in ('"', "'"):
        return val[1:-1]
    return val


def _split_yaml_comment(line: str) -> Tuple[str, str]:
    """Split a YAML line into (code, comment) respecting single/double quotes."""
    in_single = False
    in_double = False
    escaped = False
    for idx, ch in enumerate(line):
        if escaped:
            escaped = False
            continue
        if ch == "\\" and in_double:
            escaped = True
            continue
        if ch == "'" and not in_double:
            in_single = not in_single
        elif ch == '"' and not in_single:
            in_double = not in_double
        elif ch == "#" and not in_single and not in_double:
            if idx == 0 or line[idx - 1].isspace():
                return line[:idx].rstrip(), line[idx + 1 :].strip()
    return line.rstrip(), ""


def _parse_scalar(val: str) -> Any:
    val = val.strip()
    if val in ("", "null", "Null", "NULL", "~"):
        return None
    if val in ("true", "True", "TRUE"):
        return True
    if val in ("false", "False", "FALSE"):
        return False
    if val.startswith("[") and val.endswith("]"):
        inner = val[1:-1].strip()
        if not inner:
            return []
        return [_parse_scalar(part.strip()) for part in _split_csv_respecting_quotes(inner)]
    if val.startswith("{") and val.endswith("}"):
        inner = val[1:-1].strip()
        if not inner:
            return {}
        out: Dict[str, Any] = {}
        for part in _split_csv_respecting_quotes(inner):
            if ":" in part:
                k, v = part.split(":", 1)
                out[_strip_quotes(k)] = _parse_scalar(v)
        return out
    unquoted = _strip_quotes(val)
    if unquoted == val:
        if re.fullmatch(r"-?\d+", val):
            return int(val)
        if re.fullmatch(r"-?\d+\.\d+", val):
            return float(val)
    return unquoted


def _split_csv_respecting_quotes(text: str) -> List[str]:
    parts: List[str] = []
    cur: List[str] = []
    in_single = False
    in_double = False
    for ch in text:
        if ch == "'" and not in_double:
            in_single = not in_single
        elif ch == '"' and not in_single:
            in_double = not in_double
        elif ch == "," and not in_single and not in_double:
            parts.append("".join(cur))
            cur = []
            continue
        cur.append(ch)
    if cur:
        parts.append("".join(cur))
    return parts


def _read_text(path: Path) -> str:
    return path.read_text(encoding="utf-8", errors="replace")


def _interpolate(text: str, env: Dict[str, str]) -> str:
    """Resolve ${VAR}, ${VAR:?err}, and ${VAR:-default} references."""
    def repl(match: re.Match[str]) -> str:
        name = match.group(1)
        op = match.group(2)
        default = match.group(3)
        if name in env and env[name] != "":
            return env[name]
        if op == ":-" and default is not None:
            return default
        if op == "-" and default is not None:
            return default
        return match.group(0)

    pattern = re.compile(r"\$\{([A-Za-z_][A-Za-z0-9_]*)(?:(:\?|\?|:-|-)([^}]*))?\}")
    prev = None
    cur = text
    for _ in range(3):
        if cur == prev:
            break
        prev = cur
        cur = pattern.sub(repl, cur)
    return cur


def parse_env_file(path: Path) -> Dict[str, str]:
    out: Dict[str, str] = {}
    if not path.is_file():
        return out
    for raw in _read_text(path).splitlines():
        code, _ = _split_yaml_comment(raw)
        stripped = code.strip()
        if not stripped or "=" not in stripped:
            continue
        k, v = stripped.split("=", 1)
        k = k.strip()
        v = _strip_quotes(v.strip())
        if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", k):
            out[k] = v
    return out
