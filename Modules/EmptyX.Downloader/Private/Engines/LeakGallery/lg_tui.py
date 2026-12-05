#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
lg_tui.py :: Interactive 3-Pane Rich TUI Dashboard for LeakGallery (Quiet Precision)
Author: EmptyX Ecosystem
"""

import argparse
import io
import shutil
import sqlite3
import sys
import tempfile
import threading
import time
from pathlib import Path
from typing import Dict, List, Optional, Set, Tuple

if sys.platform == "win32":
    import msvcrt
else:
    msvcrt = None

if hasattr(sys.stdout, "reconfigure"):
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

# Make shared exvs_tui toolkit importable
_EXVS_PRIVATE = SCRIPT_DIR.parents[3] / "EmptyX.Theme" / "Private"
if _EXVS_PRIVATE.is_dir() and str(_EXVS_PRIVATE) not in sys.path:
    sys.path.insert(0, str(_EXVS_PRIVATE))

from rich.console import Console
from rich.layout import Layout
from rich.live import Live
from rich.markup import escape as rich_escape
from rich.panel import Panel
from rich.table import Table
from rich.text import Text

try:
    from exvs_tui import (
        DirtyRenderer,
        compute_viewport_rows,
        load_tui_theme,
        read_key_nonblocking,
        render_keycap_footer,
        render_telemetry_header,
        slice_window,
    )
except Exception:
    load_tui_theme = None
    render_telemetry_header = None
    render_keycap_footer = None

    def compute_viewport_rows(reserved_lines: int = 16, min_rows: int = 4, terminal_height: Optional[int] = None) -> int:
        height = terminal_height if terminal_height is not None else shutil.get_terminal_size((100, 30)).lines
        return max(min_rows, height - reserved_lines)

    def slice_window(items, cursor: int, viewport_rows: int):
        total = len(items)
        if total == 0:
            return items[0:0], 0, 0
        rows = max(1, viewport_rows)
        clamped = min(max(cursor, 0), total - 1)
        if total <= rows:
            return items, 0, clamped
        start = max(0, min(clamped - rows // 2, total - rows))
        return items[start : start + rows], start, clamped - start

    def read_key_nonblocking() -> Optional[str]:
        if sys.platform != "win32" or msvcrt is None or not msvcrt.kbhit():
            return None
        ch = msvcrt.getwch()
        if ch in ("\x00", "\xe0"):
            ext = msvcrt.getwch()
            return {"H": "UP", "P": "DOWN", "K": "LEFT", "M": "RIGHT", "S": "DELETE"}.get(ext)
        if ch == "\r":
            return "ENTER"
        if ch == "\x1b":
            return "ESC"
        if ch == "\x08":
            return "BACKSPACE"
        if ch == " ":
            return "SPACE"
        return ch

    class DirtyRenderer:  # type: ignore[no-redef]
        def __init__(self, size_provider=None) -> None:
            self._size_provider = size_provider or (lambda: (100, 30))
            self._last_key = None
            self.render_count = 0

        def should_render(self, version) -> bool:
            cols, rows = self._size_provider()
            key = (version, cols, rows)
            if key == self._last_key:
                return False
            self._last_key = key
            return True

        def render_if_dirty(self, version, build_fn, update_fn) -> bool:
            if not self.should_render(version):
                return False
            update_fn(build_fn())
            self.render_count += 1
            return True

import leakgallery_engine as lg
import lg_watchlist as wl

TABS = [
    ("1", "watchlist", "Watchlist"),
    ("2", "trending", "Trending"),
    ("3", "most-liked", "Most Liked"),
    ("4", "search", "Search"),
]
MEDIA_TYPES = ["All", "Photos", "Videos"]
SORT_MODES = ["MostRecent", "MostLiked", "MostViewed"]
TRENDING_PERIODS = ["Day", "Week", "Month"]

_DEFAULT_THEME: Dict[str, str] = {
    "base": "#1e1e2e",
    "surface0": "#313244",
    "overlay0": "#6c7086",
    "text": "#cdd6f4",
    "subtext0": "#a6adc8",
    "subtext1": "#bac2de",
    "primary": "#89b4fa",
    "accent": "#94e2d5",
    "success": "#a6e3a1",
    "warning": "#f9e2af",
    "error": "#f38ba8",
    "keycap": "#89b4fa",
}


def _load_theme() -> Dict[str, str]:
    merged = dict(_DEFAULT_THEME)
    try:
        if load_tui_theme is not None:
            merged.update(load_tui_theme())
    except Exception:
        pass
    return merged


def _load_presets_catalog() -> Dict[str, Dict]:
    import json
    import os

    catalog: Dict[str, Dict] = {}
    built_in = SCRIPT_DIR.parents[2] / "Data" / "presets.json"
    candidates = [built_in]
    appdata = os.environ.get("APPDATA")
    if appdata:
        candidates.append(Path(appdata) / "EmptyX" / "Downloader" / "presets.json")
    for path in candidates:
        if not path.is_file():
            continue
        try:
            raw = json.loads(path.read_text(encoding="utf-8"))
            presets_node = raw.get("presets") if isinstance(raw, dict) and isinstance(raw.get("presets"), dict) else (
                raw.get("Presets") if isinstance(raw, dict) and isinstance(raw.get("Presets"), dict) else raw
            )
            if isinstance(presets_node, dict):
                for name, body in presets_node.items():
                    if isinstance(body, dict):
                        catalog[str(name)] = body
        except Exception:
            pass
    return catalog


class LeakGalleryTUIApp:
    def __init__(
        self,
        output_dir: Path,
        watchlist_path: Optional[Path] = None,
        archive_path: Optional[Path] = None,
        initial_target: Optional[str] = None,
        doh_url: Optional[str] = lg.DEFAULT_DOH,
        proxy: Optional[str] = None,
        delay: float = 0.5,
    ):
        self.output_dir = Path(output_dir)
        self.watchlist_path = Path(watchlist_path) if watchlist_path else wl.default_watchlist_path()
        self.archive_path = Path(archive_path) if archive_path else (self.output_dir / ".archive" / "lg_archive.sqlite")
        self.doh_url = doh_url
        self.proxy = proxy
        self.delay = delay
        self.theme = _load_theme()

        self.active_tab = "watchlist"
        self.cursor = 0
        self.scroll_offset = 0
        self.filter_text = ""
        self.filter_mode = False
        self.add_mode = False
        self.add_text = ""
        self.selected_creators: Set[str] = set()

        # Live [4] Search tab state
        self.search_query: str = ""
        self.search_input_mode: bool = False
        self.search_loading: bool = False
        self.search_error: str = ""
        self.search_cursor: int = 0
        self.search_results: List[Dict] = []
        self.search_seq: int = 0

        # Inspector / Filter toggles
        self.media_type_idx = 0
        self.sort_idx = 0
        self.max_pages = 5
        self.smart_update = True
        self.split_by_type = False
        self.trending_period_idx = 1
        self.trending_period = TRENDING_PERIODS[self.trending_period_idx]
        self.show_help = False
        self._presets_catalog = _load_presets_catalog()
        self.available_presets: List[str] = list(self._presets_catalog.keys())
        self.active_preset: Optional[str] = None

        # Runtime state
        self._lock = threading.Lock()
        self.dirty = True
        self.version = 0
        self.should_quit = False
        self.is_running = False
        self.cancel_event = threading.Event()
        self.logs: List[str] = []
        self.progress_done = 0
        self.progress_total = 0
        self.transfer_bytes = 0
        self.run_started_at = 0.0
        self.renderer = DirtyRenderer()

        self.entries: List[Dict] = []
        self.reload_watchlist()

        if initial_target:
            mode, params = lg.parse_target(initial_target)
            if mode == "user":
                self.add_creator_entry(params["creator"])
                self.selected_creators.add(params["creator"])
            elif mode == "trending":
                self.active_tab = "trending"
                period = params.get("period", "Week")
                if period in TRENDING_PERIODS:
                    self.trending_period_idx = TRENDING_PERIODS.index(period)
                    self.trending_period = period
            elif mode == "most-liked":
                self.active_tab = "most-liked"

    def _bump_version(self) -> None:
        self.version += 1
        self.dirty = True

    def cycle_preset(self) -> None:
        if not self.available_presets:
            self.log("No presets found in Data/presets.json")
            return
        if self.active_preset in self.available_presets:
            idx = (self.available_presets.index(self.active_preset) + 1) % len(self.available_presets)
        else:
            idx = 0
        chosen = self.available_presets[idx]
        self.active_preset = chosen
        body = self._presets_catalog.get(chosen, {})
        engines = body.get("engines") if isinstance(body.get("engines"), dict) else (
            body.get("Engines") if isinstance(body.get("Engines"), dict) else {}
        )
        lg_cfg = engines.get("LeakGallery") if isinstance(engines.get("LeakGallery"), dict) else {}
        if "SmartUpdate" in lg_cfg:
            self.smart_update = bool(lg_cfg["SmartUpdate"])
        if "SplitByType" in lg_cfg:
            self.split_by_type = bool(lg_cfg["SplitByType"])
        if "MaxPages" in lg_cfg:
            try:
                self.max_pages = max(1, min(100, int(lg_cfg["MaxPages"])))
            except Exception:
                pass
        if "Type" in lg_cfg and str(lg_cfg["Type"]) in MEDIA_TYPES:
            self.media_type_idx = MEDIA_TYPES.index(str(lg_cfg["Type"]))
        self.log(f"Applied preset '{chosen}'")

    def log(self, message: str) -> None:
        ts = time.strftime("%H:%M:%S")
        with self._lock:
            self.logs.append(f"[{ts}] {message}")
            if len(self.logs) > 200:
                self.logs = self.logs[-200:]
            self._bump_version()

    def reload_watchlist(self) -> None:
        store = wl.load_watchlist(self.watchlist_path)
        self.entries = list(store.get("entries", []))
        if self.cursor >= len(self.entries):
            self.cursor = max(0, len(self.entries) - 1)
        self._bump_version()

    def add_creator_entry(self, creator: str) -> None:
        cleaned = creator.strip().lstrip("@")
        if not cleaned:
            return
        wl.add_creator(self.watchlist_path, cleaned)
        self.reload_watchlist()
        self.log(f"Added creator '{cleaned}' to watchlist")

    def filtered_entries(self) -> List[Dict]:
        if not self.filter_text:
            return self.entries
        needle = self.filter_text.lower()
        return [
            e for e in self.entries
            if needle in e.get("creator", "").lower()
            or any(needle in t.lower() for t in e.get("tags", []))
        ]

    def current_entry(self) -> Optional[Dict]:
        items = self.filtered_entries()
        if not items:
            return None
        idx = min(max(0, self.cursor), len(items) - 1)
        return items[idx]

    def get_archive_count(self, creator: str) -> int:
        if not self.archive_path.exists():
            return 0
        try:
            conn = sqlite3.connect(str(self.archive_path))
            row = conn.execute(
                "SELECT COUNT(*) FROM items WHERE LOWER(creator) = LOWER(?)",
                (creator,),
            ).fetchone()
            conn.close()
            return int(row[0]) if row else 0
        except Exception:
            return 0

    def start_search_worker(self, query: str) -> None:
        cleaned = query.strip()
        if not cleaned:
            return

        with self._lock:
            self.search_seq += 1
            seq = self.search_seq
            self.search_query = cleaned
            self.search_loading = True
            self.search_error = ""
            self._bump_version()

        self.log(f"Searching creators for '{cleaned}'...")

        def _worker() -> None:
            client = lg.LeakGalleryClient(
                doh_url=self.doh_url,
                proxy=self.proxy,
                delay=self.delay,
            )
            try:
                results = client.search_creators(cleaned, max_pages=min(3, self.max_pages))
                with self._lock:
                    if seq != self.search_seq:
                        return
                    self.search_results = results
                    self.search_cursor = 0
                    self.search_loading = False
                    self.search_error = ""
                    self._bump_version()
                self.log(f"Search '{cleaned}' returned {len(results)} creator(s)")
            except Exception as exc:
                with self._lock:
                    if seq != self.search_seq:
                        return
                    self.search_loading = False
                    self.search_error = str(exc)
                    self._bump_version()
                self.log(f"Search error: {exc}")
            finally:
                client.close()

        threading.Thread(target=_worker, daemon=True).start()

    def handle_key(self, key: str) -> None:
        if not key:
            return

        # Normalize SPACE token from exvs_tui.read_key_nonblocking
        if key == "SPACE":
            key = " "

        # Live [4] Search query input mode
        if self.search_input_mode:
            if key in ("ENTER", "\r", "\n"):
                self.search_input_mode = False
                if self.search_query.strip():
                    self.start_search_worker(self.search_query)
            elif key in ("ESC", "\x1b"):
                self.search_input_mode = False
            elif key in ("BACKSPACE", "\x08"):
                self.search_query = self.search_query[:-1]
            elif len(key) == 1 and key.isprintable():
                self.search_query += key
            with self._lock:
                self._bump_version()
            return

        if self.filter_mode:
            if key in ("ENTER", "\r", "\n", "ESC", "\x1b"):
                self.filter_mode = False
            elif key in ("BACKSPACE", "\x08"):
                self.filter_text = self.filter_text[:-1]
            elif len(key) == 1 and key.isprintable():
                self.filter_text += key
            self.cursor = 0
            with self._lock:
                self._bump_version()
            return

        if self.add_mode:
            if key in ("ENTER", "\r", "\n"):
                if self.add_text.strip():
                    self.add_creator_entry(self.add_text)
                self.add_mode = False
                self.add_text = ""
            elif key in ("ESC", "\x1b"):
                self.add_mode = False
                self.add_text = ""
            elif key in ("BACKSPACE", "\x08"):
                self.add_text = self.add_text[:-1]
            elif len(key) == 1 and key.isprintable():
                self.add_text += key
            with self._lock:
                self._bump_version()
            return

        if key in ("q", "Q"):
            self.cancel_event.set()
            self.should_quit = True
        elif key == "1":
            self.active_tab = "watchlist"
        elif key == "2":
            self.active_tab = "trending"
        elif key == "3":
            self.active_tab = "most-liked"
        elif key == "4":
            self.active_tab = "search"
        elif key == "/":
            if self.active_tab == "search":
                self.search_input_mode = True
            else:
                self.filter_mode = True
        elif key in ("a", "A"):
            if self.active_tab == "search" and self.search_results:
                idx = min(max(0, self.search_cursor), len(self.search_results) - 1)
                creator = str(self.search_results[idx].get("creator") or "").strip()
                if creator:
                    self.add_creator_entry(creator)
            else:
                self.add_mode = True
                self.add_text = ""
        elif key in ("d", "D"):
            self.trending_period_idx = (self.trending_period_idx + 1) % len(TRENDING_PERIODS)
            self.trending_period = TRENDING_PERIODS[self.trending_period_idx]
        elif key in ("j", "DOWN"):
            if self.active_tab == "search":
                if self.search_results:
                    self.search_cursor = (self.search_cursor + 1) % len(self.search_results)
            else:
                items = self.filtered_entries()
                if items:
                    self.cursor = (self.cursor + 1) % len(items)
        elif key in ("k", "UP"):
            if self.active_tab == "search":
                if self.search_results:
                    self.search_cursor = (self.search_cursor - 1) % len(self.search_results)
            else:
                items = self.filtered_entries()
                if items:
                    self.cursor = (self.cursor - 1) % len(items)
        elif key == " ":
            entry = self.current_entry()
            if entry:
                c = entry["creator"]
                if c in self.selected_creators:
                    self.selected_creators.remove(c)
                else:
                    self.selected_creators.add(c)
        elif key in ("e", "E"):
            entry = self.current_entry()
            if entry:
                new_state = not entry.get("enabled", True)
                wl.set_enabled(self.watchlist_path, entry["creator"], new_state)
                self.reload_watchlist()
                self.log(f"{'Enabled' if new_state else 'Disabled'} '{entry['creator']}'")
        elif key in ("t", "T"):
            self.media_type_idx = (self.media_type_idx + 1) % len(MEDIA_TYPES)
        elif key in ("o", "O"):
            self.sort_idx = (self.sort_idx + 1) % len(SORT_MODES)
        elif key in ("s", "S"):
            if self.active_tab == "search":
                self.search_input_mode = True
            else:
                self.smart_update = not self.smart_update
        elif key == "?":
            self.show_help = not self.show_help
        elif key == "ESC" and self.show_help:
            self.show_help = False
        elif key == "p":
            self.split_by_type = not self.split_by_type
        elif key == "P":
            self.cycle_preset()
        elif key == "+":
            self.max_pages = min(100, self.max_pages + 1)
        elif key == "-":
            self.max_pages = max(1, self.max_pages - 1)
        elif key in ("x", "X"):
            if self.is_running:
                self.cancel_event.set()
                self.log("Cancellation requested for active download worker")
        elif key in ("r", "R", "ENTER", "\r", "\n"):
            if not self.is_running:
                self.start_download_worker()

        with self._lock:
            self._bump_version()

    def start_download_worker(self) -> None:
        targets: List[str] = []
        if self.active_tab == "watchlist":
            if self.selected_creators:
                targets = sorted(self.selected_creators)
            else:
                cur = self.current_entry()
                if cur:
                    targets = [cur["creator"]]
        elif self.active_tab == "trending":
            targets = [f"trending/{self.trending_period}"]
        elif self.active_tab == "most-liked":
            targets = ["most-liked"]
        elif self.active_tab == "search":
            if self.search_results:
                idx = min(max(0, self.search_cursor), len(self.search_results) - 1)
                creator = str(self.search_results[idx].get("creator") or "").strip()
                if creator:
                    targets = [creator]
            elif self.search_query.strip():
                targets = [self.search_query.strip()]
            elif self.filter_text.strip():
                targets = [self.filter_text.strip()]

        if not targets:
            self.log("No target selected to acquire")
            return

        with self._lock:
            if self.is_running:
                return
            self.is_running = True
            self.cancel_event.clear()
            self.progress_done = 0
            self.progress_total = 0
            self.transfer_bytes = 0
            self.run_started_at = time.time()
            self._bump_version()
        self.log(f"Starting acquisition for {len(targets)} target(s)...")

        def _worker():
            client = lg.LeakGalleryClient(
                doh_url=self.doh_url,
                proxy=self.proxy,
                delay=self.delay,
            )
            archive_db = lg.ArchiveDB(self.archive_path)
            try:
                m_type = MEDIA_TYPES[self.media_type_idx]
                m_sort = SORT_MODES[self.sort_idx]
                for target in targets:
                    if self.cancel_event.is_set():
                        self.log("Worker stopped cleanly by user")
                        break
                    mode, params = lg.parse_target(target)
                    self.log(f"Fetching {target} ({mode}, {m_type}/{m_sort})...")
                    if mode == "user":
                        items, _, err = client.fetch_user_medias(
                            creator=params["creator"],
                            media_type=m_type,
                            sort=m_sort,
                            max_pages=self.max_pages,
                            archive_db=archive_db if self.smart_update else None,
                            smart_update=self.smart_update,
                        )
                    elif mode == "trending":
                        items, _, err = client.fetch_trending_medias(
                            period=params.get("period", "Week"),
                            max_pages=self.max_pages,
                        )
                    elif mode == "post":
                        items = client.fetch_single_post(
                            creator=params["creator"],
                            post_id=params["post_id"],
                        )
                        err = None
                    else:
                        items, _, err = client.fetch_most_liked_medias(max_pages=self.max_pages)

                    if err:
                        self.log(f"Warning ({target}): {err}")
                    with self._lock:
                        self.progress_total += len(items)
                        self._bump_version()
                    dummy_progress = lg.Progress(disable=True)
                    dummy_task = dummy_progress.add_task("tui", total=len(items))
                    downloaded = 0
                    for item in items:
                        if self.cancel_event.is_set():
                            break
                        ok, nbytes, _, d_err = lg.download_single_item(
                            item,
                            self.output_dir,
                            client,
                            dummy_progress,
                            dummy_task,
                            archive_db=archive_db,
                            split_by_type=self.split_by_type,
                        )
                        with self._lock:
                            self.progress_done += 1
                            if ok and nbytes > 0:
                                downloaded += 1
                                self.transfer_bytes += nbytes
                            self._bump_version()
                        if not ok and d_err:
                            self.log(f"Failed item {item.get('id')}: {d_err}")
                    if mode == "user":
                        wl.mark_synced(self.watchlist_path, params["creator"], item_count=downloaded)
                        self.reload_watchlist()
                    self.log(f"Finished {target}: {downloaded} new item(s)")
            except Exception as exc:
                self.log(f"Worker error: {exc}")
            finally:
                client.close()
                archive_db.close()
                with self._lock:
                    self.is_running = False
                    self._bump_version()

        threading.Thread(target=_worker, daemon=True).start()

    def build_layout(self, terminal_height: Optional[int] = None) -> Layout:
        layout = Layout()
        layout.split_column(
            Layout(name="header", size=3),
            Layout(name="body", ratio=1),
            Layout(name="monitor", size=8),
            Layout(name="footer", size=1),
        )
        layout["body"].split_row(
            Layout(name="left", ratio=3),
            Layout(name="right", ratio=2),
        )

        # Header (exvs_tui telemetry header when available, with active tabs & escaped inputs)
        tab_badges: List[Tuple[str, str]] = [
            (f"[{k}] {label}", "accent" if tid == self.active_tab else "overlay0")
            for k, tid, label in TABS
        ]
        if self.filter_text or self.filter_mode:
            tab_badges.append((f"Filter: {self.filter_text}", "warning"))
        if self.add_mode:
            tab_badges.append((f"Add: {self.add_text}_", "success"))

        if render_telemetry_header is not None:
            layout["header"].update(
                render_telemetry_header(
                    title="EmptyX.Downloader :: LeakGallery TUI",
                    subtitle=f"{len(self.entries)} watchlist · {len(self.selected_creators)} sel",
                    badges=tab_badges,
                    theme=self.theme,
                )
            )
        else:
            tab_bar = "  ".join(
                f"[bold bright_cyan][{k}] {label}[/]" if tid == self.active_tab else f"[dim][{k}] {label}[/]"
                for k, tid, label in TABS
            )
            filter_str = (
                f"  |  Filter: [bold yellow]{rich_escape(self.filter_text)}[/]"
                if (self.filter_text or self.filter_mode)
                else ""
            )
            add_str = f"  |  Add Creator: [bold green]{rich_escape(self.add_text)}_[/]" if self.add_mode else ""
            layout["header"].update(
                Panel(
                    f"{tab_bar}{filter_str}{add_str}",
                    title="[bold cyan]EmptyX.Downloader :: LeakGallery TUI[/]",
                    border_style="bright_black",
                )
            )

        # Left Pane: Dynamic Viewport Windowing via exvs_tui
        viewport_rows = compute_viewport_rows(reserved_lines=16, min_rows=4, terminal_height=terminal_height)

        if self.active_tab == "watchlist":
            left_table = Table(expand=True, box=None, show_header=True, header_style="bold dim cyan")
            left_table.add_column("Sel", width=4)
            left_table.add_column("Creator", ratio=2)
            left_table.add_column("Status", width=8)
            left_table.add_column("Last Sync", style="dim")

            entries = self.filtered_entries()
            visible_entries, start_idx, _ = slice_window(entries, self.cursor, viewport_rows)
            self.scroll_offset = start_idx

            for offset, entry in enumerate(visible_entries):
                idx = start_idx + offset
                creator = str(entry.get("creator") or "")
                mark = "[x]" if creator in self.selected_creators else "[ ]"
                status = "[green]ON[/]" if entry.get("enabled", True) else "[dim]OFF[/]"
                pointer = ">" if idx == self.cursor else " "
                style = "reverse" if idx == self.cursor else ""
                left_table.add_row(
                    rich_escape(f"{pointer}{mark}"),
                    rich_escape(creator),
                    status,
                    rich_escape(str(entry.get("last_synced_at") or "never")),
                    style=style,
                )

            if not entries:
                left_table.add_row("", "[dim]No watchlist entries (press 'a' or use lg-watch -Add)[/]", "", "")

            title_suffix = ""
            if entries:
                end_idx = start_idx + len(visible_entries)
                title_suffix = f" ({start_idx + 1}-{end_idx} of {len(entries)})"
            layout["left"].update(
                Panel(left_table, title=f"Sources & Watchlist{title_suffix}", border_style="bright_black")
            )
        elif self.active_tab == "trending":
            feed_tbl = Table.grid(padding=(0, 2))
            feed_tbl.add_column(style="dim cyan", justify="right", width=14)
            feed_tbl.add_column(style="white")
            feed_tbl.add_row("Feed", "[bold magenta]Trending Medias[/]")
            feed_tbl.add_row("Period [d]", f"[bold cyan]{rich_escape(self.trending_period)}[/] (Day / Week / Month)")
            feed_tbl.add_row("Pages", str(self.max_pages))
            feed_tbl.add_row("Action", "Press [bold green][r][/] to acquire trending media")
            layout["left"].update(Panel(feed_tbl, title="Trending Feed", border_style="bright_black"))
        elif self.active_tab == "most-liked":
            feed_tbl = Table.grid(padding=(0, 2))
            feed_tbl.add_column(style="dim cyan", justify="right", width=14)
            feed_tbl.add_column(style="white")
            feed_tbl.add_row("Feed", "[bold magenta]Most Liked Medias[/]")
            feed_tbl.add_row("Pages", str(self.max_pages))
            feed_tbl.add_row("Action", "Press [bold green][r][/] to acquire most-liked media")
            layout["left"].update(Panel(feed_tbl, title="Most Liked Feed", border_style="bright_black"))
        else:
            with self._lock:
                s_query = self.search_query
                s_input = self.search_input_mode
                s_loading = self.search_loading
                s_error = self.search_error
                s_results = list(self.search_results)
                s_cursor = self.search_cursor

            search_tbl = Table(expand=True, box=None, show_header=True, header_style="bold dim cyan")
            search_tbl.add_column("Creator", ratio=2)
            search_tbl.add_column("Items", width=7, justify="right")
            search_tbl.add_column("Photos/Vid", width=11, justify="right")
            search_tbl.add_column("Top Likes", width=10, justify="right")

            query_display = rich_escape(s_query) if s_query else "(press / or s to search)"
            cursor_bar = "_" if s_input else ""
            status_suffix = " [bold yellow]Searching...[/]" if s_loading else ""
            if s_error:
                status_suffix = f" [bold red]{rich_escape(s_error)}[/]"

            visible_res, res_start, _ = slice_window(s_results, s_cursor, max(3, viewport_rows - 2))
            for offset, item in enumerate(visible_res):
                idx = res_start + offset
                pointer = "> " if idx == s_cursor else "  "
                style = "reverse" if idx == s_cursor else ""
                search_tbl.add_row(
                    rich_escape(f"{pointer}{item.get('creator', 'unknown')}"),
                    str(item.get("total_items", 0)),
                    f"{item.get('photos', 0)}/{item.get('videos', 0)}",
                    str(item.get("top_likes", 0)),
                    style=style,
                )

            if not s_results and not s_loading:
                hint = "[dim]Press / or s to search creators, [a] add to watchlist, [Enter/r] download[/]"
                search_tbl.add_row(hint, "", "", "")

            panel_title = f"Live Search: {query_display}{cursor_bar}{status_suffix}"
            layout["left"].update(Panel(search_tbl, title=panel_title, border_style="bright_black"))

        # Right Pane: Inspector & Filters
        cur = self.current_entry()
        insp = Table.grid(padding=(0, 2))
        insp.add_column(style="dim cyan", justify="right", width=14)
        insp.add_column(style="white")
        if cur:
            safe_creator = rich_escape(str(cur.get("creator") or ""))
            safe_sync = rich_escape(str(cur.get("last_synced_at") or "never"))
            safe_tags = rich_escape(", ".join(cur.get("tags", [])) or "-")
            insp.add_row("Creator", f"[bold white]{safe_creator}[/]")
            insp.add_row("Archived", f"[bold green]{self.get_archive_count(cur['creator'])} item(s)[/]")
            insp.add_row("Last Sync", safe_sync)
            insp.add_row("Tags", safe_tags)
        else:
            insp.add_row("Selection", "[dim]None[/]")
        insp.add_row("Type [t]", f"[cyan]{MEDIA_TYPES[self.media_type_idx]}[/]")
        insp.add_row("Sort [o]", f"[cyan]{SORT_MODES[self.sort_idx]}[/]")
        insp.add_row("MaxPages [+/-]", str(self.max_pages))
        insp.add_row("SmartUpdate [s]", "[green]ON[/]" if self.smart_update else "[dim]OFF[/]")
        insp.add_row("SplitByType [p]", "[green]ON[/]" if self.split_by_type else "[dim]OFF[/]")
        insp.add_row("Preset [P]", f"[bold cyan]{rich_escape(self.active_preset)}[/]" if self.active_preset else "[dim]Custom[/]")
        if self.show_help:
            help_tbl = Table.grid(padding=(0, 2))
            help_tbl.add_column(style="bold cyan", width=12)
            help_tbl.add_column(style="white")
            help_tbl.add_row("1 - 4", "Switch Watchlist / Trending / Most Liked / Search")
            help_tbl.add_row("j / k", "Move cursor down / up")
            help_tbl.add_row("Space / a", "Select creator / Add creator to watchlist")
            help_tbl.add_row("/  or  s", "Filter watchlist or start live search")
            help_tbl.add_row("t / o / p", "Cycle Media Type, Sort, or SplitByType")
            help_tbl.add_row("Shift+P", "Cycle preset from Data/presets.json")
            help_tbl.add_row("+ / -", "Increase or decrease MaxPages")
            help_tbl.add_row("r / x", "Run download / Cancel active worker")
            help_tbl.add_row("? / Esc", "Toggle or close this Keyboard Help panel")
            layout["right"].update(Panel(help_tbl, title="Keyboard Help (? to close)", border_style="cyan"))
        else:
            layout["right"].update(Panel(insp, title="Inspector & Filters", border_style="bright_black"))

        # Bottom Monitor Pane (escaped log lines to prevent Rich MarkupError)
        with self._lock:
            done_val = self.progress_done
            total_val = self.progress_total
            bytes_val = self.transfer_bytes
            elapsed = max(0.001, time.time() - self.run_started_at) if self.run_started_at else 1.0
            rate_mb = (bytes_val / (1024 * 1024)) / elapsed if self.is_running else 0.0
            recent_logs = [rich_escape(line) for line in self.logs[-5:]]
            running = self.is_running

        state_lbl = "[bold green]RUNNING[/]" if running else "[dim]IDLE[/]"
        mon_lines = [
            f"State: {state_lbl}  |  Progress: {done_val}/{total_val}  |  Transfer: {bytes_val / (1024 * 1024):.2f} MB ({rate_mb:.2f} MB/s)"
        ]
        mon_lines.extend(recent_logs)
        layout["monitor"].update(Panel("\n".join(mon_lines), title="Live Download Monitor", border_style="bright_black"))

        # Footer (exvs_tui keycap footer when available)
        bindings = [
            ("1-4", "Tabs"),
            ("j/k", "Move"),
            ("Space", "Sel"),
            ("a", "Add"),
            ("/", "Filter/Search"),
            ("r", "Run"),
            ("P", "Preset"),
            ("?", "Help"),
            ("x", "Cancel"),
            ("q", "Quit"),
        ]
        if render_keycap_footer is not None:
            layout["footer"].update(render_keycap_footer(bindings=bindings, theme=self.theme))
        else:
            layout["footer"].update(
                Text(
                    " [1-4] Tabs  [j/k] Move  [Space] Select  [a] Add  [/] Filter  [e] Enable  [d] Period  [t/o/s/p] Options  [r] Run  [x] Cancel  [q] Quit",
                    style="dim cyan",
                )
            )
        return layout

    def run_interactive(self) -> int:
        console = Console()
        self.renderer = DirtyRenderer(size_provider=lambda: (console.size.width, console.size.height))
        with Live(self.build_layout(terminal_height=console.size.height), console=console, screen=True, auto_refresh=False) as live:
            self.renderer.render_if_dirty(
                self.version,
                lambda: self.build_layout(terminal_height=console.size.height),
                lambda layout: live.update(layout, refresh=True),
            )
            while not self.should_quit:
                key = read_key_nonblocking()
                if key is not None:
                    self.handle_key(key)
                else:
                    time.sleep(0.03)
                with self._lock:
                    ver = self.version
                    self.dirty = False
                self.renderer.render_if_dirty(
                    ver,
                    lambda: self.build_layout(terminal_height=console.size.height),
                    lambda layout: live.update(layout, refresh=True),
                )
        return 0


def run_headless_self_test(output_dir: Path, watchlist_path: Path, archive_path: Path) -> int:
    app = LeakGalleryTUIApp(
        output_dir=output_dir,
        watchlist_path=watchlist_path,
        archive_path=archive_path,
        initial_target="headless_creator",
    )
    for key in ["2", "d", "3", "4", "1", " ", "t", "o", "s", "p", "+", "-", "e", "e"]:
        app.handle_key(key)
    console = Console(file=io.StringIO(), width=100, height=30, force_terminal=False, record=True)
    console.print(app.build_layout(terminal_height=30))
    rendered = console.export_text()
    if "LeakGallery TUI" not in rendered or "Inspector & Filters" not in rendered:
        print("Headless TUI render check failed", file=sys.stderr)
        return 1
    return 0


def main() -> None:
    parser = argparse.ArgumentParser(description="LeakGallery Interactive TUI Dashboard")
    parser.add_argument("--output", default=None, help="Base output directory")
    parser.add_argument("--watchlist", default=None, help="Watchlist JSON path")
    parser.add_argument("--archive", default=None, help="SQLite archive path")
    parser.add_argument("--target", default=None, help="Optional initial creator target")
    parser.add_argument("--doh-url", default=lg.DEFAULT_DOH, help="DNS-over-HTTPS URL")
    parser.add_argument("--proxy", default=None, help="Proxy URL")
    parser.add_argument("--delay", type=float, default=0.5, help="Inter-page delay in seconds")
    parser.add_argument("--test-headless", action="store_true", help="Run non-interactive CI verification mode")
    args = parser.parse_args()

    if args.test_headless:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_dir = Path(tmp)
            out_dir = Path(args.output) if args.output else tmp_dir
            wl_path = Path(args.watchlist) if args.watchlist else (tmp_dir / "lg_watchlist.json")
            arc_path = Path(args.archive) if args.archive else (tmp_dir / "lg_archive.sqlite")
            sys.exit(run_headless_self_test(out_dir, wl_path, arc_path))

    out_dir = Path(args.output) if args.output else Path("E:\\IDM\\LG")
    wl_path = Path(args.watchlist) if args.watchlist else wl.default_watchlist_path()
    arc_path = Path(args.archive) if args.archive else (out_dir / ".archive" / "lg_archive.sqlite")

    app = LeakGalleryTUIApp(
        output_dir=out_dir,
        watchlist_path=wl_path,
        archive_path=arc_path,
        initial_target=args.target,
        doh_url=args.doh_url,
        proxy=args.proxy,
        delay=args.delay,
    )
    sys.exit(app.run_interactive())


if __name__ == "__main__":
    main()
