"""
EmptyX.Downloader 2.0 - State Persistence
SQLite-backed download state tracking for crash recovery and resume.
"""

from __future__ import annotations

import json
import os
import sqlite3
import threading
from contextlib import contextmanager
from datetime import datetime
from enum import Enum, auto
from pathlib import Path
from typing import Optional


class DownloadState(Enum):
    """Finite state machine for download lifecycle."""
    QUEUED = auto()
    EXTRACTING = auto()
    DOWNLOADING = auto()
    PAUSED = auto()
    POST_PROCESSING = auto()
    COMPLETED = auto()
    FAILED = auto()
    SKIPPED = auto()


class PersistenceManager:
    """
    SQLite-backed state persistence.
    Thread-safe, supports resume and deduplication.
    """

    def __init__(self, db_path: Optional[Path] = None):
        if db_path is None:
            appdata = os.environ.get("APPDATA", str(Path.home()))
            db_path = Path(appdata) / "EmptyX" / "Downloader" / "downloads.db"
        self.db_path = db_path
        self.db_path.parent.mkdir(parents=True, exist_ok=True)
        self._local = threading.local()
        self._init_db()

    def _get_conn(self) -> sqlite3.Connection:
        if not hasattr(self._local, "conn") or self._local.conn is None:
            self._local.conn = sqlite3.connect(str(self.db_path))
            self._local.conn.row_factory = sqlite3.Row
            self._local.conn.execute("PRAGMA journal_mode=WAL")
        return self._local.conn

    @contextmanager
    def _connection(self):
        conn = self._get_conn()
        try:
            yield conn
            conn.commit()
        except Exception:
            conn.rollback()
            raise

    def _init_db(self):
        with self._connection() as conn:
            conn.executescript("""
                CREATE TABLE IF NOT EXISTS download_jobs (
                    id TEXT PRIMARY KEY,
                    url TEXT NOT NULL,
                    title TEXT,
                    state TEXT NOT NULL DEFAULT 'QUEUED',
                    progress REAL DEFAULT 0.0,
                    file_path TEXT,
                    error_msg TEXT,
                    error_count INTEGER DEFAULT 0,
                    metadata TEXT,
                    created_at TEXT NOT NULL,
                    updated_at TEXT NOT NULL
                );

                CREATE TABLE IF NOT EXISTS archive (
                    video_id TEXT PRIMARY KEY,
                    extractor TEXT,
                    title TEXT,
                    file_path TEXT,
                    downloaded_at TEXT NOT NULL
                );

                CREATE INDEX IF NOT EXISTS idx_jobs_state
                    ON download_jobs(state);
                CREATE INDEX IF NOT EXISTS idx_archive_extractor
                    ON archive(extractor);
            """)

    # --- Job tracking ---

    def create_job(self, video_id: str, url: str, title: str = "") -> None:
        """Insert a new download job (idempotent)."""
        now = datetime.now().isoformat()
        with self._connection() as conn:
            conn.execute("""
                INSERT OR IGNORE INTO download_jobs
                    (id, url, title, state, created_at, updated_at)
                VALUES (?, ?, ?, ?, ?, ?)
            """, (video_id, url, title, DownloadState.QUEUED.name, now, now))

    def update_job(
        self,
        video_id: str,
        state: DownloadState,
        progress: float = 0.0,
        file_path: str = "",
        error_msg: str = "",
    ) -> None:
        """Update a job's state and progress."""
        now = datetime.now().isoformat()
        with self._connection() as conn:
            if state == DownloadState.FAILED:
                conn.execute("""
                    UPDATE download_jobs SET
                        state = ?, progress = ?, error_msg = ?,
                        error_count = error_count + 1, updated_at = ?
                    WHERE id = ?
                """, (state.name, progress, error_msg, now, video_id))
            else:
                conn.execute("""
                    UPDATE download_jobs SET
                        state = ?, progress = ?, file_path = ?, updated_at = ?
                    WHERE id = ?
                """, (state.name, progress, file_path, now, video_id))

    def get_resumable_jobs(self) -> list[dict]:
        """Retrieve incomplete jobs that can be resumed."""
        with self._connection() as conn:
            cur = conn.execute("""
                SELECT * FROM download_jobs
                WHERE state IN ('QUEUED', 'DOWNLOADING', 'PAUSED')
                  AND error_count < 5
                ORDER BY created_at ASC
            """)
            return [dict(row) for row in cur.fetchall()]

    def get_failed_jobs(self) -> list[dict]:
        """Retrieve failed jobs for reporting."""
        with self._connection() as conn:
            cur = conn.execute("""
                SELECT * FROM download_jobs
                WHERE state = 'FAILED'
                ORDER BY updated_at DESC
            """)
            return [dict(row) for row in cur.fetchall()]

    def clear_completed(self) -> int:
        """Remove completed jobs from the jobs table. Returns count removed."""
        with self._connection() as conn:
            cur = conn.execute(
                "DELETE FROM download_jobs WHERE state = 'COMPLETED'"
            )
            return cur.rowcount

    # --- Archive (deduplication) ---

    def is_archived(self, video_id: str) -> bool:
        """Check if a video has already been downloaded."""
        with self._connection() as conn:
            cur = conn.execute(
                "SELECT 1 FROM archive WHERE video_id = ?", (video_id,)
            )
            return cur.fetchone() is not None

    def add_to_archive(
        self, video_id: str, extractor: str, title: str, file_path: str
    ) -> None:
        """Record a completed download in the archive."""
        now = datetime.now().isoformat()
        with self._connection() as conn:
            conn.execute("""
                INSERT OR IGNORE INTO archive
                    (video_id, extractor, title, file_path, downloaded_at)
                VALUES (?, ?, ?, ?, ?)
            """, (video_id, extractor, title, file_path, now))

    def archive_count(self) -> int:
        """Return total number of archived videos."""
        with self._connection() as conn:
            cur = conn.execute("SELECT COUNT(*) FROM archive")
            return cur.fetchone()[0]

    def search_archive(self, query: str) -> list[dict]:
        """Search the archive by title."""
        with self._connection() as conn:
            cur = conn.execute(
                "SELECT * FROM archive WHERE title LIKE ? ORDER BY downloaded_at DESC",
                (f"%{query}%",)
            )
            return [dict(row) for row in cur.fetchall()]

    # --- Stats ---

    def get_stats(self) -> dict:
        """Return download statistics."""
        with self._connection() as conn:
            total = conn.execute("SELECT COUNT(*) FROM archive").fetchone()[0]
            pending = conn.execute(
                "SELECT COUNT(*) FROM download_jobs WHERE state NOT IN ('COMPLETED', 'FAILED', 'SKIPPED')"
            ).fetchone()[0]
            failed = conn.execute(
                "SELECT COUNT(*) FROM download_jobs WHERE state = 'FAILED'"
            ).fetchone()[0]
            return {
                "archived_total": total,
                "pending_jobs": pending,
                "failed_jobs": failed,
            }

    def close(self):
        """Close the database connection."""
        if hasattr(self._local, "conn") and self._local.conn:
            self._local.conn.close()
            self._local.conn = None
