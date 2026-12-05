#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
leakgallery_engine.py :: Specialist Engine for LeakGallery Acquisition
Author: EmptyX Ecosystem
Version: 2.0.0

Architecture:
1. Thread-local Chrome 124 TLS/JA3/JA4 sessions via curl_cffi with clean shutdown.
2. DNS-over-HTTPS (DoH) with automatic fallback chain (Cloudflare -> Google -> Quad9).
3. Unified paginated API client with exponential backoff, Retry-After, and pacing.
4. Resilient single-post HTML/DOM + JSON-unescaped scraper.
5. Atomic .part streaming downloads with Content-Length verification, Windows-safe filenames,
   output containment checks, and SQLite per-item archive deduplication.
6. Structured JSON IPC v2 and accurate exit codes (0=ok, 1=partial/failed, 2=invalid input).
"""

import argparse
import concurrent.futures
import html
import json
import logging
import os
import random
import re
import sqlite3
import sys
import threading
import time
import urllib.parse
from datetime import datetime, timezone
from pathlib import Path
from typing import Callable, Dict, List, Optional, Tuple

# Ensure stdout and stderr support UTF-8 on Windows
if hasattr(sys.stdout, "reconfigure"):
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

from bs4 import BeautifulSoup
from curl_cffi import requests
from rich.console import Console
from rich.panel import Panel
from rich.progress import (
    BarColumn,
    DownloadColumn,
    MofNCompleteColumn,
    Progress,
    ProgressColumn,
    SpinnerColumn,
    TextColumn,
    TimeElapsedColumn,
    TimeRemainingColumn,
    TransferSpeedColumn,
)
from rich.table import Table
from rich.text import Text
from rich.theme import Theme

# EmptyX Serene Theme
EMPTYX_THEME = Theme({
    "info": "dim cyan",
    "warning": "magenta",
    "danger": "bold red",
    "header": "bold bright_cyan",
    "accent": "cyan",
    "success": "bold green",
    "code": "bold bright_cyan",
    "meta": "bright_black",
    "title": "bold white",
})
console = Console(theme=EMPTYX_THEME, highlight=False)

logging.basicConfig(
    level=logging.WARNING,
    format="%(asctime)s [%(levelname)s] %(message)s",
    handlers=[logging.StreamHandler(sys.stderr)],
)
logger = logging.getLogger("LeakGalleryEngine")

CHROME_UA = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"
)

DEFAULT_DOH = "https://cloudflare-dns.com/dns-query"
FALLBACK_DOH_URLS = [
    "https://dns.google/dns-query",
    "https://dns.quad9.net/dns-query",
]
BASE_URL = "https://leakgallery.com"
API_BASE = "https://api.leakgallery.com"
CDN_BASE = "https://cdn.leakgallery.com"

TRANSIENT_HTTP_STATUSES = {429, 500, 502, 503, 504}
PERMANENT_HTTP_STATUSES = {400, 403, 404, 410}
WINDOWS_RESERVED_NAMES = {
    "CON", "PRN", "AUX", "NUL",
    *(f"COM{i}" for i in range(1, 10)),
    *(f"LPT{i}" for i in range(1, 10)),
}


class CircuitBreaker:
    """Thread-safe polite circuit breaker that halts requests after repeated rate-limit/server errors."""

    def __init__(self, threshold: int = 3, cooldown_seconds: float = 30.0):
        self.threshold = max(1, int(threshold))
        self.cooldown_seconds = max(0.0, float(cooldown_seconds))
        self._lock = threading.Lock()
        self._consecutive_failures = 0
        self._opened_until = 0.0

    def is_open(self) -> bool:
        with self._lock:
            if self._opened_until <= 0.0:
                return False
            if time.monotonic() >= self._opened_until:
                self._opened_until = 0.0
                self._consecutive_failures = 0
                return False
            return True

    def record_failure(self, status_code: int = 0) -> bool:
        with self._lock:
            self._consecutive_failures += 1
            if self._consecutive_failures >= self.threshold:
                self._opened_until = time.monotonic() + self.cooldown_seconds
                return True
            return False

    def record_success(self) -> None:
        with self._lock:
            self._consecutive_failures = 0
            self._opened_until = 0.0


def parse_rate_limit(spec: Optional[str]) -> Optional[int]:
    """Parse bandwidth spec like '5M', '500K', or '1048576' into bytes/sec."""
    if not spec:
        return None
    raw = str(spec).strip().upper()
    if not raw:
        return None
    m = re.fullmatch(r"(\d+(?:\.\d+)?)\s*([KMG]?B?)?", raw)
    if not m:
        raise ValueError(f"Invalid rate limit specification: {spec!r}")
    num = float(m.group(1))
    unit = (m.group(2) or "").rstrip("B")
    mult = {"": 1, "K": 1024, "M": 1024 * 1024, "G": 1024 * 1024 * 1024}.get(unit, 1)
    bps = int(num * mult)
    if bps <= 0:
        raise ValueError("Rate limit must be > 0")
    return bps


class RateLimiter:
    """Thread-safe shared token-bucket bandwidth throttle."""

    def __init__(self, bytes_per_sec: int):
        self.rate = float(bytes_per_sec)
        self.tokens = float(bytes_per_sec)
        self.last = time.monotonic()
        self._lock = threading.Lock()

    def consume(self, nbytes: int) -> None:
        if nbytes <= 0 or self.rate <= 0:
            return
        sleep_for = 0.0
        with self._lock:
            now = time.monotonic()
            elapsed = now - self.last
            self.last = now
            self.tokens = min(self.rate, self.tokens + elapsed * self.rate)
            self.tokens -= float(nbytes)
            if self.tokens < 0:
                sleep_for = -self.tokens / self.rate
        if sleep_for > 0:
            time.sleep(sleep_for)


def _extract_item_date(item: Dict) -> Optional[str]:
    for key in ("created_at", "createdAt", "date", "uploaded_at", "timestamp"):
        val = item.get(key)
        if not val:
            continue
        s = str(val).strip()
        m = re.match(r"(\d{4}-\d{2}-\d{2})", s)
        if m:
            return m.group(1)
    return None


def filter_items(
    items: List[Dict],
    min_likes: int = 0,
    min_views: int = 0,
    since: Optional[str] = None,
    until: Optional[str] = None,
    max_items: int = 0,
) -> List[Dict]:
    """Filter discovered media items by engagement, date range, and max item cap."""
    out: List[Dict] = []
    for item in items:
        if min_likes > 0:
            likes = int(item.get("likes") or item.get("like_count") or 0)
            if likes < min_likes:
                continue
        if min_views > 0:
            views = int(item.get("views") or item.get("view_count") or 0)
            if views < min_views:
                continue
        if since or until:
            item_date = _extract_item_date(item)
            if item_date:
                if since and item_date < since:
                    continue
                if until and item_date > until:
                    continue
        out.append(item)
        if max_items > 0 and len(out) >= max_items:
            break
    return out


def render_filename_template(
    template: Optional[str],
    item: Dict,
    url_filename: str,
    ext: str,
) -> str:
    """Safely render a filename template and sanitize with clean_filename()."""
    item_id = str(item.get("id", "0"))
    creator = clean_filename(item.get("creator", "unknown"))
    date_str = _extract_item_date(item) or "unknown-date"
    title = clean_filename(item.get("caption_title") or item.get("title") or item_id)
    stem_only = os.path.splitext(url_filename)[0] or item_id

    if not template:
        base_name = clean_filename(f"{item_id}_{url_filename}")
        if not base_name.lower().endswith(f".{ext.lower()}"):
            return clean_filename(f"{base_name}.{ext}")
        return base_name

    replacements = {
        "id": item_id,
        "creator": creator,
        "date": date_str,
        "title": title,
        "filename": stem_only,
        "ext": ext,
    }
    rendered = template
    for k, v in replacements.items():
        rendered = rendered.replace("{" + k + "}", str(v))
    cleaned = clean_filename(rendered)
    if not cleaned.lower().endswith(f".{ext.lower()}"):
        cleaned = clean_filename(f"{cleaned}.{ext}")
    return cleaned


def export_failed_items(failed_items: List[Dict], out_path: Path, append: bool = False) -> Path:
    """Export failed items to .json (full metadata) or .txt (retry targets/URLs, one per line)."""
    target_path = Path(out_path)
    target_path.parent.mkdir(parents=True, exist_ok=True)
    if target_path.suffix.lower() == ".json":
        combined: List[Dict] = []
        if append and target_path.exists():
            try:
                existing = json.loads(target_path.read_text(encoding="utf-8"))
                if isinstance(existing, list):
                    combined.extend(existing)
            except Exception:
                pass
        combined.extend(failed_items)
        target_path.write_text(json.dumps(combined, indent=2, ensure_ascii=False), encoding="utf-8")
    else:
        seen = set()
        lines: List[str] = []
        if append and target_path.exists():
            try:
                for raw_line in target_path.read_text(encoding="utf-8").splitlines():
                    cleaned = raw_line.strip()
                    if cleaned and cleaned not in seen:
                        seen.add(cleaned)
                        lines.append(cleaned)
            except Exception:
                pass
        for item in failed_items:
            candidate = str(item.get("retry_target") or item.get("url") or "").strip()
            if candidate and candidate not in seen:
                seen.add(candidate)
                lines.append(candidate)
        target_path.write_text("\n".join(lines) + ("\n" if lines else ""), encoding="utf-8")
    return target_path


def get_default_headers(referer: str = "https://leakgallery.com/") -> Dict[str, str]:
    return {
        "User-Agent": CHROME_UA,
        "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8",
        "Accept-Language": "en-US,en;q=0.9",
        "Referer": referer,
        "Origin": referer.rstrip("/"),
        "Sec-Ch-Ua": '"Chromium";v="124", "Google Chrome";v="124", "Not-A.Brand";v="99"',
        "Sec-Ch-Ua-Mobile": "?0",
        "Sec-Ch-Ua-Platform": '"Windows"',
        "Sec-Fetch-Dest": "empty",
        "Sec-Fetch-Mode": "cors",
        "Sec-Fetch-Site": "same-site",
    }


def clean_filename(filename: str) -> str:
    """Sanitize filename for Windows/POSIX filesystems with reserved-name & MAX_PATH safety."""
    if not filename:
        return "unnamed_media"

    # Strip ASCII control characters and replace invalid Windows filename characters
    cleaned = re.sub(r"[\x00-\x1f\x7f]", "", str(filename))
    cleaned = re.sub(r'[\\/*?:"<>|]', "_", cleaned)
    cleaned = cleaned.strip(" .")
    if not cleaned:
        return "unnamed_media"

    stem, ext = os.path.splitext(cleaned)
    ext = ext.strip(" .")
    if ext and not ext.startswith("."):
        ext = f".{ext}"

    stem = stem.strip(" .")
    if not stem:
        stem = "unnamed_media"

    # Truncate stem to <= 120 chars while preserving extension
    if len(stem) > 120:
        stem = stem[:120].rstrip(" .") or "unnamed_media"

    # Prefix Windows reserved device names (CON, PRN, AUX, NUL, COM1-9, LPT1-9)
    base_token = stem.split(".")[0].upper()
    if stem.upper() in WINDOWS_RESERVED_NAMES or base_token in WINDOWS_RESERVED_NAMES:
        stem = f"_{stem}"

    return f"{stem}{ext}"


def parse_target(target: str) -> Tuple[str, Dict[str, str]]:
    """
    Parses a target string (username or URL) into mode and parameters.
    Route precedence:
      0. Direct CDN asset URL: https://cdn.leakgallery.com/...
      1. Reserved routes: trending-medias, most-liked
      2. Single post URL: leakgallery.com/<creator>/<numeric_post_id>
      3. User profile URL: leakgallery.com/<creator>(/Type)?(/Sort)?
      4. Plain creator username (strips '@')
    Returns: (mode, params) where mode in ['user', 'post', 'trending', 'most-liked', 'direct']
    """
    target = target.strip()

    # 0. Direct CDN URL (e.g. from retry queue)
    if re.match(r"^https?://cdn\.leakgallery\.com/", target, re.IGNORECASE):
        return "direct", {"url": target}

    # 1. Reserved route: Trending URL or shorthand
    trending_match = re.search(
        r"(?:^|://(?:www\.)?)leakgallery\.com/trending-medias(?:/([\w-]+))?(?:/(\d+))?",
        target,
        re.IGNORECASE,
    )
    t_lower = target.lower()
    if trending_match or t_lower == "trending" or t_lower.startswith("trending/"):
        period = "Week"
        if trending_match and trending_match.group(1):
            period = trending_match.group(1)
        elif "/" in target and not trending_match:
            parts = [p for p in target.split("/") if p]
            if len(parts) > 1:
                period = parts[1]
        return "trending", {"period": period}

    # 2. Reserved route: Most Liked URL or shorthand
    most_liked_match = re.search(
        r"(?:^|://(?:www\.)?)leakgallery\.com/most-liked(?:/(\d+))?",
        target,
        re.IGNORECASE,
    )
    if most_liked_match or t_lower == "most-liked" or t_lower.startswith("most-liked/"):
        return "most-liked", {}

    # 3. Single post URL: https://leakgallery.com/<creator>/<post_id>
    post_match = re.search(
        r"(?:^|://(?:www\.)?)leakgallery\.com/(?!trending-medias|most-liked|random|creators)([^/?#]+)/(\d+)",
        target,
        re.IGNORECASE,
    )
    if post_match:
        return "post", {"creator": post_match.group(1), "post_id": post_match.group(2)}

    # 4. User profile URL: https://leakgallery.com/<creator>(/Photos|Videos|All)?(/MostRecent|...)?
    user_url_match = re.search(
        r"(?:^|://(?:www\.)?)leakgallery\.com/(?!trending-medias|most-liked|random|creators)([^/?#]+)"
        r"(?:/(Photos|Videos|All))?(?:/(MostRecent|MostViewed|MostLiked))?",
        target,
        re.IGNORECASE,
    )
    if user_url_match:
        creator = user_url_match.group(1)
        mtype = user_url_match.group(2) or "All"
        msort = user_url_match.group(3) or "MostRecent"
        return "user", {"creator": creator, "type": mtype, "sort": msort}

    if re.search(r"leakgallery\.com(?:/|$)", target, re.IGNORECASE):
        raise ValueError(f"Unsupported LeakGallery URL: {target}")

    # 5. Plain creator username
    clean_creator = target.replace("@", "").strip()
    if not clean_creator:
        raise ValueError("Target creator cannot be empty.")
    return "user", {"creator": clean_creator, "type": "All", "sort": "MostRecent"}


class ArchiveDB:
    """Thread-safe SQLite per-item deduplication ledger (lg_archive.sqlite)."""

    def __init__(self, db_path: Path):
        self.db_path = Path(db_path)
        self.db_path.parent.mkdir(parents=True, exist_ok=True)
        self._lock = threading.Lock()
        self._conn = sqlite3.connect(str(self.db_path), check_same_thread=False)
        with self._lock:
            self._conn.execute(
                """
                CREATE TABLE IF NOT EXISTS items (
                    media_id TEXT PRIMARY KEY,
                    creator TEXT,
                    file_path TEXT,
                    file_size INTEGER,
                    downloaded_at TEXT
                )
                """
            )
            self._conn.commit()

    def contains(self, media_id: str) -> bool:
        with self._lock:
            cur = self._conn.execute(
                "SELECT 1 FROM items WHERE media_id = ? LIMIT 1",
                (str(media_id),),
            )
            return cur.fetchone() is not None

    def record(self, media_id: str, creator: str, file_path: str, file_size: int) -> None:
        now_iso = datetime.now(timezone.utc).isoformat()
        with self._lock:
            self._conn.execute(
                """
                INSERT OR REPLACE INTO items (media_id, creator, file_path, file_size, downloaded_at)
                VALUES (?, ?, ?, ?, ?)
                """,
                (str(media_id), str(creator), str(file_path), int(file_size), now_iso),
            )
            self._conn.commit()

    def close(self) -> None:
        with self._lock:
            if self._conn is not None:
                try:
                    self._conn.close()
                except Exception:
                    pass
                self._conn = None


class LeakGalleryClient:
    def __init__(
        self,
        doh_url: Optional[str] = DEFAULT_DOH,
        proxy: Optional[str] = None,
        delay: float = 0.5,
        doh_fallback: bool = True,
    ):
        self.doh_url = doh_url
        self.proxy = proxy
        self.delay = max(0.0, float(delay))
        self.doh_fallback = doh_fallback
        self._local = threading.local()
        self._sessions: List[requests.Session] = []
        self._sessions_lock = threading.Lock()
        self._doh_lock = threading.Lock()
        self.rate_limited = False
        self.last_smart_skipped = 0
        self.circuit_breaker = CircuitBreaker()

        # Ordered DoH resolver candidates
        self._doh_candidates: List[str] = []
        if doh_url:
            self._doh_candidates.append(doh_url)
            if doh_fallback:
                for fb in FALLBACK_DOH_URLS:
                    if fb not in self._doh_candidates:
                        self._doh_candidates.append(fb)
        self._doh_index = 0

    @property
    def session(self) -> requests.Session:
        sess = getattr(self._local, "session", None)
        if sess is None:
            sess = requests.Session(impersonate="chrome124")
            self._local.session = sess
            with self._sessions_lock:
                self._sessions.append(sess)
        return sess

    def close(self) -> None:
        with self._sessions_lock:
            for sess in self._sessions:
                try:
                    sess.close()
                except Exception:
                    pass
            self._sessions.clear()
        if hasattr(self._local, "session"):
            try:
                delattr(self._local, "session")
            except Exception:
                pass

    def _active_doh_url(self) -> Optional[str]:
        with self._doh_lock:
            if not self._doh_candidates:
                return None
            return self._doh_candidates[self._doh_index]

    def _advance_doh_resolver(self) -> Optional[str]:
        with self._doh_lock:
            if not self.doh_fallback or len(self._doh_candidates) <= 1:
                return None
            if self._doh_index + 1 < len(self._doh_candidates):
                self._doh_index += 1
                self.doh_url = self._doh_candidates[self._doh_index]
                logger.warning(f"Switching DoH resolver to fallback: {self.doh_url}")
                return self.doh_url
            return None

    def _get_request_kwargs(
        self,
        referer: str = BASE_URL,
        stream: bool = False,
        params: Optional[Dict[str, str]] = None,
    ) -> Dict:
        kwargs: Dict = {
            "headers": get_default_headers(referer),
            "timeout": 25,
        }
        active_doh = self._active_doh_url()
        if active_doh:
            kwargs["doh_url"] = active_doh
        if self.proxy:
            kwargs["proxy"] = self.proxy
        if stream:
            kwargs["stream"] = True
        if params is not None:
            kwargs["params"] = params
        return kwargs

    def _request_with_retry(
        self,
        url: str,
        referer: str = BASE_URL,
        max_attempts: int = 3,
        stream: bool = False,
        params: Optional[Dict[str, str]] = None,
        extra_headers: Optional[Dict[str, str]] = None,
    ):
        """
        Centralized HTTP GET helper with:
          - Exponential backoff + jitter for transient statuses (429, 500, 502, 503, 504)
          - Retry-After header support (capped at 60s)
          - Fail-fast on permanent client errors (400, 403, 404, 410)
          - Automatic DoH fallback chain on transport errors
        """
        last_exc: Optional[Exception] = None
        last_resp = None

        if self.circuit_breaker.is_open():
            self.rate_limited = True
            return None

        for attempt in range(max_attempts):
            req_kwargs = self._get_request_kwargs(referer=referer, stream=stream, params=params)
            if extra_headers:
                req_kwargs["headers"] = {**req_kwargs["headers"], **extra_headers}
            try:
                resp = self.session.get(url, **req_kwargs)
                last_resp = resp
                status = getattr(resp, "status_code", 0)

                if status in PERMANENT_HTTP_STATUSES:
                    if status == 403:
                        self.rate_limited = True
                        self.circuit_breaker.record_failure(status)
                    return resp

                if status in TRANSIENT_HTTP_STATUSES:
                    self.circuit_breaker.record_failure(status)
                    if attempt < max_attempts - 1:
                        wait_s = 1.0 * (2 ** attempt) + random.uniform(0.0, 0.5)
                        if status == 429:
                            ra_raw = resp.headers.get("Retry-After") if hasattr(resp, "headers") else None
                            if ra_raw is not None:
                                try:
                                    wait_s = min(60.0, max(0.0, float(ra_raw)))
                                except ValueError:
                                    pass
                        try:
                            resp.close()
                        except Exception:
                            pass
                        time.sleep(wait_s)
                        continue
                    if status == 429:
                        self.rate_limited = True
                    return resp

                return resp

            except Exception as exc:
                last_exc = exc
                switched = self._advance_doh_resolver()
                if attempt < max_attempts - 1:
                    if not switched:
                        wait_s = 1.0 * (2 ** attempt) + random.uniform(0.0, 0.5)
                        time.sleep(wait_s)
                    continue

        if last_resp is not None:
            return last_resp
        if last_exc is not None:
            raise last_exc
        return None

    def _fetch_paginated_medias(
        self,
        url_builder: Callable[[int], str],
        max_pages: int = 5,
        params: Optional[Dict[str, str]] = None,
        default_creator: Optional[str] = None,
        archive_db: Optional[ArchiveDB] = None,
        smart_update: bool = False,
        abort_after: int = 5,
    ) -> Tuple[List[Dict], bool, Optional[str]]:
        """Unified pagination engine returning (items, truncated, last_error)."""
        items: List[Dict] = []
        seen_paths = set()
        truncated = False
        last_error: Optional[str] = None
        consecutive_archived = 0
        stop_smart = False
        self.last_smart_skipped = 0

        for page in range(1, max_pages + 1):
            if stop_smart:
                break
            if page > 1 and self.delay > 0:
                time.sleep(self.delay)

            url = url_builder(page)
            resp = None
            try:
                resp = self._request_with_retry(url, params=params)
                if resp is None:
                    truncated = True
                    last_error = f"Empty response on page {page}"
                    break

                if resp.status_code != 200:
                    if resp.status_code in (429, 403):
                        self.rate_limited = True
                    truncated = True
                    last_error = f"HTTP {resp.status_code} on page {page}"
                    break

                data = resp.json()
                if not data:
                    break

                medias = data.get("medias", []) if isinstance(data, dict) else data
                if not medias or not isinstance(medias, list):
                    break

                for m in medias:
                    fpath = m.get("file_path")
                    if not fpath or fpath in seen_paths:
                        continue
                    seen_paths.add(fpath)

                    item_id = str(m.get("id", ""))
                    if smart_update and archive_db is not None and item_id and archive_db.contains(item_id):
                        self.last_smart_skipped += 1
                        consecutive_archived += 1
                        if abort_after > 0 and consecutive_archived >= abort_after:
                            stop_smart = True
                            break
                        continue
                    consecutive_archived = 0

                    if default_creator is not None:
                        username = default_creator
                    elif isinstance(m.get("profile"), dict):
                        username = m["profile"].get("username", "unknown")
                    else:
                        username = "unknown"
                    m["creator"] = username
                    m["url"] = f"{CDN_BASE}/{fpath.lstrip('/')}"
                    items.append(m)

            except Exception as exc:
                logger.warning(f"Error fetching page {page} ({url}): {exc}")
                truncated = True
                last_error = str(exc)
                break
            finally:
                if resp is not None:
                    try:
                        resp.close()
                    except Exception:
                        pass

        return items, truncated, last_error

    def fetch_user_medias(
        self,
        creator: str,
        media_type: str = "All",
        sort: str = "MostRecent",
        max_pages: int = 10,
        archive_db: Optional[ArchiveDB] = None,
        smart_update: bool = False,
        abort_after: int = 5,
    ) -> Tuple[List[Dict], bool, Optional[str]]:
        q_creator = urllib.parse.quote(creator, safe="")
        return self._fetch_paginated_medias(
            url_builder=lambda page: f"{API_BASE}/profile/{q_creator}/{page}",
            max_pages=max_pages,
            params={"type": media_type, "sort": sort},
            default_creator=creator,
            archive_db=archive_db,
            smart_update=smart_update,
            abort_after=abort_after,
        )

    def search_creators(self, query: str, max_pages: int = 3) -> List[Dict]:
        """Search creators by querying trending feeds and aggregating creator stats."""
        needle = query.strip().lower()
        items, _, _ = self.fetch_trending_medias(period="Month", max_pages=max_pages)
        grouped: Dict[str, Dict] = {}
        for m in items:
            creator = str(m.get("creator") or "unknown")
            if needle and needle not in creator.lower():
                continue
            stat = grouped.setdefault(
                creator,
                {
                    "creator": creator,
                    "total_items": 0,
                    "photos": 0,
                    "videos": 0,
                    "top_likes": 0,
                    "top_views": 0,
                },
            )
            stat["total_items"] += 1
            if m.get("is_video"):
                stat["videos"] += 1
            else:
                stat["photos"] += 1
            stat["top_likes"] = max(stat["top_likes"], int(m.get("likes") or 0))
            stat["top_views"] = max(stat["top_views"], int(m.get("views") or 0))
        return sorted(grouped.values(), key=lambda x: (-x["top_likes"], -x["total_items"], x["creator"].lower()))

    def fetch_trending_medias(
        self,
        period: str = "Week",
        max_pages: int = 5,
    ) -> Tuple[List[Dict], bool, Optional[str]]:
        q_period = urllib.parse.quote(period, safe="")
        return self._fetch_paginated_medias(
            url_builder=lambda page: f"{API_BASE}/popular/media/{q_period}/{page}",
            max_pages=max_pages,
        )

    def fetch_most_liked_medias(
        self,
        max_pages: int = 5,
    ) -> Tuple[List[Dict], bool, Optional[str]]:
        return self._fetch_paginated_medias(
            url_builder=lambda page: f"{API_BASE}/most-liked/{page}",
            max_pages=max_pages,
        )

    def fetch_single_post(self, creator: str, post_id: str) -> List[Dict]:
        q_creator = urllib.parse.quote(creator, safe="")
        q_post_id = urllib.parse.quote(str(post_id), safe="")
        url = f"{BASE_URL}/{q_creator}/{q_post_id}"
        items: List[Dict] = []
        resp = None
        try:
            resp = self._request_with_retry(url, referer=BASE_URL)
            if resp is None or resp.status_code != 200:
                code = getattr(resp, "status_code", "N/A")
                logger.error(f"Failed to fetch post {creator}/{post_id}: HTTP {code}")
                return items

            raw_text = resp.text or ""
            discovered_urls: List[str] = []

            # 1. DOM extraction via BeautifulSoup
            soup = BeautifulSoup(raw_text, "html.parser")
            dom_candidates: List[str] = []
            for tag in soup.select("video source[src], video[src], img[src]"):
                src = tag.get("src")
                if src:
                    dom_candidates.append(html.unescape(src.strip()))
            for meta in soup.select('meta[property="og:video"], meta[property="og:image"]'):
                content = meta.get("content")
                if content:
                    dom_candidates.append(html.unescape(content.strip()))

            for cand in dom_candidates:
                if cand.lower().startswith(CDN_BASE.lower() + "/"):
                    discovered_urls.append(cand)

            # 2. Secondary regex fallback over HTML-unescaped & JSON-slash-unescaped text
            normalized_text = html.unescape(raw_text).replace("\\/", "/")
            cdn_pattern = (
                r"https://cdn\.leakgallery\.com/content[^/?#\"'\s<>]*/"
                r"[^?#\"'\s<>]+\.(?:mp4|mov|m4a|webm|jpe?g|png|webp)(?:\?[^\"'\s<>]*)?"
            )
            for match_url in re.findall(cdn_pattern, normalized_text, re.IGNORECASE):
                discovered_urls.append(match_url)

            seen = set()
            unique_urls: List[str] = []
            for media_url in discovered_urls:
                if media_url not in seen:
                    seen.add(media_url)
                    unique_urls.append(media_url)

            multi_media = len(unique_urls) > 1
            for media_url in unique_urls:
                url_path = urllib.parse.urlsplit(media_url).path
                filename = url_path.split("/")[-1]
                ext = filename.rsplit(".", 1)[-1].lower() if "." in filename else ""
                is_video = ext in {"mp4", "mov", "m4a", "webm"}
                entry: Dict = {
                    "id": str(post_id),
                    "creator": creator,
                    "url": media_url,
                    "file_path": url_path.lstrip("/"),
                    "is_video": is_video,
                    "caption_title": f"Post {post_id}",
                }
                if multi_media:
                    entry["archive_id"] = f"{post_id}:{filename}"
                items.append(entry)
        except Exception as exc:
            logger.error(f"Error scraping post {creator}/{post_id}: {exc}")
        finally:
            if resp is not None:
                try:
                    resp.close()
                except Exception:
                    pass

        return items


class _ItemOnlyColumn(ProgressColumn):
    """Render an inner column only for item-count tasks (not byte transfer tasks)."""

    def __init__(self, inner: ProgressColumn):
        super().__init__()
        self._inner = inner

    def render(self, task) -> Text:
        if task.fields.get("unit") == "bytes":
            return Text("")
        return self._inner.render(task)


class _BytesOnlyColumn(ProgressColumn):
    """Render an inner column only for byte-transfer tasks."""

    def __init__(self, inner: ProgressColumn):
        super().__init__()
        self._inner = inner

    def render(self, task) -> Text:
        if task.fields.get("unit") != "bytes":
            return Text("")
        return self._inner.render(task)


def render_header_card(target_desc: str, mode: str, count: int, output_dir: str, threads: int):
    table = Table.grid(padding=(0, 2))
    table.add_column(style="dim cyan", justify="right", width=14)
    table.add_column(style="white")

    table.add_row("Target", f"[bold bright_cyan]{target_desc}[/]")
    table.add_row("Mode", f"[bold magenta]{mode.upper()}[/]")
    table.add_row("Discovered", f"[bold green]{count} item(s)[/]")
    table.add_row("Output Dir", f"[dim]{output_dir}[/]")
    table.add_row(
        "Engine",
        f"[cyan]LeakGallery Specialist (Protocol 11)[/] • [dim]{threads} threads • DoH enabled[/]",
    )

    panel = Panel(
        table,
        title="[bold bright_cyan] EmptyX.Downloader :: LeakGallery Specialist Engine [/]",
        subtitle="[dim cyan]Cloudflare DoH + Chrome 124 TLS[/]",
        border_style="cyan",
        padding=(1, 2),
    )
    console.print(panel)


def render_completion_card(
    total_downloaded: int,
    total_skipped: int,
    total_failed: int,
    total_bytes: int,
    elapsed_s: float,
    failed_items: Optional[List[Dict]] = None,
):
    size_mb = total_bytes / (1024 * 1024)
    speed_mb_s = size_mb / elapsed_s if elapsed_s > 0 else 0.0

    if total_failed == 0:
        border_style = "green"
        title = "[bold green] Acquisition Successful [/]"
        status_text = "[bold green]✔ ACQUISITION COMPLETED[/]"
    elif total_downloaded > 0 or total_skipped > 0:
        border_style = "yellow"
        title = "[bold yellow] Acquisition Partially Completed [/]"
        status_text = "[bold yellow]⚠ COMPLETED WITH FAILURES[/]"
    else:
        border_style = "red"
        title = "[bold red] Acquisition Failed [/]"
        status_text = "[bold red]✖ ACQUISITION FAILED[/]"

    table = Table.grid(padding=(0, 2))
    table.add_column(style=f"dim {border_style}", justify="right", width=14)
    table.add_column(style="white")

    table.add_row("Status", status_text)
    table.add_row("Downloaded", f"[bold white]{total_downloaded}[/] items")
    if total_skipped > 0:
        table.add_row("Skipped", f"[dim]{total_skipped} existing/archived items[/]")
    if total_failed > 0:
        table.add_row("Failed", f"[bold red]{total_failed}[/] items")
    table.add_row(
        "Total Size",
        f"[bold cyan]{size_mb:,.2f} MB[/] (Avg Speed: [bold green]{speed_mb_s:,.2f} MB/s[/])",
    )
    table.add_row("Duration", f"[dim]{elapsed_s:.1f} seconds[/]")

    panel = Panel(
        table,
        title=title,
        border_style=border_style,
        padding=(1, 2),
    )
    console.print(panel)

    if failed_items:
        err_table = Table(
            title="Failed Media Items (up to 10)",
            show_header=True,
            header_style="bold red",
        )
        err_table.add_column("ID", style="bold cyan", width=12)
        err_table.add_column("URL", style="dim", overflow="fold")
        err_table.add_column("Reason", style="red")
        for fitem in failed_items[:10]:
            err_table.add_row(
                str(fitem.get("id", "")),
                str(fitem.get("url", ""))[:60],
                str(fitem.get("reason", "Unknown error")),
            )
        console.print(err_table)


def download_single_item(
    item: Dict,
    output_dir: Path,
    client: LeakGalleryClient,
    progress: Progress,
    task_id,
    save_meta: bool = False,
    force: bool = False,
    bytes_task_id=None,
    archive_db: Optional[ArchiveDB] = None,
    resume: bool = False,
    rate_limiter: Optional[RateLimiter] = None,
    split_by_type: bool = False,
    filename_template: Optional[str] = None,
    min_size_mb: float = 0.0,
    max_size_mb: float = 0.0,
) -> Tuple[bool, int, str, Optional[str]]:
    """
    Downloads a single media file with Content-Length verification, optional HTTP Range resume,
    bandwidth throttling, split-by-type, filename templates, atomic .part commit,
    output containment validation, and optional SQLite archive deduplication.
    Returns: (success: bool, downloaded_bytes: int, file_path_str: str, error_reason: Optional[str])
    """
    url = item.get("url")
    if not url:
        progress.update(task_id, advance=1)
        return False, 0, "", "Missing media URL"

    item_id = str(item.get("id", "0"))
    archive_key = str(item.get("archive_id") or item_id)
    creator = clean_filename(str(item.get("creator", "unknown")))
    is_video = bool(item.get("is_video"))

    # O(1) SQLite archive deduplication check
    if archive_db is not None and not force and archive_db.contains(archive_key):
        progress.update(task_id, advance=1, description=f"[dim]Skipped (archive): {item_id}[/]")
        return True, 0, "", None

    resolved_root = output_dir.resolve()
    if split_by_type:
        sub_dir = "Videos" if is_video else "Photos"
        creator_dir = output_dir / creator / sub_dir
    else:
        creator_dir = output_dir / creator

    url_path = urllib.parse.urlsplit(url).path
    url_filename = url_path.split("/")[-1] or "media"
    ext = url_filename.rsplit(".", 1)[-1] if "." in url_filename else ("mp4" if is_video else "jpg")
    dest_filename = render_filename_template(filename_template, item, url_filename, ext)

    dest_path = creator_dir / dest_filename
    if not dest_path.resolve().is_relative_to(resolved_root):
        progress.update(task_id, advance=1)
        return False, 0, "", "Path traversal blocked"

    creator_dir.mkdir(parents=True, exist_ok=True)

    # Fallback on-disk deduplication when archive is not used
    if dest_path.exists() and not force:
        existing_size = dest_path.stat().st_size
        if existing_size > 1024:
            if archive_db is not None:
                archive_db.record(archive_key, creator, str(dest_path), existing_size)
            if save_meta:
                meta_path = creator_dir / f"{dest_path.stem}.meta.json"
                if not meta_path.exists() and meta_path.resolve().is_relative_to(resolved_root):
                    try:
                        with open(meta_path, "w", encoding="utf-8") as mf:
                            json.dump(item, mf, indent=2, ensure_ascii=False)
                    except Exception:
                        pass
            progress.update(task_id, advance=1, description=f"[dim]Skipped (exists): {dest_filename[:30]}[/]")
            return True, 0, str(dest_path), None

    if resume:
        part_path = creator_dir / f".{dest_filename}.part"
    else:
        part_path = creator_dir / f".{dest_filename}.{os.getpid()}.{threading.get_ident()}.part"

    last_error: Optional[str] = None
    committed = False

    try:
        for attempt in range(3):
            resp = None
            allow_keep_part = resume
            try:
                existing_part_bytes = part_path.stat().st_size if (resume and part_path.exists()) else 0
                extra_headers = {"Range": f"bytes={existing_part_bytes}-"} if existing_part_bytes > 0 else None

                resp = client._request_with_retry(url, stream=True, extra_headers=extra_headers)
                if resp is None:
                    last_error = "No response"
                    time.sleep(1)
                    continue

                if resp.status_code == 416 and resume and part_path.exists():
                    part_path.unlink(missing_ok=True)
                    last_error = "HTTP 416"
                    continue

                if resp.status_code not in (200, 206):
                    last_error = f"HTTP {resp.status_code}"
                    if resp.status_code in PERMANENT_HTTP_STATUSES:
                        break
                    time.sleep(1)
                    continue

                headers = getattr(resp, "headers", {}) or {}
                accept_ranges = str(headers.get("Accept-Ranges", "")).strip().lower()
                if resume and resp.status_code == 200 and accept_ranges == "none":
                    allow_keep_part = False

                content_encoding = str(headers.get("Content-Encoding", "")).strip().lower()
                expected_len = 0
                if not content_encoding or content_encoding == "identity":
                    raw_cl = headers.get("Content-Length")
                    if raw_cl is not None:
                        try:
                            expected_len = int(raw_cl)
                        except ValueError:
                            expected_len = 0

                total_expected = expected_len
                if resp.status_code == 206 and headers.get("Content-Range"):
                    m_cr = re.search(r"/(\d+)$", str(headers.get("Content-Range")))
                    if m_cr:
                        total_expected = int(m_cr.group(1))

                if total_expected > 0:
                    size_mb = total_expected / (1024 * 1024)
                    if min_size_mb > 0 and size_mb < min_size_mb:
                        progress.update(task_id, advance=1, description=f"[dim]Skipped (<min-size): {dest_filename[:25]}[/]")
                        return True, 0, "", None
                    if max_size_mb > 0 and size_mb > max_size_mb:
                        progress.update(task_id, advance=1, description=f"[dim]Skipped (>max-size): {dest_filename[:25]}[/]")
                        return True, 0, "", None

                open_mode = "ab" if (resp.status_code == 206 and existing_part_bytes > 0) else "wb"
                bytes_written = 0
                with open(part_path, open_mode) as f:
                    for chunk in resp.iter_content(chunk_size=65536):
                        if chunk:
                            if rate_limiter is not None:
                                rate_limiter.consume(len(chunk))
                            f.write(chunk)
                            chunk_len = len(chunk)
                            bytes_written += chunk_len
                            if bytes_task_id is not None:
                                progress.update(bytes_task_id, advance=chunk_len)

                if expected_len > 0 and bytes_written != expected_len:
                    last_error = f"Truncated download ({bytes_written}/{expected_len} bytes)"
                    if not allow_keep_part:
                        part_path.unlink(missing_ok=True)
                    if attempt < 2:
                        time.sleep(1)
                    continue

                final_size = part_path.stat().st_size if part_path.exists() else 0
                if resp.status_code == 206 and total_expected > 0 and final_size != total_expected:
                    last_error = f"Incomplete resumed file ({final_size}/{total_expected} bytes)"
                    if attempt < 2:
                        time.sleep(1)
                    continue

                if final_size > 0 and part_path.exists():
                    part_path.replace(dest_path)
                    committed = True
                    if archive_db is not None:
                        archive_db.record(archive_key, creator, str(dest_path), final_size)
                    if save_meta:
                        meta_path = creator_dir / f"{dest_path.stem}.meta.json"
                        if meta_path.resolve().is_relative_to(resolved_root):
                            try:
                                with open(meta_path, "w", encoding="utf-8") as mf:
                                    json.dump(item, mf, indent=2, ensure_ascii=False)
                            except Exception:
                                pass
                    progress.update(task_id, advance=1, description=f"[green]Done: {dest_filename[:30]}[/]")
                    return True, bytes_written, str(dest_path), None

                last_error = "Empty response body"
                if not allow_keep_part:
                    part_path.unlink(missing_ok=True)
                if attempt < 2:
                    time.sleep(1)

            except Exception as exc:
                last_error = str(exc)
                if not allow_keep_part:
                    part_path.unlink(missing_ok=True)
                if attempt < 2:
                    time.sleep(1)
            finally:
                if resp is not None:
                    try:
                        resp.close()
                    except Exception:
                        pass
    finally:
        if not committed and not resume and part_path.exists():
            try:
                part_path.unlink()
            except Exception:
                pass

    progress.update(task_id, advance=1, description=f"[red]Failed: {dest_filename[:30]}[/]")
    return False, 0, "", last_error or "Download failed"


def main():
    parser = argparse.ArgumentParser(description="LeakGallery Specialist Media Acquisition Engine")
    parser.add_argument("target", nargs="?", default=None, help="Creator username or LeakGallery URL")
    parser.add_argument("--output-dir", default="E:/IDM/LG", help="Target download directory")
    parser.add_argument("--type", choices=["All", "Photos", "Videos"], default="All", help="Media filter type")
    parser.add_argument(
        "--sort",
        choices=["MostRecent", "MostViewed", "MostLiked"],
        default="MostRecent",
        help="Sort order",
    )
    parser.add_argument("--max-pages", type=int, default=5, help="Maximum API pages to retrieve")
    parser.add_argument("--threads", type=int, default=4, help="Concurrent download threads")
    parser.add_argument("--proxy", default=None, help="Proxy URL (HTTP or SOCKS5)")
    parser.add_argument("--doh-url", default=DEFAULT_DOH, help="DNS-over-HTTPS URL")
    parser.add_argument("--no-doh-fallback", action="store_true", help="Disable fallback DoH resolvers")
    parser.add_argument("--delay", type=float, default=0.5, help="Inter-page delay in seconds")
    parser.add_argument("--archive", default=None, help="Path to SQLite archive ledger")
    parser.add_argument("--smart-update", action="store_true", help="Stop pagination after N consecutive archived items")
    parser.add_argument("--abort-after", type=int, default=5, help="Consecutive archived items before SmartUpdate stops")
    parser.add_argument("--max-items", type=int, default=0, help="Hard cap on items downloaded after filtering")
    parser.add_argument("--resume", action="store_true", help="Enable HTTP Range resume")
    parser.add_argument("--rate-limit", default=None, help="Shared bandwidth cap (e.g. 5M, 500K)")
    parser.add_argument("--failed-out", default=None, help="Export failed items to .txt or .json retry file")
    parser.add_argument("--failed-append", action="store_true", help="Append to existing --failed-out file instead of overwriting")
    parser.add_argument("--min-likes", type=int, default=0, help="Minimum likes filter")
    parser.add_argument("--min-views", type=int, default=0, help="Minimum views filter")
    parser.add_argument("--since", default=None, help="Include items on or after YYYY-MM-DD")
    parser.add_argument("--until", default=None, help="Include items on or before YYYY-MM-DD")
    parser.add_argument("--min-size", type=float, default=0.0, help="Minimum file size in MB")
    parser.add_argument("--max-size", type=float, default=0.0, help="Maximum file size in MB")
    parser.add_argument("--split-by-type", action="store_true", help="Save into Photos/ and Videos/ subfolders")
    parser.add_argument("--filename-template", default=None, help="Filename template ({id},{creator},{date},{title},{filename},{ext})")
    parser.add_argument("--search", default=None, help="Search creators by keyword")
    parser.add_argument("--profile-stats", default=None, help="Inspect creator stats without downloading")
    parser.add_argument("--save-metadata", action="store_true", help="Save JSON metadata sidecar")
    parser.add_argument("--info", action="store_true", help="Preview items without downloading")
    parser.add_argument("--force", action="store_true", help="Force re-download of existing media")
    parser.add_argument("--json-file", default=None, help="Output JSON result for PowerShell bridge")

    args = parser.parse_args()

    # Blueprint 06 Phase 3: Strict startup input validation before network calls
    py_root = Path(__file__).resolve().parents[2] / "Resources" / "Python"
    if str(py_root) not in sys.path:
        sys.path.insert(0, str(py_root))
    from core.validation import (
        clamp_int,
        resolve_safe_path,
        validate_doh_url,
        validate_proxy_url,
        write_validation_error,
    )

    try:
        args.doh_url = validate_doh_url(args.doh_url)
        args.proxy = validate_proxy_url(args.proxy)
        args.threads = clamp_int(args.threads, 1, 32, "threads")
        args.max_pages = clamp_int(args.max_pages, 1, 100, "max_pages")
        if args.delay < 0 or args.delay > 60:
            raise ValueError(f"delay must be between 0 and 60 seconds (got {args.delay})")
        if args.abort_after < 0:
            raise ValueError("abort_after must be >= 0")
        if args.max_items < 0:
            raise ValueError("max_items must be >= 0")
        rate_limit_bps = parse_rate_limit(args.rate_limit)
        args.output_dir = str(resolve_safe_path(args.output_dir, must_exist=False))
        if args.json_file:
            args.json_file = str(resolve_safe_path(args.json_file, must_exist=False))
        if args.archive:
            args.archive = str(resolve_safe_path(args.archive, must_exist=False))
        if args.failed_out:
            args.failed_out = str(resolve_safe_path(args.failed_out, must_exist=False))
        for date_flag, date_val in (("--since", args.since), ("--until", args.until)):
            if date_val:
                if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", date_val):
                    raise ValueError(f"Invalid {date_flag} date '{date_val}': expected YYYY-MM-DD")
                try:
                    datetime.strptime(date_val, "%Y-%m-%d")
                except ValueError as exc:
                    raise ValueError(f"Invalid {date_flag} date '{date_val}': {exc}") from exc
        if args.since and args.until and args.since > args.until:
            raise ValueError(f"--since ({args.since}) cannot be later than --until ({args.until})")
        if not args.target and not args.search and not args.profile_stats:
            raise ValueError("A target, --search query, or --profile-stats creator is required")
        mode, params = parse_target(args.target) if args.target else ("search", {})
    except ValueError as exc:
        err_msg = str(exc)
        print(f"[LeakGallery] Input validation failed: {err_msg}", file=sys.stderr)
        write_validation_error(getattr(args, "json_file", None), err_msg, {"target": args.target})
        sys.exit(2)

    effective_type = args.type if args.type != "All" else params.get("type", "All")
    effective_sort = args.sort if args.sort != "MostRecent" else params.get("sort", "MostRecent")

    client = LeakGalleryClient(
        doh_url=args.doh_url,
        proxy=args.proxy,
        delay=args.delay,
        doh_fallback=not args.no_doh_fallback,
    )
    archive_db: Optional[ArchiveDB] = ArchiveDB(Path(args.archive)) if args.archive else None
    rate_limiter: Optional[RateLimiter] = RateLimiter(rate_limit_bps) if rate_limit_bps else None

    try:
        if args.search:
            results = client.search_creators(args.search, max_pages=args.max_pages)
            table = Table(title=f"LeakGallery Creator Search: '{args.search}'", header_style="bold cyan")
            table.add_column("Creator", style="bold white")
            table.add_column("Items", justify="right")
            table.add_column("Photos", justify="right")
            table.add_column("Videos", justify="right")
            table.add_column("Top Likes", justify="right")
            table.add_column("Top Views", justify="right")
            for r in results:
                table.add_row(
                    r["creator"], str(r["total_items"]), str(r["photos"]),
                    str(r["videos"]), str(r["top_likes"]), str(r["top_views"])
                )
            console.print(table)
            if args.json_file:
                with open(args.json_file, "w", encoding="utf-8") as f:
                    json.dump({"success": True, "search_only": True, "query": args.search, "results": results}, f)
            sys.exit(0)

        if args.profile_stats:
            p_items, p_trunc, p_err = client.fetch_user_medias(args.profile_stats, max_pages=args.max_pages)
            stats = {
                "creator": args.profile_stats,
                "total_items": len(p_items),
                "photos": sum(1 for i in p_items if not i.get("is_video")),
                "videos": sum(1 for i in p_items if i.get("is_video")),
                "top_likes": max((int(i.get("likes") or 0) for i in p_items), default=0),
                "top_views": max((int(i.get("views") or 0) for i in p_items), default=0),
                "truncated_pagination": p_trunc,
            }
            stats_table = Table(title=f"LeakGallery Profile Stats: {args.profile_stats}", header_style="bold cyan")
            stats_table.add_column("Metric", style="dim cyan")
            stats_table.add_column("Value", style="bold white")
            stats_table.add_row("Total Items", str(stats["total_items"]))
            stats_table.add_row("Photos", str(stats["photos"]))
            stats_table.add_row("Videos", str(stats["videos"]))
            stats_table.add_row("Top Likes", str(stats["top_likes"]))
            stats_table.add_row("Top Views", str(stats["top_views"]))
            stats_table.add_row("Truncated", str(stats["truncated_pagination"]))
            console.print(stats_table)
            if p_err:
                console.print(f"[bold red]Profile stats error: {p_err}[/]")
            if args.json_file:
                stats_payload: Dict = {"success": p_err is None, "profile_stats": stats}
                if p_err:
                    stats_payload["error"] = p_err
                if client.rate_limited:
                    stats_payload["error_category"] = "RATE_LIMITED"
                with open(args.json_file, "w", encoding="utf-8") as f:
                    json.dump(stats_payload, f)
            sys.exit(0 if p_err is None else 1)
        target_desc = args.target
        if mode == "user":
            target_desc = f"Creator: {params['creator']} ({effective_type}/{effective_sort})"
        elif mode == "trending":
            target_desc = f"Trending ({params.get('period', 'Week')})"
        elif mode == "most-liked":
            target_desc = "Most Liked Media"
        elif mode == "post":
            target_desc = f"Post: {params['creator']}/{params['post_id']}"
        elif mode == "direct":
            target_desc = "Direct CDN URL"

        console.print(f"\n[dim cyan]Searching media items for:[/] [bold white]{target_desc}[/]")

        items: List[Dict] = []
        truncated = False
        last_error: Optional[str] = None

        if mode == "user":
            items, truncated, last_error = client.fetch_user_medias(
                creator=params["creator"],
                media_type=effective_type,
                sort=effective_sort,
                max_pages=args.max_pages,
                archive_db=archive_db if args.smart_update else None,
                smart_update=args.smart_update,
                abort_after=args.abort_after,
            )
        elif mode == "trending":
            items, truncated, last_error = client.fetch_trending_medias(
                period=params.get("period", "Week"),
                max_pages=args.max_pages,
            )
        elif mode == "most-liked":
            items, truncated, last_error = client.fetch_most_liked_medias(
                max_pages=args.max_pages,
            )
        elif mode == "post":
            items = client.fetch_single_post(
                creator=params["creator"],
                post_id=params["post_id"],
            )
        elif mode == "direct":
            d_url = params["url"]
            u_path = urllib.parse.urlsplit(d_url).path
            u_name = u_path.split("/")[-1] or "media"
            u_stem = os.path.splitext(u_name)[0] or "0"
            u_ext = u_name.rsplit(".", 1)[-1].lower() if "." in u_name else ""
            items = [{
                "id": u_stem,
                "creator": "direct",
                "url": d_url,
                "file_path": u_path.lstrip("/"),
                "is_video": u_ext in {"mp4", "mov", "m4a", "webm"},
                "caption_title": u_name,
            }]

        if truncated:
            console.print(f"[bold yellow]Warning: Pagination stopped early ({last_error or 'network error'}).[/]")

        out_dir = Path(args.output_dir).resolve()
        effective_out_dir = out_dir
        if mode in ("user", "post") and params.get("creator"):
            cand = out_dir / clean_filename(params["creator"])
            if cand.exists() and cand.is_dir() and cand.resolve().is_relative_to(out_dir):
                effective_out_dir = cand

        if items:
            items = filter_items(
                items,
                min_likes=args.min_likes,
                min_views=args.min_views,
                since=args.since,
                until=args.until,
                max_items=args.max_items,
            )

        if not items:
            up_to_date = bool(
                args.smart_update
                and client.last_smart_skipped > 0
                and not last_error
                and not client.rate_limited
            )
            if up_to_date:
                console.print(f"[green]Already up to date for {target_desc} ({client.last_smart_skipped} archived item(s)).[/]")
                if args.json_file:
                    up_payload: Dict = {
                        "success": True,
                        "partial_success": False,
                        "up_to_date": True,
                        "target": args.target,
                        "mode": mode,
                        "output_dir": str(effective_out_dir),
                        "items_found": 0,
                        "total_downloaded": 0,
                        "total_skipped": client.last_smart_skipped,
                        "total_failed": 0,
                        "truncated_pagination": truncated,
                        "total_bytes": 0,
                        "elapsed_s": 0.0,
                        "files": [],
                        "failed_items": [],
                    }
                    with open(args.json_file, "w", encoding="utf-8") as f:
                        json.dump(up_payload, f)
                sys.exit(0)

            console.print(f"[bold yellow]No media items found for {target_desc}.[/]")
            if args.json_file:
                empty_payload: Dict = {
                    "success": False,
                    "partial_success": False,
                    "target": args.target,
                    "mode": mode,
                    "output_dir": str(effective_out_dir),
                    "items_found": 0,
                    "total_downloaded": 0,
                    "total_skipped": 0,
                    "total_failed": 0,
                    "truncated_pagination": truncated,
                    "total_bytes": 0,
                    "elapsed_s": 0.0,
                    "files": [],
                    "failed_items": [],
                    "error": last_error or "No media items discovered",
                }
                if client.rate_limited:
                    empty_payload["error_category"] = "RATE_LIMITED"
                with open(args.json_file, "w", encoding="utf-8") as f:
                    json.dump(empty_payload, f)
            sys.exit(1 if last_error or client.rate_limited else 0)

        render_header_card(target_desc, mode, len(items), str(out_dir), args.threads)

        if args.info:
            table = Table(title="Discovered Media Preview", show_header=True, header_style="bold cyan")
            table.add_column("#", style="dim", width=4)
            table.add_column("ID", style="bold cyan", width=10)
            table.add_column("Type", width=8)
            table.add_column("Caption / Title", style="white")
            table.add_column("CDN Path", style="dim", overflow="fold")

            for idx, item in enumerate(items[:25], 1):
                m_type = "[green]VIDEO[/]" if item.get("is_video") else "[blue]IMAGE[/]"
                title = item.get("caption_title") or "N/A"
                table.add_row(str(idx), str(item.get("id")), m_type, title[:40], item.get("file_path", "")[:45])

            console.print(table)
            if len(items) > 25:
                console.print(f"[dim]... and {len(items) - 25} more items.[/]")

            if args.json_file:
                with open(args.json_file, "w", encoding="utf-8") as f:
                    json.dump({
                        "success": True,
                        "info_only": True,
                        "target": args.target,
                        "mode": mode,
                        "items_found": len(items),
                        "truncated_pagination": truncated,
                        "items": items,
                    }, f)
            sys.exit(0)

        # Perform downloads
        out_dir.mkdir(parents=True, exist_ok=True)

        start_time = time.time()
        total_bytes = 0
        total_downloaded = 0
        total_skipped = 0
        total_failed = 0
        downloaded_files: List[str] = []
        failed_items: List[Dict] = []

        progress = Progress(
            SpinnerColumn(),
            TextColumn("[bold bright_cyan]{task.description}"),
            BarColumn(bar_width=36),
            _ItemOnlyColumn(MofNCompleteColumn()),
            _BytesOnlyColumn(DownloadColumn()),
            _BytesOnlyColumn(TransferSpeedColumn()),
            TimeElapsedColumn(),
            TimeRemainingColumn(),
            console=console,
        )

        with progress:
            items_task_id = progress.add_task("Acquiring media...", total=len(items), unit="items")
            bytes_task_id = progress.add_task("Transfer", total=None, unit="bytes")

            with concurrent.futures.ThreadPoolExecutor(max_workers=args.threads) as executor:
                future_map = {
                    executor.submit(
                        download_single_item,
                        item,
                        out_dir,
                        client,
                        progress,
                        items_task_id,
                        save_meta=args.save_metadata,
                        force=args.force,
                        bytes_task_id=bytes_task_id,
                        archive_db=archive_db,
                        resume=args.resume,
                        rate_limiter=rate_limiter,
                        split_by_type=args.split_by_type,
                        filename_template=args.filename_template,
                        min_size_mb=args.min_size,
                        max_size_mb=args.max_size,
                    ): item
                    for item in items
                }

                for future in concurrent.futures.as_completed(future_map):
                    item = future_map[future]
                    try:
                        success, b_count, path_str, err_reason = future.result()
                        if success:
                            if b_count > 0:
                                total_downloaded += 1
                                total_bytes += b_count
                                downloaded_files.append(path_str)
                            else:
                                total_skipped += 1
                        else:
                            total_failed += 1
                            item_creator = str(item.get("creator") or "")
                            item_id_str = str(item.get("id", ""))
                            retry_target = (
                                f"{BASE_URL}/{item_creator}/{item_id_str}"
                                if item_creator and item_creator != "direct" and item_id_str.isdigit()
                                else item.get("url", "")
                            )
                            failed_items.append({
                                "id": item_id_str,
                                "creator": item_creator,
                                "url": item.get("url", ""),
                                "retry_target": retry_target,
                                "reason": err_reason or "Download failed",
                            })
                    except Exception as exc:
                        logger.warning(f"Download thread error: {exc}")
                        total_failed += 1
                        item_creator = str(item.get("creator") or "")
                        item_id_str = str(item.get("id", ""))
                        retry_target = (
                            f"{BASE_URL}/{item_creator}/{item_id_str}"
                            if item_creator and item_creator != "direct" and item_id_str.isdigit()
                            else item.get("url", "")
                        )
                        failed_items.append({
                            "id": item_id_str,
                            "creator": item_creator,
                            "url": item.get("url", ""),
                            "retry_target": retry_target,
                            "reason": str(exc),
                        })

        elapsed = time.time() - start_time
        partial_success = (total_failed > 0) and (total_downloaded > 0 or total_skipped > 0)
        overall_success = (total_failed == 0) and (len(items) > 0)

        if args.failed_out and failed_items:
            export_failed_items(failed_items, Path(args.failed_out), append=args.failed_append)

        render_completion_card(
            total_downloaded=total_downloaded,
            total_skipped=total_skipped,
            total_failed=total_failed,
            total_bytes=total_bytes,
            elapsed_s=elapsed,
            failed_items=failed_items,
        )

        if mode in ("user", "post") and params.get("creator"):
            cand = out_dir / clean_filename(params["creator"])
            if cand.exists() and cand.is_dir() and cand.resolve().is_relative_to(out_dir):
                effective_out_dir = cand

        if args.json_file:
            payload: Dict = {
                "success": overall_success,
                "partial_success": partial_success,
                "target": args.target,
                "mode": mode,
                "output_dir": str(effective_out_dir),
                "items_found": len(items),
                "total_downloaded": total_downloaded,
                "total_skipped": total_skipped,
                "total_failed": total_failed,
                "truncated_pagination": truncated,
                "total_bytes": total_bytes,
                "elapsed_s": elapsed,
                "files": downloaded_files,
                "failed_items": failed_items,
            }
            if client.rate_limited:
                payload["error_category"] = "RATE_LIMITED"
            if last_error:
                payload["error"] = last_error
            with open(args.json_file, "w", encoding="utf-8") as f:
                json.dump(payload, f)

        sys.exit(0 if overall_success else 1)

    finally:
        client.close()
        if archive_db is not None:
            archive_db.close()


if __name__ == "__main__":
    main()
