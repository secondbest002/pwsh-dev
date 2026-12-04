"""
Declarative Instagram Watchlist Backend (IMP-10 + Blueprint 02) for EmptyX.Downloader.
Manages %APPDATA%\\EmptyX\\Downloader\\ig_watchlist.json with Pydantic validation,
tag/staleness filtering, oldest-first ordering, terminal error auto-skip,
followings staging bridge, and atomic persistence.
"""
import argparse
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import sys
from typing import Any, Callable, Dict, List, Optional, Tuple

from .schemas import WatchlistConfig, WatchlistEntry, model_to_dict, validate_model


TERMINAL_SKIP_CATEGORIES = frozenset({"PRIVATE_ACCOUNT", "NOT_FOUND"})
TERMINAL_AUDIT_CATEGORIES = frozenset({"PRIVATE_ACCOUNT", "NOT_FOUND", "USER_NOT_FOUND"})


def _load_accounts_map(accounts_path: Optional[Path]) -> Dict[str, str]:
    """Load user_id -> username mapping from accounts.json if present."""
    if not accounts_path:
        return {}
    p = Path(accounts_path)
    if not p.exists():
        return {}
    try:
        raw = json.loads(p.read_text(encoding="utf-8"))
    except Exception:
        return {}
    mapping: Dict[str, str] = {}
    if isinstance(raw, dict):
        source = raw.get("accounts") if isinstance(raw.get("accounts"), dict) else raw
        for uid, val in source.items():
            if isinstance(val, dict):
                uname = _clean_username(val.get("username") or val.get("handle"))
                if uname:
                    mapping[str(uid).strip()] = uname
            elif isinstance(val, str) and val.strip():
                mapping[str(uid).strip()] = _clean_username(val)
    return mapping


def _is_entry_flagged(entry: WatchlistEntry, max_failures: int) -> Tuple[bool, str]:
    cat = (entry.last_error_category or "").upper().strip()
    if cat in TERMINAL_AUDIT_CATEGORIES:
        return True, f"terminal_error:{cat}"
    if int(entry.consecutive_failures or 0) >= max(1, int(max_failures)):
        return True, f"consecutive_failures:{entry.consecutive_failures}>={max_failures}"
    return False, ""


def audit_watchlist(
    path: Optional[Path] = None,
    max_failures: int = 3,
    accounts_path: Optional[Path] = None,
) -> Dict[str, Any]:
    """Audit watchlist for dead/failing accounts and renamed handles via accounts.json."""
    resolved = path or _default_watchlist_path()
    cfg, exists = load_watchlist(resolved)
    acct_map = _load_accounts_map(accounts_path)

    flagged: List[Dict[str, Any]] = []
    renames: List[Dict[str, Any]] = []
    for entry in cfg.accounts:
        is_bad, reason = _is_entry_flagged(entry, max_failures)
        if is_bad:
            flagged.append(
                {
                    "username": entry.username,
                    "enabled": entry.enabled,
                    "consecutive_failures": entry.consecutive_failures,
                    "last_error_category": entry.last_error_category,
                    "reason": reason,
                }
            )
        if entry.user_id and str(entry.user_id).strip() in acct_map:
            new_name = acct_map[str(entry.user_id).strip()]
            if new_name and new_name.lower() != entry.username.lower():
                renames.append(
                    {
                        "user_id": str(entry.user_id).strip(),
                        "old_username": entry.username,
                        "new_username": new_name,
                    }
                )

    return {
        "ok": True,
        "path": str(resolved),
        "exists": exists,
        "total": len(cfg.accounts),
        "max_failures": int(max_failures),
        "flagged": flagged,
        "flagged_count": len(flagged),
        "renames": renames,
        "rename_count": len(renames),
    }


def prune_watchlist(
    path: Optional[Path] = None,
    max_failures: int = 3,
    remove: bool = False,
    dry_run: bool = False,
    accounts_path: Optional[Path] = None,
) -> Dict[str, Any]:
    """Disable or remove dead/failing watchlist entries and reconcile renamed handles."""
    resolved = path or _default_watchlist_path()
    cfg, exists = load_watchlist(resolved)
    acct_map = _load_accounts_map(accounts_path)

    kept: List[WatchlistEntry] = []
    disabled_count = 0
    removed_count = 0
    renamed_count = 0
    affected: List[str] = []
    reconciled: List[Dict[str, str]] = []

    for entry in cfg.accounts:
        if entry.user_id and str(entry.user_id).strip() in acct_map:
            new_name = acct_map[str(entry.user_id).strip()]
            if new_name and new_name.lower() != entry.username.lower():
                reconciled.append({"old_username": entry.username, "new_username": new_name})
                renamed_count += 1
                if not dry_run:
                    entry.username = new_name

        is_bad, _ = _is_entry_flagged(entry, max_failures)
        if is_bad:
            affected.append(entry.username)
            if remove:
                removed_count += 1
                continue
            else:
                if entry.enabled:
                    disabled_count += 1
                    if not dry_run:
                        entry.enabled = False
                kept.append(entry)
        else:
            kept.append(entry)

    if not dry_run and (disabled_count > 0 or removed_count > 0 or renamed_count > 0):
        cfg.accounts = kept
        save_watchlist(cfg, resolved)

    return {
        "ok": True,
        "path": str(resolved),
        "exists": exists,
        "dry_run": bool(dry_run),
        "remove": bool(remove),
        "affected": affected,
        "affected_count": len(affected),
        "disabled_count": disabled_count,
        "removed_count": removed_count,
        "renamed_count": renamed_count,
        "reconciled": reconciled,
    }


def _default_watchlist_path() -> Path:
    appdata = os.environ.get("APPDATA", "")
    base = Path(appdata) if appdata else Path.home()
    return base / "EmptyX" / "Downloader" / "ig_watchlist.json"


def _utc_now() -> datetime:
    return datetime.now(timezone.utc)


def _format_iso_utc(dt_obj: datetime) -> str:
    return dt_obj.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def _parse_iso_utc(raw: Optional[str]) -> Optional[datetime]:
    text = (raw or "").strip()
    if not text:
        return None
    if text.endswith("Z"):
        text = text[:-1] + "+00:00"
    parsed = datetime.fromisoformat(text)
    if parsed.tzinfo is None:
        return parsed.replace(tzinfo=timezone.utc)
    return parsed.astimezone(timezone.utc)


def _clean_username(username: Optional[str]) -> str:
    return (username or "").strip().lstrip("@").strip()


def _clear_error_state(entry: WatchlistEntry) -> None:
    entry.last_error_category = None
    entry.last_error_at = None
    entry.consecutive_failures = 0


def _find_entry(
    cfg: WatchlistConfig,
    username: str,
    user_id: Optional[str] = None,
) -> Optional[WatchlistEntry]:
    clean_user = _clean_username(username)
    clean_uid = str(user_id).strip() if user_id else None
    for entry in cfg.accounts:
        if clean_user and entry.username.lower() == clean_user.lower():
            return entry
        if clean_uid and entry.user_id and entry.user_id == clean_uid:
            return entry
    return None


def _sort_key(item: Dict[str, Any]) -> Tuple[int, str, str]:
    ts = item.get("last_synced_at")
    uname = item["username"].lower()
    if not ts:
        return (0, "", uname)
    try:
        dt_val = _parse_iso_utc(ts)
        norm_ts = _format_iso_utc(dt_val) if dt_val is not None else str(ts)
    except ValueError:
        norm_ts = str(ts)
    return (1, norm_ts, uname)


def _split_csv(raw: Optional[str]) -> List[str]:
    if not raw:
        return []
    return [part.strip() for part in raw.split(",") if part.strip()]


def load_watchlist(path: Optional[Path] = None) -> Tuple[WatchlistConfig, bool]:
    """Load and validate ig_watchlist.json. Raises ValueError/JSONDecodeError if corrupt."""
    target = Path(path) if path is not None else _default_watchlist_path()
    if not target.exists():
        return (WatchlistConfig(), False)
    raw = json.loads(target.read_text(encoding="utf-8-sig"))
    return (validate_model(WatchlistConfig, raw), True)


def save_watchlist(cfg: WatchlistConfig, path: Optional[Path] = None) -> Path:
    """Persist validated WatchlistConfig atomically."""
    target = Path(path) if path is not None else _default_watchlist_path()
    target.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = target.with_suffix(".tmp")
    tmp_path.write_text(
        json.dumps(model_to_dict(cfg), indent=2, ensure_ascii=False),
        encoding="utf-8",
    )
    os.replace(tmp_path, target)
    return target


def select_accounts(
    path: Optional[Path] = None,
    tags: Optional[List[str]] = None,
    only_stale_hours: Optional[int] = None,
    include_disabled: bool = False,
    include_errored: bool = False,
    now: Optional[datetime] = None,
) -> Dict[str, Any]:
    """Select matching watchlist accounts, resolve defaults, auto-skip terminal errors, and sort oldest-first."""
    target = Path(path) if path is not None else _default_watchlist_path()
    cfg, exists = load_watchlist(target)

    tag_filter = {t.strip().lower() for t in (tags or []) if t and t.strip()}
    current_time = (now or _utc_now()).astimezone(timezone.utc)
    stale_seconds = (only_stale_hours * 3600.0) if (only_stale_hours is not None and only_stale_hours >= 0) else None

    matched: List[Dict[str, Any]] = []
    skipped_errored_count = 0

    for entry in cfg.accounts:
        if not include_disabled and not entry.enabled:
            continue

        if tag_filter:
            entry_tags = {t.strip().lower() for t in entry.tags if t and t.strip()}
            if not (entry_tags & tag_filter):
                continue

        err_cat = (entry.last_error_category or "").strip().upper()
        if not include_errored and err_cat in TERMINAL_SKIP_CATEGORIES:
            skipped_errored_count += 1
            continue

        if stale_seconds is not None and stale_seconds > 0 and entry.last_synced_at:
            try:
                last_dt = _parse_iso_utc(entry.last_synced_at)
            except ValueError:
                last_dt = None
            if last_dt is not None:
                age_seconds = (current_time - last_dt).total_seconds()
                if age_seconds < stale_seconds:
                    continue

        resolved = model_to_dict(entry)
        resolved["content_types"] = (
            list(entry.content_types)
            if entry.content_types
            else list(cfg.defaults.content_types)
        )
        resolved["smart_update"] = cfg.defaults.smart_update
        resolved["account_delay"] = cfg.defaults.account_delay
        matched.append(resolved)

    matched.sort(key=_sort_key)

    return {
        "path": str(target),
        "exists": exists,
        "missing": not exists,
        "defaults": model_to_dict(cfg.defaults),
        "total_accounts": len(cfg.accounts),
        "matched_count": len(matched),
        "skipped_errored_count": skipped_errored_count,
        "accounts": matched,
    }


def mark_synced(
    username: str,
    path: Optional[Path] = None,
    user_id: Optional[str] = None,
    synced_at: Optional[str] = None,
) -> Dict[str, Any]:
    """Update last_synced_at (and optional user_id) and clear error state after a successful sync."""
    target = Path(path) if path is not None else _default_watchlist_path()
    clean_user = _clean_username(username)
    cfg, exists = load_watchlist(target)
    if not exists or not clean_user:
        return {
            "path": str(target),
            "updated": False,
            "username": clean_user,
            "last_synced_at": None,
        }

    found_entry = _find_entry(cfg, clean_user, user_id=user_id)
    if found_entry is None:
        return {
            "path": str(target),
            "updated": False,
            "username": clean_user,
            "last_synced_at": None,
        }

    found_entry.last_synced_at = synced_at or _format_iso_utc(_utc_now())
    if user_id:
        found_entry.user_id = str(user_id).strip()
    _clear_error_state(found_entry)

    save_watchlist(cfg, target)
    return {
        "path": str(target),
        "updated": True,
        "username": found_entry.username,
        "last_synced_at": found_entry.last_synced_at,
    }


def mark_failed(
    username: str,
    error_category: str,
    path: Optional[Path] = None,
    failed_at: Optional[str] = None,
) -> Dict[str, Any]:
    """Record persistent failure metadata and increment consecutive_failures for a watchlist entry."""
    target = Path(path) if path is not None else _default_watchlist_path()
    clean_user = _clean_username(username)
    cfg, exists = load_watchlist(target)
    if not exists or not clean_user:
        return {
            "path": str(target),
            "updated": False,
            "username": clean_user,
            "last_error_category": None,
            "last_error_at": None,
            "consecutive_failures": 0,
            "auto_skipped": False,
        }

    found_entry = _find_entry(cfg, clean_user)
    if found_entry is None:
        return {
            "path": str(target),
            "updated": False,
            "username": clean_user,
            "last_error_category": None,
            "last_error_at": None,
            "consecutive_failures": 0,
            "auto_skipped": False,
        }

    clean_cat = (error_category or "").strip().upper() or "EXECUTION_ERROR"
    found_entry.last_error_category = clean_cat
    found_entry.last_error_at = failed_at or _format_iso_utc(_utc_now())
    found_entry.consecutive_failures = int(found_entry.consecutive_failures or 0) + 1

    save_watchlist(cfg, target)
    return {
        "path": str(target),
        "updated": True,
        "username": found_entry.username,
        "last_error_category": found_entry.last_error_category,
        "last_error_at": found_entry.last_error_at,
        "consecutive_failures": found_entry.consecutive_failures,
        "auto_skipped": clean_cat in TERMINAL_SKIP_CATEGORIES,
    }


def set_account_enabled(
    username: str,
    enabled: bool,
    path: Optional[Path] = None,
) -> Dict[str, Any]:
    """Toggle enabled state for an entry; re-enabling clears recorded terminal error fields."""
    target = Path(path) if path is not None else _default_watchlist_path()
    clean_user = _clean_username(username)
    cfg, exists = load_watchlist(target)
    if not exists or not clean_user:
        return {
            "path": str(target),
            "updated": False,
            "username": clean_user,
            "enabled": bool(enabled),
        }

    found_entry = _find_entry(cfg, clean_user)
    if found_entry is None:
        return {
            "path": str(target),
            "updated": False,
            "username": clean_user,
            "enabled": bool(enabled),
        }

    found_entry.enabled = bool(enabled)
    if found_entry.enabled:
        _clear_error_state(found_entry)

    save_watchlist(cfg, target)
    return {
        "path": str(target),
        "updated": True,
        "username": found_entry.username,
        "enabled": found_entry.enabled,
        "entry": model_to_dict(found_entry),
    }


def remove_account(
    username: str,
    path: Optional[Path] = None,
) -> Dict[str, Any]:
    """Remove an account entry (case-insensitive) from ig_watchlist.json."""
    target = Path(path) if path is not None else _default_watchlist_path()
    clean_user = _clean_username(username)
    cfg, exists = load_watchlist(target)
    if not exists or not clean_user:
        return {"path": str(target), "removed": False, "username": clean_user}

    for idx, entry in enumerate(cfg.accounts):
        if entry.username.lower() == clean_user.lower():
            removed = cfg.accounts.pop(idx)
            save_watchlist(cfg, target)
            return {"path": str(target), "removed": True, "username": removed.username}

    return {"path": str(target), "removed": False, "username": clean_user}


def add_account(
    username: str,
    path: Optional[Path] = None,
    content_types: Optional[List[str]] = None,
    tags: Optional[List[str]] = None,
    user_id: Optional[str] = None,
    enabled: bool = True,
) -> Dict[str, Any]:
    """Add or update an entry in ig_watchlist.json."""
    target = Path(path) if path is not None else _default_watchlist_path()
    cfg, _ = load_watchlist(target)
    clean_user = _clean_username(username)

    existing = _find_entry(cfg, clean_user)
    if existing is not None:
        if content_types is not None:
            existing.content_types = list(content_types)
        if tags is not None:
            existing.tags = list(tags)
        if user_id is not None:
            existing.user_id = str(user_id).strip() or None
        existing.enabled = bool(enabled)
        if existing.enabled:
            _clear_error_state(existing)
        save_watchlist(cfg, target)
        return {"path": str(target), "added": False, "updated": True, "entry": model_to_dict(existing)}

    new_entry = validate_model(
        WatchlistEntry,
        {
            "username": clean_user,
            "user_id": user_id,
            "content_types": content_types,
            "enabled": bool(enabled),
            "tags": tags or [],
            "last_synced_at": None,
        },
    )
    cfg.accounts.append(new_entry)
    save_watchlist(cfg, target)
    return {"path": str(target), "added": True, "updated": False, "entry": model_to_dict(new_entry)}


def update_account(
    username: str,
    path: Optional[Path] = None,
    content_types: Optional[List[str]] = None,
    tags: Optional[List[str]] = None,
    user_id: Optional[str] = None,
    enabled: Optional[bool] = None,
) -> Dict[str, Any]:
    """Update fields on an existing watchlist entry without creating a new entry."""
    target = Path(path) if path is not None else _default_watchlist_path()
    clean_user = _clean_username(username)
    cfg, exists = load_watchlist(target)
    if not exists or not clean_user:
        return {"path": str(target), "updated": False, "username": clean_user}

    existing = _find_entry(cfg, clean_user)
    if existing is None:
        return {"path": str(target), "updated": False, "username": clean_user}

    if content_types is not None:
        existing.content_types = list(content_types)
    if tags is not None:
        existing.tags = list(tags)
    if user_id is not None:
        existing.user_id = str(user_id).strip() or None
    if enabled is not None:
        existing.enabled = bool(enabled)
        if existing.enabled:
            _clear_error_state(existing)

    save_watchlist(cfg, target)
    return {"path": str(target), "updated": True, "entry": model_to_dict(existing)}


def _load_usernames_from_file(from_file: Path) -> List[Any]:
    if not from_file.exists():
        raise FileNotFoundError(f"Followings file not found: {from_file}")
    raw_text = from_file.read_text(encoding="utf-8-sig")
    stripped = raw_text.lstrip()
    if from_file.suffix.lower() == ".json" or stripped.startswith("[") or stripped.startswith("{"):
        parsed = json.loads(raw_text)
        if isinstance(parsed, list):
            return parsed
        if isinstance(parsed, dict):
            for key in ("accounts", "followings", "usernames"):
                if isinstance(parsed.get(key), list):
                    return parsed[key]
        raise ValueError(f"Unsupported JSON followings structure in: {from_file}")

    lines: List[str] = []
    for raw_line in raw_text.splitlines():
        item = raw_line.strip()
        if not item or item.startswith("#"):
            continue
        lines.append(item)
    return lines


def import_followings(
    usernames: Optional[List[Any]] = None,
    path: Optional[Path] = None,
    tags: Optional[List[str]] = None,
    content_types: Optional[List[str]] = None,
    enabled: bool = False,
    source_user: Optional[str] = None,
    from_file: Optional[Path] = None,
    limit: int = 0,
    cookies_file: Optional[str] = None,
    browser_cookies: Optional[str] = None,
    fetcher: Optional[Callable[..., List[str]]] = None,
) -> Dict[str, Any]:
    """Import followings from a username list, text/JSON file, or ig_followings fetcher."""
    target = Path(path) if path is not None else _default_watchlist_path()

    if usernames is not None:
        raw_candidates: List[Any] = list(usernames)
    elif from_file is not None:
        raw_candidates = _load_usernames_from_file(Path(from_file))
    elif source_user:
        clean_source = _clean_username(source_user)
        if not clean_source:
            raise ValueError("source_user must not be empty.")
        fetch_fn = fetcher
        if fetch_fn is None:
            python_root = str(Path(__file__).resolve().parent.parent)
            if python_root not in sys.path:
                sys.path.insert(0, python_root)
            import ig_followings  # pylint: disable=import-outside-toplevel

            fetch_fn = ig_followings.get_followings
        raw_candidates = list(
            fetch_fn(
                clean_source,
                cookies_file=cookies_file,
                browser_cookies=browser_cookies,
                limit=limit,
            )
        )
    else:
        raise ValueError("Provide usernames, source_user, or from_file to import_followings.")

    if limit and limit > 0:
        raw_candidates = raw_candidates[:limit]

    cfg, exists = load_watchlist(target)
    known_usernames = {e.username.lower() for e in cfg.accounts}
    known_user_ids = {str(e.user_id).strip() for e in cfg.accounts if e.user_id}

    imported_usernames: List[str] = []
    skipped_existing_count = 0
    clean_tags = [t.strip() for t in (tags or []) if t and t.strip()]
    clean_ctypes = list(content_types) if content_types is not None else None

    for candidate in raw_candidates:
        cand_uid: Optional[str] = None
        if isinstance(candidate, dict):
            cand_user = _clean_username(candidate.get("username"))
            raw_uid = candidate.get("user_id")
            cand_uid = str(raw_uid).strip() if raw_uid else None
        else:
            cand_user = _clean_username(str(candidate) if candidate is not None else "")

        if not cand_user:
            continue

        if cand_user.lower() in known_usernames or (cand_uid and cand_uid in known_user_ids):
            skipped_existing_count += 1
            continue

        new_entry = validate_model(
            WatchlistEntry,
            {
                "username": cand_user,
                "user_id": cand_uid,
                "content_types": clean_ctypes,
                "enabled": bool(enabled),
                "tags": clean_tags,
                "last_synced_at": None,
            },
        )
        cfg.accounts.append(new_entry)
        known_usernames.add(new_entry.username.lower())
        if new_entry.user_id:
            known_user_ids.add(new_entry.user_id)
        imported_usernames.append(new_entry.username)

    if imported_usernames or not exists:
        save_watchlist(cfg, target)

    return {
        "path": str(target),
        "imported_count": len(imported_usernames),
        "skipped_existing_count": skipped_existing_count,
        "imported_usernames": imported_usernames,
        "enabled": bool(enabled),
        "total_accounts": len(cfg.accounts),
    }


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="EmptyX Instagram Watchlist Manager")
    sub = parser.add_subparsers(dest="command", required=True)

    p_select = sub.add_parser("select", help="Select matching watchlist accounts as JSON")
    p_select.add_argument("--path", default=None, help="Path to ig_watchlist.json")
    p_select.add_argument("--tag", action="append", default=[], help="Filter by tag (repeatable)")
    p_select.add_argument("--tags", default="", help="Comma-separated tag filter")
    p_select.add_argument("--only-stale-hours", type=int, default=None, help="Only select accounts stale >= N hours")
    p_select.add_argument("--include-disabled", action="store_true", help="Include disabled accounts")
    p_select.add_argument("--include-errored", action="store_true", help="Include terminal errored accounts (PRIVATE_ACCOUNT/NOT_FOUND)")
    p_select.add_argument("--json", action="store_true", help="Emit JSON output")

    p_mark = sub.add_parser("mark-synced", help="Mark an account as synced after successful run")
    p_mark.add_argument("--path", default=None, help="Path to ig_watchlist.json")
    p_mark.add_argument("--username", required=True, help="Account username")
    p_mark.add_argument("--user-id", default=None, help="Optional numeric Instagram user_id")
    p_mark.add_argument("--timestamp", default=None, help="Optional UTC ISO-8601 timestamp")
    p_mark.add_argument("--json", action="store_true", help="Emit JSON output")

    p_fail = sub.add_parser("mark-failed", help="Record persistent failure state for an account")
    p_fail.add_argument("--path", default=None, help="Path to ig_watchlist.json")
    p_fail.add_argument("--username", required=True, help="Account username")
    p_fail.add_argument("--error-category", required=True, help="Classified error category (e.g. PRIVATE_ACCOUNT, NOT_FOUND)")
    p_fail.add_argument("--timestamp", default=None, help="Optional UTC ISO-8601 timestamp")
    p_fail.add_argument("--json", action="store_true", help="Emit JSON output")

    p_init = sub.add_parser("init", help="Create default ig_watchlist.json if missing")
    p_init.add_argument("--path", default=None, help="Path to ig_watchlist.json")
    p_init.add_argument("--force", action="store_true", help="Overwrite existing file")
    p_init.add_argument("--json", action="store_true", help="Emit JSON output")

    p_add = sub.add_parser("add", help="Add or update an account in ig_watchlist.json")
    p_add.add_argument("--path", default=None, help="Path to ig_watchlist.json")
    p_add.add_argument("--username", required=True, help="Account username")
    p_add.add_argument("--content-types", default=None, help="Comma-separated content types")
    p_add.add_argument("--tags", default=None, help="Comma-separated tags")
    p_add.add_argument("--user-id", default=None, help="Numeric Instagram user_id")
    p_add.add_argument("--disabled", action="store_true", help="Add account as disabled")
    p_add.add_argument("--json", action="store_true", help="Emit JSON output")

    p_update = sub.add_parser("update", help="Update an existing account in ig_watchlist.json")
    p_update.add_argument("--path", default=None, help="Path to ig_watchlist.json")
    p_update.add_argument("--username", required=True, help="Account username")
    p_update.add_argument("--content-types", default=None, help="Comma-separated content types")
    p_update.add_argument("--tags", default=None, help="Comma-separated tags")
    p_update.add_argument("--user-id", default=None, help="Numeric Instagram user_id")
    p_update.add_argument("--disabled", action="store_true", help="Set account disabled")
    p_update.add_argument("--enabled", action="store_true", help="Set account enabled")
    p_update.add_argument("--json", action="store_true", help="Emit JSON output")

    p_enable = sub.add_parser("enable", help="Enable a watchlist account and clear error state")
    p_enable.add_argument("--path", default=None, help="Path to ig_watchlist.json")
    p_enable.add_argument("--username", required=True, help="Account username")
    p_enable.add_argument("--json", action="store_true", help="Emit JSON output")

    p_disable = sub.add_parser("disable", help="Disable a watchlist account")
    p_disable.add_argument("--path", default=None, help="Path to ig_watchlist.json")
    p_disable.add_argument("--username", required=True, help="Account username")
    p_disable.add_argument("--json", action="store_true", help="Emit JSON output")

    p_remove = sub.add_parser("remove", help="Remove an account from ig_watchlist.json")
    p_remove.add_argument("--path", default=None, help="Path to ig_watchlist.json")
    p_remove.add_argument("--username", required=True, help="Account username")
    p_remove.add_argument("--json", action="store_true", help="Emit JSON output")

    p_list = sub.add_parser("list", help="Dump full watchlist JSON")
    p_list.add_argument("--path", default=None, help="Path to ig_watchlist.json")
    p_list.add_argument("--json", action="store_true", help="Emit JSON output")

    p_import = sub.add_parser("import-followings", help="Import followings from ig_followings or file as staged entries")
    p_import.add_argument("--path", default=None, help="Path to ig_watchlist.json")
    p_import.add_argument("--source-user", default=None, help="Instagram account whose followings to fetch")
    p_import.add_argument("--from-file", default=None, help="Offline text or JSON file of usernames")
    p_import.add_argument("--limit", type=int, default=0, help="Maximum accounts to import (0=all)")
    p_import.add_argument("--cookies", default=None, help="Path to Netscape cookies.txt")
    p_import.add_argument("--browser-cookies", default=None, help="Browser cookie spec (e.g. firefox:ig-archive)")
    p_import.add_argument("--tags", default="", help="Comma-separated tags for imported entries")
    p_import.add_argument("--content-types", default="", help="Comma-separated content types for imported entries")
    p_import.add_argument("--enable-imported", action="store_true", help="Import entries as enabled=true instead of false")
    p_import.add_argument("--json", action="store_true", help="Emit JSON output")

    p_audit = sub.add_parser("audit", help="Audit watchlist for failing/terminal accounts and handle renames")
    p_audit.add_argument("--path", default=None, help="Path to ig_watchlist.json")
    p_audit.add_argument("--max-failures", type=int, default=3, help="Consecutive failure threshold")
    p_audit.add_argument("--accounts-path", default=None, help="Optional path to accounts.json")
    p_audit.add_argument("--json", action="store_true", help="Emit JSON output")

    p_prune = sub.add_parser("prune", help="Disable or remove dead/failing watchlist entries and reconcile renames")
    p_prune.add_argument("--path", default=None, help="Path to ig_watchlist.json")
    p_prune.add_argument("--max-failures", type=int, default=3, help="Consecutive failure threshold")
    p_prune.add_argument("--accounts-path", default=None, help="Optional path to accounts.json")
    p_prune.add_argument("--remove", action="store_true", help="Delete flagged entries instead of disabling")
    p_prune.add_argument("--dry-run", action="store_true", help="Preview changes without writing")
    p_prune.add_argument("--json", action="store_true", help="Emit JSON output")

    return parser


def main(argv: Optional[List[str]] = None) -> int:
    parser = _build_parser()
    args = parser.parse_args(argv)
    target_path = Path(args.path) if args.path else None

    try:
        if args.command == "select":
            all_tags = list(args.tag or [])
            if args.tags:
                all_tags.extend(_split_csv(args.tags))
            result = select_accounts(
                path=target_path,
                tags=all_tags,
                only_stale_hours=args.only_stale_hours,
                include_disabled=args.include_disabled,
                include_errored=args.include_errored,
            )
            print(json.dumps(result, indent=2, ensure_ascii=False))
            return 0

        if args.command == "mark-synced":
            result = mark_synced(
                username=args.username,
                path=target_path,
                user_id=args.user_id,
                synced_at=args.timestamp,
            )
            print(json.dumps(result, indent=2, ensure_ascii=False))
            return 0 if result["updated"] else 1

        if args.command == "mark-failed":
            result = mark_failed(
                username=args.username,
                error_category=args.error_category,
                path=target_path,
                failed_at=args.timestamp,
            )
            print(json.dumps(result, indent=2, ensure_ascii=False))
            return 0 if result["updated"] else 1

        if args.command == "init":
            resolved = target_path or _default_watchlist_path()
            if resolved.exists() and not args.force:
                cfg, _ = load_watchlist(resolved)
                print(json.dumps({"path": str(resolved), "created": False, "accounts": len(cfg.accounts)}))
                return 0
            save_watchlist(WatchlistConfig(), resolved)
            print(json.dumps({"path": str(resolved), "created": True, "accounts": 0}))
            return 0

        if args.command == "add":
            ctypes = _split_csv(args.content_types) if args.content_types is not None else None
            tags = _split_csv(args.tags) if args.tags is not None else None
            res = add_account(
                username=args.username,
                path=target_path,
                content_types=ctypes,
                tags=tags,
                user_id=args.user_id,
                enabled=not args.disabled,
            )
            print(json.dumps(res, indent=2, ensure_ascii=False))
            return 0

        if args.command == "update":
            ctypes = _split_csv(args.content_types) if args.content_types is not None else None
            tags = _split_csv(args.tags) if args.tags is not None else None
            enabled_val: Optional[bool] = None
            if args.disabled:
                enabled_val = False
            elif args.enabled:
                enabled_val = True
            res = update_account(
                username=args.username,
                path=target_path,
                content_types=ctypes,
                tags=tags,
                user_id=args.user_id,
                enabled=enabled_val,
            )
            print(json.dumps(res, indent=2, ensure_ascii=False))
            return 0 if res["updated"] else 1

        if args.command in ("enable", "disable"):
            res = set_account_enabled(
                username=args.username,
                enabled=(args.command == "enable"),
                path=target_path,
            )
            print(json.dumps(res, indent=2, ensure_ascii=False))
            return 0 if res["updated"] else 1

        if args.command == "remove":
            res = remove_account(username=args.username, path=target_path)
            print(json.dumps(res, indent=2, ensure_ascii=False))
            return 0 if res["removed"] else 1

        if args.command == "list":
            cfg, exists = load_watchlist(target_path)
            payload = model_to_dict(cfg)
            payload["exists"] = exists
            payload["path"] = str(target_path or _default_watchlist_path())
            print(json.dumps(payload, indent=2, ensure_ascii=False))
            return 0

        if args.command == "import-followings":
            tags = _split_csv(args.tags) if args.tags else []
            ctypes = _split_csv(args.content_types) if args.content_types else None
            res = import_followings(
                path=target_path,
                tags=tags,
                content_types=ctypes,
                enabled=bool(args.enable_imported),
                source_user=args.source_user,
                from_file=Path(args.from_file) if args.from_file else None,
                limit=args.limit,
                cookies_file=args.cookies,
                browser_cookies=args.browser_cookies,
            )
            print(json.dumps(res, indent=2, ensure_ascii=False))
            return 0

        if args.command == "audit":
            res = audit_watchlist(
                path=target_path,
                max_failures=args.max_failures,
                accounts_path=Path(args.accounts_path) if args.accounts_path else None,
            )
            print(json.dumps(res, indent=2, ensure_ascii=False))
            return 0

        if args.command == "prune":
            res = prune_watchlist(
                path=target_path,
                max_failures=args.max_failures,
                remove=bool(args.remove),
                dry_run=bool(args.dry_run),
                accounts_path=Path(args.accounts_path) if args.accounts_path else None,
            )
            print(json.dumps(res, indent=2, ensure_ascii=False))
            return 0

    except Exception as exc:
        print(json.dumps({"error": str(exc)}), file=sys.stderr)
        return 1

    return 1


if __name__ == "__main__":
    sys.exit(main())
