#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
missav_tui.py :: State-of-the-Art Interactive TUI for MissAV Downloader
Author: EmptyX Ecosystem
Version: 2.0.0
Architecture:
- Reactive State Management (AppState) with Multi-Pane/Tab Focus
- Multi-threaded Async Concurrency (UI loop @ 20 FPS + Background Worker)
- Full-screen Rich Live Layout with Catppuccin Mocha / Serene EXVS Palette
- Non-blocking Windows Console Input (msvcrt)
- Pure ctypes Windows Clipboard Integration & Process Suspension (NtSuspendProcess)
- Local HLS Loopback Proxy + Subprocess Stream Progress Tracking
- ANSI TrueColor 24-bit Half-Block Terminal Cover Art Renderer (Pillow)
- Persistent JSON Configuration (~/.emptyx/Downloader/config.json)
"""

import argparse
import asyncio
import ctypes
from ctypes import wintypes
import io
import json
import logging
import msvcrt
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import threading
import time
import urllib.parse
from typing import Any, Dict, List, Optional, Tuple

# Ensure stdout and stderr support UTF-8 on Windows
if hasattr(sys.stdout, "reconfigure"):
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

# Add current script directory to path so missav_engine can be imported
SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

# Import Pillow for ANSI poster art rendering
try:
    from PIL import Image
except ImportError:
    Image = None

# Import Rich
try:
    from rich import box
    from rich.align import Align
    from rich.console import Console
    from rich.layout import Layout
    from rich.live import Live
    from rich.panel import Panel
    from rich.progress import BarColumn, Progress, TextColumn
    from rich.style import Style
    from rich.table import Table
    from rich.text import Text
except ImportError:
    print("Error: 'rich' library is required. Please install it.")
    sys.exit(1)

# Import MissAV Specialist Engine
try:
    from missav_engine import (
        DEFAULT_DOH,
        ACTIVE_DOMAINS,
        HLSLoopbackProxy,
        fetch_missav_data,
        search_missav,
        save_cover_and_nfo,
        resolve_binary,
        get_default_headers,
        read_process_lines,
    )
except ImportError as e:
    print(f"Error importing missav_engine: {e}")
    sys.exit(1)


# =============================================================================
# CONSTANTS & THEME (Catppuccin Mocha / EXVS Serene)
# =============================================================================

THEME = {
    "base": "#1e1e2e",        # Background
    "mantle": "#181825",      # Darker panels
    "surface0": "#313244",    # Elevated border
    "surface1": "#45475a",    # Selection highlight
    "surface2": "#585b70",    # Sub-highlight
    "overlay0": "#6c7086",    # Muted
    "text": "#cdd6f4",        # Primary text
    "subtext0": "#a6adc8",    # Secondary text
    "subtext1": "#bac2de",    # Tertiary text
    "blue": "#89b4fa",        # Accents & Headers
    "lavender": "#b4befe",    # Secondary highlight
    "teal": "#94e2d5",        # Active panel border
    "green": "#a6e3a1",       # Success & Active download
    "yellow": "#f9e2af",      # Warnings & Status
    "peach": "#fab387",       # Badges
    "mauve": "#cba6f7",       # Actresses & Cast
    "red": "#f38ba8",         # Errors & Alerts
    "pink": "#f5c2e7",        # Special highlights
    "sky": "#89dceb",         # Resolution badges
}

# NerdFont Icons
ICONS = {
    "brand": "󰈹",        # nf-md-television_play
    "cursor": "󰄾",       # nf-md-chevron_right
    "checked": "󰄬",      # nf-md-check
    "unchecked": "󰄰",    # nf-md-checkbox_blank_circle_outline
    "search": "󰍉",       # nf-md-magnify
    "download": "",     # nf-fa-download
    "pause": "󰏤",        # nf-md-pause
    "pending": "󰅐",      # nf-md-clock_outline
    "completed": "󰄳",    # nf-md-checkbox_marked_circle
    "failed": "󰅙",       # nf-md-close_circle
    "stopped": "󰓛",      # nf-md-stop
    "star": "󰓎",         # nf-md-star
    "actress": "󰋊",      # nf-md-account_heart
    "folder": "󰉋",       # nf-md-folder
    "settings": "󰒓",     # nf-md-cog
    "key": "󰌆",          # nf-md-key
    "clip": "󰅌",         # nf-md-clipboard
    "play": "󰐊",         # nf-md-play
    "eye": "󰈈",          # nf-md-eye
    "threads": "󰓦",      # nf-md-speedometer
}

# Windows Virtual Key Codes
KEYS = {
    "UP": b'H',
    "DOWN": b'P',
    "LEFT": b'K',
    "RIGHT": b'M',
    "PAGE_UP": b'I',
    "PAGE_DOWN": b'Q',
    "HOME": b'G',
    "END": b'O',
    "ENTER": b'\r',
    "TAB": b'\t',
    "ESC": b'\x1b',
    "BACKSPACE": b'\x08',
    "DELETE": b'S',
    "SPACE": b' ',
}


# =============================================================================
# WINDOWS PROCESS CONTROL (PURE CTYPES SUSPEND / RESUME)
# =============================================================================

def suspend_process(pid: int) -> bool:
    """Suspends target process on Windows via ntdll!NtSuspendProcess."""
    if not pid:
        return False
    PROCESS_ALL_ACCESS = 0x1F0FFF
    try:
        h_proc = ctypes.windll.kernel32.OpenProcess(PROCESS_ALL_ACCESS, False, pid)
        if h_proc:
            try:
                status = ctypes.windll.ntdll.NtSuspendProcess(h_proc)
                return status == 0
            finally:
                ctypes.windll.kernel32.CloseHandle(h_proc)
    except Exception:
        pass
    return False


def resume_process(pid: int) -> bool:
    """Resumes target process on Windows via ntdll!NtResumeProcess."""
    if not pid:
        return False
    PROCESS_ALL_ACCESS = 0x1F0FFF
    try:
        h_proc = ctypes.windll.kernel32.OpenProcess(PROCESS_ALL_ACCESS, False, pid)
        if h_proc:
            try:
                status = ctypes.windll.ntdll.NtResumeProcess(h_proc)
                return status == 0
            finally:
                ctypes.windll.kernel32.CloseHandle(h_proc)
    except Exception:
        pass
    return False


# =============================================================================
# PERSISTENT CONFIGURATION
# =============================================================================

CONFIG_DIR = Path(os.environ.get("APPDATA", str(Path.home()))) / "EmptyX" / "Downloader"
CONFIG_FILE = CONFIG_DIR / "config.json"


def load_persistent_config() -> Dict[str, Any]:
    """Loads settings from %APPDATA%/EmptyX/Downloader/config.json."""
    if CONFIG_FILE.exists():
        try:
            with open(CONFIG_FILE, "r", encoding="utf-8") as f:
                return json.load(f)
        except Exception:
            pass
    return {}


def save_persistent_config(settings: Dict[str, Any]):
    """Persists settings into %APPDATA%/EmptyX/Downloader/config.json."""
    try:
        CONFIG_DIR.mkdir(parents=True, exist_ok=True)
        cfg = load_persistent_config()
        cfg["JAVStoragePath"] = settings.get("output_dir", "E:\\IDM\\Videos")
        cfg["JAVPreferredQuality"] = settings.get("resolution", "best")
        cfg["JAVThreads"] = settings.get("threads", 16)
        cfg["folder_by_actress"] = settings.get("folder_by_actress", True)
        cfg["save_metadata"] = settings.get("save_metadata", True)
        cfg["open_when_done"] = settings.get("open_when_done", False)
        cfg["play_when_done"] = settings.get("play_when_done", False)
        with open(CONFIG_FILE, "w", encoding="utf-8") as f:
            json.dump(cfg, f, indent=4)
    except Exception:
        pass


# =============================================================================
# ANSI TRUECOLOR TERMINAL POSTER RENDERER
# =============================================================================

POSTER_CACHE_DIR = Path(os.environ.get("LOCALAPPDATA", str(Path.home()))) / "EmptyX" / "Downloader" / "Cache" / "Posters"


def render_cover_ansi(image_data: bytes, width: int = 24, height: int = 12) -> Text:
    """
    Renders image data into ANSI 24-bit TrueColor upper-half blocks (▀).
    Each character cell represents 2 vertical pixels (foreground=top, background=bottom).
    """
    if not Image:
        msg = f"[dim]Pillow not installed.\nPress [bold white]V[/] for cover.[/]"
        return Text.from_markup(msg)

    try:
        img = Image.open(io.BytesIO(image_data)).convert("RGB")
        target_w = width
        target_h = height * 2  # 2 vertical pixels per text row
        img = img.resize((target_w, target_h), Image.Resampling.LANCZOS)

        lines = []
        for y in range(0, target_h, 2):
            line_parts = []
            for x in range(target_w):
                r1, g1, b1 = img.getpixel((x, y))
                if y + 1 < target_h:
                    r2, g2, b2 = img.getpixel((x, y + 1))
                else:
                    r2, g2, b2 = r1, g1, b1
                line_parts.append(f"\033[38;2;{r1};{g1};{b1}m\033[48;2;{r2};{g2};{b2}m▀\033[0m")
            lines.append("".join(line_parts))

        return Text.from_ansi("\n".join(lines))
    except Exception as e:
        return Text.from_markup(f"[dim red]Cover render error:\n{e}[/]")


# =============================================================================
# PURE WINDOWS CLIPBOARD HELPER
# =============================================================================

def get_windows_clipboard() -> str:
    """Safely extracts UTF-16 text from Windows Clipboard via user32.dll."""
    user32 = ctypes.windll.user32
    kernel32 = ctypes.windll.kernel32

    if not user32.OpenClipboard(None):
        return ""

    try:
        CF_UNICODETEXT = 13
        handle = user32.GetClipboardData(CF_UNICODETEXT)
        if not handle:
            return ""

        kernel32.GlobalLock.restype = ctypes.c_wchar_p
        text_ptr = kernel32.GlobalLock(handle)
        text = str(text_ptr) if text_ptr else ""
        kernel32.GlobalUnlock(handle)
        return text.strip()
    except Exception:
        return ""
    finally:
        user32.CloseClipboard()


# =============================================================================
# REACTIVE STATE MANAGEMENT
# =============================================================================

class AppState:
    def __init__(self, initial_query: str = "", default_output: str = "E:\\IDM\\Videos"):
        self.lock = threading.RLock()

        # Load persisted config from disk
        persisted = load_persistent_config()
        saved_output = persisted.get("JAVStoragePath")
        active_output = default_output if (default_output and default_output != "E:\\IDM\\Videos") else (saved_output or default_output or "E:\\IDM\\Videos")

        # Configuration & Settings
        self.settings = {
            "output_dir": active_output,
            "resolution": persisted.get("JAVPreferredQuality", "best"),  # 'best', '1080p', '720p', '480p'
            "threads": persisted.get("JAVThreads", 16),
            "save_metadata": persisted.get("save_metadata", True),
            "folder_by_actress": persisted.get("folder_by_actress", True),
            "open_when_done": persisted.get("open_when_done", False),
            "play_when_done": persisted.get("play_when_done", False),
            "doh_url": DEFAULT_DOH,
            "proxy": "",
        }

        # Search & Discovery
        self.search_query = initial_query
        self.search_results: List[Dict[str, Any]] = []
        self.selected_result_idx = 0
        self.search_scroll_offset = 0
        self.is_searching = False
        self.search_error: Optional[str] = None

        # Queue Management
        self.queue: List[Dict[str, Any]] = []
        self.selected_queue_idx = 0
        self.is_downloading = False
        self.is_paused = False
        self.active_download: Optional[Dict[str, Any]] = None

        # Cached Media Metadata & ANSI Posters
        self.metadata_cache: Dict[str, Dict[str, Any]] = {}
        self.poster_cache: Dict[str, Text] = {}
        self.is_fetching_meta = False
        self.is_fetching_poster: Dict[str, bool] = {}

        # Multi-Pane Navigation
        self.panes = ["search", "details", "queue", "settings"]
        self.active_pane = "search"

        # Modals: None | 'search' | 'direct_code' | 'settings_path' | 'help'
        self.modal_open: Optional[str] = None
        self.modal_input_buffer = ""
        self.modal_selected_opt = 0

        # Status & Activity
        self.status_msg = "Ready"
        self.status_type = "info"  # 'info', 'success', 'warning', 'error'
        self.spinner_frame = 0

    def cycle_pane(self, forward: bool = True):
        with self.lock:
            cur_idx = self.panes.index(self.active_pane) if self.active_pane in self.panes else 0
            new_idx = (cur_idx + 1) % len(self.panes) if forward else (cur_idx - 1) % len(self.panes)
            self.active_pane = self.panes[new_idx]
            self.status_msg = f"Switched to [{self.active_pane.upper()}] view"
            self.status_type = "info"

    def set_pane(self, pane_name: str):
        with self.lock:
            if pane_name in self.panes:
                self.active_pane = pane_name
                self.status_msg = f"Switched to [{pane_name.upper()}] view"
                self.status_type = "info"

    def get_selected_item(self) -> Optional[Dict[str, Any]]:
        with self.lock:
            if self.active_pane == "queue":
                if 0 <= self.selected_queue_idx < len(self.queue):
                    return self.queue[self.selected_queue_idx]
            else:
                if 0 <= self.selected_result_idx < len(self.search_results):
                    return self.search_results[self.selected_result_idx]
            return None

    def is_item_queued(self, code: str) -> bool:
        clean_code = code.upper()
        with self.lock:
            for item in self.queue:
                if item.get("code", "").upper() == clean_code:
                    return True
        return False

    def toggle_queue_item(self, item: Dict[str, Any], force_add: bool = False):
        clean_code = item.get("code", "").upper()
        with self.lock:
            for idx, q in enumerate(self.queue):
                if q.get("code", "").upper() == clean_code:
                    if force_add:
                        return True
                    # Remove from queue
                    self.queue.pop(idx)
                    self.status_msg = f"Removed [{clean_code}] from queue"
                    self.status_type = "warning"
                    if self.selected_queue_idx >= len(self.queue):
                        self.selected_queue_idx = max(0, len(self.queue) - 1)
                    return False

            # Add to queue
            q_entry = {
                "code": clean_code,
                "title": item.get("title", ""),
                "url": item.get("url", f"https://missav.ws/en/{clean_code.lower()}"),
                "status": "Pending",  # 'Pending', 'Downloading', 'Paused', 'Stopped', 'Completed', 'Failed'
                "progress": 0.0,
                "speed": "--",
                "size": "--",
                "error": None,
            }
            self.queue.append(q_entry)
            self.status_msg = f"Added [{clean_code}] to download queue ({len(self.queue)} total)"
            self.status_type = "success"
            return True

    def toggle_all_queue(self):
        with self.lock:
            if not self.search_results:
                return
            all_in = all(self.is_item_queued(item["code"]) for item in self.search_results)
            if all_in:
                # Remove all search results from queue
                codes_to_remove = set(item["code"].upper() for item in self.search_results)
                self.queue = [q for q in self.queue if q["code"].upper() not in codes_to_remove]
                self.status_msg = f"Deselected all {len(codes_to_remove)} items"
                self.status_type = "warning"
                if self.selected_queue_idx >= len(self.queue):
                    self.selected_queue_idx = max(0, len(self.queue) - 1)
            else:
                # Add all missing search results to queue
                existing_codes = set(q["code"].upper() for q in self.queue)
                added = 0
                for item in self.search_results:
                    c = item["code"].upper()
                    if c not in existing_codes:
                        self.queue.append({
                            "code": c,
                            "title": item.get("title", ""),
                            "url": item.get("url", f"https://missav.ws/en/{c.lower()}"),
                            "status": "Pending",
                            "progress": 0.0,
                            "speed": "--",
                            "size": "--",
                            "error": None,
                        })
                        existing_codes.add(c)
                        added += 1
                self.status_msg = f"Selected all {len(self.search_results)} items for batch download"
                self.status_type = "success"

    def remove_queue_item(self, idx: Optional[int] = None):
        with self.lock:
            if not self.queue:
                return
            target_idx = self.selected_queue_idx if idx is None else idx
            if 0 <= target_idx < len(self.queue):
                removed = self.queue.pop(target_idx)
                code = removed.get("code", "")
                self.status_msg = f"Removed [{code}] from queue"
                self.status_type = "warning"
                if self.selected_queue_idx >= len(self.queue):
                    self.selected_queue_idx = max(0, len(self.queue) - 1)

    def clear_completed_queue(self):
        with self.lock:
            initial_len = len(self.queue)
            self.queue = [q for q in self.queue if q["status"] not in ["Completed", "Failed", "Stopped"]]
            diff = initial_len - len(self.queue)
            self.status_msg = f"Cleared {diff} finished/stopped items from queue"
            self.status_type = "info"
            if self.selected_queue_idx >= len(self.queue):
                self.selected_queue_idx = max(0, len(self.queue) - 1)


# =============================================================================
# BACKGROUND WORKER POOL
# =============================================================================

class WorkerPool:
    def __init__(self, state: AppState):
        self.state = state
        self.download_thread: Optional[threading.Thread] = None
        self.search_thread: Optional[threading.Thread] = None
        self.meta_thread: Optional[threading.Thread] = None
        self.poster_thread: Optional[threading.Thread] = None
        self.stop_requested = False

        # Subprocess & Proxy control handles
        self.current_proc: Optional[asyncio.subprocess.Process] = None
        self.current_proxy: Optional[HLSLoopbackProxy] = None
        self.current_target_item: Optional[Dict[str, Any]] = None
        self.stop_current_item = False

    def start_search(self, query: str):
        if not query.strip():
            return

        with self.state.lock:
            self.state.is_searching = True
            self.state.search_error = None
            self.state.status_msg = f"Searching for '{query}' across all pages..."
            self.state.status_type = "info"

        def _search_job():
            try:
                results = search_missav(
                    query.strip(),
                    max_pages=6,
                    doh_url=self.state.settings["doh_url"],
                    proxy=self.state.settings["proxy"] or None
                )
                with self.state.lock:
                    self.state.search_results = results
                    self.state.selected_result_idx = 0
                    self.state.search_scroll_offset = 0
                    self.state.is_searching = False
                    self.state.status_msg = f"Found {len(results)} videos for '{query}'"
                    self.state.status_type = "success" if results else "warning"

                # Trigger pre-fetch of first result
                if results:
                    self.fetch_metadata_async(results[0]["code"])
            except Exception as e:
                with self.state.lock:
                    self.state.search_error = str(e)
                    self.state.is_searching = False
                    self.state.status_msg = f"Search error: {e}"
                    self.state.status_type = "error"

        self.search_thread = threading.Thread(target=_search_job, daemon=True)
        self.search_thread.start()

    def fetch_metadata_async(self, code: str):
        clean_code = code.upper()
        with self.state.lock:
            if clean_code in self.state.metadata_cache:
                return
            self.state.is_fetching_meta = True

        def _meta_job():
            try:
                meta = fetch_missav_data(
                    clean_code,
                    doh_url=self.state.settings["doh_url"],
                    proxy=self.state.settings["proxy"] or None
                )
                with self.state.lock:
                    self.state.metadata_cache[clean_code] = meta
                    self.state.is_fetching_meta = False
            except Exception:
                with self.state.lock:
                    self.state.is_fetching_meta = False

        self.meta_thread = threading.Thread(target=_meta_job, daemon=True)
        self.meta_thread.start()

    def fetch_poster_async(self, code: str, url: str):
        """Optional poster fetcher stub for safety."""
        pass

    def start_queue_worker(self):
        if self.state.is_downloading:
            return

        def _queue_job():
            asyncio.run(self._async_download_loop())

        self.download_thread = threading.Thread(target=_queue_job, daemon=True)
        self.download_thread.start()

    def pause_active_download(self):
        """Pauses the currently running acquisition process."""
        with self.state.lock:
            if not self.state.is_downloading or not self.current_proc:
                return
            pid = self.current_proc.pid
            if pid and suspend_process(pid):
                self.state.is_paused = True
                if self.current_target_item:
                    self.current_target_item["status"] = "Paused"
                self.state.status_msg = f"PAUSED download of [{self.current_target_item.get('code', '')}]"
                self.state.status_type = "warning"

    def resume_active_download(self):
        """Resumes the paused acquisition process."""
        with self.state.lock:
            if not self.state.is_downloading or not self.current_proc:
                return
            pid = self.current_proc.pid
            if pid and resume_process(pid):
                self.state.is_paused = False
                if self.current_target_item:
                    self.current_target_item["status"] = "Downloading"
                self.state.status_msg = f"RESUMED download of [{self.current_target_item.get('code', '')}]"
                self.state.status_type = "success"

    def stop_active_download(self):
        """Stops/cancels the currently running acquisition."""
        with self.state.lock:
            if not self.state.is_downloading or not self.current_proc:
                return
            self.stop_current_item = True
            # Resume first if suspended so process can receive kill
            if self.state.is_paused:
                resume_process(self.current_proc.pid)
            try:
                self.current_proc.terminate()
            except Exception:
                pass
            self.state.is_paused = False
            if self.current_target_item:
                self.current_target_item["status"] = "Stopped"
            self.state.status_msg = f"STOPPED download of [{self.current_target_item.get('code', '')}]"
            self.state.status_type = "error"

    async def _async_download_loop(self):
        with self.state.lock:
            self.state.is_downloading = True
            self.state.is_paused = False

        while not self.stop_requested:
            # Find next pending item
            target_item = None
            with self.state.lock:
                for item in self.state.queue:
                    if item["status"] in ["Pending", "Paused", "Stopped"]:
                        target_item = item
                        break

            if not target_item:
                break

            code = target_item["code"]
            self.current_target_item = target_item
            self.stop_current_item = False

            with self.state.lock:
                target_item["status"] = "Downloading"
                self.state.status_msg = f"Starting acquisition of [{code}]..."
                self.state.status_type = "info"
                self.state.active_download = {
                    "code": code,
                    "title": target_item.get("title", ""),
                    "pct": target_item.get("progress", 0.0),
                    "speed": "--",
                    "size": "--",
                    "eta": "--",
                }

            try:
                await self._download_single_item(target_item)
                with self.state.lock:
                    if not self.stop_current_item:
                        target_item["status"] = "Completed"
                        target_item["progress"] = 100.0
                        self.state.status_msg = f"Successfully downloaded [{code}]!"
                        self.state.status_type = "success"
            except Exception as ex:
                with self.state.lock:
                    if self.stop_current_item:
                        target_item["status"] = "Stopped"
                        self.state.status_msg = f"Acquisition cancelled for [{code}]"
                        self.state.status_type = "warning"
                    else:
                        target_item["status"] = "Failed"
                        target_item["error"] = str(ex)
                        self.state.status_msg = f"Acquisition failed for [{code}]: {ex}"
                        self.state.status_type = "error"

        with self.state.lock:
            self.state.is_downloading = False
            self.state.is_paused = False
            self.state.active_download = None
            self.current_proc = None
            self.current_target_item = None

    async def _download_single_item(self, item: Dict[str, Any]):
        code = item["code"]

        # 1. Fetch metadata if not in cache
        meta = self.state.metadata_cache.get(code)
        if not meta:
            meta = fetch_missav_data(
                code,
                doh_url=self.state.settings["doh_url"],
                proxy=self.state.settings["proxy"] or None
            )
            with self.state.lock:
                self.state.metadata_cache[code] = meta

        # 2. Resolve target resolution
        desired_res = self.state.settings["resolution"]
        variants = meta.get("stream_variants", {})
        target_m3u8 = meta.get("m3u8_url")

        if desired_res == "1080p" and "1080p" in variants:
            target_m3u8 = variants["1080p"]
        elif desired_res == "720p" and "720p" in variants:
            target_m3u8 = variants["720p"]
        elif desired_res == "480p" and "480p" in variants:
            target_m3u8 = variants["480p"]
        elif desired_res == "best":
            if "1080p" in variants:
                target_m3u8 = variants["1080p"]
            elif "720p" in variants:
                target_m3u8 = variants["720p"]
            elif "480p" in variants:
                target_m3u8 = variants["480p"]
        else:
            for r in ["720p", "1080p", "480p"]:
                if r in variants:
                    target_m3u8 = variants[r]
                    break

        if not target_m3u8:
            raise RuntimeError(f"Could not resolve M3U8 stream URL for {code}")

        # 3. Resolve destination folder
        output_dir = os.path.abspath(self.state.settings["output_dir"])
        if self.state.settings["folder_by_actress"] and meta.get("actresses"):
            primary_actress = meta["actresses"][0]
            safe_actress = re.sub(r'[\\/*?:"<>|]', "", primary_actress).strip()
            if safe_actress:
                output_dir = os.path.join(output_dir, safe_actress)
        os.makedirs(output_dir, exist_ok=True)

        # 4. Start Local HLS Loopback Proxy
        proxy = HLSLoopbackProxy(
            target_playlist_url=target_m3u8,
            referer=meta.get("page_url", "https://missav.ws/"),
            doh_url=self.state.settings["doh_url"],
            proxy=self.state.settings["proxy"] or None
        )
        self.current_proxy = proxy
        await proxy.start()

        loopback_playlist = f"http://127.0.0.1:{proxy.port}/playlist.m3u8"
        raw_title = meta.get("title", "")
        safe_title = re.sub(r'[\\/*?:"<>|]', "", raw_title)[:80].strip()
        actress_str = f" ({', '.join(meta.get('actresses', [])[:2])})" if meta.get("actresses") else ""
        clean_filename = f"[{code}] {safe_title}{actress_str}".strip()

        try:
            # 5. Execute Subprocess (N_m3u8DL-RE / FFmpeg) with stream parsing
            n_m3u8 = resolve_binary("N_m3u8DL-RE") or resolve_binary("n-m3u8dl-re")
            out_file = os.path.join(output_dir, f"{clean_filename}.mp4")

            if n_m3u8:
                cmd = [
                    n_m3u8,
                    loopback_playlist,
                    "--save-dir", output_dir,
                    "--save-name", clean_filename,
                    "--thread-count", str(self.state.settings["threads"]),
                    "--auto-select",
                    "--no-log",
                    "--check-segments-count=false",
                    "--binary-merge",
                ]
                ffmpeg_bin = resolve_binary("ffmpeg")
                if ffmpeg_bin:
                    cmd.extend(["--ffmpeg-binary-path", ffmpeg_bin, "--use-ffmpeg-concat-demuxer"])

                proc = await asyncio.create_subprocess_exec(
                    *cmd,
                    stdout=subprocess.PIPE,
                    stderr=subprocess.STDOUT
                )
                self.current_proc = proc

                async for line_str in read_process_lines(proc.stdout):
                    if self.stop_current_item:
                        try:
                            proc.kill()
                        except Exception:
                            pass
                        break

                    pct_match = re.search(r"(\d+\.?\d*)%", line_str)
                    speed_match = re.search(r"([\d.]+\s*(?:[M|K]B/s|[M|K]bps))", line_str, re.IGNORECASE)
                    size_match = re.search(r"([\d.]+\s*(?:GB|MB|KB))", line_str, re.IGNORECASE)

                    with self.state.lock:
                        if self.state.active_download:
                            if pct_match:
                                self.state.active_download["pct"] = float(pct_match.group(1))
                                item["progress"] = self.state.active_download["pct"]
                            if speed_match:
                                self.state.active_download["speed"] = speed_match.group(1)
                                item["speed"] = speed_match.group(1)
                            if size_match:
                                self.state.active_download["size"] = size_match.group(1)
                                item["size"] = size_match.group(1)
                            if self.state.is_paused:
                                self.state.active_download["speed"] = "[PAUSED]"

                await proc.wait()
            else:
                # Fallback to FFmpeg
                ff_bin = resolve_binary("ffmpeg")
                if not ff_bin:
                    raise RuntimeError("Neither N_m3u8DL-RE nor FFmpeg found.")

                out_part_file = f"{out_file[:-4] if out_file.lower().endswith('.mp4') else out_file}.part.mp4"
                if os.path.exists(out_part_file):
                    try:
                        os.remove(out_part_file)
                    except Exception:
                        pass

                cmd = [
                    ff_bin, "-y",
                    "-nostdin",
                    "-i", loopback_playlist,
                    "-c", "copy",
                    "-bsf:a", "aac_adtstoasc",
                    "-movflags", "+faststart",
                    "-f", "mp4",
                    "-progress", "pipe:2",
                    out_part_file
                ]
                proc = await asyncio.create_subprocess_exec(
                    *cmd,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.PIPE
                )
                self.current_proc = proc

                duration_sec = proxy.total_duration_sec or 7200.0
                async for line_str in read_process_lines(proc.stderr):
                    if self.stop_current_item:
                        try:
                            proc.kill()
                        except Exception:
                            pass
                        break

                    t_match = re.search(r"(?:out_time|time)=(\d+):(\d+):(\d+\.?\d*)", line_str)
                    s_match = re.search(r"speed=\s*([\d.]+x)", line_str)
                    sz_match = re.search(r"(?:total_size|size)=\s*(\d+)(?:KiB|kB|B)?", line_str)

                    with self.state.lock:
                        if self.state.active_download:
                            if t_match:
                                cur_sec = float(t_match.group(1)) * 3600 + float(t_match.group(2)) * 60 + float(t_match.group(3))
                                pct = min(99.0, (cur_sec / duration_sec) * 100.0) if duration_sec > 0 else 50.0
                                self.state.active_download["pct"] = pct
                                item["progress"] = pct
                            elif "progress=end" in line_str:
                                self.state.active_download["pct"] = 100.0
                                item["progress"] = 100.0

                            if s_match:
                                self.state.active_download["speed"] = s_match.group(1)
                                item["speed"] = s_match.group(1)
                            if sz_match:
                                val = float(sz_match.group(1))
                                if "total_size" in line_str or val > 10000000:
                                    sz_str = f"{val / (1024 * 1024):.1f} MB"
                                else:
                                    sz_str = f"{val / 1024:.1f} MB"
                                self.state.active_download["size"] = sz_str
                            if self.state.is_paused:
                                self.state.active_download["speed"] = "[PAUSED]"

                await proc.wait()
                if proc.returncode == 0 and os.path.exists(out_part_file) and os.path.getsize(out_part_file) > 1024 * 1024:
                    if os.path.exists(out_file):
                        try:
                            os.remove(out_file)
                        except Exception:
                            pass
                    os.rename(out_part_file, out_file)

            if self.stop_current_item:
                return

            # 6. Save Metadata & Cover Poster
            if self.state.settings["save_metadata"]:
                save_cover_and_nfo(meta, output_dir, clean_filename)

            # 7. Post actions
            if self.state.settings["open_when_done"] and os.path.exists(out_file):
                subprocess.Popen(f'explorer.exe /select,"{out_file}"', shell=True)

            if self.state.settings["play_when_done"] and os.path.exists(out_file):
                os.startfile(out_file)

        finally:
            self.current_proc = None
            self.current_proxy = None
            await proxy.stop()


# =============================================================================
# TUI LAYOUT & RENDER ENGINE
# =============================================================================

class MissAVTUI:
    def __init__(self, initial_query: str = "", default_output: str = "E:\\IDM\\Videos"):
        self.console = Console()
        self.layout = Layout()
        self.state = AppState(initial_query=initial_query, default_output=default_output)
        self.worker = WorkerPool(self.state)
        self.modal_active = False
        self.running = True

        self.setup_layout()

        # If initial query provided, start search immediately
        if initial_query:
            self.worker.start_search(initial_query)

    def setup_layout(self):
        self.layout.split(
            Layout(name="header", size=3),
            Layout(name="body"),
            Layout(name="footer", size=3)
        )
        self.setup_body()

    def setup_body(self):
        self.layout["body"]._children = []
        if self.state.active_pane == "settings":
            self.layout["body"].update(self.render_settings_pane())
        else:
            self.layout["body"].split_row(
                Layout(name="left_pane", ratio=1),
                Layout(name="right_pane", ratio=1)
            )
            self.layout["right_pane"].split(
                Layout(name="details", ratio=5),
                Layout(name="download_monitor", ratio=4)
            )

    def render_header(self) -> Panel:
        with self.state.lock:
            q_count = len(self.state.queue)
            completed_count = sum(1 for x in self.state.queue if x["status"] == "Completed")
            is_dl = self.state.is_downloading
            is_paused = self.state.is_paused
            out_dir = self.state.settings["output_dir"]
            res = self.state.settings["resolution"]
            active = self.state.active_pane

        # Build Interactive Tab Indicators
        tabs = [
            ("search", "1 Discovery", ICONS["search"]),
            ("details", "2 Inspector", ICONS["eye"]),
            ("queue", f"3 Queue ({completed_count}/{q_count})", ICONS["download"]),
            ("settings", "4 Settings", ICONS["settings"]),
        ]

        tab_badges = []
        for pane_key, label, icon in tabs:
            if active == pane_key:
                tab_badges.append(f"[bold black on {THEME['teal']}] ● {icon} {label} [/]")
            else:
                tab_badges.append(f"[dim {THEME['subtext0']}]  {icon} {label}  [/]")

        tab_str = " ".join(tab_badges)

        status_badge = ""
        if is_dl and is_paused:
            status_badge = f"[bold yellow]{ICONS['pause']} PAUSED[/]"
        elif is_dl:
            status_badge = f"[bold green]{ICONS['download']} DOWNLOADING[/]"
        else:
            status_badge = f"[dim {THEME['subtext0']}]IDLE[/]"

        grid = Table.grid(expand=True)
        grid.add_column(justify="left", ratio=3)
        grid.add_column(justify="right", ratio=4)

        title = f"[bold {THEME['teal']}]{ICONS['brand']} MissAV Acquisition[/] [dim]• EXVS 3.0[/]  {tab_str}"
        right_info = f"{status_badge}  [{THEME['peach']}]{ICONS['folder']} {out_dir}[/]  [{THEME['sky']}]{res.upper()}[/]"

        grid.add_row(title, right_info)

        return Panel(
            grid,
            border_style=THEME["surface0"],
            box=box.ROUNDED,
            padding=(0, 1)
        )

    def render_left_pane(self) -> Panel:
        with self.state.lock:
            active_pane = self.state.active_pane
            results = list(self.state.search_results)
            cursor_idx = self.state.selected_result_idx
            is_searching = self.state.is_searching
            query = self.state.search_query
            queue = list(self.state.queue)

        is_focused = (active_pane == "search")
        border_color = THEME["teal"] if is_focused else THEME["surface0"]

        table = Table(box=None, expand=True, show_header=True, padding=(0, 1))
        table.add_column("State", width=6, justify="center", no_wrap=True)
        table.add_column("Code", width=18, style="bold", no_wrap=True)
        table.add_column("Title / Actress", ratio=1, no_wrap=True)

        if is_searching:
            spinner_chars = ["⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏"]
            spin = spinner_chars[int(time.time() * 10) % len(spinner_chars)]
            table.add_row("", f"[{THEME['yellow']}]{spin} Searching[/]", f"[{THEME['subtext0']}]Harvesting MissAV across all pages via DoH...[/]")
        elif not results:
            table.add_row("", f"[{THEME['overlay0']}]No Results[/]", f"[{THEME['subtext0']}]Press [bold {THEME['blue']}]S[/] to search actress/code or [bold {THEME['blue']}]C[/] from clipboard[/]")
        else:
            visible_count = 14
            start_idx = max(0, min(cursor_idx - 6, len(results) - visible_count))
            end_idx = min(len(results), start_idx + visible_count)

            for i in range(start_idx, end_idx):
                item = results[i]
                code = item.get("code", "UNKNOWN")
                title = item.get("title", "")

                # Status icon
                q_item = next((q for q in queue if q.get("code", "").upper() == code.upper()), None)
                if q_item:
                    st = q_item.get("status")
                    if st == "Downloading":
                        state_icon = f"[bold cyan]{ICONS['download']}[/]"
                    elif st == "Paused":
                        state_icon = f"[bold yellow]{ICONS['pause']}[/]"
                    elif st == "Completed":
                        state_icon = f"[bold green]{ICONS['completed']}[/]"
                    elif st == "Failed":
                        state_icon = f"[bold red]{ICONS['failed']}[/]"
                    elif st == "Stopped":
                        state_icon = f"[bold magenta]{ICONS['stopped']}[/]"
                    else:
                        state_icon = f"[bold green]{ICONS['checked']}[/]"
                else:
                    state_icon = f"[dim]{ICONS['unchecked']}[/]"

                if i == cursor_idx:
                    row_bg = THEME["surface1"] if is_focused else THEME["surface0"]
                    code_cell = f"[{THEME['text']}]{ICONS['cursor']} {code}[/]"
                    title_cell = f"[{THEME['text']}]{title}[/]"
                    table.add_row(state_icon, code_cell, title_cell, style=f"on {row_bg}")
                else:
                    code_cell = f"  [{THEME['blue']}]{code}[/]"
                    title_cell = f"[{THEME['subtext0']}]{title}[/]"
                    table.add_row(state_icon, code_cell, title_cell)

        active_tag = f" [bold {THEME['teal']}][● ACTIVE][/]" if is_focused else ""
        if query:
            pane_title = f"[bold {THEME['blue']}]{ICONS['search']} Discovery: \"{query}\"[/] [bold green]({len(results)} videos)[/]{active_tag}"
        else:
            pane_title = f"[bold {THEME['blue']}]{ICONS['search']} Discovery List[/] [dim]({len(results)} videos)[/]{active_tag}"

        return Panel(
            table,
            title=pane_title,
            border_style=border_color,
            box=box.ROUNDED,
            padding=(0, 1)
        )

    def render_details(self) -> Panel:
        item = self.state.get_selected_item()
        with self.state.lock:
            active_pane = self.state.active_pane
            is_fetching = self.state.is_fetching_meta
            cache = self.state.metadata_cache

        is_focused = (active_pane == "details")
        border_color = THEME["teal"] if is_focused else THEME["surface0"]
        active_tag = f" [bold {THEME['teal']}][● ACTIVE][/]" if is_focused else ""

        if not item:
            content = Align.center(f"\n[{THEME['subtext0']}]No video selected.\nUse Up/Down arrows to inspect videos.[/]")
            return Panel(content, title=f"[bold {THEME['mauve']}]{ICONS['brand']} Media Inspector[/]{active_tag}", border_style=border_color, box=box.ROUNDED)

        code = item.get("code", "UNKNOWN")
        meta = cache.get(code.upper(), {})

        meta_table = Table.grid(padding=(0, 2))
        meta_table.add_column(style=f"bold {THEME['teal']}", justify="right", width=14)
        meta_table.add_column(style=THEME["text"])

        meta_table.add_row("Code", f"[bold bright_cyan]{code}[/]")
        meta_table.add_row("Title", f"[bold white]{meta.get('title') or item.get('title', 'N/A')}[/]")

        actresses = meta.get("actresses", [])
        if actresses:
            actress_badges = "  ".join([f"[bold {THEME['mauve']}]{ICONS['actress']} {a}[/]" for a in actresses])
            meta_table.add_row("Cast", actress_badges)
        elif is_fetching:
            meta_table.add_row("Cast", f"[{THEME['yellow']}]Resolving cast details...[/]")
        else:
            meta_table.add_row("Cast", "[dim]N/A[/]")

        variants = meta.get("stream_variants", {})
        if variants:
            res_str = "  ".join([f"[bold {THEME['green']}]{r}[/]" for r in sorted(variants.keys())])
            meta_table.add_row("Quality", res_str)
        else:
            meta_table.add_row("Quality", f"[{THEME['sky']}]{self.state.settings['resolution'].upper()} (Auto)[/]")

        meta_table.add_row("Page URL", f"[dim {THEME['subtext0']}]{meta.get('page_url') or item.get('url', '')}[/]")
        meta_table.add_row("Cover Art", f"[{THEME['yellow']}]Press [bold]V[/] to view high-res cover art in Windows Viewer[/]")

        return Panel(
            meta_table,
            title=f"[bold {THEME['mauve']}]{ICONS['brand']} [{code}] Media Inspector[/]{active_tag}",
            border_style=border_color,
            box=box.ROUNDED,
            padding=(1, 2)
        )

    def render_download_monitor(self) -> Panel:
        with self.state.lock:
            active_dl = self.state.active_download
            is_dl = self.state.is_downloading
            is_paused = self.state.is_paused
            queue = list(self.state.queue)
            cursor_idx = self.state.selected_queue_idx
            active_pane = self.state.active_pane

        is_focused = (active_pane == "queue")
        border_color = THEME["teal"] if is_focused else THEME["surface0"]
        active_tag = f" [bold {THEME['teal']}][● ACTIVE][/]" if is_focused else ""

        grid = Table.grid(expand=True)
        grid.add_column(ratio=1)

        # 1. Live Progress Bar if actively downloading or paused
        if is_dl and active_dl:
            code = active_dl.get("code", "")
            pct = active_dl.get("pct", 0.0)
            speed = active_dl.get("speed", "--")
            size = active_dl.get("size", "--")

            if is_paused:
                status_icon = f"[bold yellow]{ICONS['pause']} PAUSED[/]"
                bar_color = "yellow"
            else:
                status_icon = f"[bold green]{ICONS['download']} DOWNLOADING[/]"
                bar_color = "green"

            header_text = f"{status_icon} [bold cyan][{code}][/] • Speed: [bold]{speed}[/] • Size: [dim]{size}[/]"
            grid.add_row(header_text)

            bar_width = 38
            completed_chars = int((pct / 100.0) * bar_width)
            remaining_chars = max(0, bar_width - completed_chars)
            bar_visual = f"[bold {bar_color}]{'━' * completed_chars}[/][dim {THEME['surface1']}]{'━' * remaining_chars}[/]"
            grid.add_row(f"{bar_visual}  [bold white]{pct:>5.1f}%[/]\n")

        # 2. Queue Items Table
        table = Table(box=None, expand=True, show_header=True, padding=(0, 1))
        table.add_column("Status", width=14, no_wrap=True)
        table.add_column("Code", width=18, no_wrap=True)
        table.add_column("Title", ratio=1, no_wrap=True)

        if not queue:
            table.add_row(f"[{THEME['subtext0']}]Idle[/]", "", f"[{THEME['subtext0']}]Queue is empty. Select videos in Discovery and press [bold {THEME['blue']}]Space[/] to enqueue.[/]")
        else:
            # Windowed display around selected_queue_idx
            max_show = 6
            start_q = max(0, min(cursor_idx - 2, len(queue) - max_show))
            end_q = min(len(queue), start_q + max_show)

            for i in range(start_q, end_q):
                q = queue[i]
                st = q["status"]
                c = q["code"]
                title = q.get("title", "")

                if st == "Completed":
                    st_badge = f"[bold green]{ICONS['completed']} Done[/]"
                elif st == "Failed":
                    st_badge = f"[bold red]{ICONS['failed']} Error[/]"
                elif st == "Downloading":
                    st_badge = f"[bold cyan]{ICONS['download']} Active[/]"
                elif st == "Paused":
                    st_badge = f"[bold yellow]{ICONS['pause']} Paused[/]"
                elif st == "Stopped":
                    st_badge = f"[bold magenta]{ICONS['stopped']} Stopped[/]"
                else:
                    st_badge = f"[{THEME['yellow']}]{ICONS['pending']} Pending[/]"

                if i == cursor_idx and is_focused:
                    row_bg = THEME["surface1"]
                    code_cell = f"[{THEME['text']}]{ICONS['cursor']} {c}[/]"
                    title_cell = f"[{THEME['text']}]{title}[/]"
                    table.add_row(st_badge, code_cell, title_cell, style=f"on {row_bg}")
                elif i == cursor_idx:
                    row_bg = THEME["surface0"]
                    code_cell = f"[{THEME['teal']}]{ICONS['cursor']} {c}[/]"
                    title_cell = f"[{THEME['text']}]{title}[/]"
                    table.add_row(st_badge, code_cell, title_cell, style=f"on {row_bg}")
                else:
                    code_cell = f"  [{THEME['blue']}]{c}[/]"
                    title_cell = f"[{THEME['subtext0']}]{title}[/]"
                    table.add_row(st_badge, code_cell, title_cell)

        grid.add_row(table)

        return Panel(
            grid,
            title=f"[bold {THEME['green']}]{ICONS['download']} Acquisition Monitor & Queue ({len(queue)} items)[/]{active_tag}",
            border_style=border_color,
            box=box.ROUNDED,
            padding=(0, 1)
        )

    def render_settings_pane(self) -> Panel:
        with self.state.lock:
            settings = dict(self.state.settings)
            active_pane = self.state.active_pane

        is_focused = (active_pane == "settings")
        border_color = THEME["teal"] if is_focused else THEME["surface0"]

        table = Table.grid(padding=(1, 2))
        table.add_column(style=f"bold {THEME['teal']}", justify="right", width=24)
        table.add_column(style=THEME["text"])

        table.add_row(
            "[1 / E] Storage Path",
            f"[bold {THEME['peach']}]{settings['output_dir']}[/]  [dim](Press [bold]1[/] or [bold]E[/] to edit / paste)[/]"
        )
        table.add_row(
            "[2 / R] Resolution Quality",
            f"[bold {THEME['sky']}]{settings['resolution'].upper()}[/]  [dim](Press [bold]2[/] or [bold]R[/] to cycle BEST/1080P/720P/480P)[/]"
        )
        table.add_row(
            "[3 / T] Concurrency Threads",
            f"[bold {THEME['blue']}]{settings['threads']}[/]  [dim](Press [bold]3[/] or [bold]T[/] to cycle 8/16/32)[/]"
        )
        table.add_row(
            "[4] Actress Subfolders",
            f"[bold green]{'ENABLED' if settings['folder_by_actress'] else 'DISABLED'}[/]  [dim](Press [bold]4[/] to toggle)[/]"
        )
        table.add_row(
            "[5] Save Metadata & NFO",
            f"[bold green]{'ENABLED' if settings['save_metadata'] else 'DISABLED'}[/]  [dim](Press [bold]5[/] to toggle)[/]"
        )
        table.add_row(
            "[6] Explorer on Complete",
            f"[bold green]{'ENABLED' if settings['open_when_done'] else 'DISABLED'}[/]  [dim](Press [bold]6[/] to toggle)[/]"
        )
        table.add_row(
            "[7] Auto-Play on Complete",
            f"[bold green]{'ENABLED' if settings['play_when_done'] else 'DISABLED'}[/]  [dim](Press [bold]7[/] to toggle)[/]"
        )

        footer_hint = (
            f"\n[dim]All settings are persistently saved to: [/][bold white]{CONFIG_FILE}[/]\n"
            f"[dim]Press [bold white]Tab[/] or [bold white]1-3[/] to return to Acquisition Dashboard.[/]"
        )

        container = Table.grid(expand=True)
        container.add_column(ratio=1)
        container.add_row(table)
        container.add_row(footer_hint)

        return Panel(
            container,
            title=f"[bold {THEME['teal']}]{ICONS['settings']} EmptyX Downloader & Specialist Configuration [● ACTIVE][/]",
            border_style=border_color,
            box=box.ROUNDED,
            padding=(1, 2)
        )

    def render_footer(self) -> Panel:
        with self.state.lock:
            status_text = self.state.status_msg
            status_type = self.state.status_type
            active_pane = self.state.active_pane

        if active_pane == "search":
            shortcuts = [
                (f"[{THEME['green']}][Enter][/]", "Download"),
                (f"[{THEME['blue']}][Space][/]", "Enqueue"),
                (f"[{THEME['blue']}][A][/]", "All"),
                (f"[{THEME['blue']}][S][/]", "Search"),
                (f"[{THEME['blue']}][C][/]", "Clip"),
                (f"[{THEME['teal']}][Tab/1-4][/]", "Panes"),
                (f"[{THEME['red']}][Q][/]", "Quit"),
            ]
        elif active_pane == "queue":
            shortcuts = [
                (f"[{THEME['yellow']}][Space/P][/]", "Pause/Resume"),
                (f"[{THEME['red']}][S/K][/]", "Stop"),
                (f"[{THEME['red']}][X/Del][/]", "Remove"),
                (f"[{THEME['blue']}][C][/]", "Clear Done"),
                (f"[{THEME['green']}][D][/]", "Run Queue"),
                (f"[{THEME['teal']}][Tab/1-4][/]", "Panes"),
                (f"[{THEME['red']}][Q][/]", "Quit"),
            ]
        elif active_pane == "details":
            shortcuts = [
                (f"[{THEME['mauve']}][V][/]", "Full Poster"),
                (f"[{THEME['green']}][Enter][/]", "Download"),
                (f"[{THEME['blue']}][Space][/]", "Enqueue"),
                (f"[{THEME['teal']}][Tab/1-4][/]", "Panes"),
                (f"[{THEME['red']}][Q][/]", "Quit"),
            ]
        elif active_pane == "settings":
            shortcuts = [
                (f"[{THEME['peach']}][1/E][/]", "Storage Path"),
                (f"[{THEME['sky']}][2/R][/]", "Resolution"),
                (f"[{THEME['blue']}][3/T][/]", "Threads"),
                (f"[{THEME['green']}][4-7][/]", "Toggles"),
                (f"[{THEME['teal']}][Tab/1-4][/]", "Panes"),
                (f"[{THEME['red']}][Q][/]", "Quit"),
            ]
        else:
            shortcuts = [
                (f"[{THEME['teal']}][Tab/1-4][/]", "Panes"),
                (f"[{THEME['red']}][Q][/]", "Quit"),
            ]

        shortcut_str = " ".join([f"{key} [{THEME['subtext0']}]{desc}[/]" for key, desc in shortcuts])

        if status_type == "success":
            status_style = f"bold {THEME['green']}"
            icon = ICONS["completed"]
        elif status_type == "error":
            status_style = f"bold {THEME['red']}"
            icon = ICONS["failed"]
        elif status_type == "warning":
            status_style = f"bold {THEME['yellow']}"
            icon = ICONS["pause"]
        else:
            status_style = THEME["text"]
            icon = ICONS["star"]

        grid = Table.grid(expand=True)
        grid.add_column(justify="left", ratio=3)
        grid.add_column(justify="right", ratio=2)
        grid.add_row(shortcut_str, f"[{status_style}]{icon} {status_text}[/]")

        return Panel(
            grid,
            border_style=THEME["surface0"],
            box=box.ROUNDED,
            padding=(0, 1)
        )

    def render_modal(self) -> Optional[Align]:
        with self.state.lock:
            modal_type = self.state.modal_open
            buf = self.state.modal_input_buffer
            settings = dict(self.state.settings)

        if not modal_type:
            return None

        if modal_type == "search":
            title = f"{ICONS['search']} Search MissAV (Actress / JAV Code / Keyword)"
            cursor = "█"
            display_buf = buf if buf else ""
            body = (
                f"[bold white]Type actress name, movie code, or keyword:[/]\n\n"
                f"  [bold {THEME['teal']}]Query:[/]  [bold white on {THEME['surface1']}]  {display_buf}  [/][bold cyan]{cursor}[/]\n\n"
                f"[dim]• Press [bold white]Enter[/] to harvest all pages (up to 70+ videos)\n"
                f"• Press [bold white]ESC[/] to cancel[/]"
            )
            width = 74

        elif modal_type == "settings_path":
            title = f"{ICONS['folder']} Configure Download Storage Directory"
            cursor = "█"
            display_buf = buf if buf else ""
            body = (
                f"[bold white]Enter new target download directory:[/]\n\n"
                f"  [bold {THEME['teal']}]Path:[/]  [bold white on {THEME['surface1']}]  {display_buf}  [/][bold cyan]{cursor}[/]\n\n"
                f"[dim]• Press [bold white]Enter[/] to save • [bold white]Ctrl+V / Shift+Ins[/] to paste\n"
                f"• Press [bold white]ESC[/] to cancel[/]"
            )
            width = 78

        elif modal_type == "direct_code":
            title = f"{ICONS['brand']} Direct JAV Code / URL"
            cursor = "█"
            display_buf = buf if buf else ""
            body = (
                f"[bold white]Enter JAV Code (e.g. SSIS-123) or MissAV URL:[/]\n\n"
                f"  [bold {THEME['teal']}]Target:[/]  [bold white on {THEME['surface1']}]  {display_buf}  [/][bold cyan]{cursor}[/]\n\n"
                f"[dim]• Press [bold white]Enter[/] to add to queue • [bold white]ESC[/] to cancel[/]"
            )
            width = 74

        elif modal_type == "help":
            title = "󰋖 MissAV Downloader Navigation & Help"
            body = (
                "[bold cyan]Navigation:[/] [bold]Tab / Shift-Tab[/] cycle panes, [bold]1-4[/] direct jump\n"
                "[bold cyan]Discovery:[/]  [bold]S[/] Search, [bold]C[/] Paste from Clipboard, [bold]A[/] Select All\n"
                "[bold cyan]Inspection:[/] [bold]V[/] Open High-Res Poster in Viewer\n"
                "[bold cyan]Queue:[/]      [bold]Space/P[/] Pause/Resume, [bold]S[/] Stop, [bold]X/Del[/] Remove, [bold]D[/] Run Queue\n"
                "[bold cyan]Settings:[/]   [bold]1/E[/] Path, [bold]2/R[/] Quality, [bold]3/T[/] Threads, [bold]4-7[/] Toggles\n"
            )
            width = 74
        else:
            return None

        panel = Panel(
            body,
            title=f"[bold {THEME['teal']}]{title}[/]",
            border_style=THEME["teal"],
            box=box.DOUBLE,
            width=width,
            padding=(1, 2)
        )
        return Align.center(panel, vertical="middle")

    def run(self):
        with Live(self.layout, console=self.console, screen=True, refresh_per_second=10) as live:
            while self.running:
                # 1. Update Layout
                self.layout["header"].update(self.render_header())

                modal = self.render_modal()
                if modal:
                    if not self.modal_active:
                        self.modal_active = True
                        self.layout["body"]._children = []
                    self.layout["body"].update(modal)
                else:
                    if self.modal_active:
                        self.modal_active = False
                        self.setup_body()

                    if self.state.active_pane == "settings":
                        self.layout["body"].update(self.render_settings_pane())
                    else:
                        if len(self.layout["body"]._children) != 2:
                            self.setup_body()
                        self.layout["left_pane"].update(self.render_left_pane())
                        self.layout["right_pane"]["details"].update(self.render_details())
                        self.layout["right_pane"]["download_monitor"].update(self.render_download_monitor())

                self.layout["footer"].update(self.render_footer())
                live.refresh()

                # 2. Check Keyboard Input (Low CPU, responsive 20ms check)
                for _ in range(4):
                    if msvcrt.kbhit():
                        ch = msvcrt.getch()
                        self.handle_input(ch)
                        break
                    time.sleep(0.02)

    def handle_input(self, ch: bytes):
        # 1. Handle Modal Input
        if self.state.modal_open:
            if ch == KEYS["ESC"]:
                with self.state.lock:
                    self.state.modal_open = None
                    self.state.status_msg = "Modal closed"
                    self.state.status_type = "info"
                return

            if self.state.modal_open in ["search", "direct_code", "settings_path"]:
                if ch == KEYS["ENTER"]:
                    buf = self.state.modal_input_buffer.strip()
                    m_type = self.state.modal_open
                    with self.state.lock:
                        self.state.modal_open = None
                        self.state.modal_input_buffer = ""

                    if m_type == "search" and buf:
                        self.state.search_query = buf
                        self.worker.start_search(buf)
                    elif m_type == "direct_code" and buf:
                        self.state.toggle_queue_item({"code": buf, "title": buf})
                        self.worker.fetch_metadata_async(buf)
                    elif m_type == "settings_path" and buf:
                        clean_path = os.path.abspath(buf)
                        self.state.settings["output_dir"] = clean_path
                        save_persistent_config(self.state.settings)
                        self.state.status_msg = f"Target storage path set to: {clean_path}"
                        self.state.status_type = "success"

                elif ch == KEYS["BACKSPACE"]:
                    with self.state.lock:
                        self.state.modal_input_buffer = self.state.modal_input_buffer[:-1]
                elif ch == b'\x16':  # Ctrl+V paste
                    clip_text = get_windows_clipboard()
                    if clip_text:
                        with self.state.lock:
                            self.state.modal_input_buffer += clip_text
                elif ch.isascii() and ch not in [b'\t', b'\r', b'\n']:
                    try:
                        with self.state.lock:
                            self.state.modal_input_buffer += ch.decode("utf-8")
                    except Exception:
                        pass
                return

            elif self.state.modal_open == "help":
                if ch in [KEYS["ESC"], KEYS["ENTER"], b'q', b'Q']:
                    self.state.modal_open = None
                return

        # 2. Handle Multi-byte Keys (Arrows, PageUp, PageDown)
        if ch in [b'\x00', b'\xe0']:
            ch = msvcrt.getch()
            active_pane = self.state.active_pane

            if active_pane == "queue":
                with self.state.lock:
                    q_len = len(self.state.queue)
                    if ch == KEYS["UP"] and self.state.selected_queue_idx > 0:
                        self.state.selected_queue_idx -= 1
                    elif ch == KEYS["DOWN"] and self.state.selected_queue_idx < q_len - 1:
                        self.state.selected_queue_idx += 1
                    elif ch == KEYS["PAGE_UP"]:
                        self.state.selected_queue_idx = max(0, self.state.selected_queue_idx - 5)
                    elif ch == KEYS["PAGE_DOWN"]:
                        self.state.selected_queue_idx = min(max(0, q_len - 1), self.state.selected_queue_idx + 5)
                    if self.state.queue:
                        selected_q = self.state.queue[self.state.selected_queue_idx]
                        self.worker.fetch_metadata_async(selected_q["code"])
                return

            # Default: navigate discovery search results
            if ch == KEYS["UP"]:
                with self.state.lock:
                    if self.state.search_results and self.state.selected_result_idx > 0:
                        self.state.selected_result_idx -= 1
                        selected = self.state.search_results[self.state.selected_result_idx]
                        self.worker.fetch_metadata_async(selected["code"])
            elif ch == KEYS["DOWN"]:
                with self.state.lock:
                    if self.state.search_results and self.state.selected_result_idx < len(self.state.search_results) - 1:
                        self.state.selected_result_idx += 1
                        selected = self.state.search_results[self.state.selected_result_idx]
                        self.worker.fetch_metadata_async(selected["code"])
            elif ch == KEYS["PAGE_UP"]:
                with self.state.lock:
                    self.state.selected_result_idx = max(0, self.state.selected_result_idx - 10)
            elif ch == KEYS["PAGE_DOWN"]:
                with self.state.lock:
                    if self.state.search_results:
                        self.state.selected_result_idx = min(len(self.state.search_results) - 1, self.state.selected_result_idx + 10)
            return

        # 3. Direct Tab & Pane Jump Hotkeys
        if ch == KEYS["TAB"]:
            self.state.cycle_pane(forward=True)
            self.setup_body()
            return
        elif ch == b'1':
            self.state.set_pane("search")
            self.setup_body()
            return
        elif ch == b'2':
            self.state.set_pane("details")
            self.setup_body()
            return
        elif ch == b'3':
            self.state.set_pane("queue")
            self.setup_body()
            return
        elif ch == b'4':
            self.state.set_pane("settings")
            self.setup_body()
            return

        # 4. Handle Standard Hotkeys
        if ch in [b'q', b'Q']:
            self.running = False
            self.worker.stop_requested = True
            return

        elif ch == KEYS["ESC"]:
            if self.state.active_pane == "settings":
                self.state.set_pane("search")
                self.setup_body()
            else:
                self.running = False
                self.worker.stop_requested = True
            return

        # Settings Configuration Hotkeys
        if self.state.active_pane == "settings":
            if ch in [b'e', b'E', b'1']:
                with self.state.lock:
                    self.state.modal_open = "settings_path"
                    self.state.modal_input_buffer = self.state.settings["output_dir"]
            elif ch in [b'r', b'R', b'2']:
                res_opts = ["best", "1080p", "720p", "480p"]
                cur_idx = res_opts.index(self.state.settings["resolution"]) if self.state.settings["resolution"] in res_opts else 0
                self.state.settings["resolution"] = res_opts[(cur_idx + 1) % len(res_opts)]
                save_persistent_config(self.state.settings)
                self.state.status_msg = f"Acquisition quality set to {self.state.settings['resolution'].upper()}"
                self.state.status_type = "success"
            elif ch in [b't', b'T', b'3']:
                th_opts = [8, 16, 32]
                cur_idx = th_opts.index(self.state.settings["threads"]) if self.state.settings["threads"] in th_opts else 1
                self.state.settings["threads"] = th_opts[(cur_idx + 1) % len(th_opts)]
                save_persistent_config(self.state.settings)
                self.state.status_msg = f"Concurrency threads set to {self.state.settings['threads']}"
                self.state.status_type = "success"
            elif ch == b'4':
                self.state.settings["folder_by_actress"] = not self.state.settings["folder_by_actress"]
                save_persistent_config(self.state.settings)
            elif ch == b'5':
                self.state.settings["save_metadata"] = not self.state.settings["save_metadata"]
                save_persistent_config(self.state.settings)
            elif ch == b'6':
                self.state.settings["open_when_done"] = not self.state.settings["open_when_done"]
                save_persistent_config(self.state.settings)
            elif ch == b'7':
                self.state.settings["play_when_done"] = not self.state.settings["play_when_done"]
                save_persistent_config(self.state.settings)
            return

        # Queue Management Hotkeys
        if self.state.active_pane == "queue":
            if ch == KEYS["SPACE"] or ch in [b'p', b'P']:
                # Toggle Pause / Resume
                if self.state.is_paused:
                    self.worker.resume_active_download()
                else:
                    self.worker.pause_active_download()
                return

            elif ch in [b's', b'S', b'k', b'K']:
                # Stop / Cancel Active Download
                self.worker.stop_active_download()
                return

            elif ch in [b'x', b'X', KEYS["DELETE"]]:
                # Remove selected item from queue
                self.state.remove_queue_item()
                return

            elif ch in [b'c', b'C']:
                # Clear Completed / Failed / Stopped items
                self.state.clear_completed_queue()
                return

            elif ch in [b'd', b'D']:
                # Run queue
                self.worker.start_queue_worker()
                self.state.status_msg = "Starting acquisition of queued videos..."
                self.state.status_type = "info"
                return

            elif ch == KEYS["ENTER"]:
                # Inspect selected queue item in Media Inspector
                selected = self.state.get_selected_item()
                if selected and selected.get("code"):
                    self.worker.fetch_metadata_async(selected["code"])
                    self.state.set_pane("details")
                    self.setup_body()
                return

        # Discovery & Media Inspector Hotkeys
        if ch == KEYS["SPACE"]:
            selected = self.state.get_selected_item()
            if selected:
                self.state.toggle_queue_item(selected)

        elif ch in [b'a', b'A']:
            self.state.toggle_all_queue()

        elif ch == KEYS["ENTER"]:
            selected = self.state.get_selected_item()
            if selected:
                code = selected.get("code")
                if code:
                    self.state.toggle_queue_item(selected, force_add=True)
                    self.worker.start_queue_worker()
                    self.state.status_msg = f"Started acquisition of [{code}]!"
                    self.state.status_type = "success"

        elif ch in [b's', b'S']:
            with self.state.lock:
                self.state.modal_open = "search"
                self.state.modal_input_buffer = ""

        elif ch in [b'c', b'C']:
            # Auto detect from Windows Clipboard
            clip_text = get_windows_clipboard()
            if clip_text:
                matches = re.findall(r'([a-zA-Z0-9]+-[a-zA-Z0-9]+|https?://[^\s]+missav[^\s]+)', clip_text)
                if matches:
                    detected = matches[0]
                    clean_code = (detected.rstrip("/").split("/")[-1]).upper()
                    self.state.toggle_queue_item({"code": clean_code, "title": f"Clipboard: {clean_code}"})
                    self.worker.fetch_metadata_async(clean_code)
                else:
                    self.state.status_msg = "No JAV code or MissAV URL found in clipboard"
                    self.state.status_type = "warning"
            else:
                self.state.status_msg = "Clipboard is empty"
                self.state.status_type = "warning"

        elif ch in [b'd', b'D']:
            # Start queue downloading
            if not self.state.queue:
                self.state.status_msg = "Queue is empty. Select items and press Space first."
                self.state.status_type = "warning"
            else:
                self.worker.start_queue_worker()
                self.state.status_msg = "Starting acquisition of queued videos..."
                self.state.status_type = "info"

        elif ch in [b'p', b'P']:
            self.state.set_pane("settings")
            self.setup_body()

        elif ch in [b'h', b'H', b'?']:
            with self.state.lock:
                self.state.modal_open = "help"

        elif ch in [b'v', b'V']:
            # View High-Res Poster
            selected = self.state.get_selected_item()
            if selected:
                code = selected.get("code", "").upper()
                meta = self.state.metadata_cache.get(code)
                if meta and meta.get("cover_url"):
                    cover_url = meta["cover_url"]
                    self.state.status_msg = f"Opening poster for [{code}]..."
                    threading.Thread(target=lambda: os.system(f'start "" "{cover_url}"'), daemon=True).start()
                else:
                    self.state.status_msg = f"Poster URL not resolved yet for [{code}]. Press Enter first."
                    self.state.status_type = "warning"


# =============================================================================
# CLI ENTRYPOINT & HEADLESS TEST HARNESS
# =============================================================================

def main():
    parser = argparse.ArgumentParser(description="EmptyX MissAV Downloader Interactive TUI")
    parser.add_argument("-s", "--search", default="", help="Initial search query to populate on launch")
    parser.add_argument("-o", "--output-dir", default="E:\\IDM\\Videos", help="Default target output directory")
    parser.add_argument("-r", "--resolution", default="best", choices=["best", "1080p", "720p", "480p"], help="Default resolution")
    parser.add_argument("--test-headless", action="store_true", help="Verification mode: renders all panes and exits 0")

    args = parser.parse_args()

    app = MissAVTUI(initial_query=args.search, default_output=args.output_dir)
    if args.resolution != "best":
        app.state.settings["resolution"] = args.resolution

    if args.test_headless:
        print("[TEST] Running MissAV TUI Headless Verification...")

        # 1. Render Default View (Search focused)
        app.layout["header"].update(app.render_header())
        app.layout["left_pane"].update(app.render_left_pane())
        app.layout["right_pane"]["details"].update(app.render_details())
        app.layout["right_pane"]["download_monitor"].update(app.render_download_monitor())
        app.layout["footer"].update(app.render_footer())
        print("[TEST] Pane 1 (Discovery) rendered successfully.")

        # 2. Test Multi-Pane Navigation (Tab cycling)
        app.state.cycle_pane(forward=True)
        assert app.state.active_pane == "details", f"Expected details pane, got {app.state.active_pane}"
        app.layout["right_pane"]["details"].update(app.render_details())
        print("[TEST] Pane 2 (Inspector) rendered successfully.")

        app.state.cycle_pane(forward=True)
        assert app.state.active_pane == "queue", f"Expected queue pane, got {app.state.active_pane}"
        app.layout["right_pane"]["download_monitor"].update(app.render_download_monitor())
        print("[TEST] Pane 3 (Queue Monitor) rendered successfully.")

        app.state.cycle_pane(forward=True)
        assert app.state.active_pane == "settings", f"Expected settings pane, got {app.state.active_pane}"
        app.setup_body()
        app.layout["body"].update(app.render_settings_pane())
        print("[TEST] Pane 4 (Settings) rendered successfully.")

        # 3. Direct Jump hotkeys
        app.state.set_pane("search")
        assert app.state.active_pane == "search"
        app.setup_body()

        # 4. Test Queue Management (Enqueue, Pause simulation, Stop simulation, Remove, Clear)
        app.state.search_results = [
            {"code": "IPX-001", "title": "Test Video One"},
            {"code": "SSIS-002", "title": "Test Video Two"}
        ]
        app.state.toggle_all_queue()
        assert len(app.state.queue) == 2, f"Expected 2 queue items, got {len(app.state.queue)}"

        # Select & remove item
        app.state.set_pane("queue")
        app.state.selected_queue_idx = 0
        app.state.remove_queue_item()
        assert len(app.state.queue) == 1, f"Expected 1 queue item after remove, got {len(app.state.queue)}"

        # Simulate pause & stop
        item = app.state.queue[0]
        item["status"] = "Paused"
        app.state.is_paused = True
        app.state.active_download = {"code": item["code"], "pct": 45.0, "speed": "--", "size": "500 MB"}
        app.layout["right_pane"]["download_monitor"].update(app.render_download_monitor())

        item["status"] = "Stopped"
        app.state.clear_completed_queue()
        assert len(app.state.queue) == 0, "Clear completed should remove stopped item"

        # 5. Test Media Inspector Detail Rendering
        app.state.search_results = [{"code": "TEST-001", "title": "Test Title"}]
        app.state.selected_result_idx = 0
        app.layout["right_pane"]["details"].update(app.render_details())
        print("[TEST] Clean Media Inspector detail view verified.")

        # 6. Test Modals
        app.state.modal_open = "settings_path"
        app.state.modal_input_buffer = "D:\\Media\\JAV"
        modal = app.render_modal()
        assert modal is not None, "Modal should render"
        app.state.modal_open = None

        # 7. Test Persistent Settings
        test_settings = dict(app.state.settings)
        test_settings["resolution"] = "1080p"
        save_persistent_config(test_settings)
        reloaded = load_persistent_config()
        assert reloaded.get("JAVPreferredQuality") == "1080p", "Persistent config save/load failed"

        print("HEADLESS_VERIFICATION_SUCCESS")
        sys.exit(0)

    try:
        app.run()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
