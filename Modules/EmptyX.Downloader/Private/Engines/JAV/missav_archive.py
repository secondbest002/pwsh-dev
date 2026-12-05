#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
missav_archive.py :: SQLite Archive Deduplication Store for MissAV
Keyed by normalized uppercase JAV code (e.g. SNOS-334).
"""

from datetime import datetime, timezone
import json
from pathlib import Path
import sqlite3
from typing import Dict, List, Optional, Union


def normalize_code(code: str) -> str:
    return str(code or "").strip().upper()


class MissAVArchiveDB:
    """Thread-safe SQLite archive tracking downloaded MissAV JAV codes."""

    def __init__(self, db_path: Union[str, Path]):
        self.db_path = Path(db_path)
        self.db_path.parent.mkdir(parents=True, exist_ok=True)
        self._conn = sqlite3.connect(str(self.db_path), timeout=15.0)
        self._conn.row_factory = sqlite3.Row
        self._init_schema()

    def _init_schema(self) -> None:
        self._conn.execute(
            """
            CREATE TABLE IF NOT EXISTS items (
                code TEXT PRIMARY KEY,
                title TEXT,
                actresses TEXT,
                file_path TEXT,
                resolution TEXT,
                downloaded_at TEXT NOT NULL
            )
            """
        )
        self._conn.execute(
            "CREATE INDEX IF NOT EXISTS idx_items_downloaded_at ON items(downloaded_at DESC)"
        )
        self._conn.commit()

    def is_archived(self, code: str) -> bool:
        norm = normalize_code(code)
        if not norm:
            return False
        row = self._conn.execute("SELECT 1 FROM items WHERE code = ?", (norm,)).fetchone()
        return row is not None

    def mark_archived(
        self,
        code: str,
        title: str = "",
        actresses: Optional[List[str]] = None,
        file_path: str = "",
        resolution: str = "",
    ) -> None:
        norm = normalize_code(code)
        if not norm:
            return
        ts = datetime.now(timezone.utc).isoformat()
        act_json = json.dumps(list(actresses or []), ensure_ascii=False)
        self._conn.execute(
            """
            INSERT INTO items (code, title, actresses, file_path, resolution, downloaded_at)
            VALUES (?, ?, ?, ?, ?, ?)
            ON CONFLICT(code) DO UPDATE SET
                title = CASE WHEN excluded.title <> '' THEN excluded.title ELSE items.title END,
                actresses = CASE WHEN excluded.actresses <> '[]' THEN excluded.actresses ELSE items.actresses END,
                file_path = CASE WHEN excluded.file_path <> '' THEN excluded.file_path ELSE items.file_path END,
                resolution = CASE WHEN excluded.resolution <> '' THEN excluded.resolution ELSE items.resolution END,
                downloaded_at = excluded.downloaded_at
            """,
            (norm, str(title or ""), act_json, str(file_path or ""), str(resolution or ""), ts),
        )
        self._conn.commit()

    def remove(self, code: str) -> bool:
        norm = normalize_code(code)
        if not norm:
            return False
        cur = self._conn.execute("DELETE FROM items WHERE code = ?", (norm,))
        self._conn.commit()
        return cur.rowcount > 0

    def count(self) -> int:
        row = self._conn.execute("SELECT COUNT(*) AS c FROM items").fetchone()
        return int(row["c"]) if row else 0

    def list_recent(self, limit: int = 20) -> List[Dict]:
        rows = self._conn.execute(
            "SELECT code, title, actresses, file_path, resolution, downloaded_at FROM items ORDER BY downloaded_at DESC LIMIT ?",
            (max(1, int(limit)),),
        ).fetchall()
        out: List[Dict] = []
        for r in rows:
            try:
                acts = json.loads(r["actresses"]) if r["actresses"] else []
            except Exception:
                acts = []
            out.append(
                {
                    "code": r["code"],
                    "title": r["title"],
                    "actresses": acts,
                    "file_path": r["file_path"],
                    "resolution": r["resolution"],
                    "downloaded_at": r["downloaded_at"],
                }
            )
        return out

    def close(self) -> None:
        try:
            self._conn.close()
        except Exception:
            pass
