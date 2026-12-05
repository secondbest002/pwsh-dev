#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
ig_tui.py :: Interactive Instagram Specialist TUI Dashboard (Blueprint 03)
Thin Rich Live + Layout presentation and batch orchestration over core.watchlist,
core.auth_check, core.accounts, core.engines.instagram, safety.json, and SQLite archive.
"""

import argparse
from collections import deque
from dataclasses import dataclass, field
from datetime import datetime, timedelta, timezone
import io
import json
import os
from pathlib import Path
import random
import re
import sqlite3
import sys
import tempfile
import threading
import time
from typing import Any, Callable, Dict, List, Optional, Set, Tuple

if os.name == "nt":
    import msvcrt  # pragma: no cover
else:  # pragma: no cover
    msvcrt = None

if hasattr(sys.stdout, "reconfigure"):
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

PYTHON_ROOT = Path(__file__).resolve().parents[2] / "Resources" / "Python"
if str(PYTHON_ROOT) not in sys.path:
    sys.path.insert(0, str(PYTHON_ROOT))

_EXVS_PRIVATE = Path(__file__).resolve().parents[3] / "EmptyX.Theme" / "Private"
if _EXVS_PRIVATE.is_dir() and str(_EXVS_PRIVATE) not in sys.path:
    sys.path.insert(0, str(_EXVS_PRIVATE))

try:
    from exvs_tui import load_tui_theme  # noqa: E402
except Exception:
    load_tui_theme = None

from rich import box  # noqa: E402
from rich.console import Console  # noqa: E402
from rich.layout import Layout  # noqa: E402
from rich.live import Live  # noqa: E402
from rich.panel import Panel  # noqa: E402
from rich.table import Table  # noqa: E402
from rich.text import Text  # noqa: E402

from core.accounts import AccountStore  # noqa: E402
from core.auth_check import check_auth  # noqa: E402
from core.config import config  # noqa: E402
from core.engines.instagram import instagram_engine, scrub_secrets  # noqa: E402
from core.schemas import model_to_dict  # noqa: E402
from core.watchlist import (  # noqa: E402
    TERMINAL_SKIP_CATEGORIES,
    add_account,
    load_watchlist,
    mark_failed,
    mark_synced,
    update_account,
)


_DEFAULT_IG_THEME = {
    "surface0": "#313244",
    "surface1": "#45475a",
    "overlay0": "#6c7086",
    "text": "#cdd6f4",
    "subtext0": "#a6adc8",
    "blue": "#89b4fa",
    "lavender": "#b4befe",
    "teal": "#94e2d5",
    "green": "#a6e3a1",
    "yellow": "#f9e2af",
    "peach": "#fab387",
    "red": "#f38ba8",
}


def _load_ig_theme(loader=None) -> Dict[str, str]:
    merged = dict(_DEFAULT_IG_THEME)
    active_loader = loader if loader is not None else load_tui_theme
    try:
        if active_loader is not None:
            tokens = active_loader() or {}
            if isinstance(tokens, dict):
                if tokens.get("accent"):
                    merged["blue"] = str(tokens["accent"])
                    merged["lavender"] = str(tokens["accent"])
                if tokens.get("primary"):
                    merged["teal"] = str(tokens["primary"])
                if tokens.get("success"):
                    merged["green"] = str(tokens["success"])
                if tokens.get("warning"):
                    merged["yellow"] = str(tokens["warning"])
                if tokens.get("error"):
                    merged["red"] = str(tokens["error"])
                if tokens.get("text"):
                    merged["text"] = str(tokens["text"])
                if tokens.get("muted"):
                    merged["subtext0"] = str(tokens["muted"])
                if tokens.get("border"):
                    merged["surface1"] = str(tokens["border"])
    except Exception:
        pass
    return merged


THEME = _load_ig_theme()

TAB_ORDER = ("posts", "reels", "stories", "highlights", "tagged")
TAB_SHORT = {
    "posts": "P",
    "reels": "R",
    "stories": "S",
    "highlights": "H",
    "tagged": "T",
}
TAB_KEYS = {
    "1": "posts",
    "2": "reels",
    "3": "stories",
    "4": "highlights",
    "5": "tagged",
}

UNICODE_GLYPHS = {
    "brand": "◈",
    "pointer": "▸",
    "checked": "◉",
    "unchecked": "○",
    "disabled": "◌",
    "error": "✕",
    "bar_full": "━",
    "bar_empty": "─",
    "rule": "─",
    "sep": "·",
    "dash": "—",
    "arrows": "↑/↓",
}

ASCII_GLYPHS = {
    "brand": "*",
    "pointer": ">",
    "checked": "[x]",
    "unchecked": "[ ]",
    "disabled": "[-]",
    "error": "[!]",
    "bar_full": "#",
    "bar_empty": "-",
    "rule": "-",
    "sep": "|",
    "dash": "-",
    "arrows": "Up/Dn",
}

_RESERVED_IG_PATHS = {"p", "reel", "reels", "stories", "explore", "accounts", "tv", "direct"}


def _select_glyphs(no_color: bool = False, encoding: Optional[str] = None) -> Dict[str, str]:
    if no_color:
        return dict(ASCII_GLYPHS)
    eff_enc = (encoding or getattr(sys.stdout, "encoding", None) or "utf-8").strip() or "utf-8"
    try:
        for glyph in UNICODE_GLYPHS.values():
            glyph.encode(eff_enc)
    except (LookupError, UnicodeEncodeError):
        return dict(ASCII_GLYPHS)
    return dict(UNICODE_GLYPHS)


def _normalize_handle_input(raw: str) -> str:
    text = (raw or "").strip()
    if not text:
        return ""
    text = text.split("?", 1)[0].split("#", 1)[0].strip()
    match = re.search(r"instagram\.com/([^/\s]+)", text, flags=re.IGNORECASE)
    if match:
        seg = match.group(1).lstrip("@").strip()
        if seg.lower() in _RESERVED_IG_PATHS:
            return ""
        return seg
    return text.lstrip("@").strip("/").strip()


def _default_appdata_dir() -> Path:
    appdata = os.environ.get("APPDATA", "")
    base = Path(appdata) if appdata else Path.home()
    return base / "EmptyX" / "Downloader"


def _parse_iso_utc(raw: Optional[str]) -> Optional[datetime]:
    text = (raw or "").strip()
    if not text:
        return None
    if text.endswith("Z"):
        text = text[:-1] + "+00:00"
    try:
        dt_val = datetime.fromisoformat(text)
    except ValueError:
        return None
    if dt_val.tzinfo is None:
        return dt_val.replace(tzinfo=timezone.utc)
    return dt_val.astimezone(timezone.utc)


def _relative_age(raw_ts: Optional[str], now: Optional[datetime] = None) -> str:
    dt_val = _parse_iso_utc(raw_ts)
    if dt_val is None:
        return "never"
    ref = (now or datetime.now(timezone.utc)).astimezone(timezone.utc)
    seconds = max(0.0, (ref - dt_val).total_seconds())
    if seconds < 60:
        return "just now"
    if seconds < 3600:
        return f"{int(seconds // 60)}m ago"
    if seconds < 86400:
        return f"{int(seconds // 3600)}h ago"
    return f"{int(seconds // 86400)}d ago"


def _normalize_session_key(session_key: Optional[str]) -> str:
    raw = (session_key or "").strip()
    return raw if raw else "default"


def _resolve_session_bucket_key(sessions: Dict[str, Any], session_key: str) -> str:
    eff_key = _normalize_session_key(session_key)
    if eff_key in sessions:
        return eff_key
    if eff_key == "anonymous" and "default" in sessions:
        return "default"
    return eff_key


def _read_safety_summary(
    safety_path: Path,
    session_key: str,
    daily_limit_default: int = 500,
    now: Optional[datetime] = None,
) -> Dict[str, Any]:
    ref_utc = (now or datetime.now(timezone.utc)).astimezone(timezone.utc)
    today_utc = ref_utc.strftime("%Y-%m-%d")
    eff_key = _normalize_session_key(session_key)
    summary: Dict[str, Any] = {
        "status": "Clean",
        "is_blocked": False,
        "reason": None,
        "blocked_until": None,
        "downloaded_today": 0,
        "daily_limit": daily_limit_default,
        "session_key": eff_key,
    }

    if not safety_path.exists():
        return summary

    try:
        raw = json.loads(safety_path.read_text(encoding="utf-8-sig"))
    except Exception:
        return summary

    if not isinstance(raw, dict):
        return summary

    ig_block = raw.get("Instagram")
    if not isinstance(ig_block, dict):
        return summary

    session_data: Optional[Dict[str, Any]] = None
    sessions = ig_block.get("Sessions")
    if isinstance(sessions, dict):
        bucket_key = _resolve_session_bucket_key(sessions, eff_key)
        summary["session_key"] = bucket_key
        candidate = sessions.get(bucket_key)
        if isinstance(candidate, dict):
            session_data = candidate
    else:
        session_data = ig_block

    if not session_data:
        return summary

    status_val = str(session_data.get("Status") or "Clean")
    blocked_until_raw = session_data.get("BlockedUntil")
    blocked_dt = _parse_iso_utc(blocked_until_raw) if blocked_until_raw else None
    is_blocked = bool(blocked_dt is not None and blocked_dt > ref_utc and status_val.lower() != "clean")

    summary["status"] = status_val if is_blocked else "Clean"
    summary["is_blocked"] = is_blocked
    summary["reason"] = session_data.get("Reason") if is_blocked else None
    summary["blocked_until"] = blocked_until_raw if is_blocked else None

    dq = session_data.get("DailyQuota")
    if isinstance(dq, dict):
        limit_val = int(dq.get("Limit") or daily_limit_default)
        summary["daily_limit"] = limit_val
        if dq.get("Date") == today_utc:
            summary["downloaded_today"] = int(dq.get("Downloaded") or 0)

    return summary


def _load_raw_safety_state(safety_path: Path) -> Dict[str, Any]:
    if not safety_path.exists():
        return {}
    try:
        raw = json.loads(safety_path.read_text(encoding="utf-8-sig"))
        return raw if isinstance(raw, dict) else {}
    except Exception:
        return {}


def _atomic_write_json(path: Path, payload: Dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = path.parent / f".{path.name}.{os.getpid()}.{threading.get_ident()}.tmp"
    try:
        tmp_path.write_text(json.dumps(payload, indent=2), encoding="utf-8")
        os.replace(tmp_path, path)
    finally:
        if tmp_path.exists():
            try:
                tmp_path.unlink()
            except Exception:
                pass


def _ensure_instagram_session_bucket(
    raw: Dict[str, Any],
    session_key: str,
    daily_limit_default: int,
    today_utc: str,
) -> Dict[str, Any]:
    raw["SchemaVersion"] = 2

    ig_block = raw.get("Instagram")
    if not isinstance(ig_block, dict):
        ig_block = {}
        raw["Instagram"] = ig_block

    sessions = ig_block.get("Sessions")
    if not isinstance(sessions, dict):
        sessions = {}
        legacy_keys = ("Status", "Reason", "BlockedUntil", "LastStrike")
        if any(k in ig_block for k in legacy_keys):
            sessions["default"] = {
                "Status": ig_block.pop("Status", "Clean"),
                "Reason": ig_block.pop("Reason", None),
                "BlockedUntil": ig_block.pop("BlockedUntil", None),
                "LastStrike": ig_block.pop("LastStrike", None),
                "StrikeHistory": [],
                "DailyQuota": {"Date": today_utc, "Downloaded": 0, "Limit": daily_limit_default},
            }
        ig_block["Sessions"] = sessions

    bucket_key = _resolve_session_bucket_key(sessions, session_key)
    sess = sessions.get(bucket_key)
    if not isinstance(sess, dict):
        sess = {
            "Status": "Clean",
            "Reason": None,
            "BlockedUntil": None,
            "LastStrike": None,
            "StrikeHistory": [],
            "DailyQuota": {"Date": today_utc, "Downloaded": 0, "Limit": daily_limit_default},
        }
        sessions[bucket_key] = sess

    if not isinstance(sess.get("StrikeHistory"), list):
        sess["StrikeHistory"] = []
    if not isinstance(sess.get("DailyQuota"), dict):
        sess["DailyQuota"] = {"Date": today_utc, "Downloaded": 0, "Limit": daily_limit_default}
    return sess


def _record_safety_quota(
    safety_path: Path,
    session_key: str,
    items_downloaded: int,
    daily_limit_default: int = 500,
    now: Optional[datetime] = None,
) -> Dict[str, Any]:
    ref_utc = (now or datetime.now(timezone.utc)).astimezone(timezone.utc)
    today_utc = ref_utc.strftime("%Y-%m-%d")
    raw = _load_raw_safety_state(safety_path)
    sess = _ensure_instagram_session_bucket(raw, session_key, daily_limit_default, today_utc)

    dq = sess["DailyQuota"]
    limit_val = int(dq.get("Limit") or daily_limit_default)
    prev_downloaded = int(dq.get("Downloaded") or 0) if dq.get("Date") == today_utc else 0
    sess["DailyQuota"] = {
        "Date": today_utc,
        "Downloaded": prev_downloaded + max(0, int(items_downloaded)),
        "Limit": limit_val,
    }
    _atomic_write_json(safety_path, raw)
    return _read_safety_summary(safety_path, session_key, daily_limit_default=limit_val, now=ref_utc)


def _record_safety_strike(
    safety_path: Path,
    session_key: str,
    reason: str,
    daily_limit_default: int = 500,
    now: Optional[datetime] = None,
) -> Dict[str, Any]:
    ref_utc = (now or datetime.now(timezone.utc)).astimezone(timezone.utc)
    today_utc = ref_utc.strftime("%Y-%m-%d")
    cutoff_utc = ref_utc - timedelta(hours=24)

    raw = _load_raw_safety_state(safety_path)
    sess = _ensure_instagram_session_bucket(raw, session_key, daily_limit_default, today_utc)

    pruned: List[Dict[str, Any]] = []
    for entry in sess.get("StrikeHistory", []):
        if not isinstance(entry, dict):
            continue
        ts_raw = entry.get("Timestamp")
        ts_dt = _parse_iso_utc(str(ts_raw)) if ts_raw else None
        if ts_dt is not None and ts_dt > cutoff_utc:
            pruned.append(
                {
                    "Type": str(entry.get("Type") or "VelocityLimit"),
                    "Timestamp": ts_dt.isoformat(),
                    "Reason": str(entry.get("Reason") or ""),
                }
            )

    pruned.append(
        {
            "Type": "VelocityLimit",
            "Timestamp": ref_utc.isoformat(),
            "Reason": reason,
        }
    )

    velocity_count = sum(1 for item in pruned if item.get("Type") == "VelocityLimit")
    if velocity_count >= 3:
        effective_status = "SoftBan"
        effective_reason = f"[Auto-Escalated 3x VelocityLimit/24h] {reason}"
        blocked_until = ref_utc + timedelta(hours=24)
    else:
        effective_status = "VelocityLimit"
        effective_reason = reason
        blocked_until = ref_utc + timedelta(hours=1)

    sess["Status"] = effective_status
    sess["Reason"] = effective_reason
    sess["BlockedUntil"] = blocked_until.isoformat()
    sess["LastStrike"] = ref_utc.isoformat()
    sess["StrikeHistory"] = pruned

    _atomic_write_json(safety_path, raw)
    dq_limit = int((sess.get("DailyQuota") or {}).get("Limit") or daily_limit_default)
    return _read_safety_summary(safety_path, session_key, daily_limit_default=dq_limit, now=ref_utc)


def _escape_sql_like(value: str) -> str:
    return value.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")


def _query_archive_counts_bulk(
    archive_path: Optional[Path],
    entries: List[Dict[str, Any]],
) -> Dict[str, Optional[int]]:
    if not entries:
        return {}
    usernames = [str(e.get("username") or "").strip() for e in entries if str(e.get("username") or "").strip()]
    if not archive_path:
        return {u: None for u in usernames}
    if not archive_path.exists():
        return {u: 0 for u in usernames}

    try:
        conn = sqlite3.connect(f"file:{archive_path}?mode=ro", uri=True, timeout=0.25)
    except sqlite3.Error:
        try:
            conn = sqlite3.connect(str(archive_path), timeout=0.25)
        except sqlite3.Error:
            return {u: None for u in usernames}

    results: Dict[str, Optional[int]] = {}
    try:
        cur = conn.cursor()
        for entry in entries:
            uname = str(entry.get("username") or "").strip()
            if not uname:
                continue
            uid = str(entry.get("user_id") or "").strip()
            p_user = f"instagram\\_{_escape_sql_like(uname)}\\_%"
            try:
                if uid:
                    p_uid = f"instagram\\_{_escape_sql_like(uid)}\\_%"
                    cur.execute(
                        "SELECT count(*) FROM archive WHERE entry LIKE ? ESCAPE '\\' OR entry LIKE ? ESCAPE '\\'",
                        (p_user, p_uid),
                    )
                else:
                    cur.execute(
                        "SELECT count(*) FROM archive WHERE entry LIKE ? ESCAPE '\\'",
                        (p_user,),
                    )
                row = cur.fetchone()
                results[uname] = int(row[0]) if row else 0
            except sqlite3.Error:
                results[uname] = None
    finally:
        try:
            conn.close()
        except Exception:
            pass
    return results


def _query_archive_count(
    archive_path: Optional[Path],
    username: str,
    user_id: Optional[str] = None,
) -> Optional[int]:
    clean = (username or "").strip()
    if not clean:
        return None
    counts = _query_archive_counts_bulk(archive_path, [{"username": clean, "user_id": user_id}])
    return counts.get(clean)


@dataclass
class IGTUIState:
    entries: List[Dict[str, Any]] = field(default_factory=list)
    selected_usernames: Set[str] = field(default_factory=set)
    cursor_idx: int = 0
    scroll_offset: int = 0
    active_tabs: Dict[str, bool] = field(
        default_factory=lambda: {
            "posts": True,
            "reels": True,
            "stories": False,
            "highlights": False,
            "tagged": False,
        }
    )
    smart_update: bool = True
    dry_run: bool = False
    abort_after: int = 5
    sort_mode: str = "watchlist"
    _watchlist_order: List[str] = field(default_factory=list)
    auth_summary: Dict[str, Any] = field(default_factory=dict)
    safety_summary: Dict[str, Any] = field(default_factory=dict)
    is_running: bool = False
    cancel_event: threading.Event = field(default_factory=threading.Event)
    modal_mode: Optional[str] = None
    modal_buffer: str = ""
    filter_query: str = ""
    progress_current: int = 0
    progress_total: int = 0
    current_target: Optional[str] = None
    session_downloaded: int = 0
    session_skipped: int = 0
    status_message: str = "Ready"
    log_lines: deque = field(default_factory=lambda: deque(maxlen=50))
    lock: threading.RLock = field(default_factory=threading.RLock)
    watchlist_path: Optional[Path] = None
    accounts_path: Optional[Path] = None
    safety_path: Optional[Path] = None
    archive_path: Optional[Path] = None
    output_dir: str = "E:\\IDM\\IG"
    cookies_file: Optional[str] = None
    browser_cookies: Optional[str] = None
    min_delay: float = 15.0
    max_delay: float = 45.0
    default_content_types: List[str] = field(default_factory=lambda: ["posts", "reels"])
    _version: int = 0
    _last_max_rows: int = 16

    def _touch(self) -> None:
        with self.lock:
            self._version += 1

    def filtered_entries(self) -> List[Dict[str, Any]]:
        needle = (self.filter_query or "").strip().lower()
        with self.lock:
            if not needle:
                return list(self.entries)
            matched: List[Dict[str, Any]] = []
            for entry in self.entries:
                uname = str(entry.get("username") or "").lower()
                tags = [str(t).lower() for t in (entry.get("tags") or [])]
                if needle in uname or any(needle in t for t in tags):
                    matched.append(entry)
            return matched

    def _sync_scroll_window(self, total_visible: int, max_rows: Optional[int] = None) -> None:
        rows = max(1, int(max_rows if max_rows is not None else self._last_max_rows))
        if total_visible <= 0:
            self.cursor_idx = 0
            self.scroll_offset = 0
            return
        self.cursor_idx = max(0, min(total_visible - 1, self.cursor_idx))
        if self.cursor_idx < self.scroll_offset:
            self.scroll_offset = self.cursor_idx
        elif self.cursor_idx >= self.scroll_offset + rows:
            self.scroll_offset = self.cursor_idx - rows + 1
        max_offset = max(0, total_visible - rows)
        self.scroll_offset = max(0, min(max_offset, self.scroll_offset))

    @classmethod
    def from_paths(
        cls,
        watchlist_path: Optional[Path] = None,
        accounts_path: Optional[Path] = None,
        safety_path: Optional[Path] = None,
        archive_path: Optional[Path] = None,
        output_dir: Optional[str] = None,
        cookies_file: Optional[str] = None,
        browser_cookies: Optional[str] = None,
        initial_target: Optional[str] = None,
        dry_run: bool = False,
        smart_update: Optional[bool] = None,
        abort_after: Optional[int] = None,
    ) -> "IGTUIState":
        config.load()
        base_dir = _default_appdata_dir()

        eff_wl = Path(watchlist_path) if watchlist_path is not None else (base_dir / "ig_watchlist.json")
        eff_accts = Path(accounts_path) if accounts_path is not None else (base_dir / "accounts.json")
        eff_safety = Path(safety_path) if safety_path is not None else (base_dir / "safety.json")
        eff_output = output_dir or str(config.get("InstagramPath") or "E:\\IDM\\IG")
        default_archive = Path(eff_output) / ".archive" / "gallery_dl_archive.sqlite"
        eff_archive = (
            Path(archive_path)
            if archive_path is not None
            else Path(str(config.get("InstagramArchivePath") or default_archive))
        )

        min_cookie_cfg = config.get("InstagramMinCookieHours")
        min_cookie_hours = float(min_cookie_cfg) if min_cookie_cfg is not None else 48.0
        daily_limit = int(config.get("InstagramDailyItemLimit") or 500)
        min_delay = float(config.get("InstagramAccountDelayMin") or 15.0)
        max_delay = float(config.get("InstagramAccountDelayMax") or 45.0)

        auth_report = check_auth(
            cookies_file=cookies_file,
            browser_cookies=browser_cookies,
            online=False,
            skip_binary_check=True,
            min_cookie_hours=min_cookie_hours,
        )
        session_key = str(auth_report.get("session_key") or "anonymous")
        safety_report = _read_safety_summary(eff_safety, session_key, daily_limit_default=daily_limit)

        cfg, _ = load_watchlist(eff_wl)
        store = AccountStore(path=eff_accts)

        entries: List[Dict[str, Any]] = []
        for entry in cfg.accounts:
            row = model_to_dict(entry)
            ident = store.find_by_username(entry.username)
            if ident is not None:
                row["user_id"] = row.get("user_id") or ident.user_id
                row["aliases"] = list(ident.aliases)
            else:
                row["aliases"] = []
            entries.append(row)

        archive_counts = _query_archive_counts_bulk(eff_archive, entries)
        for row in entries:
            row["archived_count"] = archive_counts.get(row["username"])

        eff_smart_update = bool(cfg.defaults.smart_update) if smart_update is None else bool(smart_update)
        eff_abort_after = int(abort_after) if (abort_after is not None and int(abort_after) > 0) else 5

        state = cls(
            entries=entries,
            smart_update=eff_smart_update,
            dry_run=bool(dry_run),
            abort_after=eff_abort_after,
            _watchlist_order=[row["username"] for row in entries],
            auth_summary=auth_report,
            safety_summary=safety_report,
            watchlist_path=eff_wl,
            accounts_path=eff_accts,
            safety_path=eff_safety,
            archive_path=eff_archive,
            output_dir=eff_output,
            cookies_file=cookies_file,
            browser_cookies=browser_cookies,
            min_delay=min_delay,
            max_delay=max_delay,
            default_content_types=list(cfg.defaults.content_types or ["posts", "reels"]),
        )

        if initial_target and initial_target.strip():
            state.add_target_entry(initial_target, persist=False)

        return state

    def current_entry(self) -> Optional[Dict[str, Any]]:
        visible = self.filtered_entries()
        if not visible or self.cursor_idx < 0 or self.cursor_idx >= len(visible):
            return None
        return visible[self.cursor_idx]

    def is_selected(self, username: str) -> bool:
        needle = (username or "").strip().lower()
        return any(item.lower() == needle for item in self.selected_usernames)

    def move_cursor(self, delta: int) -> None:
        visible = self.filtered_entries()
        with self.lock:
            if not visible:
                self.cursor_idx = 0
                self.scroll_offset = 0
            else:
                self.cursor_idx = max(0, min(len(visible) - 1, self.cursor_idx + delta))
                self._sync_scroll_window(len(visible))
            self._version += 1

    def toggle_select_current(self) -> bool:
        entry = self.current_entry()
        if entry is None:
            return False
        uname = entry["username"]
        with self.lock:
            existing = next((u for u in self.selected_usernames if u.lower() == uname.lower()), None)
            if existing is not None:
                self.selected_usernames.remove(existing)
                self._version += 1
                return False
            self.selected_usernames.add(uname)
            self._version += 1
            return True

    def select_all_active(self) -> int:
        selected: Set[str] = set()
        for entry in self.filtered_entries():
            if not entry.get("enabled", True):
                continue
            err_cat = str(entry.get("last_error_category") or "").strip().upper()
            if err_cat in TERMINAL_SKIP_CATEGORIES:
                continue
            selected.add(entry["username"])
        with self.lock:
            self.selected_usernames = selected
            self._version += 1
        return len(selected)

    select_all_stale = select_all_active

    def toggle_current_enabled(self, persist: bool = True) -> Optional[bool]:
        entry = self.current_entry()
        if entry is None:
            return None

        uname = entry["username"]
        err_cat = str(entry.get("last_error_category") or "").strip().upper()
        currently_enabled = bool(entry.get("enabled", True))
        has_error = bool(err_cat)

        if not currently_enabled or has_error:
            if persist and self.watchlist_path is not None:
                res = update_account(uname, path=self.watchlist_path, enabled=True)
                updated_entry = res.get("entry") if res.get("updated") else None
            else:
                updated_entry = None

            with self.lock:
                if updated_entry is not None:
                    entry["enabled"] = bool(updated_entry.get("enabled", True))
                    entry["last_error_category"] = updated_entry.get("last_error_category")
                    entry["last_error_at"] = updated_entry.get("last_error_at")
                    entry["consecutive_failures"] = int(updated_entry.get("consecutive_failures") or 0)
                else:
                    entry["enabled"] = True
                    entry["last_error_category"] = None
                    entry["last_error_at"] = None
                    entry["consecutive_failures"] = 0
                self.status_message = f"Enabled @{uname}" + (" (cleared error)" if has_error else "")
                self._version += 1
            self.append_log(f"[Watchlist] Enabled @{uname}" + (" and cleared error state." if has_error else "."))
            return True

        if persist and self.watchlist_path is not None:
            update_account(uname, path=self.watchlist_path, enabled=False)

        with self.lock:
            entry["enabled"] = False
            self.selected_usernames = {u for u in self.selected_usernames if u.lower() != uname.lower()}
            self.status_message = f"Disabled @{uname}"
            self._version += 1
        self.append_log(f"[Watchlist] Disabled @{uname}.")
        return False

    def cycle_sort_mode(self) -> str:
        modes = ("watchlist", "oldest", "archived")
        cur_idx = modes.index(self.sort_mode) if self.sort_mode in modes else 0
        next_mode = modes[(cur_idx + 1) % len(modes)]

        with self.lock:
            pinned_entry = self.current_entry()
            pinned_username = pinned_entry["username"].lower() if pinned_entry is not None else None
            base_pos = {u.lower(): idx for idx, u in enumerate(self._watchlist_order)}

            def _base_rank(item: Dict[str, Any], fallback_idx: int) -> int:
                return base_pos.get(str(item.get("username") or "").lower(), len(base_pos) + fallback_idx)

            indexed = list(enumerate(self.entries))
            if next_mode == "watchlist":
                indexed.sort(key=lambda pair: _base_rank(pair[1], pair[0]))
            elif next_mode == "oldest":
                indexed.sort(
                    key=lambda pair: (
                        0 if not pair[1].get("last_synced_at") else 1,
                        str(pair[1].get("last_synced_at") or ""),
                        _base_rank(pair[1], pair[0]),
                    )
                )
            elif next_mode == "archived":
                indexed.sort(
                    key=lambda pair: (
                        -(pair[1].get("archived_count") if pair[1].get("archived_count") is not None else -1),
                        _base_rank(pair[1], pair[0]),
                    )
                )

            self.entries = [pair[1] for pair in indexed]
            self.sort_mode = next_mode
            visible_after = self.filtered_entries()
            if pinned_username is not None:
                for idx, item in enumerate(visible_after):
                    if str(item.get("username") or "").lower() == pinned_username:
                        self.cursor_idx = idx
                        break
            self._sync_scroll_window(len(visible_after))
            self.status_message = f"Sort: {next_mode}"
            self._version += 1
        return next_mode

    def toggle_tab(self, tab_key: str) -> bool:
        key = TAB_KEYS.get(tab_key, str(tab_key).strip().lower())
        if key not in self.active_tabs:
            return False
        with self.lock:
            self.active_tabs[key] = not self.active_tabs[key]
            self._version += 1
        return True

    def add_target_entry(self, username: str, persist: bool = True) -> Optional[Dict[str, Any]]:
        clean = _normalize_handle_input(username)
        if not clean:
            return None

        for entry in self.entries:
            if entry["username"].lower() == clean.lower():
                with self.lock:
                    self.selected_usernames.add(entry["username"])
                    visible_now = self.filtered_entries()
                    for v_idx, v_entry in enumerate(visible_now):
                        if v_entry["username"].lower() == clean.lower():
                            self.cursor_idx = v_idx
                            self._sync_scroll_window(len(visible_now))
                            break
                    self.status_message = f"Selected @{entry['username']}"
                    self._version += 1
                return entry

        if persist and self.watchlist_path is not None:
            res = add_account(clean, path=self.watchlist_path)
            new_row = dict(res["entry"])
        else:
            new_row = {
                "username": clean,
                "user_id": None,
                "content_types": None,
                "enabled": True,
                "tags": [],
                "last_synced_at": None,
                "last_error_category": None,
                "last_error_at": None,
                "consecutive_failures": 0,
            }

        new_row["aliases"] = []
        new_row["archived_count"] = _query_archive_count(self.archive_path, clean, user_id=new_row.get("user_id"))
        with self.lock:
            self.entries.append(new_row)
            if not any(u.lower() == new_row["username"].lower() for u in self._watchlist_order):
                self._watchlist_order.append(new_row["username"])
            self.selected_usernames.add(new_row["username"])
            visible_now = self.filtered_entries()
            for v_idx, v_entry in enumerate(visible_now):
                if v_entry["username"].lower() == new_row["username"].lower():
                    self.cursor_idx = v_idx
                    self._sync_scroll_window(len(visible_now))
                    break
            self._version += 1
        self.append_log(f"[+] Added @{clean} to watchlist queue.")
        return new_row

    def append_log(self, message: str) -> None:
        stamp = datetime.now().strftime("%H:%M:%S")
        safe = scrub_secrets(str(message or ""))
        with self.lock:
            self.log_lines.append(f"{stamp} {safe}")
            self._version += 1

    def refresh_auth_and_safety(self) -> None:
        config.load()
        min_cookie_cfg = config.get("InstagramMinCookieHours")
        min_cookie_hours = float(min_cookie_cfg) if min_cookie_cfg is not None else 48.0
        daily_limit = int(config.get("InstagramDailyItemLimit") or 500)
        auth_report = check_auth(
            cookies_file=self.cookies_file,
            browser_cookies=self.browser_cookies,
            online=False,
            skip_binary_check=True,
            min_cookie_hours=min_cookie_hours,
        )
        session_key = str(auth_report.get("session_key") or "anonymous")
        safety_report = (
            _read_safety_summary(self.safety_path, session_key, daily_limit_default=daily_limit)
            if self.safety_path is not None
            else dict(self.safety_summary)
        )
        with self.lock:
            self.auth_summary = auth_report
            self.safety_summary = safety_report
            self.status_message = "Auth & safety refreshed"
            self._version += 1
        self.append_log(f"[Auth] {auth_report.get('auth_mode', 'Unknown')} (valid={auth_report.get('is_valid')})")

    def handle_key(
        self,
        key: str,
        start_cb: Optional[Callable[[bool], None]] = None,
    ) -> bool:
        if self.modal_mode == "add_target":
            if key in ("\r", "\n", "ENTER"):
                candidate = self.modal_buffer.strip()
                with self.lock:
                    self.modal_mode = None
                    self.modal_buffer = ""
                    self._version += 1
                if candidate:
                    self.add_target_entry(candidate, persist=True)
                return True
            if key in ("\x1b", "ESC"):
                with self.lock:
                    self.modal_mode = None
                    self.modal_buffer = ""
                    self._version += 1
                return True
            if key in ("\x08", "\x7f", "BACKSPACE"):
                with self.lock:
                    self.modal_buffer = self.modal_buffer[:-1]
                    self._version += 1
                return True
            if len(key) == 1 and key.isprintable():
                with self.lock:
                    self.modal_buffer += key
                    self._version += 1
            return True

        if self.modal_mode == "filter":
            if key in ("\r", "\n", "ENTER"):
                with self.lock:
                    self.modal_mode = None
                    self.status_message = f"Filter: {self.filter_query}" if self.filter_query else "Filter cleared"
                    self._version += 1
                return True
            if key in ("\x1b", "ESC"):
                with self.lock:
                    self.modal_mode = None
                    self.filter_query = ""
                    self.cursor_idx = 0
                    self.scroll_offset = 0
                    self.status_message = "Filter cleared"
                    self._version += 1
                return True
            if key in ("\x08", "\x7f", "BACKSPACE"):
                with self.lock:
                    self.filter_query = self.filter_query[:-1]
                    self.cursor_idx = 0
                    self.scroll_offset = 0
                    self._version += 1
                return True
            if len(key) == 1 and key.isprintable():
                with self.lock:
                    self.filter_query += key
                    self.cursor_idx = 0
                    self.scroll_offset = 0
                    self._version += 1
            return True

        if key in ("\x1b", "ESC") and self.filter_query:
            with self.lock:
                self.filter_query = ""
                self.cursor_idx = 0
                self.scroll_offset = 0
                self.status_message = "Filter cleared"
                self._version += 1
            return True

        low = key.lower() if len(key) == 1 else key
        if low == "q":
            if self.is_running:
                self.cancel_event.set()
                with self.lock:
                    self.status_message = "Stopping after current account..."
                    self._version += 1
                return True
            return False

        if low == "x":
            self.cancel_event.set()
            with self.lock:
                self.status_message = "Cancel requested (finishing active item)"
                self._version += 1
            self.append_log("[!] Cancel requested; stopping after active account finishes.")
            return True

        if key in ("DOWN", "j", "J"):
            self.move_cursor(1)
            return True

        if key in ("UP", "k", "K"):
            self.move_cursor(-1)
            return True

        if key == "HOME":
            visible = self.filtered_entries()
            with self.lock:
                if visible:
                    self.cursor_idx = 0
                    self.scroll_offset = 0
                self._version += 1
            return True

        if key == "END":
            visible = self.filtered_entries()
            with self.lock:
                if visible:
                    self.cursor_idx = len(visible) - 1
                    self._sync_scroll_window(len(visible))
                self._version += 1
            return True

        if key == "PGUP":
            self.move_cursor(-10)
            return True

        if key == "PGDN":
            self.move_cursor(10)
            return True

        if key in (" ", "SPACE"):
            self.toggle_select_current()
            return True

        if low == "a":
            selected_n = self.select_all_active()
            with self.lock:
                self.status_message = f"Selected {selected_n} active account(s)"
                self._version += 1
            return True

        if low == "e":
            self.toggle_current_enabled(persist=True)
            return True

        if low == "o":
            self.cycle_sort_mode()
            return True

        if key == "/":
            with self.lock:
                self.modal_mode = "filter"
                self._version += 1
            return True

        if key in TAB_KEYS:
            self.toggle_tab(key)
            return True

        if low == "m":
            with self.lock:
                self.smart_update = not self.smart_update
                self._version += 1
            return True

        if low == "v":
            with self.lock:
                self.dry_run = not self.dry_run
                self._version += 1
            return True

        if key == "+" and not self.is_running:
            with self.lock:
                self.modal_mode = "add_target"
                self.modal_buffer = ""
                self._version += 1
            return True

        if low == "c":
            self.refresh_auth_and_safety()
            return True

        if low in ("s", "d"):
            want_dry = (low == "d") or self.dry_run
            if self.is_running:
                with self.lock:
                    self.status_message = "Batch already running"
                    self._version += 1
                return True
            if start_cb is not None:
                start_cb(want_dry)
            else:
                with self.lock:
                    self.dry_run = want_dry
                    self._version += 1
            return True

        return True

    def run_batch_sync(
        self,
        engine_factory: Optional[Callable[[], Any]] = None,
        sleeper: Optional[Callable[[float], Any]] = None,
        jitter_fn: Optional[Callable[[], float]] = None,
    ) -> Dict[str, Any]:
        processed = 0
        total_downloaded = 0
        total_skipped = 0
        cancelled = False
        status_override: Optional[str] = None

        try:
            with self.lock:
                selected_lower = {u.lower() for u in self.selected_usernames}
                queue = [e["username"] for e in self.entries if e["username"].lower() in selected_lower]
                if not queue:
                    cur = self.current_entry()
                    if cur is not None:
                        queue = [cur["username"]]

            if not queue:
                status_override = "No accounts selected"
                return {"processed": 0, "downloaded": 0, "skipped": 0, "cancelled": False}

            selected_tabs = [t for t in TAB_ORDER if self.active_tabs.get(t)]
            if not selected_tabs:
                selected_tabs = list(self.default_content_types or ["posts", "reels"])

            session_key = _normalize_session_key(
                str(
                    (self.auth_summary or {}).get("session_key")
                    or (self.safety_summary or {}).get("session_key")
                    or "default"
                )
            )
            daily_limit = int((self.safety_summary or {}).get("daily_limit") or 500)

            if not self.dry_run and self.safety_path is not None:
                latest_safety = _read_safety_summary(
                    self.safety_path,
                    session_key,
                    daily_limit_default=daily_limit,
                )
                with self.lock:
                    self.safety_summary = latest_safety
                    self._version += 1
                if latest_safety.get("is_blocked"):
                    st_label = str(latest_safety.get("status") or "Blocked")
                    blocked_until = str(latest_safety.get("blocked_until") or "unknown")
                    self.append_log(f"[SAFETY_BLOCKED] Cooldown active ({st_label}) until {blocked_until}")
                    status_override = f"Safety blocked ({st_label})"
                    return {"processed": 0, "downloaded": 0, "skipped": 0, "cancelled": False}
                dl_today = int(latest_safety.get("downloaded_today") or 0)
                dl_lim = int(latest_safety.get("daily_limit") or daily_limit)
                if dl_today >= dl_lim:
                    self.append_log(f"[QUOTA_REACHED] Daily limit ({dl_today}/{dl_lim}) reached")
                    status_override = f"Daily quota reached ({dl_today}/{dl_lim})"
                    return {"processed": 0, "downloaded": 0, "skipped": 0, "cancelled": False}

            engine = engine_factory() if engine_factory is not None else instagram_engine
            eff_sleeper: Callable[[float], Any] = (
                sleeper if sleeper is not None else (lambda sec: self.cancel_event.wait(timeout=sec))
            )
            eff_jitter: Callable[[], float] = (
                jitter_fn
                if jitter_fn is not None
                else (lambda: random.uniform(self.min_delay, max(self.min_delay, self.max_delay)))
            )

            with self.lock:
                self.is_running = True
                self.cancel_event.clear()
                self.progress_current = 0
                self.progress_total = len(queue)
                self.current_target = None
                self.status_message = f"Running batch ({len(queue)} account(s))..."
                self._version += 1

            for idx, uname in enumerate(queue, 1):
                if self.cancel_event.is_set():
                    cancelled = True
                    break

                with self.lock:
                    self.current_target = uname
                    self.status_message = f"[{idx}/{len(queue)}] @{uname} ({', '.join(selected_tabs)})"
                    self._version += 1

                res = engine.download_account(
                    target=uname,
                    output_dir=self.output_dir,
                    content_types=selected_tabs,
                    cookies_file=self.cookies_file,
                    browser_cookies=self.browser_cookies,
                    archive_file=str(self.archive_path) if self.archive_path else None,
                    smart_update=self.smart_update,
                    abort_after=self.abort_after,
                    dry_run=self.dry_run,
                    no_color=True,
                )

                dl_count = int(getattr(res, "downloaded", 0) or 0)
                sk_count = int(getattr(res, "skipped", 0) or 0)
                res_ok = bool(getattr(res, "success", False))
                res_cat = str(getattr(res, "error_category", "EXECUTION_ERROR") or "EXECUTION_ERROR")
                res_exit = int(getattr(res, "exit_code", 1 if not res_ok else 0))
                res_uid = getattr(res, "user_id", None)

                processed += 1
                total_downloaded += dl_count
                total_skipped += sk_count

                with self.lock:
                    self.progress_current = idx
                    self.session_downloaded += dl_count
                    self.session_skipped += sk_count
                    self._version += 1

                if not self.dry_run and self.watchlist_path is not None and self.watchlist_path.exists():
                    if res_ok:
                        with self.lock:
                            existing_uid = next(
                                (
                                    e.get("user_id")
                                    for e in self.entries
                                    if e["username"].lower() == uname.lower()
                                ),
                                None,
                            )
                        eff_uid = res_uid or existing_uid
                        sync_info = mark_synced(uname, path=self.watchlist_path, user_id=res_uid)
                        arch_count = _query_archive_count(self.archive_path, uname, user_id=eff_uid)
                        with self.lock:
                            for entry in self.entries:
                                if entry["username"].lower() == uname.lower():
                                    entry["last_synced_at"] = sync_info.get("last_synced_at")
                                    entry["last_error_category"] = None
                                    entry["last_error_at"] = None
                                    entry["consecutive_failures"] = 0
                                    if res_uid:
                                        entry["user_id"] = res_uid
                                    entry["archived_count"] = arch_count
                                    self._version += 1
                                    break
                    else:
                        fail_info = mark_failed(uname, error_category=res_cat, path=self.watchlist_path)
                        with self.lock:
                            for entry in self.entries:
                                if entry["username"].lower() == uname.lower():
                                    entry["last_error_category"] = fail_info.get("last_error_category")
                                    entry["last_error_at"] = fail_info.get("last_error_at")
                                    entry["consecutive_failures"] = fail_info.get("consecutive_failures", 0)
                                    self._version += 1
                                    break

                if not self.dry_run and self.safety_path is not None:
                    if dl_count > 0:
                        updated_safety = _record_safety_quota(
                            self.safety_path,
                            session_key,
                            dl_count,
                            daily_limit_default=daily_limit,
                        )
                        with self.lock:
                            self.safety_summary = updated_safety
                            self._version += 1
                    if res_cat == "RATE_LIMITED" or res_exit == 3:
                        updated_safety = _record_safety_strike(
                            self.safety_path,
                            session_key,
                            f"HTTP 429 / RATE_LIMITED on @{uname}",
                            daily_limit_default=daily_limit,
                        )
                        with self.lock:
                            self.safety_summary = updated_safety
                            self._version += 1

                tag = "[DRY]" if (self.dry_run and res_ok) else ("[OK]" if res_ok else f"[{res_cat}]")
                self.append_log(f"{tag} @{uname} -> +{dl_count} new, {sk_count} skipped")

                if res_exit in (2, 3) and res_cat != "PRIVATE_ACCOUNT":
                    self.append_log(f"[Batch] Halting early on {res_cat} (exit {res_exit}).")
                    break

                if self.cancel_event.is_set():
                    cancelled = True
                    break

                if not self.dry_run and self.safety_path is not None:
                    cur_dl = int((self.safety_summary or {}).get("downloaded_today") or 0)
                    cur_lim = int((self.safety_summary or {}).get("daily_limit") or daily_limit)
                    if cur_dl >= cur_lim:
                        self.append_log(f"[QUOTA_REACHED] Daily limit ({cur_dl}/{cur_lim}) reached")
                        status_override = f"Daily quota reached ({cur_dl}/{cur_lim})"
                        break

                if idx < len(queue) and not self.dry_run:
                    delay_s = float(eff_jitter())
                    if delay_s > 0:
                        self.append_log(f"[Batch] Waiting {delay_s:.1f}s inter-account jitter...")
                        eff_sleeper(delay_s)
                        if self.cancel_event.is_set():
                            cancelled = True
                            break
        finally:
            with self.lock:
                self.is_running = False
                self.current_target = None
                self.status_message = (
                    status_override
                    if status_override is not None
                    else ("Cancelled" if cancelled else "Batch complete")
                )
                self._version += 1

        return {
            "processed": processed,
            "downloaded": total_downloaded,
            "skipped": total_skipped,
            "cancelled": cancelled,
        }


class IGTUIApp:
    """Rich Live 3-pane dashboard for EmptyX Instagram Archiver."""

    def __init__(self, state: IGTUIState):
        self.state = state
        self._worker_thread: Optional[threading.Thread] = None

    def _start_worker(self, dry_run: bool) -> None:
        with self.state.lock:
            if self.state.is_running:
                return
            self.state.dry_run = dry_run
            self.state.is_running = True
            self.state._version += 1

        def _job():
            try:
                self.state.run_batch_sync()
            except Exception as exc:
                self.state.append_log(f"[Error] Worker failure: {exc}")
                with self.state.lock:
                    self.state.is_running = False
                    self.state.current_target = None
                    self.state.status_message = "Worker error"
                    self.state._version += 1

        self._worker_thread = threading.Thread(target=_job, daemon=True)
        self._worker_thread.start()

    def check_dirty(
        self,
        last_render_key: Optional[Tuple[int, int, int]],
        width: int,
        height: int,
    ) -> Tuple[bool, Tuple[int, int, int]]:
        cur_key = (self.state._version, int(width), int(height))
        return (cur_key != last_render_key, cur_key)

    def render_header(self, width: int = 120, glyphs: Optional[Dict[str, str]] = None) -> Text:
        g = glyphs or _select_glyphs()
        with self.state.lock:
            auth = dict(self.state.auth_summary or {})
            safety = dict(self.state.safety_summary or {})
            sort_mode = self.state.sort_mode
            smart_update = self.state.smart_update
            abort_after = self.state.abort_after
            dry_run = self.state.dry_run
            output_dir = str(self.state.output_dir)

        uid_masked = auth.get("ds_user_id_masked") or auth.get("session_key") or "anonymous"
        auth_kind = auth.get("auth_kind") or "Anonymous"
        ttl_days = auth.get("cookie_expires_in_days")
        ttl_str = f"{ttl_days:.0f}d" if isinstance(ttl_days, (int, float)) else ("OK" if auth.get("is_valid") else "NoAuth")

        safety_label = str(safety.get("status") or "Clean").upper()
        safety_color = THEME["red"] if safety.get("is_blocked") else THEME["green"]
        q_dl = int(safety.get("downloaded_today") or 0)
        q_lim = max(1, int(safety.get("daily_limit") or 500))
        q_ratio = min(1.0, max(0.0, q_dl / q_lim))
        q_pct = int(round(q_ratio * 100))
        q_filled = int(round(q_ratio * 10))
        q_bar = (g["bar_full"] * q_filled) + (g["bar_empty"] * (10 - q_filled))
        q_color = THEME["red"] if q_pct >= 90 else (THEME["yellow"] if q_pct >= 70 else THEME["teal"])

        left_1 = f"{g['brand']} Instagram TUI   Auth: {auth_kind} ({uid_masked} {g['sep']} {ttl_str})"
        right_1 = f"Quota: {q_bar} {q_dl}/{q_lim} ({q_pct}%)"
        pad_1 = max(2, width - len(left_1) - len(right_1) - 1)

        txt = Text(no_wrap=True, overflow="crop")
        txt.append(f"{g['brand']} Instagram TUI", style=f"bold {THEME['lavender']}")
        txt.append("   Auth: ", style=THEME["subtext0"])
        txt.append(f"{auth_kind} ({uid_masked} {g['sep']} {ttl_str})", style=THEME["text"])
        txt.append(" " * pad_1)
        txt.append("Quota: ", style=THEME["subtext0"])
        txt.append(f"{q_bar} {q_dl}/{q_lim} ({q_pct}%)\n", style=q_color)

        mode_str = f"SmartUpdate({abort_after})" if smart_update else "Full"
        max_out_len = max(12, width - (78 if dry_run else 66))
        disp_out = output_dir if len(output_dir) <= max_out_len else ("..." + output_dir[-(max_out_len - 3) :])

        txt.append("Safety: ", style=THEME["subtext0"])
        txt.append(f"{safety_label}", style=f"bold {safety_color}")
        txt.append("   Sort: ", style=THEME["subtext0"])
        txt.append(f"{sort_mode}", style=THEME["text"])
        txt.append("   Mode: ", style=THEME["subtext0"])
        txt.append(mode_str, style=THEME["text"])
        if dry_run:
            txt.append("   DryRun: ", style=THEME["subtext0"])
            txt.append("ON", style=f"bold {THEME['yellow']}")
        txt.append("   Output: ", style=THEME["subtext0"])
        txt.append(f"{disp_out}\n", style=THEME["text"])
        txt.append(g["rule"] * max(20, width), style=THEME["surface0"])
        return txt

    def render_watchlist(self, max_rows: int = 16, glyphs: Optional[Dict[str, str]] = None) -> Panel:
        g = glyphs or _select_glyphs()
        table = Table(expand=True, box=None, pad_edge=False, padding=(0, 1), show_header=True)
        table.add_column("Sel", width=5, no_wrap=True)
        table.add_column("Account", min_width=14, ratio=1, no_wrap=True)
        table.add_column("Types", width=7, no_wrap=True)
        table.add_column("Sync", width=6, no_wrap=True)
        table.add_column("Items", width=5, justify="right", no_wrap=True)
        table.add_column("St", width=5, no_wrap=True)

        eff_rows = max(4, int(max_rows))
        with self.state.lock:
            visible_all = self.state.filtered_entries()
            self.state._last_max_rows = eff_rows
            self.state._sync_scroll_window(len(visible_all), max_rows=eff_rows)
            cursor_idx = self.state.cursor_idx
            start_idx = self.state.scroll_offset
            selected_copy = set(self.state.selected_usernames)
            default_types = list(self.state.default_content_types)
            filter_query = self.state.filter_query
            modal_mode = self.state.modal_mode
            visible_count = len(visible_all)
            visible = [dict(e) for e in visible_all[start_idx : start_idx + eff_rows]]

        selected_lower = {u.lower() for u in selected_copy}

        for offset, entry in enumerate(visible):
            real_idx = start_idx + offset
            uname = entry["username"]
            is_cur = real_idx == cursor_idx
            is_sel = uname.lower() in selected_lower
            pointer = g["pointer"] if is_cur else " "

            err_cat = str(entry.get("last_error_category") or "").strip().upper()
            is_enabled = bool(entry.get("enabled", True))
            if not is_enabled:
                box_str = g["disabled"]
            elif err_cat in TERMINAL_SKIP_CATEGORIES:
                box_str = g["error"]
            elif is_sel:
                box_str = g["checked"]
            else:
                box_str = g["unchecked"]

            ctypes = entry.get("content_types") or default_types
            type_abbr = ",".join(TAB_SHORT.get(str(t).lower(), str(t)[:1].upper()) for t in ctypes)
            age = _relative_age(entry.get("last_synced_at"))
            items = entry.get("archived_count")
            items_str = str(items) if items is not None else "--"

            if not is_enabled:
                st = Text("OFF", style=THEME["overlay0"])
            elif err_cat == "PRIVATE_ACCOUNT":
                st = Text("PRIV", style=THEME["red"])
            elif err_cat == "NOT_FOUND":
                st = Text("404", style=THEME["red"])
            elif err_cat:
                st = Text("ERR", style=THEME["yellow"])
            else:
                st = Text("OK", style=THEME["green"])

            row_style = f"bold {THEME['lavender']}" if is_cur else ""
            table.add_row(f"{pointer} {box_str}", f"@{uname}", type_abbr, age, items_str, st, style=row_style)

        if not visible:
            empty_msg = "(no matches - press Esc to clear)" if filter_query else "(empty watchlist - press +)"
            table.add_row("", empty_msg, "", "", "", "")

        filter_lbl = f" {g['sep']} Filter: {filter_query}" if filter_query else f" {g['sep']} Filter: all"
        title = f"WATCHLIST ({len(selected_copy)}/{visible_count} queued{filter_lbl})"
        border_style = THEME["peach"] if modal_mode == "filter" else THEME["surface0"]
        return Panel(table, title=title, border_style=border_style, box=box.ROUNDED)

    def render_inspector(self, glyphs: Optional[Dict[str, str]] = None) -> Panel:
        g = glyphs or _select_glyphs()
        with self.state.lock:
            modal_mode = self.state.modal_mode
            modal_buffer = self.state.modal_buffer
            filter_query = self.state.filter_query
            smart_update = self.state.smart_update
            dry_run = self.state.dry_run
            active_tabs = dict(self.state.active_tabs)
            norm = _normalize_handle_input(modal_buffer)
            exists = bool(norm) and any(
                str(e.get("username") or "").lower() == norm.lower() for e in self.state.entries
            )
            visible_now = self.state.filtered_entries()
            matched_count = len(visible_now)
            cur = self.state.current_entry()
            entry = dict(cur) if cur is not None else None

        if modal_mode == "add_target":
            modal_txt = Text()
            modal_txt.append("Quick-Add Instagram Username / URL\n", style=f"bold {THEME['peach']}")
            modal_txt.append(f"Input: {modal_buffer}_\n", style=f"bold {THEME['text']}")
            if norm:
                modal_txt.append(f"Normalized: @{norm}  {g['sep']}  ", style=f"bold {THEME['blue']}")
                if exists:
                    modal_txt.append(f"Already in watchlist {g['dash']} Enter selects\n\n", style=THEME["yellow"])
                else:
                    modal_txt.append(f"New target {g['dash']} Enter adds & selects\n\n", style=THEME["green"])
            else:
                modal_txt.append("Enter @handle or instagram.com/<user> URL\n\n", style=THEME["subtext0"])
            modal_txt.append("[Enter] Confirm   [Esc] Cancel   [Backspace] Edit", style=THEME["subtext0"])
            return Panel(modal_txt, title="ADD TARGET MODAL", border_style=THEME["peach"], box=box.ROUNDED)

        txt = Text()
        if modal_mode == "filter":
            txt.append(f"Filter Watchlist: /{filter_query}_ ", style=f"bold {THEME['peach']}")
            txt.append(f"({matched_count} matched)\n", style=THEME["subtext0"])

        if entry is None:
            txt.append("No target selected. Press '+' to add an Instagram username.\n", style=THEME["subtext0"])
        else:
            uid = entry.get("user_id") or "unknown"
            aliases = ", ".join(entry.get("aliases") or []) or "none"
            archived = entry.get("archived_count")
            archived_str = f"{archived:,}" if isinstance(archived, int) else "--"
            tags_str = ", ".join(entry.get("tags") or []) or "none"

            txt.append(f"Active: @{entry['username']} ", style=f"bold {THEME['blue']}")
            txt.append(f"(uid: {uid})\n", style=THEME["subtext0"])
            txt.append(f"Aliases: {aliases}   Archived: {archived_str}   Tags: {tags_str}\n", style=THEME["text"])
            if entry.get("last_error_category"):
                txt.append(
                    f"Last Error: {entry['last_error_category']} (failures={entry.get('consecutive_failures', 0)})\n",
                    style=THEME["red"],
                )

        txt.append("Tabs: ", style=THEME["subtext0"])
        for num, tab_key in TAB_KEYS.items():
            is_on = bool(active_tabs.get(tab_key))
            mark = g["checked"] if is_on else g["unchecked"]
            short_lbl = {"highlights": "Hlt", "tagged": "Tag"}.get(tab_key, tab_key.title())
            txt.append(f"{mark}{num}:{short_lbl} ", style=THEME["green"] if is_on else THEME["overlay0"])
        txt.append("\nFlags: ", style=THEME["subtext0"])
        txt.append(f"[m]SmartUpdate:{'ON' if smart_update else 'OFF'}  ", style=THEME["text"])
        txt.append(f"[v]DryRun:{'ON' if dry_run else 'OFF'}", style=THEME["yellow"] if dry_run else THEME["text"])

        return Panel(txt, title="TARGET INSPECTOR", border_style=THEME["surface0"], box=box.ROUNDED)

    @classmethod
    def _append_semantic_log(cls, txt: Text, line: str) -> None:
        rest = line
        if len(rest) >= 9 and rest[2] == ":" and rest[5] == ":" and rest[8] == " ":
            txt.append(f"  {rest[:9]}", style=THEME["overlay0"])
            rest = rest[9:]
        else:
            txt.append("  ", style=THEME["overlay0"])

        if rest.startswith("[OK]"):
            txt.append("[OK]", style=f"bold {THEME['green']}")
            txt.append(f"{rest[4:]}\n", style=THEME["text"])
        elif rest.startswith("[DRY]"):
            txt.append("[DRY]", style=f"bold {THEME['yellow']}")
            txt.append(f"{rest[5:]}\n", style=THEME["text"])
        elif any(rest.startswith(tag) for tag in ("[Batch]", "[Auth]", "[Watchlist]", "[+]")):
            end_idx = rest.find("]") + 1
            txt.append(rest[:end_idx], style=f"bold {THEME['blue']}")
            txt.append(f"{rest[end_idx:]}\n", style=THEME["subtext0"])
        elif rest.startswith("[") and "]" in rest:
            end_idx = rest.find("]") + 1
            txt.append(rest[:end_idx], style=f"bold {THEME['red']}")
            txt.append(f"{rest[end_idx:]}\n", style=THEME["red"])
        else:
            txt.append(f"{rest}\n", style=THEME["subtext0"])

    def render_monitor(self, max_log_lines: int = 6, glyphs: Optional[Dict[str, str]] = None) -> Panel:
        g = glyphs or _select_glyphs()
        eff_logs = max(3, int(max_log_lines))
        with self.state.lock:
            cur = self.state.progress_current
            tot = self.state.progress_total
            target = self.state.current_target
            running = self.state.is_running
            dl_n = self.state.session_downloaded
            sk_n = self.state.session_skipped
            status_msg = self.state.status_message
            logs = list(self.state.log_lines)[-eff_logs:]

        ratio = (cur / tot) if tot > 0 else 0.0
        bar_w = 18
        filled = int(round(ratio * bar_w))
        bar = (g["bar_full"] * filled) + (g["bar_empty"] * (bar_w - filled))

        txt = Text()
        state_lbl = "RUNNING" if running else "IDLE"
        state_col = THEME["green"] if running else THEME["subtext0"]
        txt.append("Status: ", style=THEME["subtext0"])
        txt.append(f"{state_lbl}", style=f"bold {state_col}")
        if target:
            txt.append(f" @{target}", style=THEME["blue"])
        txt.append(f" ({status_msg})\n", style=THEME["text"])
        txt.append(f"Progress: {bar} {cur}/{tot}   New: {dl_n}  Skip: {sk_n}\n", style=THEME["teal"])
        if logs:
            for line in logs:
                self._append_semantic_log(txt, line)
        else:
            txt.append("  (no activity yet)\n", style=THEME["overlay0"])

        border_style = THEME["green"] if running else THEME["surface0"]
        return Panel(txt, title="LIVE RIP MONITOR", border_style=border_style, box=box.ROUNDED)

    def render_footer(self, width: int = 120, glyphs: Optional[Dict[str, str]] = None) -> Text:
        g = glyphs or _select_glyphs()
        sep = f" {g['sep']} "
        with self.state.lock:
            modal_mode = self.state.modal_mode
        if modal_mode == "add_target":
            hints = f"Enter Save & Select{sep}Backspace Delete{sep}Esc Cancel"
        elif modal_mode == "filter":
            hints = f"Type handle/tag{sep}Enter Lock filter{sep}Esc Clear & exit"
        elif width < 100:
            hints = sep.join(
                [f"{g['arrows']} Nav", "Space Sel", "/ Filter", "e Enable", "o Sort", "+ Add", "s Rip", "x Stop", "q Quit"]
            )
        else:
            hints = sep.join(
                [
                    f"{g['arrows']} Nav",
                    "Space Sel",
                    "a All",
                    "/ Filter",
                    "e Enable",
                    "o Sort",
                    "1-5 Tabs",
                    "+ Add",
                    "s Rip",
                    "x Stop",
                    "q Quit",
                ]
            )
        return Text(hints, style=THEME["subtext0"])

    def build_layout(
        self,
        width: Optional[int] = None,
        height: Optional[int] = None,
        no_color: bool = False,
    ) -> Layout:
        con_size = Console().size
        eff_width = width if width is not None else con_size.width
        eff_height = height if height is not None else con_size.height
        glyphs = _select_glyphs(no_color=no_color)

        body_h = max(12, eff_height - 4)
        if eff_width < 100:
            watchlist_max_rows = max(5, (body_h // 2) - 4)
            monitor_log_lines = max(3, (body_h // 4) - 4)
        else:
            watchlist_max_rows = max(6, body_h - 5)
            monitor_log_lines = max(4, (body_h - 8) - 6)

        root = Layout()
        root.split_column(
            Layout(name="header", size=3),
            Layout(name="body", ratio=1),
            Layout(name="footer", size=1),
        )
        root["header"].update(self.render_header(width=eff_width, glyphs=glyphs))
        root["footer"].update(self.render_footer(width=eff_width, glyphs=glyphs))

        if eff_width < 100:
            root["body"].split_column(
                Layout(self.render_watchlist(max_rows=watchlist_max_rows, glyphs=glyphs), name="left", ratio=1),
                Layout(self.render_inspector(glyphs=glyphs), name="inspector", size=7),
                Layout(self.render_monitor(max_log_lines=monitor_log_lines, glyphs=glyphs), name="monitor", ratio=1),
            )
        else:
            root["body"].split_row(
                Layout(self.render_watchlist(max_rows=watchlist_max_rows, glyphs=glyphs), name="left", ratio=1),
                Layout(name="right", ratio=1),
            )
            root["body"]["right"].split_column(
                Layout(self.render_inspector(glyphs=glyphs), name="inspector", size=8),
                Layout(self.render_monitor(max_log_lines=monitor_log_lines, glyphs=glyphs), name="monitor", ratio=1),
            )
        return root

    @staticmethod
    def decode_windows_ext_key(ext: str) -> Optional[str]:
        mapping = {
            "H": "UP",
            "P": "DOWN",
            "G": "HOME",
            "O": "END",
            "I": "PGUP",
            "Q": "PGDN",
        }
        return mapping.get(ext)

    @staticmethod
    def decode_ansi_sequence(seq: str) -> Optional[str]:
        mapping = {
            "\x1b[A": "UP",
            "\x1b[B": "DOWN",
            "\x1b[H": "HOME",
            "\x1b[1~": "HOME",
            "\x1b[F": "END",
            "\x1b[4~": "END",
            "\x1b[5~": "PGUP",
            "\x1b[6~": "PGDN",
        }
        return mapping.get(seq)

    @classmethod
    def _read_key(cls) -> Optional[str]:  # pragma: no cover
        if msvcrt is None or not msvcrt.kbhit():
            return None
        ch = msvcrt.getwch()
        if ch in ("\x00", "\xe0"):
            ext = msvcrt.getwch()
            return cls.decode_windows_ext_key(ext)
        if ch == "\x1b" and msvcrt.kbhit():
            seq = ch
            while msvcrt.kbhit() and len(seq) < 6:
                seq += msvcrt.getwch()
                decoded = cls.decode_ansi_sequence(seq)
                if decoded is not None:
                    return decoded
            return None
        return ch

    def run_interactive(self) -> int:  # pragma: no cover
        console = Console()
        last_render_key: Optional[Tuple[int, int, int]] = None
        init_layout = self.build_layout(
            width=console.size.width,
            height=console.size.height,
            no_color=console.no_color,
        )
        _, last_render_key = self.check_dirty(None, console.size.width, console.size.height)
        with Live(init_layout, console=console, screen=True, refresh_per_second=8) as live:
            running_ui = True
            while running_ui:
                key = self._read_key()
                if key is not None:
                    running_ui = self.state.handle_key(key, start_cb=self._start_worker)
                dirty, last_render_key = self.check_dirty(
                    last_render_key,
                    console.size.width,
                    console.size.height,
                )
                if dirty:
                    live.update(
                        self.build_layout(
                            width=console.size.width,
                            height=console.size.height,
                            no_color=console.no_color,
                        )
                    )
                time.sleep(0.05)
        if self._worker_thread is not None and self._worker_thread.is_alive():
            self.state.cancel_event.set()
            self._worker_thread.join(timeout=5.0)
        return 0


def run_headless_self_test() -> int:
    """Offline CI self-test exercising state transitions, mock rip, and wide/narrow rendering."""
    with tempfile.TemporaryDirectory(prefix="ig_tui_headless_") as tmpdir:
        root = Path(tmpdir)
        wl_path = root / "ig_watchlist.json"
        accts_path = root / "accounts.json"
        safety_path = root / "safety.json"
        archive_path = root / "gallery_dl_archive.sqlite"

        wl_path.write_text(
            json.dumps(
                {
                    "defaults": {"content_types": ["posts", "reels"], "smart_update": True, "account_delay": 5.0},
                    "accounts": [
                        {"username": "nasa", "user_id": "528817151", "enabled": True, "tags": ["space"]},
                        {"username": "natgeo", "user_id": "787132", "enabled": True, "tags": ["nature"]},
                        {"username": "locked_u", "enabled": True, "last_error_category": "PRIVATE_ACCOUNT", "consecutive_failures": 1},
                    ],
                },
                indent=2,
            ),
            encoding="utf-8",
        )
        accts_path.write_text(
            json.dumps({"528817151": {"user_id": "528817151", "current_username": "nasa", "aliases": ["nasa_old"]}}),
            encoding="utf-8",
        )
        safety_path.write_text(
            json.dumps(
                {
                    "SchemaVersion": 2,
                    "Instagram": {
                        "Sessions": {
                            "anonymous": {
                                "Status": "Clean",
                                "DailyQuota": {"Date": datetime.now(timezone.utc).strftime("%Y-%m-%d"), "Downloaded": 5, "Limit": 500},
                            }
                        }
                    },
                }
            ),
            encoding="utf-8",
        )
        conn = sqlite3.connect(str(archive_path))
        try:
            conn.execute("CREATE TABLE archive (entry TEXT PRIMARY KEY)")
            conn.execute("INSERT INTO archive VALUES ('instagram_nasa_1')")
            conn.commit()
        finally:
            conn.close()

        state = IGTUIState.from_paths(
            watchlist_path=wl_path,
            accounts_path=accts_path,
            safety_path=safety_path,
            archive_path=archive_path,
            output_dir=str(root / "IG"),
        )
        state.handle_key("a")
        assert state.selected_usernames == {"nasa", "natgeo"}, f"Unexpected selection: {state.selected_usernames}"
        state.handle_key("3")
        assert state.active_tabs["stories"] is True

        class _HeadlessEngine:
            def download_account(self, target, **kwargs):
                return argparse.Namespace(
                    success=True,
                    exit_code=0,
                    error_category="OK",
                    downloaded=2,
                    skipped=1,
                    simulated=0,
                    user_id="528817151" if target == "nasa" else "787132",
                )

        summary = state.run_batch_sync(
            engine_factory=lambda: _HeadlessEngine(),
            sleeper=lambda _sec: None,
            jitter_fn=lambda: 0.0,
        )
        assert summary["processed"] == 2
        assert summary["downloaded"] == 4

        state.handle_key("+")
        for ch in "esa":
            state.handle_key(ch)
        state.handle_key("\r")
        assert any(e["username"] == "esa" for e in state.entries)

        app = IGTUIApp(state=state)
        for width in (120, 85):
            console = Console(file=io.StringIO(), record=True, width=width, height=40, no_color=True)
            console.print(app.build_layout(width=width))
            text = console.export_text()
            assert "Instagram TUI" in text

    print("HEADLESS_VERIFICATION_SUCCESS")
    return 0


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="EmptyX Instagram Interactive TUI Dashboard")
    parser.add_argument("--output", default=None, help="Root output directory")
    parser.add_argument("--archive", default=None, help="Path to gallery_dl_archive.sqlite")
    parser.add_argument("--cookies", default=None, help="Path to Netscape cookies.txt")
    parser.add_argument("--browser-cookies", default=None, help="Browser cookie spec (e.g. firefox:ig-archive)")
    parser.add_argument("--watchlist", default=None, help="Path to ig_watchlist.json")
    parser.add_argument("--target", default=None, help="Initial Instagram username to pre-select")
    parser.add_argument("--dry-run", action="store_true", help="Start with DryRun mode enabled")
    parser.add_argument("--no-smart-update", action="store_true", help="Disable SmartUpdate mode on startup")
    parser.add_argument("--abort-after", type=int, default=None, help="Consecutive archived items threshold before SmartUpdate aborts")
    parser.add_argument("--test-headless", action="store_true", help="Run non-blocking offline CI verification")
    return parser


def main(argv: Optional[List[str]] = None) -> int:
    parser = _build_parser()
    args = parser.parse_args(argv)

    if args.test_headless:
        return run_headless_self_test()

    state = IGTUIState.from_paths(
        watchlist_path=Path(args.watchlist) if args.watchlist else None,
        archive_path=Path(args.archive) if args.archive else None,
        output_dir=args.output,
        cookies_file=args.cookies,
        browser_cookies=args.browser_cookies,
        initial_target=args.target,
        dry_run=args.dry_run,
        smart_update=(False if args.no_smart_update else None),
        abort_after=args.abort_after,
    )
    app = IGTUIApp(state=state)
    return app.run_interactive()


if __name__ == "__main__":
    sys.exit(main())
