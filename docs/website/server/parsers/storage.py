"""Parsers for NAS exports (NFSv4 + Samba), backup crons, and Markdown docs."""
from __future__ import annotations

import json
import re
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

from .infra import _resolve_net_label
from .utils import _read_text

def parse_nas_exports(repo_root: Path, ip_to_vm: Dict[str, str]) -> Dict[str, Any]:
    path = repo_root / "apps" / "nas" / "infra" / "init.sh"
    nfs_exports: List[Dict[str, Any]] = []
    samba_shares: List[Dict[str, Any]] = []
    if not path.is_file():
        return {"nfs": nfs_exports, "samba": samba_shares}

    text = _read_text(path)
    text = text.replace("$MOUNT_POINT", "/data")

    m_exp = re.search(r"cat\s*>\s*/etc/exports\s*<<EOF\n(.*?)\nEOF", text, re.S)
    if m_exp:
        for raw in m_exp.group(1).splitlines():
            stripped = raw.strip()
            if not stripped or stripped.startswith("#"):
                continue
            tokens = stripped.split()
            export_path = tokens[0]
            if export_path == "/data":
                continue  # NFSv4 pseudo-root
            clients: List[Dict[str, str]] = []
            for tok in tokens[1:]:
                m_c = re.match(r"^([0-9./]+)\(([^)]+)\)$", tok)
                if m_c:
                    cidr = m_c.group(1)
                    opts = m_c.group(2)
                    label = _resolve_net_label(cidr, ip_to_vm)
                    mode = "rw" if opts.startswith("rw") else "ro"
                    clients.append({"cidr": cidr, "label": label, "mode": mode})
            nfs_exports.append({
                "path": export_path,
                "relative_export": export_path[len("/data"):] if export_path.startswith("/data") else export_path,
                "clients": clients,
                "protocol": "NFSv4",
            })

    m_smb = re.search(r"cat\s*>\s*/etc/samba/smb\.conf\s*<<EOF\n(.*?)\nEOF", text, re.S)
    if m_smb:
        cur_share: Optional[Dict[str, Any]] = None
        for raw in m_smb.group(1).splitlines():
            stripped = raw.strip()
            if not stripped or stripped.startswith(("#", ";")):
                continue
            m_sec = re.match(r"^\[([^\]]+)\]$", stripped)
            if m_sec:
                if cur_share:
                    samba_shares.append(cur_share)
                name = m_sec.group(1)
                cur_share = None if name == "global" else {"name": name, "path": "", "guest": False, "read_only": True}
                continue
            if cur_share is not None and "=" in stripped:
                k, v = [p.strip() for p in stripped.split("=", 1)]
                if k == "path":
                    cur_share["path"] = v
                elif k == "guest ok":
                    cur_share["guest"] = v.lower() == "yes"
                elif k == "read only":
                    cur_share["read_only"] = v.lower() == "yes"
        if cur_share:
            samba_shares.append(cur_share)

    return {"nfs": nfs_exports, "samba": samba_shares}


def parse_backup_cron(path: Path) -> List[Dict[str, Any]]:
    jobs: List[Dict[str, Any]] = []
    if not path.is_file():
        return jobs
    last_comment = ""
    for raw in _read_text(path).splitlines():
        stripped = raw.strip()
        if stripped.startswith("#"):
            last_comment = stripped.lstrip("#").strip()
            continue
        if "backup_restore.sh" in stripped and "--mode backup" in stripped:
            m_sched = re.match(r"^([0-9*/,-]+\s+[0-9*/,-]+\s+[0-9*/,-]+\s+[0-9*/,-]+\s+[0-9*/,-]+)\s+", stripped)
            m_type = re.search(r"--type\s+(\S+)", stripped)
            m_app = re.search(r"--app\s+(\S+)", stripped)
            m_src = re.search(r"--source\s+(\S+)", stripped)
            m_ret = re.search(r"--retention\s+(\d+)", stripped)
            sched = m_sched.group(1) if m_sched else ""
            cadence = _cron_to_label(sched)
            jobs.append({
                "app": m_app.group(1) if m_app else "",
                "type": m_type.group(1) if m_type else "unknown",
                "source": m_src.group(1) if m_src else "",
                "schedule": sched,
                "cadence": cadence,
                "retention": int(m_ret.group(1)) if m_ret else 4,
                "comment": last_comment,
                "from_cron": True,
            })
            last_comment = ""
    return jobs


def _cron_to_label(expr: str) -> str:
    parts = expr.split()
    if len(parts) != 5:
        return expr or "Scheduled"
    minute, hour, dom, _mon, dow = parts
    time_str = f"{int(hour):02d}:{int(minute):02d}" if hour.isdigit() and minute.isdigit() else f"{hour}:{minute}"
    dow_names = {"0": "Sun", "1": "Mon", "2": "Tue", "3": "Wed", "4": "Thu", "5": "Fri", "6": "Sat", "7": "Sun"}
    if dow != "*" and dom == "*":
        return f"Weekly ({dow_names.get(dow, dow)} {time_str})"
    if dom == "*" and dow == "*":
        return f"Daily ({time_str})"
    return expr


def _extract_md_meta(content: str, fallback_title: str) -> Tuple[str, str]:
    """Extract first H1 heading as title and first prose paragraph as summary."""
    title = fallback_title
    summary = ""
    in_fence = False
    para_lines: List[str] = []

    def flush_para() -> Optional[str]:
        if not para_lines:
            return None
        joined = " ".join(para_lines)
        para_lines.clear()
        # Strip inline markdown punctuation for compact preview summaries
        cleaned = re.sub(r"!\[[^\]]*\]\([^)]+\)", "", joined)
        cleaned = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", cleaned)
        cleaned = re.sub(r"[`*_~]+", "", cleaned)
        cleaned = re.sub(r"\s+", " ", cleaned).strip()
        if cleaned:
            return cleaned[:220] + ("…" if len(cleaned) > 220 else "")
        return None

    for raw in content.splitlines():
        stripped = raw.strip()
        if stripped.startswith("```"):
            if not in_fence and not summary:
                summary = flush_para() or ""
            in_fence = not in_fence
            continue
        if in_fence:
            continue
        if not stripped:
            if not summary:
                summary = flush_para() or ""
            continue
        m_h1 = re.match(r"^#\s+(.+)$", stripped)
        if m_h1 and title == fallback_title:
            title = m_h1.group(1).strip()
            continue
        if stripped.startswith(("#", ">", "|", "-", "*", "```", "<")) or re.match(r"^\d+\.\s", stripped):
            if not summary:
                summary = flush_para() or ""
            continue
        if not summary:
            para_lines.append(stripped)

    if not summary:
        summary = flush_para() or ""
    return title, summary


def _read_markdown_file(path: Path, rel_path: str, fallback_title: str) -> Optional[Dict[str, Any]]:
    if not path.is_file():
        return None
    text = _read_text(path)
    title, summary = _extract_md_meta(text, fallback_title)
    return {
        "path": rel_path,
        "title": title,
        "summary": summary,
        "content": text,
    }


def _read_vm_docs(vm_dir: Path) -> Dict[str, Any]:
    meta_path = vm_dir / "docs" / "meta.json"
    if meta_path.is_file():
        try:
            return json.loads(_read_text(meta_path))
        except json.JSONDecodeError:
            pass
    return {}
