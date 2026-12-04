#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
lg_watchlist.py :: Atomic JSON Watchlist Store & CLI for LeakGallery
Author: EmptyX Ecosystem
Version: 1.0.0 (Blueprint 08 Wave A — Feature F1)

Default store: %APPDATA%/EmptyX/Downloader/lg_watchlist.json
Mirrors EmptyX.Downloader Instagram watchlist conventions (atomic write, oldest-first ordering).
"""

import argparse
import json
import os
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Dict, List, Optional

SCHEMA_VERSION = 1


def default_watchlist_path() -> Path:
    appdata = os.environ.get("APPDATA") or str(Path.home())
    return Path(appdata) / "EmptyX" / "Downloader" / "lg_watchlist.json"


def normalize_creator(creator: str) -> str:
    return creator.strip().lstrip("@").strip()


def _utc_now() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def _empty_store() -> Dict:
    return {"schema_version": SCHEMA_VERSION, "entries": []}


def load_watchlist(path: Optional[Path] = None) -> Dict:
    wl_path = Path(path) if path else default_watchlist_path()
    if not wl_path.exists():
        return _empty_store()
    try:
        data = json.loads(wl_path.read_text(encoding="utf-8"))
        if not isinstance(data, dict) or not isinstance(data.get("entries"), list):
            return _empty_store()
        data.setdefault("schema_version", SCHEMA_VERSION)
        for entry in data["entries"]:
            entry.setdefault("enabled", True)
            entry.setdefault("type", "All")
            entry.setdefault("tags", [])
            entry.setdefault("last_synced_at", None)
            entry.setdefault("last_item_count", 0)
            entry.setdefault("consecutive_errors", 0)
            entry.setdefault("last_error", None)
        return data
    except Exception:
        return _empty_store()


def save_watchlist(data: Dict, path: Optional[Path] = None) -> Path:
    wl_path = Path(path) if path else default_watchlist_path()
    wl_path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = wl_path.parent / f".{wl_path.name}.{os.getpid()}.tmp"
    payload = json.dumps(data, indent=2, ensure_ascii=False)
    tmp_path.write_text(payload, encoding="utf-8")
    tmp_path.replace(wl_path)
    return wl_path


def add_creator(
    path: Optional[Path],
    creator: str,
    media_type: str = "All",
    tags: Optional[List[str]] = None,
    enabled: bool = True,
) -> Dict:
    clean = normalize_creator(creator)
    if not clean:
        raise ValueError("Creator username cannot be empty")
    data = load_watchlist(path)
    clean_tags = sorted({t.strip() for t in (tags or []) if t and t.strip()})
    for entry in data["entries"]:
        if entry["creator"].lower() == clean.lower():
            entry["type"] = media_type
            entry["enabled"] = bool(enabled)
            if clean_tags:
                entry["tags"] = sorted(set(entry.get("tags", [])) | set(clean_tags))
            save_watchlist(data, path)
            return entry

    new_entry = {
        "creator": clean,
        "enabled": bool(enabled),
        "type": media_type,
        "tags": clean_tags,
        "last_synced_at": None,
        "last_item_count": 0,
        "consecutive_errors": 0,
        "last_error": None,
    }
    data["entries"].append(new_entry)
    save_watchlist(data, path)
    return new_entry


def remove_creator(path: Optional[Path], creator: str) -> bool:
    clean = normalize_creator(creator).lower()
    data = load_watchlist(path)
    before = len(data["entries"])
    data["entries"] = [e for e in data["entries"] if e["creator"].lower() != clean]
    if len(data["entries"]) != before:
        save_watchlist(data, path)
        return True
    return False


def set_enabled(path: Optional[Path], creator: str, enabled: bool) -> Optional[Dict]:
    clean = normalize_creator(creator).lower()
    data = load_watchlist(path)
    for entry in data["entries"]:
        if entry["creator"].lower() == clean:
            entry["enabled"] = bool(enabled)
            if enabled:
                entry["consecutive_errors"] = 0
                entry["last_error"] = None
            save_watchlist(data, path)
            return entry
    return None


def update_tags(path: Optional[Path], creator: str, tags: List[str]) -> Optional[Dict]:
    clean = normalize_creator(creator).lower()
    clean_tags = sorted({t.strip() for t in tags if t and t.strip()})
    data = load_watchlist(path)
    for entry in data["entries"]:
        if entry["creator"].lower() == clean:
            entry["tags"] = clean_tags
            save_watchlist(data, path)
            return entry
    return None


def import_file(
    path: Optional[Path],
    txt_file: Path,
    media_type: str = "All",
    tags: Optional[List[str]] = None,
) -> int:
    data = load_watchlist(path)
    existing = {e["creator"].lower() for e in data["entries"]}
    clean_tags = sorted({t.strip() for t in (tags or []) if t and t.strip()})
    added = 0
    for raw_line in Path(txt_file).read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#"):
            continue
        clean = normalize_creator(line)
        if not clean or clean.lower() in existing:
            continue
        existing.add(clean.lower())
        data["entries"].append({
            "creator": clean,
            "enabled": True,
            "type": media_type,
            "tags": list(clean_tags),
            "last_synced_at": None,
            "last_item_count": 0,
            "consecutive_errors": 0,
            "last_error": None,
        })
        added += 1
    if added > 0 or not Path(path or default_watchlist_path()).exists():
        save_watchlist(data, path)
    return added


def select_creators(
    path: Optional[Path] = None,
    tags: Optional[List[str]] = None,
    include_disabled: bool = False,
    max_accounts: Optional[int] = None,
) -> List[Dict]:
    data = load_watchlist(path)
    entries = list(data["entries"])

    if not include_disabled:
        entries = [e for e in entries if e.get("enabled", True)]

    if tags:
        wanted = {t.strip().lower() for t in tags if t and t.strip()}
        if wanted:
            entries = [
                e for e in entries
                if wanted & {str(t).lower() for t in e.get("tags", [])}
            ]

    # Oldest last_synced_at first (never-synced first), creator tie-breaker
    def sort_key(entry: Dict):
        ts = entry.get("last_synced_at")
        return (0 if not ts else 1, ts or "", entry.get("creator", "").lower())

    entries.sort(key=sort_key)
    if max_accounts is not None and max_accounts > 0:
        entries = entries[:max_accounts]
    return entries


def mark_synced(
    path: Optional[Path],
    creator: str,
    item_count: int = 0,
    synced_at: Optional[str] = None,
) -> Optional[Dict]:
    clean = normalize_creator(creator).lower()
    data = load_watchlist(path)
    for entry in data["entries"]:
        if entry["creator"].lower() == clean:
            entry["last_synced_at"] = synced_at or _utc_now()
            entry["last_item_count"] = int(item_count)
            entry["consecutive_errors"] = 0
            entry["last_error"] = None
            save_watchlist(data, path)
            return entry
    return None


def mark_failed(path: Optional[Path], creator: str, error: str) -> Optional[Dict]:
    clean = normalize_creator(creator).lower()
    data = load_watchlist(path)
    for entry in data["entries"]:
        if entry["creator"].lower() == clean:
            entry["consecutive_errors"] = int(entry.get("consecutive_errors", 0)) + 1
            entry["last_error"] = str(error)
            save_watchlist(data, path)
            return entry
    return None


def _is_lg_entry_flagged(entry: Dict, max_failures: int) -> tuple:
    errs = int(entry.get("consecutive_errors", 0) or 0)
    last_err = str(entry.get("last_error") or "").upper()
    if "NOT_FOUND" in last_err or "404" in last_err:
        return True, f"terminal_error:{entry.get('last_error')}"
    if errs >= max(1, int(max_failures)):
        return True, f"consecutive_errors:{errs}>={max_failures}"
    return False, ""


def audit_watchlist(path: Optional[Path] = None, max_failures: int = 3) -> Dict:
    wl_path = Path(path) if path else default_watchlist_path()
    data = load_watchlist(wl_path)
    flagged = []
    for entry in data["entries"]:
        is_bad, reason = _is_lg_entry_flagged(entry, max_failures)
        if is_bad:
            flagged.append(
                {
                    "creator": entry["creator"],
                    "enabled": entry.get("enabled", True),
                    "consecutive_errors": int(entry.get("consecutive_errors", 0) or 0),
                    "last_error": entry.get("last_error"),
                    "reason": reason,
                }
            )
    return {
        "ok": True,
        "watchlist_path": str(wl_path),
        "total": len(data["entries"]),
        "max_failures": int(max_failures),
        "flagged": flagged,
        "flagged_count": len(flagged),
    }


def prune_watchlist(
    path: Optional[Path] = None,
    max_failures: int = 3,
    remove: bool = False,
    dry_run: bool = False,
) -> Dict:
    wl_path = Path(path) if path else default_watchlist_path()
    data = load_watchlist(wl_path)
    kept = []
    affected = []
    disabled_count = 0
    removed_count = 0

    for entry in data["entries"]:
        is_bad, _ = _is_lg_entry_flagged(entry, max_failures)
        if is_bad:
            affected.append(entry["creator"])
            if remove:
                removed_count += 1
                continue
            else:
                if entry.get("enabled", True):
                    disabled_count += 1
                    if not dry_run:
                        entry["enabled"] = False
                kept.append(entry)
        else:
            kept.append(entry)

    if not dry_run and (disabled_count > 0 or removed_count > 0):
        data["entries"] = kept
        save_watchlist(data, wl_path)

    return {
        "ok": True,
        "watchlist_path": str(wl_path),
        "dry_run": bool(dry_run),
        "remove": bool(remove),
        "affected": affected,
        "affected_count": len(affected),
        "disabled_count": disabled_count,
        "removed_count": removed_count,
    }


def main() -> None:
    parser = argparse.ArgumentParser(description="LeakGallery Watchlist Manager")
    parser.add_argument("--watchlist", default=None, help="Path to lg_watchlist.json")
    sub = parser.add_subparsers(dest="action", required=True)

    p_list = sub.add_parser("list")
    p_list.add_argument("--include-disabled", action="store_true")
    p_list.add_argument("--tag", action="append", default=[])
    p_list.add_argument("--max-accounts", type=int, default=0)

    p_add = sub.add_parser("add")
    p_add.add_argument("creator")
    p_add.add_argument("--type", choices=["All", "Photos", "Videos"], default="All")
    p_add.add_argument("--tag", action="append", default=[])

    p_rm = sub.add_parser("remove")
    p_rm.add_argument("creator")

    p_en = sub.add_parser("enable")
    p_en.add_argument("creator")

    p_dis = sub.add_parser("disable")
    p_dis.add_argument("creator")

    p_tag = sub.add_parser("tag")
    p_tag.add_argument("creator")
    p_tag.add_argument("--tag", action="append", default=[])

    p_imp = sub.add_parser("import")
    p_imp.add_argument("file")
    p_imp.add_argument("--type", choices=["All", "Photos", "Videos"], default="All")
    p_imp.add_argument("--tag", action="append", default=[])

    p_sync = sub.add_parser("mark-synced")
    p_sync.add_argument("creator")
    p_sync.add_argument("--items", type=int, default=0)

    p_fail = sub.add_parser("mark-failed")
    p_fail.add_argument("creator")
    p_fail.add_argument("--error", default="Sync failed")

    p_audit = sub.add_parser("audit", help="Audit watchlist for dead or failing creators")
    p_audit.add_argument("--max-failures", type=int, default=3)

    p_prune = sub.add_parser("prune", help="Disable or remove dead/failing creators")
    p_prune.add_argument("--max-failures", type=int, default=3)
    p_prune.add_argument("--remove", action="store_true")
    p_prune.add_argument("--dry-run", action="store_true")

    args = parser.parse_args()
    wl_path = Path(args.watchlist) if args.watchlist else default_watchlist_path()

    if args.action == "list":
        entries = select_creators(
            wl_path,
            tags=args.tag or None,
            include_disabled=args.include_disabled,
            max_accounts=args.max_accounts if args.max_accounts > 0 else None,
        )
        print(json.dumps({"watchlist_path": str(wl_path), "entries": entries}, ensure_ascii=False))
    elif args.action == "add":
        entry = add_creator(wl_path, args.creator, media_type=args.type, tags=args.tag)
        print(json.dumps({"ok": True, "entry": entry}, ensure_ascii=False))
    elif args.action == "remove":
        ok = remove_creator(wl_path, args.creator)
        print(json.dumps({"ok": ok, "creator": args.creator}, ensure_ascii=False))
    elif args.action == "enable":
        entry = set_enabled(wl_path, args.creator, True)
        print(json.dumps({"ok": entry is not None, "entry": entry}, ensure_ascii=False))
    elif args.action == "disable":
        entry = set_enabled(wl_path, args.creator, False)
        print(json.dumps({"ok": entry is not None, "entry": entry}, ensure_ascii=False))
    elif args.action == "tag":
        entry = update_tags(wl_path, args.creator, args.tag)
        print(json.dumps({"ok": entry is not None, "entry": entry}, ensure_ascii=False))
    elif args.action == "import":
        count = import_file(wl_path, Path(args.file), media_type=args.type, tags=args.tag)
        print(json.dumps({"ok": True, "added": count}, ensure_ascii=False))
    elif args.action == "mark-synced":
        entry = mark_synced(wl_path, args.creator, item_count=args.items)
        print(json.dumps({"ok": entry is not None, "entry": entry}, ensure_ascii=False))
    elif args.action == "mark-failed":
        entry = mark_failed(wl_path, args.creator, args.error)
        print(json.dumps({"ok": entry is not None, "entry": entry}, ensure_ascii=False))
    elif args.action == "audit":
        res = audit_watchlist(wl_path, max_failures=args.max_failures)
        print(json.dumps(res, ensure_ascii=False))
    elif args.action == "prune":
        res = prune_watchlist(
            wl_path,
            max_failures=args.max_failures,
            remove=bool(args.remove),
            dry_run=bool(args.dry_run),
        )
        print(json.dumps(res, ensure_ascii=False))


if __name__ == "__main__":
    main()
