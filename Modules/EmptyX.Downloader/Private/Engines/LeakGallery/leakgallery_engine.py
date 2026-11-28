#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
leakgallery_engine.py :: Specialist Engine for LeakGallery Acquisition
Author: EmptyX Ecosystem
Version: 1.0.0

Architecture:
1. Impersonates Chrome 124 TLS/JA3/JA4 fingerprint via curl_cffi to bypass DDoS-Guard / Cloudflare.
2. Uses DNS-over-HTTPS (DoH via Cloudflare/Google) to defeat ISP DNS sinkholing (e.g. Internet Positif).
3. Interfaces with https://api.leakgallery.com/ for profiles, trending, and most-liked items.
4. Scrapes single-post HTML pages via regex when given individual post URLs.
5. High-speed multi-threaded streaming downloads with Rich progress display.
6. Emits structured JSON results for PowerShell bridge integration.
"""

import argparse
import concurrent.futures
import html
import json
import logging
import os
import re
import sys
import time
import urllib.parse
from pathlib import Path
from typing import Dict, List, Optional, Tuple, Set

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
from rich.table import Table
from rich.text import Text
from rich.theme import Theme
from rich.progress import (
    Progress,
    SpinnerColumn,
    BarColumn,
    TextColumn,
    DownloadColumn,
    TransferSpeedColumn,
    TimeRemainingColumn,
    TimeElapsedColumn
)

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
    "title": "bold white"
})
console = Console(theme=EMPTYX_THEME, highlight=False)

logging.basicConfig(
    level=logging.WARNING,
    format="%(asctime)s [%(levelname)s] %(message)s",
    handlers=[logging.StreamHandler(sys.stderr)]
)
logger = logging.getLogger("LeakGalleryEngine")

CHROME_UA = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"
)

DEFAULT_DOH = "https://cloudflare-dns.com/dns-query"
BASE_URL = "https://leakgallery.com"
API_BASE = "https://api.leakgallery.com"
CDN_BASE = "https://cdn.leakgallery.com"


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
    """Sanitize filename for Windows filesystem."""
    filename = re.sub(r'[\\/*?:"<>|]', '_', filename)
    filename = filename.strip(' .')
    return filename or "unnamed_media"


def parse_target(target: str) -> Tuple[str, Dict[str, str]]:
    """
    Parses a target string (username, URL) into mode and parameters.
    Returns: (mode, params)
      mode in: ['user', 'post', 'trending', 'most-liked']
    """
    target = target.strip()

    # 1. Post URL: https://leakgallery.com/creator/12345
    post_match = re.search(r"leakgallery\.com/([^/?#]+)/(\d+)", target, re.IGNORECASE)
    if post_match:
        return "post", {"creator": post_match.group(1), "post_id": post_match.group(2)}

    # 2. Trending URL: https://leakgallery.com/trending-medias(/Period)?
    trending_match = re.search(r"leakgallery\.com/trending-medias(?:/([\w-]+))?", target, re.IGNORECASE)
    if trending_match or target.lower().startswith("trending"):
        period = "Week"
        if trending_match and trending_match.group(1):
            period = trending_match.group(1)
        elif "/" in target:
            period = target.split("/")[-1]
        return "trending", {"period": period}

    # 3. Most Liked URL: https://leakgallery.com/most-liked
    if "most-liked" in target.lower():
        return "most-liked", {}

    # 4. User URL: https://leakgallery.com/creator(/Photos|Videos|All)?(/MostRecent|...)?
    user_url_match = re.search(
        r"leakgallery\.com/(?!trending-medias|most-liked|random)([^/?#]+)(?:/(Photos|Videos|All))?(?:/(MostRecent|MostViewed|MostLiked))?",
        target,
        re.IGNORECASE
    )
    if user_url_match:
        creator = user_url_match.group(1)
        mtype = user_url_match.group(2) or "All"
        msort = user_url_match.group(3) or "MostRecent"
        return "user", {"creator": creator, "type": mtype, "sort": msort}

    # 5. Plain creator name
    clean_creator = target.replace("@", "").strip()
    return "user", {"creator": clean_creator, "type": "All", "sort": "MostRecent"}


class LeakGalleryClient:
    def __init__(self, doh_url: str = DEFAULT_DOH, proxy: Optional[str] = None):
        self.doh_url = doh_url
        self.proxy = proxy
        self.session = requests.Session(impersonate="chrome124")

    def _get_request_kwargs(self, referer: str = BASE_URL) -> Dict:
        kwargs = {
            "headers": get_default_headers(referer),
            "timeout": 25
        }
        if self.doh_url:
            kwargs["doh_url"] = self.doh_url
        if self.proxy:
            kwargs["proxy"] = self.proxy
        return kwargs

    def fetch_user_medias(self, creator: str, media_type: str = "All", sort: str = "MostRecent", max_pages: int = 10) -> List[Dict]:
        items = []
        seen_paths = set()

        for page in range(1, max_pages + 1):
            url = f"{API_BASE}/profile/{creator}/{page}"
            params = {"type": media_type, "sort": sort}
            try:
                resp = self.session.get(url, params=params, **self._get_request_kwargs())
                if resp.status_code != 200:
                    break
                data = resp.json()
                if not data:
                    break
                
                # Check if data is a list or dict with 'medias'
                medias = data.get("medias", []) if isinstance(data, dict) else data
                if not medias or not isinstance(medias, list):
                    break

                for m in medias:
                    fpath = m.get("file_path")
                    if not fpath or fpath in seen_paths:
                        continue
                    seen_paths.add(fpath)
                    m["creator"] = creator
                    m["url"] = f"{CDN_BASE}/{fpath.lstrip('/')}"
                    items.append(m)

            except Exception as e:
                logger.warning(f"Error fetching page {page} for user {creator}: {e}")
                break

        return items

    def fetch_trending_medias(self, period: str = "Week", max_pages: int = 5) -> List[Dict]:
        items = []
        seen_paths = set()

        for page in range(1, max_pages + 1):
            url = f"{API_BASE}/popular/media/{period}/{page}"
            try:
                resp = self.session.get(url, **self._get_request_kwargs())
                if resp.status_code != 200:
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
                    username = "unknown"
                    if isinstance(m.get("profile"), dict):
                        username = m["profile"].get("username", "unknown")
                    m["creator"] = username
                    m["url"] = f"{CDN_BASE}/{fpath.lstrip('/')}"
                    items.append(m)

            except Exception as e:
                logger.warning(f"Error fetching trending page {page}: {e}")
                break

        return items

    def fetch_most_liked_medias(self, max_pages: int = 5) -> List[Dict]:
        items = []
        seen_paths = set()

        for page in range(1, max_pages + 1):
            url = f"{API_BASE}/most-liked/{page}"
            try:
                resp = self.session.get(url, **self._get_request_kwargs())
                if resp.status_code != 200:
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
                    username = "unknown"
                    if isinstance(m.get("profile"), dict):
                        username = m["profile"].get("username", "unknown")
                    m["creator"] = username
                    m["url"] = f"{CDN_BASE}/{fpath.lstrip('/')}"
                    items.append(m)

            except Exception as e:
                logger.warning(f"Error fetching most-liked page {page}: {e}")
                break

        return items

    def fetch_single_post(self, creator: str, post_id: str) -> List[Dict]:
        url = f"{BASE_URL}/{creator}/{post_id}"
        items = []
        try:
            resp = self.session.get(url, **self._get_request_kwargs(referer=BASE_URL))
            if resp.status_code != 200:
                logger.error(f"Failed to fetch post {creator}/{post_id}: HTTP {resp.status_code}")
                return items

            page_text = resp.text
            # Match videos and images from CDN
            video_pattern = (
                r"https://cdn\.leakgallery\.com/content[^/?#\"\']*/"
                r"(?:compressed_)?watermark_[^/?#\"\']+\.(?:mp4|mov|m4a|webm)"
            )
            image_pattern = (
                r"https://cdn\.leakgallery\.com/content[^/?#\"\']*/"
                r"watermark_[^/?#\"\']+\.(?:jpe?g|png|webp)"
            )

            urls = re.findall(video_pattern, page_text, re.IGNORECASE) + \
                   re.findall(image_pattern, page_text, re.IGNORECASE)

            seen = set()
            for media_url in urls:
                if media_url in seen:
                    continue
                seen.add(media_url)
                filename = media_url.split("/")[-1]
                ext = filename.split(".")[-1]
                is_video = ext.lower() in ["mp4", "mov", "m4a", "webm"]
                items.append({
                    "id": post_id,
                    "creator": creator,
                    "url": media_url,
                    "file_path": media_url.replace(f"{CDN_BASE}/", ""),
                    "is_video": is_video,
                    "caption_title": f"Post {post_id}"
                })
        except Exception as e:
            logger.error(f"Error scraping post {creator}/{post_id}: {e}")

        return items


def render_header_card(target_desc: str, mode: str, count: int, output_dir: str, threads: int):
    table = Table.grid(padding=(0, 2))
    table.add_column(style="dim cyan", justify="right", width=14)
    table.add_column(style="white")

    table.add_row("Target", f"[bold bright_cyan]{target_desc}[/]")
    table.add_row("Mode", f"[bold magenta]{mode.upper()}[/]")
    table.add_row("Discovered", f"[bold green]{count} item(s)[/]")
    table.add_row("Output Dir", f"[dim]{output_dir}[/]")
    table.add_row("Engine", f"[cyan]LeakGallery Specialist (Protocol 11)[/] • [dim]{threads} threads • DoH enabled[/]")

    panel = Panel(
        table,
        title="[bold bright_cyan] EmptyX.Downloader :: LeakGallery Specialist Engine [/]",
        subtitle="[dim cyan]Cloudflare DoH + Chrome 124 TLS[/]",
        border_style="cyan",
        padding=(1, 2)
    )
    console.print(panel)


def render_completion_card(total_downloaded: int, total_skipped: int, total_bytes: int, elapsed_s: float):
    size_mb = total_bytes / (1024 * 1024)
    speed_mb_s = size_mb / elapsed_s if elapsed_s > 0 else 0

    table = Table.grid(padding=(0, 2))
    table.add_column(style="dim green", justify="right", width=14)
    table.add_column(style="white")

    table.add_row("Status", "[bold green]✔ ACQUISITION COMPLETED[/]")
    table.add_row("Downloaded", f"[bold white]{total_downloaded}[/] items")
    if total_skipped > 0:
        table.add_row("Skipped", f"[dim]{total_skipped} existing items[/]")
    table.add_row("Total Size", f"[bold cyan]{size_mb:,.2f} MB[/] (Speed: [bold green]{speed_mb_s:,.2f} MB/s[/])")
    table.add_row("Duration", f"[dim]{elapsed_s:.1f} seconds[/]")

    panel = Panel(
        table,
        title="[bold green] Acquisition Successful [/]",
        border_style="green",
        padding=(1, 2)
    )
    console.print(panel)


def download_single_item(
    item: Dict,
    output_dir: Path,
    client: LeakGalleryClient,
    progress: Progress,
    task_id,
    save_meta: bool = False,
    force: bool = False
) -> Tuple[bool, int, str]:
    """
    Downloads a single media file.
    Returns: (success: bool, downloaded_bytes: int, file_path_str: str)
    """
    url = item.get("url")
    if not url:
        return False, 0, ""

    creator = clean_filename(item.get("creator", "unknown"))
    item_id = str(item.get("id", "0"))
    
    # Organize into Creator folder
    creator_dir = output_dir / creator
    creator_dir.mkdir(parents=True, exist_ok=True)

    url_filename = url.split("?")[0].split("/")[-1]
    ext = url_filename.split(".")[-1] if "." in url_filename else ("mp4" if item.get("is_video") else "jpg")
    
    # Standard format: {id}_{filename}.{ext}
    base_name = clean_filename(f"{item_id}_{url_filename}")
    if not base_name.endswith(f".{ext}"):
        dest_filename = f"{base_name}.{ext}"
    else:
        dest_filename = base_name

    dest_path = creator_dir / dest_filename

    # Save metadata JSON sidecar if requested
    if save_meta:
        meta_path = creator_dir / f"{dest_path.stem}.meta.json"
        try:
            with open(meta_path, "w", encoding="utf-8") as mf:
                json.dump(item, mf, indent=2, ensure_ascii=False)
        except Exception:
            pass

    # Check existing file for deduplication
    if dest_path.exists() and not force:
        existing_size = dest_path.stat().st_size
        if existing_size > 1024:  # Non-empty file
            progress.update(task_id, advance=1, description=f"[dim]Skipped (exists): {dest_filename[:30]}[/]")
            return True, 0, str(dest_path)

    # Perform download with retry
    part_path = creator_dir / f"{dest_filename}.part"
    for attempt in range(3):
        try:
            req_kwargs = client._get_request_kwargs()
            req_kwargs["stream"] = True

            resp = client.session.get(url, **req_kwargs)
            if resp.status_code not in (200, 206):
                time.sleep(1)
                continue

            bytes_written = 0
            with open(part_path, "wb") as f:
                for chunk in resp.iter_content(chunk_size=65536):
                    if chunk:
                        f.write(chunk)
                        bytes_written += len(chunk)

            if part_path.exists() and part_path.stat().st_size > 0:
                if dest_path.exists():
                    dest_path.unlink()
                part_path.rename(dest_path)
                progress.update(task_id, advance=1, description=f"[green]Done: {dest_filename[:30]}[/]")
                return True, bytes_written, str(dest_path)

        except Exception as e:
            if part_path.exists():
                try:
                    part_path.unlink()
                except Exception:
                    pass
            time.sleep(1)

    progress.update(task_id, advance=1, description=f"[red]Failed: {dest_filename[:30]}[/]")
    return False, 0, ""


def main():
    parser = argparse.ArgumentParser(description="LeakGallery Specialist Media Acquisition Engine")
    parser.add_argument("target", help="Creator username or LeakGallery URL")
    parser.add_argument("--output-dir", default="E:/IDM/LG", help="Target download directory")
    parser.add_argument("--type", choices=["All", "Photos", "Videos"], default="All", help="Media filter type")
    parser.add_argument("--sort", choices=["MostRecent", "MostViewed", "MostLiked"], default="MostRecent", help="Sort order")
    parser.add_argument("--max-pages", type=int, default=5, help="Maximum API pages to retrieve")
    parser.add_argument("--threads", type=int, default=4, help="Concurrent download threads")
    parser.add_argument("--proxy", default=None, help="Proxy URL (HTTP or SOCKS5)")
    parser.add_argument("--doh-url", default=DEFAULT_DOH, help="DNS-over-HTTPS URL")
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
        args.output_dir = str(resolve_safe_path(args.output_dir, must_exist=False))
        if args.json_file:
            args.json_file = str(resolve_safe_path(args.json_file, must_exist=False))
    except ValueError as exc:
        err_msg = str(exc)
        print(f"[LeakGallery] Input validation failed: {err_msg}", file=sys.stderr)
        write_validation_error(getattr(args, "json_file", None), err_msg, {"target": args.target})
        sys.exit(2)

    # Parse target
    mode, params = parse_target(args.target)
    client = LeakGalleryClient(doh_url=args.doh_url, proxy=args.proxy)

    target_desc = args.target
    if mode == "user":
        target_desc = f"Creator: {params['creator']} ({args.type}/{args.sort})"
    elif mode == "trending":
        target_desc = f"Trending ({params.get('period', 'Week')})"
    elif mode == "most-liked":
        target_desc = "Most Liked Media"
    elif mode == "post":
        target_desc = f"Post: {params['creator']}/{params['post_id']}"

    console.print(f"\n[dim cyan]Searching media items for:[/] [bold white]{target_desc}[/]")

    # Retrieve media items
    items = []
    if mode == "user":
        items = client.fetch_user_medias(
            creator=params["creator"],
            media_type=args.type if args.type != "All" else params.get("type", "All"),
            sort=args.sort if args.sort != "MostRecent" else params.get("sort", "MostRecent"),
            max_pages=args.max_pages
        )
    elif mode == "trending":
        items = client.fetch_trending_medias(
            period=params.get("period", "Week"),
            max_pages=args.max_pages
        )
    elif mode == "most-liked":
        items = client.fetch_most_liked_medias(
            max_pages=args.max_pages
        )
    elif mode == "post":
        items = client.fetch_single_post(
            creator=params["creator"],
            post_id=params["post_id"]
        )

    out_dir = Path(args.output_dir).resolve()

    if not items:
        console.print(f"[bold yellow]No media items found for {target_desc}.[/]")
        if args.json_file:
            with open(args.json_file, "w", encoding="utf-8") as f:
                json.dump({
                    "success": False,
                    "target": args.target,
                    "mode": mode,
                    "items_found": 0,
                    "downloaded": 0,
                    "error": "No media items discovered"
                }, f)
        sys.exit(0)

    render_header_card(target_desc, mode, len(items), str(out_dir), args.threads)

    if args.info:
        # Display preview table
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
                    "items": items
                }, f)
        sys.exit(0)

    # Perform downloads
    out_dir.mkdir(parents=True, exist_ok=True)
    start_time = time.time()
    total_bytes = 0
    total_downloaded = 0
    total_skipped = 0
    downloaded_files = []

    progress = Progress(
        SpinnerColumn(),
        TextColumn("[bold bright_cyan]{task.description}"),
        BarColumn(bar_width=40),
        DownloadColumn(),
        TransferSpeedColumn(),
        TimeRemainingColumn(),
        console=console
    )

    with progress:
        task_id = progress.add_task("Acquiring media...", total=len(items))

        with concurrent.futures.ThreadPoolExecutor(max_workers=args.threads) as executor:
            futures = [
                executor.submit(
                    download_single_item,
                    item,
                    out_dir,
                    client,
                    progress,
                    task_id,
                    args.save_metadata,
                    args.force
                )
                for item in items
            ]

            for future in concurrent.futures.as_completed(futures):
                try:
                    success, b_count, path_str = future.result()
                    if success:
                        if b_count > 0:
                            total_downloaded += 1
                            total_bytes += b_count
                            downloaded_files.append(path_str)
                        else:
                            total_skipped += 1
                except Exception as e:
                    logger.warning(f"Download thread error: {e}")

    elapsed = time.time() - start_time
    render_completion_card(total_downloaded, total_skipped, total_bytes, elapsed)

    if args.json_file:
        with open(args.json_file, "w", encoding="utf-8") as f:
            json.dump({
                "success": True,
                "target": args.target,
                "mode": mode,
                "output_dir": str(out_dir),
                "items_found": len(items),
                "total_downloaded": total_downloaded,
                "total_skipped": total_skipped,
                "total_bytes": total_bytes,
                "elapsed_s": elapsed,
                "files": downloaded_files
            }, f)


if __name__ == "__main__":
    main()
