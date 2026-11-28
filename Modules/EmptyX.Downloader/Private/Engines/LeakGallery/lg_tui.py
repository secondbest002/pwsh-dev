#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
lg_tui.py :: Interactive 3-Pane Rich TUI Dashboard for LeakGallery (Quiet Precision)
Author: EmptyX Ecosystem
Version: 1.0.0 (Blueprint 08 Wave C — Feature F6)

Zero extra dependencies: pure Python Rich + stdlib (sqlite3, threading, msvcrt).
Supports --test-headless CI verification mode without requiring a TTY.
"""

import argparse
import io
import os
import sqlite3
import sys
import tempfile
import threading
import time
from collections import deque
from pathlib import Path
from typing import Dict, List, Optional, Set

if hasattr(sys.stdout, "reconfigure"):
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

LG_DIR = Path(__file__).resolve().parent
if str(LG_DIR) not in sys.path:
    sys.path.insert(0, str(LG_DIR))

from rich.console import Console
from rich.layout import Layout
from rich.live import Live
from rich.panel import Panel
from rich.table import Table
from rich.text import Text

import leakgallery_engine as lg
import lg_watchlist as wl

try:
    import msvcrt  # type: ignore
except ImportError:
    msvcrt = None


TABS = [
    ("1", "watchlist", "Watchlist"),
    ("2", "trending", "Trending"),
    ("3", "most-liked", "Most Liked"),
    ("4", "search", "Search"),
]
MEDIA_TYPES = ["All", "Photos", "Videos"]
SORT_MODES = ["MostRecent", "MostViewed", "MostLiked"]
TRENDING_PERIODS = ["Day", "Week", "Month"]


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

        self.active_tab = "watchlist"
        self.cursor = 0
        self.filter_text = ""
        self.filter_mode = False
        self.add_mode = False
        self.add_text = ""
        self.selected_creators: Set[str] = set()
        self.search_results: List[Dict] = []

        # Inspector / Filter toggles
        self.media_type_idx = 0
        self.sort_idx = 0
        self.max_pages = 5
        self.smart_update = True
        self.split_by_type = False
        self.trending_period_idx = 1
        self.trending_period = TRENDING_PERIODS[self.trending_period_idx]

        # Worker & Live Download Monitor state
        self.is_running = False
        self.cancel_event = threading.Event()
        self.progress_done = 0
        self.progress_total = 0
        self.transfer_bytes = 0
        self.run_started_at = 0.0
        self.logs: deque = deque(maxlen=40)
        self.dirty = True
        self.should_quit = False
        self._lock = threading.RLock()

        self.entries: List[Dict] = []
        self.reload_watchlist()

        if initial_target:
            self.add_creator_entry(initial_target)
            self.selected_creators.add(wl.normalize_creator(initial_target))

    def log(self, message: str) -> None:
        with self._lock:
            ts = time.strftime("%H:%M:%S")
            self.logs.append(f"[{ts}] {message}")
            self.dirty = True

    def reload_watchlist(self) -> None:
        entries = wl.select_creators(self.watchlist_path, include_disabled=True)
        with self._lock:
            self.entries = entries
            if self.cursor >= len(self.entries):
                self.cursor = max(0, len(self.entries) - 1)
            self.dirty = True

    def add_creator_entry(self, creator: str) -> None:
        clean = wl.normalize_creator(creator)
        if not clean:
            return
        wl.add_creator(self.watchlist_path, clean)
        self.reload_watchlist()
        self.log(f"Added creator '{clean}' to watchlist")

    def filtered_entries(self) -> List[Dict]:
        with self._lock:
            entries_copy = list(self.entries)
        if not self.filter_text:
            return entries_copy
        needle = self.filter_text.lower()
        return [
            e for e in entries_copy
            if needle in e.get("creator", "").lower()
            or any(needle in str(t).lower() for t in e.get("tags", []))
        ]

    def current_entry(self) -> Optional[Dict]:
        items = self.filtered_entries()
        if not items:
            return None
        idx = max(0, min(self.cursor, len(items) - 1))
        return items[idx]

    def get_archive_count(self, creator: str) -> int:
        if not creator or not self.archive_path.exists():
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

    def handle_key(self, key: str) -> None:
        if not key:
            return

        if self.filter_mode:
            if key in ("\r", "\n", "\x1b"):
                self.filter_mode = False
            elif key == "\x08":
                self.filter_text = self.filter_text[:-1]
            elif len(key) == 1 and key.isprintable():
                self.filter_text += key
            self.cursor = 0
            self.dirty = True
            return

        if self.add_mode:
            if key in ("\r", "\n"):
                if self.add_text.strip():
                    self.add_creator_entry(self.add_text)
                self.add_mode = False
                self.add_text = ""
            elif key == "\x1b":
                self.add_mode = False
                self.add_text = ""
            elif key == "\x08":
                self.add_text = self.add_text[:-1]
            elif len(key) == 1 and key.isprintable():
                self.add_text += key
            with self._lock:
                self.dirty = True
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
            self.filter_mode = True
        elif key in ("a", "A"):
            self.add_mode = True
            self.add_text = ""
        elif key in ("d", "D"):
            self.trending_period_idx = (self.trending_period_idx + 1) % len(TRENDING_PERIODS)
            self.trending_period = TRENDING_PERIODS[self.trending_period_idx]
        elif key in ("j", "DOWN"):
            items = self.filtered_entries()
            if items:
                self.cursor = (self.cursor + 1) % len(items)
        elif key in ("k", "UP"):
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
            self.smart_update = not self.smart_update
        elif key in ("p", "P"):
            self.split_by_type = not self.split_by_type
        elif key == "+":
            self.max_pages = min(100, self.max_pages + 1)
        elif key == "-":
            self.max_pages = max(1, self.max_pages - 1)
        elif key in ("x", "X"):
            if self.is_running:
                self.cancel_event.set()
                self.log("Cancellation requested for active download worker")
        elif key in ("r", "R", "\r", "\n"):
            if not self.is_running:
                self.start_download_worker()

        self.dirty = True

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
        elif self.active_tab == "search" and self.filter_text.strip():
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
            self.dirty = True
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
                        self.dirty = True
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
                            self.dirty = True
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
                    self.dirty = True

        threading.Thread(target=_worker, daemon=True).start()

    def build_layout(self) -> Layout:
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

        # Header
        tab_bar = "  ".join(
            f"[bold bright_cyan][{k}] {label}[/]" if tid == self.active_tab else f"[dim][{k}] {label}[/]"
            for k, tid, label in TABS
        )
        filter_str = f"  |  Filter: [bold yellow]{self.filter_text}[/]" if (self.filter_text or self.filter_mode) else ""
        add_str = f"  |  Add Creator: [bold green]{self.add_text}_[/]" if self.add_mode else ""
        layout["header"].update(
            Panel(
                f"{tab_bar}{filter_str}{add_str}",
                title="[bold bright_cyan] EmptyX.Downloader :: LeakGallery TUI [/]",
                border_style="cyan",
            )
        )

        # Left Pane: Active Tab View
        if self.active_tab == "watchlist":
            left_table = Table(expand=True, box=None, show_header=True, header_style="bold cyan")
            left_table.add_column("Sel", width=4)
            left_table.add_column("Creator", style="white")
            left_table.add_column("Status", width=10)
            left_table.add_column("Last Sync", style="dim")

            entries = self.filtered_entries()
            for idx, entry in enumerate(entries[:20]):
                creator = entry["creator"]
                mark = "[x]" if creator in self.selected_creators else "[ ]"
                status = "[green]ON[/]" if entry.get("enabled", True) else "[dim]OFF[/]"
                pointer = ">" if idx == self.cursor else " "
                style = "reverse" if idx == self.cursor else ""
                left_table.add_row(
                    f"{pointer}{mark}",
                    creator,
                    status,
                    entry.get("last_synced_at") or "never",
                    style=style,
                )

            if not entries:
                left_table.add_row("", "[dim]No watchlist entries (press 'a' or use lg-watch -Add)[/]", "", "")

            layout["left"].update(Panel(left_table, title="Sources & Watchlist", border_style="bright_black"))
        elif self.active_tab == "trending":
            feed_tbl = Table.grid(padding=(0, 2))
            feed_tbl.add_column(style="dim cyan", justify="right", width=14)
            feed_tbl.add_column(style="white")
            feed_tbl.add_row("Feed", "[bold magenta]Trending Medias[/]")
            feed_tbl.add_row("Period [d]", f"[bold cyan]{self.trending_period}[/] (Day / Week / Month)")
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
            search_tbl = Table.grid(padding=(0, 2))
            search_tbl.add_column(style="dim cyan", justify="right", width=14)
            search_tbl.add_column(style="white")
            search_tbl.add_row("Query [/]", f"[bold yellow]{self.filter_text or '(press / to enter creator/URL)'}[/]")
            search_tbl.add_row("Action", "Press [bold green][r][/] to acquire target directly")
            layout["left"].update(Panel(search_tbl, title="Search & Direct Target", border_style="bright_black"))

        # Right Pane: Inspector & Filters
        cur = self.current_entry()
        insp = Table.grid(padding=(0, 2))
        insp.add_column(style="dim cyan", justify="right", width=14)
        insp.add_column(style="white")
        if cur:
            insp.add_row("Creator", f"[bold white]{cur['creator']}[/]")
            insp.add_row("Archived", f"[bold green]{self.get_archive_count(cur['creator'])} item(s)[/]")
            insp.add_row("Last Sync", cur.get("last_synced_at") or "never")
            insp.add_row("Tags", ", ".join(cur.get("tags", [])) or "-")
        else:
            insp.add_row("Selection", "[dim]None[/]")
        insp.add_row("Type [t]", f"[cyan]{MEDIA_TYPES[self.media_type_idx]}[/]")
        insp.add_row("Sort [o]", f"[cyan]{SORT_MODES[self.sort_idx]}[/]")
        insp.add_row("MaxPages [+/-]", str(self.max_pages))
        insp.add_row("SmartUpdate [s]", "[green]ON[/]" if self.smart_update else "[dim]OFF[/]")
        insp.add_row("SplitByType [p]", "[green]ON[/]" if self.split_by_type else "[dim]OFF[/]")
        layout["right"].update(Panel(insp, title="Inspector & Filters", border_style="bright_black"))

        # Bottom Pane: Live Download Monitor
        with self._lock:
            done_val = self.progress_done
            total_val = self.progress_total
            bytes_val = self.transfer_bytes
            running = self.is_running
            started_at = self.run_started_at
            recent_logs = list(self.logs)[-4:]
        elapsed = max(0.001, time.time() - started_at) if started_at else 0.0
        rate_mb = (bytes_val / (1024 * 1024)) / elapsed if elapsed > 0 and bytes_val > 0 else 0.0
        state_lbl = "[bold green]RUNNING[/]" if running else "[dim]IDLE[/]"
        mon_lines = [
            f"State: {state_lbl}  |  Progress: {done_val}/{total_val}  |  Transfer: {bytes_val / (1024 * 1024):.2f} MB ({rate_mb:.2f} MB/s)"
        ]
        mon_lines.extend(recent_logs)
        layout["monitor"].update(Panel("\n".join(mon_lines), title="Live Download Monitor", border_style="bright_black"))

        # Footer
        layout["footer"].update(
            Text(
                " [1-4] Tabs  [j/k] Move  [Space] Select  [a] Add  [/] Filter  [e] Enable  [d] Period  [t/o/s/p] Options  [r] Run  [x] Cancel  [q] Quit",
                style="dim cyan",
            )
        )
        return layout

    def run_interactive(self) -> int:
        console = Console()
        with Live(self.build_layout(), console=console, screen=True, auto_refresh=False) as live:
            while not self.should_quit:
                with self._lock:
                    is_dirty = self.dirty
                    if is_dirty:
                        self.dirty = False
                if is_dirty:
                    live.update(self.build_layout(), refresh=True)
                if msvcrt is not None and msvcrt.kbhit():
                    ch = msvcrt.getwch()
                    if ch in ("\x00", "\xe0"):
                        ext = msvcrt.getwch()
                        if ext == "H":
                            self.handle_key("UP")
                        elif ext == "P":
                            self.handle_key("DOWN")
                    else:
                        self.handle_key(ch)
                else:
                    time.sleep(0.05)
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
    console.print(app.build_layout())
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
