"""
Declarative Instagram Watchlist Backend (IMP-10) for EmptyX.Downloader.
Manages %APPDATA%\\EmptyX\\Downloader\\ig_watchlist.json with Pydantic validation,
tag/staleness filtering, default inheritance, and atomic last_synced_at updates.
"""
import argparse
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import sys
from typing import Any, Dict, List, Optional, Tuple

from .schemas import WatchlistConfig, WatchlistEntry, model_to_dict, validate_model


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
    now: Optional[datetime] = None,
) -> Dict[str, Any]:
    """Select matching watchlist accounts and resolve default settings per entry."""
    target = Path(path) if path is not None else _default_watchlist_path()
    cfg, exists = load_watchlist(target)

    tag_filter = {t.strip().lower() for t in (tags or []) if t and t.strip()}
    current_time = (now or _utc_now()).astimezone(timezone.utc)
    stale_seconds = (only_stale_hours * 3600.0) if (only_stale_hours is not None and only_stale_hours >= 0) else None

    matched: List[Dict[str, Any]] = []
    for entry in cfg.accounts:
        if not include_disabled and not entry.enabled:
            continue

        if tag_filter:
            entry_tags = {t.strip().lower() for t in entry.tags if t and t.strip()}
            if not (entry_tags & tag_filter):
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

    return {
        "path": str(target),
        "exists": exists,
        "missing": not exists,
        "defaults": model_to_dict(cfg.defaults),
        "total_accounts": len(cfg.accounts),
        "matched_count": len(matched),
        "accounts": matched,
    }


def mark_synced(
    username: str,
    path: Optional[Path] = None,
    user_id: Optional[str] = None,
    synced_at: Optional[str] = None,
) -> Dict[str, Any]:
    """Update last_synced_at (and optional user_id) for an account after a successful sync."""
    target = Path(path) if path is not None else _default_watchlist_path()
    clean_user = (username or "").strip().lstrip("@")
    cfg, exists = load_watchlist(target)
    if not exists or not clean_user:
        return {
            "path": str(target),
            "updated": False,
            "username": clean_user,
            "last_synced_at": None,
        }

    stamp = synced_at or _format_iso_utc(_utc_now())
    found_entry: Optional[WatchlistEntry] = None
    for entry in cfg.accounts:
        if entry.username.lower() == clean_user.lower() or (
            user_id and entry.user_id and entry.user_id == str(user_id).strip()
        ):
            entry.last_synced_at = stamp
            if user_id:
                entry.user_id = str(user_id).strip()
            found_entry = entry
            break

    if found_entry is None:
        return {
            "path": str(target),
            "updated": False,
            "username": clean_user,
            "last_synced_at": None,
        }

    save_watchlist(cfg, target)
    return {
        "path": str(target),
        "updated": True,
        "username": found_entry.username,
        "last_synced_at": found_entry.last_synced_at,
    }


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
    clean_user = (username or "").strip().lstrip("@")

    for existing in cfg.accounts:
        if existing.username.lower() == clean_user.lower():
            if content_types is not None:
                existing.content_types = list(content_types)
            if tags is not None:
                existing.tags = list(tags)
            if user_id is not None:
                existing.user_id = str(user_id).strip()
            existing.enabled = enabled
            save_watchlist(cfg, target)
            return {"path": str(target), "added": False, "updated": True, "entry": model_to_dict(existing)}

    new_entry = validate_model(
        WatchlistEntry,
        {
            "username": clean_user,
            "user_id": user_id,
            "content_types": content_types,
            "enabled": enabled,
            "tags": tags or [],
            "last_synced_at": None,
        },
    )
    cfg.accounts.append(new_entry)
    save_watchlist(cfg, target)
    return {"path": str(target), "added": True, "updated": False, "entry": model_to_dict(new_entry)}


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="EmptyX Instagram Watchlist Manager")
    sub = parser.add_subparsers(dest="command", required=True)

    p_select = sub.add_parser("select", help="Select matching watchlist accounts as JSON")
    p_select.add_argument("--path", default=None, help="Path to ig_watchlist.json")
    p_select.add_argument("--tag", action="append", default=[], help="Filter by tag (repeatable)")
    p_select.add_argument("--tags", default="", help="Comma-separated tag filter")
    p_select.add_argument("--only-stale-hours", type=int, default=None, help="Only select accounts stale >= N hours")
    p_select.add_argument("--include-disabled", action="store_true", help="Include disabled accounts")
    p_select.add_argument("--json", action="store_true", help="Emit JSON output")

    p_mark = sub.add_parser("mark-synced", help="Mark an account as synced after successful run")
    p_mark.add_argument("--path", default=None, help="Path to ig_watchlist.json")
    p_mark.add_argument("--username", required=True, help="Account username")
    p_mark.add_argument("--user-id", default=None, help="Optional numeric Instagram user_id")
    p_mark.add_argument("--timestamp", default=None, help="Optional UTC ISO-8601 timestamp")
    p_mark.add_argument("--json", action="store_true", help="Emit JSON output")

    p_init = sub.add_parser("init", help="Create default ig_watchlist.json if missing")
    p_init.add_argument("--path", default=None, help="Path to ig_watchlist.json")
    p_init.add_argument("--force", action="store_true", help="Overwrite existing file")

    p_add = sub.add_parser("add", help="Add or update an account in ig_watchlist.json")
    p_add.add_argument("--path", default=None, help="Path to ig_watchlist.json")
    p_add.add_argument("--username", required=True, help="Account username")
    p_add.add_argument("--content-types", default="", help="Comma-separated content types")
    p_add.add_argument("--tags", default="", help="Comma-separated tags")
    p_add.add_argument("--user-id", default=None, help="Numeric Instagram user_id")
    p_add.add_argument("--disabled", action="store_true", help="Add account as disabled")

    p_list = sub.add_parser("list", help="Dump full watchlist JSON")
    p_list.add_argument("--path", default=None, help="Path to ig_watchlist.json")

    return parser


def main(argv: Optional[List[str]] = None) -> int:
    parser = _build_parser()
    args = parser.parse_args(argv)
    target_path = Path(args.path) if args.path else None

    try:
        if args.command == "select":
            all_tags = list(args.tag or [])
            if args.tags:
                all_tags.extend(t.strip() for t in args.tags.split(",") if t.strip())
            result = select_accounts(
                path=target_path,
                tags=all_tags,
                only_stale_hours=args.only_stale_hours,
                include_disabled=args.include_disabled,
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
            ctypes = [c.strip() for c in args.content_types.split(",") if c.strip()] if args.content_types else None
            tags = [t.strip() for t in args.tags.split(",") if t.strip()] if args.tags else []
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

        if args.command == "list":
            cfg, exists = load_watchlist(target_path)
            payload = model_to_dict(cfg)
            payload["exists"] = exists
            payload["path"] = str(target_path or _default_watchlist_path())
            print(json.dumps(payload, indent=2, ensure_ascii=False))
            return 0

    except Exception as exc:
        print(json.dumps({"error": str(exc)}), file=sys.stderr)
        return 1

    return 1


if __name__ == "__main__":
    sys.exit(main())
