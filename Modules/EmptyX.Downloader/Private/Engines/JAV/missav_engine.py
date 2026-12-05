#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
missav_engine.py :: Specialist Engine for MissAV Acquisition
Author: EmptyX Ecosystem
Version: 1.1.0

Architecture:
1. Impersonates Chrome 124 TLS/JA3/JA4 fingerprint via curl_cffi to bypass Cloudflare.
2. Uses DNS-over-HTTPS (DoH via Cloudflare/Google) to bypass ISP DNS poisoning/censorship (e.g. Internet Positif).
3. Auto-resolves active streaming domains (missav.ws, missav.ai, missav.live).
4. Deobfuscates Dean Edwards packed JS in MissAV video pages to extract master/1080p m3u8.
5. Hosts a local asynchronous HLS loopback proxy (127.0.0.1:port) that rewrites chunk URLs
   and proxies them with valid headers and TLS session to defeat surrit.com 403 Forbidden.
6. Executes N_m3u8DL-RE (or falls back to ffmpeg / internal fetcher) to download multi-threaded.
7. Saves clean metadata, cover poster, and Emby/Jellyfin/Plex .nfo tags.
"""

import argparse
import asyncio
import html
import json
import logging
import os
import re
import shutil
import subprocess
import sys
import time
import urllib.parse
from pathlib import Path
from typing import Any, Callable, Dict, List, Optional, Tuple

# Ensure stdout and stderr support UTF-8 on Windows
if hasattr(sys.stdout, "reconfigure"):
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

from aiohttp import web
from bs4 import BeautifulSoup
from curl_cffi import requests
from curl_cffi.requests import AsyncSession
from rich.console import Console
from rich.markup import escape
from rich.panel import Panel
from rich.table import Table
from rich.text import Text
from rich.theme import Theme
from rich.progress import (
    Progress,
    SpinnerColumn,
    BarColumn,
    TextColumn,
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

# Configure logging to only show warnings/errors so TUI stays clean
logging.basicConfig(
    level=logging.WARNING,
    format="%(asctime)s [%(levelname)s] %(message)s",
    handlers=[logging.StreamHandler(sys.stderr)]
)
logger = logging.getLogger("MissAVEngine")


# Standard headers for MissAV requests
CHROME_UA = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"
)

ACTIVE_DOMAINS = ["missav.ws", "missav.ai", "missav.live"]
DEFAULT_DOH = "https://cloudflare-dns.com/dns-query"


def get_default_headers(referer: str = "https://missav.ws/") -> Dict[str, str]:
    return {
        "User-Agent": CHROME_UA,
        "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8",
        "Accept-Language": "en-US,en;q=0.9,ja;q=0.8",
        "Referer": referer,
        "Origin": referer.rstrip("/"),
        "Sec-Ch-Ua": '"Chromium";v="124", "Google Chrome";v="124", "Not-A.Brand";v="99"',
        "Sec-Ch-Ua-Mobile": "?0",
        "Sec-Ch-Ua-Platform": '"Windows"',
        "Sec-Fetch-Dest": "empty",
        "Sec-Fetch-Mode": "cors",
        "Sec-Fetch-Site": "cross-site",
    }


def render_media_card(meta: Dict, selected_res: str, threads: int, tool_name: str, output_dir: str):
    code = escape(str(meta.get("code", "UNKNOWN")))
    title = escape(str(meta.get("title", "")))
    actresses = meta.get("actresses", [])
    actress_str = escape(", ".join(actresses)) if actresses else "N/A"
    variants = meta.get("stream_variants", {})

    table = Table.grid(padding=(0, 2))
    table.add_column(style="dim cyan", justify="right", width=14)
    table.add_column(style="white")

    table.add_row("Code", f"[bold bright_cyan]{code}[/]")
    table.add_row("Title", f"[bold white]{title}[/]")
    if actresses:
        table.add_row("Cast", f"[bold magenta]{actress_str}[/]")

    res_badges = []
    for r in ["1080p", "720p", "480p"]:
        if r in variants or (r == "1080p" and "1080p" in meta.get("m3u8_url", "")):
            if r == selected_res or (selected_res == "best" and r == "1080p"):
                res_badges.append(f"[bold green]✔ {r} (Selected)[/]")
            else:
                res_badges.append(f"[dim]{r}[/]")
        elif r == selected_res:
            res_badges.append(f"[yellow]{r}[/]")

    table.add_row("Resolutions", "  ".join(res_badges) if res_badges else escape(str(selected_res)))
    table.add_row("Output Dir", f"[dim]{escape(str(output_dir))}[/]")
    engine_desc = f"[cyan]{escape(str(tool_name))}[/]"
    if "m3u8" in tool_name.lower():
        engine_desc += f" ({threads} threads)"
    engine_desc += " • [dim]Chrome 124 TLS + DoH[/]"
    table.add_row("Engine", engine_desc)

    panel = Panel(
        table,
        title="[bold bright_cyan] EmptyX.Downloader :: MissAV Specialist Engine [/]",
        subtitle="[dim cyan]Surrit HLS Loopback Proxy[/]",
        border_style="cyan",
        padding=(1, 2)
    )
    console.print(panel)


def render_completion_card(result: Dict):
    code = escape(str(result.get("code", "UNKNOWN")))
    file_path = escape(str(result.get("file_path", "")))
    size_mb = result.get("size_bytes", 0) / (1024 * 1024)
    speed_str = escape(str(result.get("speed_str", "N/A")))
    elapsed_s = result.get("elapsed_s", 0)

    table = Table.grid(padding=(0, 2))
    table.add_column(style="dim green", justify="right", width=14)
    table.add_column(style="white")

    table.add_row("Status", "[bold green]✔ ACQUISITION COMPLETE[/]")
    table.add_row("File", f"[bold white]{file_path}[/]")
    table.add_row("Size", f"[bold cyan]{size_mb:,.2f} MB[/] (Speed: [bold green]{speed_str}[/])")
    table.add_row("Duration", f"[dim]{elapsed_s:.1f} seconds[/]")

    panel = Panel(
        table,
        title=f"[bold green] [{code}] Download Successful [/]",
        border_style="green",
        padding=(1, 2)
    )
    console.print(panel)


def search_missav(
    query: str,
    max_pages: int = 5,
    doh_url: str = DEFAULT_DOH,
    proxy: Optional[str] = None,
    domains: Optional[List[str]] = None,
) -> List[Dict]:
    candidate_domains = list(domains) if domains else list(ACTIVE_DOMAINS)
    results = []
    seen_codes = set()

    with requests.Session(impersonate="chrome124") as session:
        for domain in candidate_domains:
            headers = get_default_headers(referer=f"https://{domain}/")
            req_kwargs = {"headers": headers, "timeout": 20}
            if doh_url:
                req_kwargs["doh_url"] = doh_url
            if proxy:
                req_kwargs["proxy"] = proxy

            mirror_ok = False
            for page in range(1, max_pages + 1):
                search_url = f"https://{domain}/en/search/{urllib.parse.quote(query)}?page={page}"
                try:
                    resp = session.get(search_url, **req_kwargs)
                    if resp.status_code != 200:
                        break
                except Exception:
                    break

                mirror_ok = True
                soup = BeautifulSoup(resp.text, "html.parser")
                page_new = 0

                for a in soup.find_all("a", href=True):
                    href = a["href"]
                    match = re.search(r"/en/([a-zA-Z0-9]+(?:-[a-zA-Z0-9]+)+)$", href)
                    if not match:
                        continue
                    code = match.group(1).upper()
                    if not re.search(r"\d", code) or code in seen_codes or any(x in code for x in ["VIP", "LOGIN", "REGISTER"]):
                        continue
                    seen_codes.add(code)

                    img = a.find("img")
                    alt_title = img.get("alt", "") if img else ""
                    card_text = a.get_text(strip=True)
                    title = alt_title or card_text
                    clean_title = re.sub(r"^" + re.escape(code) + r"\s*", "", title, flags=re.I).strip()

                    results.append({
                        "code": code,
                        "title": clean_title or title,
                        "url": f"https://{domain}/en/{code.lower()}"
                    })
                    page_new += 1

                if page_new == 0:
                    break

            if mirror_ok:
                break

    return results


def render_search_results(results: List[Dict], query: str):
    table = Table(
        title=f"[bold bright_cyan]MissAV Search Results for:[/] [bold magenta]\"{escape(str(query))}\"[/] ([cyan]{len(results)} found[/])",
        border_style="cyan",
        header_style="bold bright_cyan",
        padding=(0, 1),
        show_lines=True
    )
    table.add_column("#", style="dim cyan", justify="right", width=4)
    table.add_column("Code", style="bold bright_cyan", width=14)
    table.add_column("Title", style="white")
    table.add_column("URL", style="dim")

    for idx, item in enumerate(results, start=1):
        table.add_row(
            str(idx),
            escape(str(item.get("code", "UNKNOWN"))),
            escape(str(item.get("title", ""))),
            escape(str(item.get("url", ""))),
        )

    console.print(table)




# ==============================================================================
# [1] DEAN EDWARDS JAVASCRIPT UNPACKER
# ==============================================================================

def unpack_dean_edwards(p: str, a: int, c: int, k: List[str]) -> str:
    """
    Pure Python implementation of Dean Edwards Packer deobfuscation.
    Decodes eval(function(p,a,c,k,e,d)...) blocks without executing untrusted JS.
    """
    chars = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
    char_map = {ch: i for i, ch in enumerate(chars)}

    def decode_token(token: str) -> int:
        if a <= 10:
            return int(token)
        elif a <= 36:
            return int(token, a)
        elif a <= 62:
            val = 0
            for ch in token:
                val = val * a + char_map[ch]
            return val
        return int(token)

    def replace_word(match):
        token = match.group(0)
        try:
            idx = decode_token(token)
            if 0 <= idx < len(k) and k[idx]:
                return k[idx]
        except (ValueError, KeyError, IndexError):
            pass
        return token

    return re.sub(r"\b\w+\b", replace_word, p)


def extract_packed_js(html_text: str) -> List[str]:
    """
    Searches HTML for Dean Edwards packed JS scripts and returns unpacked strings.
    """
    unpacked_blocks = []
    eval_pos = 0
    while True:
        idx = html_text.find("eval(function(p,a,c,k,e,", eval_pos)
        if idx == -1:
            idx = html_text.find("eval(function(p,a,c,k,e,d)", eval_pos)
        if idx == -1:
            idx = html_text.find("eval(function(p,a,c,k,e,r)", eval_pos)
        if idx == -1:
            break

        end_script = html_text.find("</script>", idx)
        block = html_text[idx:end_script if end_script != -1 else idx + 10000]

        match = re.search(
            r'''\}\s*\(\s*('(?:\\.|[^'\\])*'|"(?:\\.|[^"\\])*")\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*('(?:\\.|[^'\\])*'|"(?:\\.|[^"\\])*")\.split\(\s*['"]\|['"]\s*\)''',
            block,
            re.DOTALL
        )

        if match:
            raw_p = match.group(1)
            raw_a = int(match.group(2))
            raw_c = int(match.group(3))
            raw_k = match.group(4)

            unescape_re = re.compile(r"""\\(["'\\])""")
            p = unescape_re.sub(r"\1", raw_p[1:-1])
            k_str = unescape_re.sub(r"\1", raw_k[1:-1])
            k = k_str.split("|")

            try:
                unpacked = unpack_dean_edwards(p, raw_a, raw_c, k)
                unpacked_blocks.append(unpacked)
            except Exception as e:
                logger.debug(f"Unpack failed for block: {e}")

        eval_pos = idx + len("eval(function(p,a,c,k,e,")

    return unpacked_blocks


# ==============================================================================
# [2] MISSAV SCRAPER & METADATA RESOLVER
# ==============================================================================

def normalize_missav_url(target: str) -> Tuple[str, str]:
    """
    Normalizes a given target (which can be a full URL, partial URL, or JAV code).
    Converts outdated missav.com domains to active missav.ws domain.
    Returns (normalized_url, code).
    """
    target = target.strip()
    if target.startswith("http://") or target.startswith("https://"):
        parsed = urllib.parse.urlparse(target)
        # If user passed old missav.com, swap to missav.ws
        netloc = "missav.ws" if "missav.com" in parsed.netloc else parsed.netloc
        path_parts = [p for p in parsed.path.strip("/").split("/") if p and p not in ("en", "ja", "zh", "dm1", "dm2", "dm13", "dm16", "dm100")]
        code = path_parts[-1].upper() if path_parts else "UNKNOWN"
        return f"https://{netloc}{parsed.path}", code

    clean_code = target.lower()
    return f"https://missav.ws/en/{clean_code}", target.upper()


def fetch_missav_data(target_url: str, doh_url: str = DEFAULT_DOH, proxy: Optional[str] = None) -> Dict:
    """
    Fetches the MissAV page with Chrome TLS impersonation and DoH to bypass censorship.
    Extracts:
    - Metadata: Code, Title, Actresses, Cover URL, Release Date
    - Master and Resolution-specific M3U8 Playlist URLs
    """
    norm_url, code = normalize_missav_url(target_url)

    # Candidate URLs to try (primary domain, then mirrors)
    candidate_urls = [norm_url]
    parsed = urllib.parse.urlparse(norm_url)
    clean_path = parsed.path
    for d in ACTIVE_DOMAINS:
        mirror_url = f"https://{d}{clean_path}"
        if mirror_url not in candidate_urls:
            candidate_urls.append(mirror_url)

    last_error = None
    resp = None
    working_url = norm_url

    with requests.Session(impersonate="chrome124") as session:
        for url in candidate_urls:
            logger.info(f"Fetching page via curl_cffi: {url}")
            headers = get_default_headers(referer=f"https://{urllib.parse.urlparse(url).netloc}/")

            req_kwargs = {"headers": headers, "timeout": 20}
            if doh_url:
                req_kwargs["doh_url"] = doh_url
            if proxy:
                req_kwargs["proxy"] = proxy

            try:
                r = session.get(url, **req_kwargs)
                if r.status_code == 200 and "ThisAV" not in r.text[:500]:
                    resp = r
                    working_url = url
                    break
                elif r.status_code == 404:
                    last_error = f"Video not found on MissAV (HTTP 404): {url}"
                else:
                    last_error = f"HTTP {r.status_code} on {url}"
            except Exception as ex:
                logger.warning(f"Domain {url} attempt failed: {ex}")
                last_error = str(ex)

    if not resp:
        raise RuntimeError(f"Failed to fetch MissAV page across all domains: {last_error}")

    html_text = resp.text
    soup = BeautifulSoup(html_text, "html.parser")

    # 1. Parse OpenGraph and Meta tags
    title = ""
    og_title = soup.find("meta", property="og:title")
    if og_title and og_title.get("content"):
        title = og_title["content"].strip()
    elif soup.title:
        title = soup.title.string.strip()

    cover_url = ""
    og_image = soup.find("meta", property="og:image")
    if og_image and og_image.get("content"):
        cover_url = og_image["content"].strip()

    code_match = re.search(
        r"\b((?:FC2-PPV-\d{5,8}|[A-Za-z]{2,6}-\d{2,7}(?:-[A-Za-z0-9]+)?))\b",
        title,
        re.IGNORECASE,
    )
    if code_match:
        resolved_code = code_match.group(1).upper()
    else:
        resolved_code = code

    actresses = []
    for a_tag in soup.find_all("a", href=re.compile(r"/actresses/")):
        name = a_tag.get_text(strip=True)
        if name and name not in actresses and "ranking" not in name.lower() and not name.lower().startswith("actress"):
            actresses.append(name)

    # 2. Extract Master & Resolution M3U8 Playlist URLs
    m3u8_url = None
    stream_variants = {}

    unpacked_list = extract_packed_js(html_text)
    for code_block in unpacked_list:
        found_m3u8s = re.findall(r"https?://[^\s'\"<>]+\.m3u8", code_block)
        for m_url in found_m3u8s:
            if "1080p" in m_url:
                stream_variants["1080p"] = m_url
            elif "720p" in m_url:
                stream_variants["720p"] = m_url
            elif "480p" in m_url:
                stream_variants["480p"] = m_url
            elif "playlist.m3u8" in m_url:
                m3u8_url = m_url

        if not m3u8_url:
            uuid_match = re.search(r"['\"]([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})['\"]", code_block)
            if uuid_match:
                uuid_str = uuid_match.group(1)
                m3u8_url = f"https://surrit.com/{uuid_str}/playlist.m3u8"
                break

    if not m3u8_url and "1080p" in stream_variants:
        m3u8_url = stream_variants["1080p"]
    elif not m3u8_url and "720p" in stream_variants:
        m3u8_url = stream_variants["720p"]

    if not m3u8_url:
        direct_match = re.search(r"https?://[a-zA-Z0-9.-]+\.surrit\.com/[0-9a-fA-F-]+/playlist\.m3u8", html_text)
        if direct_match:
            m3u8_url = direct_match.group(0)

    if not m3u8_url:
        raise RuntimeError("Failed to resolve m3u8 stream URL from MissAV page. The site layout may have changed.")

    logger.info(f"Resolved Stream: Code={resolved_code}, Master={m3u8_url}, Variants={list(stream_variants.keys())}")

    return {
        "code": resolved_code,
        "title": title,
        "actresses": actresses,
        "cover_url": cover_url,
        "m3u8_url": m3u8_url,
        "stream_variants": stream_variants,
        "page_url": working_url,
        "doh_url": doh_url,
        "proxy": proxy
    }


# ==============================================================================
# [3] LOCAL HLS LOOPBACK PROXY
# ==============================================================================

class HLSLoopbackProxy:
    """
    A lightweight local HTTP server (127.0.0.1:port) that intercepts HLS playlist,
    key, and segment requests, rewriting URLs into clean .ts and .bin endpoints.
    Proxies requests via curl_cffi with Chrome 124 TLS impersonation and DoH
    to bypass Cloudflare 403 Forbidden and ISP DNS hijacking without filename mismatches.
    """
    def __init__(self, target_playlist_url: str, referer: str = "https://missav.ws/", doh_url: str = DEFAULT_DOH, proxy: Optional[str] = None):
        self.target_playlist_url = target_playlist_url
        self.referer = referer
        self.doh_url = doh_url
        self.proxy = proxy
        self.port: int = 0
        self.app = web.Application()
        self.runner: Optional[web.AppRunner] = None
        self.site: Optional[web.TCPSite] = None
        self.session: Optional[AsyncSession] = None

        # Clean in-memory URL registries
        self.segment_map: Dict[str, str] = {}
        self.key_map: Dict[str, str] = {}
        self.playlist_map: Dict[str, str] = {}
        self.total_duration_sec: float = 0.0
        self.cached_master: Optional[str] = None

        self._setup_routes()

    def _setup_routes(self):
        self.app.router.add_get("/playlist.m3u8", self.handle_master_playlist)
        self.app.router.add_get(r"/{name:[a-zA-Z0-9_-]+\.m3u8}", self.handle_variant_playlist)
        self.app.router.add_get(r"/{name:[a-zA-Z0-9_-]+\.ts}", self.handle_segment_by_name)
        self.app.router.add_get(r"/{name:[a-zA-Z0-9_-]+\.bin}", self.handle_key_by_name)

    async def preload_playlist(self) -> float:
        try:
            resp = await self._fetch_remote(self.target_playlist_url, timeout=20)
            if resp.status_code == 200:
                base_url = self.target_playlist_url[:self.target_playlist_url.rfind("/") + 1]
                self.cached_master = self._rewrite_playlist(resp.text, base_url)
                durations = [float(m.group(1)) for m in re.finditer(r"#EXTINF:([\d.]+)", resp.text)]
                self.total_duration_sec = sum(durations)
                return self.total_duration_sec
        except Exception as e:
            logger.debug(f"Preload failed (non-fatal): {e}")
        return 0.0

    async def start(self):
        self.session = AsyncSession(impersonate="chrome124")
        self.runner = web.AppRunner(self.app)
        await self.runner.setup()
        self.site = web.TCPSite(self.runner, "127.0.0.1", 0)
        await self.site.start()
        if self.site._server and self.site._server.sockets:
            self.port = self.site._server.sockets[0].getsockname()[1]
        await self.preload_playlist()
        logger.info(f"HLS Loopback Proxy active at: http://127.0.0.1:{self.port}")

    async def stop(self):
        if self.site:
            await self.site.stop()
        if self.runner:
            await self.runner.cleanup()
        if self.session:
            await self.session.close()
        logger.info("HLS Loopback Proxy stopped.")

    async def _fetch_remote(self, url: str, timeout: int = 30, max_retries: int = 3):
        headers = get_default_headers(referer=self.referer)
        req_kwargs = {"headers": headers, "timeout": timeout}
        if self.doh_url:
            req_kwargs["doh_url"] = self.doh_url
        if self.proxy:
            req_kwargs["proxy"] = self.proxy

        retryable_codes = {429, 500, 502, 503, 504}
        last_exc = None
        last_resp = None
        for attempt in range(max(1, max_retries)):
            try:
                resp = await self.session.get(url, **req_kwargs)
                last_resp = resp
                if getattr(resp, "status_code", 200) not in retryable_codes or attempt == max_retries - 1:
                    return resp
            except Exception as exc:
                last_exc = exc
                if attempt == max_retries - 1:
                    raise
            await asyncio.sleep(0.15 * (2 ** attempt))

        if last_resp is not None:
            return last_resp
        raise last_exc

    def _rewrite_playlist(self, m3u8_text: str, base_url: str) -> str:
        rewritten_lines = []
        for line in m3u8_text.splitlines():
            line_strip = line.strip()
            if not line_strip:
                rewritten_lines.append(line)
                continue

            if line_strip.startswith("#EXT-X-KEY"):
                def replace_key_uri(match):
                    key_uri = match.group(1)
                    full_key_url = urllib.parse.urljoin(base_url, key_uri)
                    key_name = f"key_{len(self.key_map)}.bin"
                    self.key_map[key_name] = full_key_url
                    return f'URI="http://127.0.0.1:{self.port}/{key_name}"'

                new_line = re.sub(r'URI="([^"]+)"', replace_key_uri, line)
                rewritten_lines.append(new_line)

            elif not line_strip.startswith("#"):
                full_url = urllib.parse.urljoin(base_url, line_strip)
                if line_strip.endswith(".m3u8") or ".m3u8?" in line_strip:
                    pl_name = f"var_{len(self.playlist_map)}.m3u8"
                    self.playlist_map[pl_name] = full_url
                    rewritten_lines.append(f"http://127.0.0.1:{self.port}/{pl_name}")
                else:
                    seg_name = f"seg_{len(self.segment_map)}.ts"
                    self.segment_map[seg_name] = full_url
                    rewritten_lines.append(f"http://127.0.0.1:{self.port}/{seg_name}")
            else:
                rewritten_lines.append(line)

        return "\n".join(rewritten_lines)

    async def handle_master_playlist(self, request: web.Request) -> web.Response:
        try:
            resp = await self._fetch_remote(self.target_playlist_url, timeout=20)
            if resp.status_code != 200:
                return web.Response(status=resp.status_code, text="Failed to fetch master playlist")

            base_url = self.target_playlist_url[:self.target_playlist_url.rfind("/") + 1]
            rewritten = self._rewrite_playlist(resp.text, base_url)
            return web.Response(
                text=rewritten,
                content_type="application/vnd.apple.mpegurl",
            )
        except Exception as ex:
            return web.Response(status=502, text=f"Master playlist error: {ex}")

    async def handle_variant_playlist(self, request: web.Request) -> web.Response:
        name = request.match_info.get("name")
        remote_url = self.playlist_map.get(name)
        if not remote_url:
            return web.Response(status=404, text=f"Unknown variant playlist: {name}")

        try:
            resp = await self._fetch_remote(remote_url, timeout=20)
            if resp.status_code != 200:
                return web.Response(status=resp.status_code, text="Failed to fetch variant playlist")

            base_url = remote_url[:remote_url.rfind("/") + 1]
            rewritten = self._rewrite_playlist(resp.text, base_url)
            return web.Response(
                text=rewritten,
                content_type="application/vnd.apple.mpegurl",
            )
        except Exception as ex:
            return web.Response(status=502, text=f"Variant playlist error: {ex}")

    async def handle_segment_by_name(self, request: web.Request) -> web.Response:
        name = request.match_info.get("name")
        remote_url = self.segment_map.get(name)
        if not remote_url:
            return web.Response(status=404, text=f"Unknown segment: {name}")

        try:
            resp = await self._fetch_remote(remote_url, timeout=35)
            if resp.status_code != 200:
                logger.warning(f"Segment fetch failed (HTTP {resp.status_code}): {remote_url}")
                return web.Response(status=resp.status_code, text="Segment fetch error")

            return web.Response(
                body=resp.content,
                content_type="video/mp2t",
                headers={
                    "Content-Disposition": f'inline; filename="{name}"'
                }
            )
        except Exception as ex:
            logger.warning(f"Segment fetch exception ({name}): {ex}")
            return web.Response(status=502, text=f"Segment error: {ex}")

    async def handle_key_by_name(self, request: web.Request) -> web.Response:
        name = request.match_info.get("name")
        remote_url = self.key_map.get(name)
        if not remote_url:
            return web.Response(status=404, text=f"Unknown key: {name}")

        try:
            resp = await self._fetch_remote(remote_url, timeout=20)
            if resp.status_code != 200:
                logger.warning(f"Key fetch failed (HTTP {resp.status_code}): {remote_url}")
                return web.Response(status=resp.status_code, text="Key fetch error")

            return web.Response(
                body=resp.content,
                content_type="application/octet-stream",
            )
        except Exception as ex:
            logger.warning(f"Key fetch exception ({name}): {ex}")
            return web.Response(status=502, text=f"Key error: {ex}")


# ==============================================================================
# [4] DOWNLOAD EXECUTION (N_m3u8DL-RE / FFmpeg)
# ==============================================================================

async def read_process_lines(stream: asyncio.StreamReader):
    """
    Yields lines from an asyncio StreamReader, handling both \\r and \\n delimiters.
    This ensures FFmpeg progress updates (terminated with \\r) are yielded immediately
    without waiting for a trailing \\n.
    """
    buffer = bytearray()
    while True:
        chunk = await stream.read(512)
        if not chunk:
            if buffer:
                line = buffer.decode("utf-8", errors="replace").strip()
                if line:
                    yield line
            break
        buffer.extend(chunk)
        while True:
            r_idx = buffer.find(b'\r')
            n_idx = buffer.find(b'\n')
            if r_idx == -1 and n_idx == -1:
                break
            if r_idx != -1 and n_idx != -1:
                split_idx = min(r_idx, n_idx)
            else:
                split_idx = r_idx if r_idx != -1 else n_idx

            line_bytes = buffer[:split_idx]
            if split_idx + 1 < len(buffer) and buffer[split_idx:split_idx+2] in (b'\r\n', b'\n\r'):
                buffer = buffer[split_idx+2:]
            else:
                buffer = buffer[split_idx+1:]

            line_str = line_bytes.decode("utf-8", errors="replace").strip()
            if line_str:
                yield line_str


def resolve_binary(binary_name: str, explicit_path: Optional[str] = None) -> Optional[str]:
    """
    Finds executable path checking explicit path, PATH, and Scoop/Chocolatey shims.
    Validates that explicit_path actually matches the requested binary_name.
    """
    target_clean = re.sub(r'[^a-z0-9]', '', binary_name.lower())

    if explicit_path and os.path.isfile(explicit_path):
        explicit_stem = re.sub(r'[^a-z0-9]', '', Path(explicit_path).stem.lower())
        if target_clean in explicit_stem or explicit_stem in target_clean:
            return explicit_path

    found = shutil.which(binary_name)
    if found:
        return found

    user_profile = os.environ.get("USERPROFILE", "")
    scoop_paths = [
        os.path.join(user_profile, "scoop", "shims", f"{binary_name}.exe"),
        os.path.join(user_profile, "scoop", "apps", binary_name, "current", f"{binary_name}.exe"),
    ]
    for sp in scoop_paths:
        if os.path.isfile(sp):
            return sp

    return None


def resolve_stream_target(meta: Dict, resolution: str = "best") -> str:
    """
    Selects the best matching M3U8 stream URL from metadata for the requested resolution.
    """
    code = meta.get("code", "UNKNOWN")
    variants = meta.get("stream_variants", {})
    target_m3u8 = meta.get("m3u8_url")

    if resolution in ("1080p", "720p", "480p") and resolution in variants:
        target_m3u8 = variants[resolution]
    elif resolution == "best":
        for candidate in ("1080p", "720p", "480p"):
            if candidate in variants:
                target_m3u8 = variants[candidate]
                break
    elif not target_m3u8:
        for candidate in ("720p", "1080p", "480p"):
            if candidate in variants:
                target_m3u8 = variants[candidate]
                break

    if not target_m3u8:
        raise RuntimeError(f"Could not resolve M3U8 stream URL for {code}")
    return target_m3u8


_WINDOWS_RESERVED_NAMES = frozenset({
    "CON", "PRN", "AUX", "NUL",
    *(f"COM{i}" for i in range(1, 10)),
    *(f"LPT{i}" for i in range(1, 10)),
})


def _sanitize_win_segment(name: str, fallback: str = "UNKNOWN", max_len: Optional[int] = None) -> str:
    """Sanitize a single Windows filename/folder segment against traversal and reserved names."""
    cleaned = re.sub(r'[\x00-\x1f\\/*?:"<>|]', "", str(name or ""))
    cleaned = re.sub(r"\s+", " ", cleaned).strip().rstrip(". ")
    if max_len is not None:
        cleaned = cleaned[:max_len].strip().rstrip(". ")
    if not cleaned or cleaned in {".", ".."}:
        return fallback
    stem = cleaned.split(".", 1)[0].upper()
    if stem in _WINDOWS_RESERVED_NAMES:
        cleaned = f"_{cleaned}"
    return cleaned


def build_output_paths(
    meta: Dict,
    base_output_dir: str,
    subfolder_by_actress: bool = False,
    code_override: Optional[str] = None,
) -> Tuple[str, str, str]:
    """
    Resolves and creates the target output directory and sanitized filename/mp4 path.
    Returns (output_dir, clean_filename, out_mp4_path).
    """
    base_abs = os.path.abspath(base_output_dir)
    output_dir = base_abs
    actresses = meta.get("actresses", [])
    if subfolder_by_actress and actresses:
        safe_actress = _sanitize_win_segment(actresses[0], fallback="")
        if safe_actress:
            output_dir = os.path.join(base_abs, safe_actress)

    resolved_code = _sanitize_win_segment(code_override or meta.get("code") or "UNKNOWN", fallback="UNKNOWN")
    safe_title = _sanitize_win_segment(meta.get("title", ""), fallback="", max_len=80)
    safe_cast = [re.sub(r'[\\/]+', "", str(a)).strip() for a in actresses[:2] if str(a).strip()]
    actress_str = f" ({', '.join(safe_cast)})" if safe_cast else ""
    clean_filename = f"[{resolved_code}] {safe_title}{actress_str}".strip().rstrip(". ")
    if not clean_filename:
        clean_filename = resolved_code
    out_mp4_path = os.path.join(output_dir, f"{clean_filename}.mp4")

    if os.path.commonpath([base_abs, os.path.abspath(output_dir)]) != base_abs:
        raise ValueError(f"Output directory escapes base directory: {output_dir}")
    if os.path.commonpath([base_abs, os.path.abspath(out_mp4_path)]) != base_abs:
        raise ValueError(f"Output file escapes base directory: {out_mp4_path}")

    os.makedirs(output_dir, exist_ok=True)
    return output_dir, clean_filename, out_mp4_path


async def execute_download(
    proxy_url: str,
    output_dir: str,
    filename: str,
    resolution: str = "best",
    total_duration_sec: float = 0.0,
    threads: int = 16,
    tool_path: Optional[str] = None,
    on_progress: Optional[Callable[[Dict[str, Any]], None]] = None,
    on_process: Optional[Callable[[Optional[asyncio.subprocess.Process]], None]] = None,
    should_stop: Optional[Callable[[], bool]] = None,
) -> Tuple[bool, str, Dict]:
    """
    Executes the download against the local loopback proxy using N_m3u8DL-RE or FFmpeg.
    When on_progress is provided, emits progress dicts instead of rendering a Rich Progress bar.
    Returns (success, output_path, stats_dict).
    """
    os.makedirs(output_dir, exist_ok=True)
    out_mp4_path = os.path.join(output_dir, f"{filename}.mp4")
    out_part_path = os.path.join(output_dir, f"{filename}.part.mp4")

    # 1. Check for genuine N_m3u8DL-RE
    n_m3u8 = resolve_binary("N_m3u8DL-RE", tool_path) or resolve_binary("n-m3u8dl-re", tool_path)

    if n_m3u8:
        cmd = [
            n_m3u8,
            proxy_url,
            "--save-dir", output_dir,
            "--save-name", filename,
            "--thread-count", str(threads),
            "--auto-select",
            "--no-log",
            "--check-segments-count=false",
            "--binary-merge",
        ]
        ffmpeg_bin = resolve_binary("ffmpeg")
        if ffmpeg_bin:
            cmd.extend(["--ffmpeg-binary-path", ffmpeg_bin, "--use-ffmpeg-concat-demuxer"])

        process = await asyncio.create_subprocess_exec(
            *cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT
        )
        if on_process:
            on_process(process)
        elapsed_start = time.time()
        stopped = False

        async def _consume_n_m3u8(progress_ctx=None, task_id=None):
            nonlocal stopped
            async for line_str in read_process_lines(process.stdout):
                if should_stop and should_stop():
                    stopped = True
                    try:
                        process.kill()
                    except Exception:
                        pass
                    break

                pct_match = re.search(r"(\d+\.?\d*)%", line_str)
                speed_match = re.search(r"([\d.]+\s*(?:[M|K]B/s|[M|K]bps))", line_str, re.IGNORECASE)
                size_match = re.search(r"([\d.]+\s*(?:GB|MB|KB))(?!\s*/\s*s)", line_str, re.IGNORECASE)

                if on_progress is not None:
                    update: Dict[str, Any] = {}
                    if pct_match:
                        update["pct"] = float(pct_match.group(1))
                    if speed_match:
                        update["speed"] = speed_match.group(1)
                    if size_match:
                        update["size"] = size_match.group(1)
                    if update:
                        on_progress(update)
                elif progress_ctx is not None and task_id is not None:
                    if pct_match:
                        pct = float(pct_match.group(1))
                        progress_ctx.update(task_id, completed=pct, status=line_str[:40])
                    else:
                        progress_ctx.update(task_id, status=line_str[:40])

        try:
            if on_progress is not None:
                await _consume_n_m3u8()
            else:
                with Progress(
                    SpinnerColumn(spinner_name="dots", style="cyan"),
                    TextColumn("[bold cyan]N_m3u8DL-RE Acquisition[/]"),
                    BarColumn(bar_width=32, style="dark_cyan", complete_style="bright_cyan"),
                    TextColumn("[bold white]{task.percentage:>3.0f}%[/]"),
                    TextColumn("• [dim cyan]{task.fields[status]}[/]"),
                    console=console,
                    transient=False
                ) as progress:
                    task_id = progress.add_task("Downloading", total=100, status="Starting...")
                    await _consume_n_m3u8(progress, task_id)

            await process.wait()
        finally:
            if on_process:
                on_process(None)

        elapsed_total = time.time() - elapsed_start
        if stopped:
            return False, out_mp4_path, {"elapsed_s": elapsed_total, "speed_str": "Stopped", "stopped": True}

        stats = {"elapsed_s": elapsed_total, "speed_str": "Multi-threaded"}
        if process.returncode == 0 and os.path.exists(out_mp4_path) and os.path.getsize(out_mp4_path) > 64 * 1024:
            return True, out_mp4_path, stats
        else:
            logger.warning(f"N_m3u8DL-RE exited with code {process.returncode}. Falling back to FFmpeg...")

    # 2. Fallback to FFmpeg
    ffmpeg_bin = resolve_binary("ffmpeg", tool_path)
    if ffmpeg_bin:
        if os.path.exists(out_part_path):
            try:
                os.remove(out_part_path)
            except Exception:
                pass

        cmd = [
            ffmpeg_bin,
            "-y",
            "-nostdin",
            "-i", proxy_url,
            "-c", "copy",
            "-bsf:a", "aac_adtstoasc",
            "-movflags", "+faststart",
            "-f", "mp4",
            "-progress", "pipe:2",
            out_part_path
        ]
        process = await asyncio.create_subprocess_exec(
            *cmd,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE
        )
        if on_process:
            on_process(process)

        error_lines = []
        last_speed = "1.0x"
        last_size = "0 MB"
        elapsed_start = time.time()
        total_sec = total_duration_sec if total_duration_sec > 0 else 0.0
        cb_duration_sec = total_duration_sec if total_duration_sec > 0 else 7200.0
        stopped = False

        async def _consume_ffmpeg(progress_ctx=None, task_id=None):
            nonlocal last_speed, last_size, stopped
            async for line_str in read_process_lines(process.stderr):
                if should_stop and should_stop():
                    stopped = True
                    try:
                        process.kill()
                    except Exception:
                        pass
                    break

                t_match = re.search(r"(?:out_time|time)=(\d+):(\d+):(\d+\.?\d*)", line_str)
                s_match = re.search(r"speed=\s*([\d.]+x)", line_str)
                sz_match = re.search(r"(?:total_size|size)=\s*(\d+)(?:KiB|kB|B)?", line_str)

                if s_match:
                    last_speed = s_match.group(1)
                if sz_match:
                    val = float(sz_match.group(1))
                    if "total_size" in line_str or val > 10000000:
                        last_size = f"{val / (1024 * 1024):.1f} MB"
                    else:
                        last_size = f"{val / 1024:.1f} MB"

                if on_progress is not None:
                    update: Dict[str, Any] = {}
                    if t_match:
                        cur_sec = float(t_match.group(1)) * 3600 + float(t_match.group(2)) * 60 + float(t_match.group(3))
                        update["pct"] = min(99.0, (cur_sec / cb_duration_sec) * 100.0) if cb_duration_sec > 0 else 50.0
                    elif "progress=end" in line_str:
                        update["pct"] = 100.0
                    if s_match:
                        update["speed"] = last_speed
                    if sz_match:
                        update["size"] = last_size
                    if update:
                        on_progress(update)
                elif progress_ctx is not None and task_id is not None:
                    if t_match:
                        h = float(t_match.group(1))
                        m = float(t_match.group(2))
                        s = float(t_match.group(3))
                        cur_sec = h * 3600 + m * 60 + s

                        if total_sec > 0:
                            progress_ctx.update(
                                task_id,
                                completed=min(cur_sec, total_sec),
                                speed=last_speed,
                                size=last_size
                            )
                        else:
                            progress_ctx.update(
                                task_id,
                                advance=1,
                                speed=last_speed,
                                size=last_size
                            )
                    elif "progress=end" in line_str:
                        if total_sec > 0:
                            progress_ctx.update(task_id, completed=total_sec)
                    else:
                        if any(w in line_str.lower() for w in ["error", "fatal", "failed"]):
                            error_lines.append(line_str)
                            if len(error_lines) > 50:
                                error_lines.pop(0)

                if on_progress is not None and not (t_match or s_match or sz_match or "progress=end" in line_str):
                    if any(w in line_str.lower() for w in ["error", "fatal", "failed"]):
                        error_lines.append(line_str)
                        if len(error_lines) > 50:
                            error_lines.pop(0)

        try:
            if on_progress is not None:
                await _consume_ffmpeg()
            else:
                with Progress(
                    SpinnerColumn(spinner_name="dots", style="cyan"),
                    TextColumn(f"[bold cyan]Acquiring {resolution}[/]"),
                    BarColumn(bar_width=32, style="dark_cyan", complete_style="bright_cyan"),
                    TextColumn("[bold white]{task.percentage:>3.0f}%[/]"),
                    TextColumn("• [bold green]{task.fields[speed]}[/]"),
                    TextColumn("• [dim cyan]{task.fields[size]}[/]"),
                    TimeRemainingColumn(),
                    console=console,
                    transient=False
                ) as progress:
                    task_id = progress.add_task(
                        "Downloading",
                        total=total_sec if total_sec > 0 else 100.0,
                        speed="--x",
                        size="0 MB"
                    )
                    await _consume_ffmpeg(progress, task_id)

            await process.wait()
        finally:
            if on_process:
                on_process(None)

        elapsed_total = time.time() - elapsed_start
        if stopped:
            return False, out_mp4_path, {"elapsed_s": elapsed_total, "speed_str": last_speed, "stopped": True}

        stats = {
            "elapsed_s": elapsed_total,
            "speed_str": last_speed
        }

        if process.returncode == 0 and os.path.exists(out_part_path) and os.path.getsize(out_part_path) > 1024 * 1024:
            if os.path.exists(out_mp4_path):
                try:
                    os.remove(out_mp4_path)
                except Exception:
                    pass
            shutil.move(out_part_path, out_mp4_path)
            return True, out_mp4_path, stats
        else:
            err_text = "\n".join(error_lines[-15:]) if error_lines else f"FFmpeg exited with code {process.returncode}."
            logger.error(f"FFmpeg failed (exit {process.returncode}):\n{err_text}")

    raise RuntimeError(
        f"Download failed. Neither N_m3u8DL-RE nor FFmpeg succeeded. "
        f"Output path: {out_mp4_path}"
    )


# ==============================================================================
# [5] METADATA & COVER ARTIFACTS
# ==============================================================================

def save_cover_and_nfo(metadata: Dict, output_dir: str, filename: str):
    """
    Saves poster cover art and Jellyfin/Emby/Plex .nfo metadata file.
    """
    code = metadata.get("code", "UNKNOWN")
    title = metadata.get("title", "")
    actresses = metadata.get("actresses", [])
    cover_url = metadata.get("cover_url", "")
    page_url = metadata.get("page_url", "")
    doh_url = metadata.get("doh_url")
    proxy = metadata.get("proxy")

    if cover_url:
        try:
            poster_path = os.path.join(output_dir, f"{filename}-poster.jpg")
            req_kwargs = {"headers": get_default_headers(), "timeout": 20}
            if doh_url:
                req_kwargs["doh_url"] = doh_url
            if proxy:
                req_kwargs["proxy"] = proxy

            with requests.Session(impersonate="chrome124") as session:
                resp = session.get(cover_url, **req_kwargs)
                if resp.status_code == 200:
                    with open(poster_path, "wb") as f:
                        f.write(resp.content)
                    logger.info(f"Saved poster: {poster_path}")
        except Exception as e:
            logger.warning(f"Failed to download poster: {e}")

    try:
        nfo_path = os.path.join(output_dir, f"{filename}.nfo")
        actor_xml = "\n".join([f"    <actor>\n        <name>{html.escape(a)}</name>\n        <type>Actor</type>\n    </actor>" for a in actresses])
        nfo_content = f"""<?xml version="1.0" encoding="utf-8" standalone="yes"?>
<movie>
    <plot>{html.escape(title)}</plot>
    <outline>{html.escape(title)}</outline>
    <title>{html.escape(f"[{code}] {title}")}</title>
    <originaltitle>{html.escape(title)}</originaltitle>
    <num>{html.escape(code)}</num>
    <year>{html.escape(metadata.get('release_date', '')[:4])}</year>
    <premiered>{html.escape(metadata.get('release_date', ''))}</premiered>
    <studio>MissAV</studio>
    <website>{html.escape(page_url)}</website>
{actor_xml}
</movie>
"""
        with open(nfo_path, "w", encoding="utf-8") as f:
            f.write(nfo_content)
        logger.info(f"Saved NFO: {nfo_path}")
    except Exception as e:
        logger.warning(f"Failed to write .nfo file: {e}")


# ==============================================================================
# [6] MAIN CONTROLLER & CLI ENTRYPOINT
# ==============================================================================

async def async_main(args) -> int:
    # 1. Search Mode
    if args.search:
        with console.status(f"[cyan]Searching MissAV for [bold magenta]\"{args.search}\"[/] via DoH...[/]"):
            try:
                results = search_missav(args.search, doh_url=args.doh_url, proxy=args.proxy)
            except Exception as e:
                console.print(f"[bold red]Search Error:[/] {e}")
                return 1

        if not results:
            console.print(f"[yellow]No videos found matching \"{args.search}\".[/]")
            return 0

        render_search_results(results, args.search)

        if args.json_file:
            with open(args.json_file, "w", encoding="utf-8") as f:
                json.dump({"success": True, "results": results}, f, ensure_ascii=False, indent=2)

        if args.json_output:
            print(json.dumps({"success": True, "results": results}, ensure_ascii=False))

        return 0

    if not args.url:
        console.print("[bold red]Error:[/] Please provide a JAV code or URL (or use --search).")
        return 1

    # 2. Fetch Metadata
    with console.status(f"[cyan]Resolving stream metadata for [bold bright_cyan]{args.url}[/] via DoH...[/]"):
        try:
            meta = fetch_missav_data(args.url, doh_url=args.doh_url, proxy=args.proxy)
        except Exception as e:
            console.print(f"[bold red]Metadata Resolution Error:[/] {e}")
            if args.json_file:
                with open(args.json_file, "w", encoding="utf-8") as f:
                    json.dump({"success": False, "error": str(e)}, f, ensure_ascii=False)
            return 1

    resolved_code = meta.get("code") or "UNKNOWN"
    title = meta.get("title", "")
    variants = meta.get("stream_variants", {})
    target_m3u8 = resolve_stream_target(meta, args.resolution)
    output_dir, clean_filename, _ = build_output_paths(
        meta, args.output_dir, subfolder_by_actress=args.subfolder_by_actress, code_override=resolved_code
    )

    tool_resolved = resolve_binary("N_m3u8DL-RE", args.tool_path) or resolve_binary("ffmpeg", args.tool_path) or "ffmpeg"
    tool_name = Path(tool_resolved).name if tool_resolved else "ffmpeg"

    # Render Pre-flight Media Card
    render_media_card(meta, args.resolution, args.threads, tool_name, output_dir)

    # 3. Info / Preview Only Mode
    if args.info:
        info_obj = {
            "success": True,
            "info_only": True,
            "code": resolved_code,
            "title": title,
            "actresses": meta.get("actresses", []),
            "cover_url": meta.get("cover_url", ""),
            "resolutions": list(variants.keys()),
            "page_url": meta.get("page_url"),
            "m3u8_url": target_m3u8
        }
        if args.json_file:
            with open(args.json_file, "w", encoding="utf-8") as f:
                json.dump(info_obj, f, ensure_ascii=False, indent=2)
        if args.json_output:
            print(json.dumps(info_obj, ensure_ascii=False))
        return 0

    # 4. Start Local HLS Proxy with DoH
    proxy = HLSLoopbackProxy(
        target_playlist_url=target_m3u8,
        referer=meta.get("page_url", "https://missav.ws/"),
        doh_url=args.doh_url,
        proxy=args.proxy
    )
    await proxy.start()

    loopback_playlist_url = f"http://127.0.0.1:{proxy.port}/playlist.m3u8"

    file_path = None
    success = False
    error_msg = None
    stats = {}

    try:
        success, file_path, stats = await execute_download(
            proxy_url=loopback_playlist_url,
            output_dir=output_dir,
            filename=clean_filename,
            resolution=args.resolution,
            total_duration_sec=proxy.total_duration_sec,
            threads=args.threads,
            tool_path=args.tool_path
        )
    except Exception as ex:
        error_msg = str(ex)
        logger.error(f"Download execution error: {ex}")
    finally:
        await proxy.stop()

    if success and file_path and os.path.exists(file_path):
        size_bytes = os.path.getsize(file_path)

        if args.save_metadata:
            save_cover_and_nfo(meta, output_dir, clean_filename)

        result_obj = {
            "success": True,
            "code": resolved_code,
            "title": title,
            "actresses": meta.get("actresses", []),
            "file_path": file_path,
            "size_bytes": size_bytes,
            "page_url": meta.get("page_url"),
            "elapsed_s": stats.get("elapsed_s", 0),
            "speed_str": stats.get("speed_str", "N/A"),
            "error": None
        }

        render_completion_card(result_obj)

        if args.json_file:
            with open(args.json_file, "w", encoding="utf-8") as f:
                json.dump(result_obj, f, ensure_ascii=False, indent=2)

        if args.json_output:
            print(json.dumps(result_obj, ensure_ascii=False))

        return 0
    else:
        result_obj = {
            "success": False,
            "code": resolved_code,
            "title": title,
            "file_path": None,
            "size_bytes": 0,
            "page_url": meta.get("page_url"),
            "error": error_msg or "Unknown download error"
        }

        console.print(f"[bold red]Acquisition Failed:[/] {escape(str(result_obj['error']))}")

        if args.json_file:
            with open(args.json_file, "w", encoding="utf-8") as f:
                json.dump(result_obj, f, ensure_ascii=False, indent=2)

        if args.json_output:
            print(json.dumps(result_obj, ensure_ascii=False))

        return 1


def main():
    parser = argparse.ArgumentParser(description="EmptyX MissAV Acquisition Specialist Engine")
    parser.add_argument("url", nargs="?", default="", help="MissAV URL or JAV Code (e.g. SSIS-123)")
    parser.add_argument("-o", "--output-dir", default=".", help="Output directory path")
    parser.add_argument("-r", "--resolution", default="best", choices=["best", "1080p", "720p", "480p"], help="Desired resolution")
    parser.add_argument("-t", "--threads", type=int, default=16, help="Download threads (default: 16)")
    parser.add_argument("-m", "--save-metadata", action="store_true", help="Save poster image and .nfo metadata")
    parser.add_argument("-i", "--info", action="store_true", help="Inspect metadata and resolutions without downloading")
    parser.add_argument("-s", "--search", help="Search MissAV for videos by query or actress")
    parser.add_argument("--subfolder-by-actress", action="store_true", help="Organize output inside subfolder named after the primary actress")
    parser.add_argument("--tool-path", help="Explicit path to N_m3u8DL-RE or ffmpeg binary")
    parser.add_argument("--doh-url", default=DEFAULT_DOH, help=f"DNS-over-HTTPS resolver (default: {DEFAULT_DOH})")
    parser.add_argument("--proxy", help="HTTP or SOCKS5 proxy URL (e.g. socks5://127.0.0.1:10808)")
    parser.add_argument("--json-output", action="store_true", help="Output results in JSON format to stdout")
    parser.add_argument("--json-file", help="Path to write JSON results object upon completion")

    args = parser.parse_args()

    # Blueprint 06 Phase 3: Strict startup input validation before network/subprocess calls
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
        args.output_dir = str(resolve_safe_path(args.output_dir, must_exist=False))
        if args.json_file:
            args.json_file = str(resolve_safe_path(args.json_file, must_exist=False))
    except ValueError as exc:
        err_msg = str(exc)
        print(f"[MissAV] Input validation failed: {err_msg}", file=sys.stderr)
        write_validation_error(getattr(args, "json_file", None), err_msg, {"code": args.url})
        sys.exit(2)

    exit_code = asyncio.run(async_main(args))
    sys.exit(exit_code)


if __name__ == "__main__":
    main()
