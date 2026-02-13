# 🧪 Research Handoff Buffer

This file is a bridge between **Antigravity** and external **Super-Models**.

## 📥 External Model Responses
*Paste responses from Kimi, Gemini, or Perplexity below this line.*

---
<!-- PASTE START -->
Gemini Response: This architecture is designed for **Python 3.12+** and leverages the full power of **`yt-dlp`** (the active fork of youtube-dl). It focuses on decoupling configuration from execution, ensuring the core logic is resilient, stateless where possible, and highly observable.

Given your background in data analysis and Linux, I have structured this to be "pipe-friendly" and logging-centric.

### 1. Configuration Schema: `DownloadConfig`

Instead of passing a raw dictionary, we use a `dataclass` to enforce type safety and defaults. This maps high-level intents to `yt-dlp`'s low-level `ydl_opts`.

```python
from dataclasses import dataclass, field
from typing import Optional, List, Literal
from pathlib import Path

@dataclass
class DownloadConfig:
    # --- Paths & IO ---
    output_template: str = "%(title)s [%(id)s].%(ext)s"
    download_dir: Path = Path("./downloads")
    archive_file: Path = Path("./archive.txt")  # Tracks downloaded IDs to prevent duplicates
    
    # --- Quality & Format ---
    format_mode: Literal['best_video', 'audio_only', 'optimized_media'] = 'best_video'
    audio_format: str = 'mp3' # used if audio_only
    audio_quality: str = '0' # 0 is best
    
    # --- Smart Filters ---
    date_after: Optional[str] = None # YYYYMMDD
    date_before: Optional[str] = None
    min_duration: Optional[int] = None # Seconds
    max_duration: Optional[int] = None # Seconds (e.g., 60 for shorts)
    match_title_regex: Optional[str] = None
    
    # --- Resilience & Network ---
    retries: int = 10
    fragment_retries: int = 10
    proxy_url: Optional[str] = None
    
    # --- Authentication ---
    cookies_path: Optional[Path] = None # Netscape format
    browser_cookies: Optional[str] = None # e.g., 'chrome', 'firefox'
    
    # --- SOTA Features ---
    use_sponsorblock: bool = False
    embed_chapters: bool = True
    write_subs: bool = True
    sub_langs: List[str] = field(default_factory=lambda: ['en', 'id', 'ja']) # English, Indonesian, Japanese

```

---

### 2. The Functional Core: `DownloadManager`

This class wraps `yt_dlp.YoutubeDL`. It implements the **"Smart Filtering"** logic using a custom `match_filter` injection, which gives you granular control over what gets downloaded *before* the stream starts.

```python
import yt_dlp
import logging
import re
from datetime import datetime

# Setup Logging
logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(levelname)s - %(message)s')
logger = logging.getLogger("EmptyX.Core")

class DownloadManager:
    def __init__(self, config: DownloadConfig):
        self.config = config
        self.ydl_opts = self._build_opts()

    def _build_opts(self) -> dict:
        """Transpiles DownloadConfig into yt-dlp options dict."""
        
        opts = {
            # Filesystem
            'outtmpl': str(self.config.download_dir / self.config.output_template),
            'download_archive': str(self.config.archive_file),
            'restrictfilenames': True, # ASCII only, good for Linux/Scripting
            
            # Resilience
            'retries': self.config.retries,
            'fragment_retries': self.config.fragment_retries,
            'ignoreerrors': True, # Skip failed, continue batch
            'nocheckcertificate': False,
            
            # Network
            'proxy': self.config.proxy_url,
            
            # Metadata & Subtitles
            'writethumbnail': True,
            'addmetadata': True,
            'writesubtitles': self.config.write_subs,
            'subtitleslangs': self.config.sub_langs,
            'writeautomaticsub': True, # Fallback to auto-gen
            
            # Post-Processing
            'postprocessors': [],
            
            # Logic Injection
            'match_filter': self._smart_filter,
            'logger': logger,
            'progress_hooks': [self._progress_hook],
        }

        # Mode Handling
        if self.config.format_mode == 'audio_only':
            opts.update({
                'format': 'bestaudio/best',
                'postprocessors': [{
                    'key': 'FFmpegExtractAudio',
                    'preferredcodec': self.config.audio_format,
                    'preferredquality': self.config.audio_quality,
                }]
            })
        elif self.config.format_mode == 'best_video':
            opts['format'] = 'bestvideo+bestaudio/best'
            opts['merge_output_format'] = 'mkv' # Resilient container
            opts['postprocessors'].append({'key': 'FFmpegEmbedSubtitle'})

        # SOTA: Chapters & SponsorBlock
        if self.config.embed_chapters:
             opts['postprocessors'].append({'key': 'FFmpegMetadata', 'add_chapters': True})
        
        if self.config.use_sponsorblock:
            # Requires 'sponsorblock' pip package installed alongside yt-dlp
            opts['postprocessors'].append({
                'key': 'SponsorBlock',
                'categories': ['sponsor', 'intro', 'outro', 'selfpromo'],
                'when': 'after_filter'
            })

        # Auth
        if self.config.cookies_path:
            opts['cookiefile'] = str(self.config.cookies_path)
        elif self.config.browser_cookies:
            opts['cookiesfrombrowser'] = (self.config.browser_cookies, ) # Tuple required

        # Date Filtering (Native yt-dlp support)
        if self.config.date_after:
            opts['dateafter'] = self.config.date_after
        if self.config.date_before:
            opts['datebefore'] = self.config.date_before

        return opts

    def _smart_filter(self, info_dict, *, incomplete):
        """
        The Logic Gatekeeper.
        Returns None to accept, or a string reason to reject.
        """
        title = info_dict.get('title', '')
        duration = info_dict.get('duration', 0)
        
        # 1. Regex Title Filtering
        if self.config.match_title_regex:
            if not re.search(self.config.match_title_regex, title, re.IGNORECASE):
                return f"Title '{title}' does not match regex."

        # 2. Duration Logic
        if self.config.min_duration and duration < self.config.min_duration:
            return f"Duration {duration}s < min {self.config.min_duration}s."
            
        if self.config.max_duration and duration > self.config.max_duration:
            return f"Duration {duration}s > max {self.config.max_duration}s."

        # 3. Playlist Lazy Loading check (Optional advanced logic)
        # If you wanted to stop a playlist after X videos, you'd track state here.

        return None # Download proceeds

    def _progress_hook(self, d):
        """
        Real-time status emitter. 
        In a headless environment, this writes to logs or a socket.
        """
        if d['status'] == 'downloading':
            p = d.get('_percent_str', '0%').replace('%','')
            # Log every 10% to avoid spamming I/O
            # logger.debug(f"Progress: {p}% | Speed: {d.get('_speed_str')} | ETA: {d.get('_eta_str')}")
        elif d['status'] == 'finished':
            logger.info(f"Download Complete: {d['filename']}")

    def run(self, urls: List[str]):
        """Main execution entry point."""
        logger.info(f"Starting Batch with {len(urls)} URLs")
        with yt_dlp.YoutubeDL(self.ydl_opts) as ydl:
            try:
                error_code = ydl.download(urls)
                return error_code
            except Exception as e:
                logger.error(f"Critical Batch Failure: {e}")
                raise

```

### 3. Usage Example (The "Playground" Script)

This is how you would invoke it for a specific task, like archiving a math channel but skipping Shorts.

```python
if __name__ == "__main__":
    # Scenario: Archive '3Blue1Brown' style videos, but skip Shorts (<60s)
    # and only from 2025 onwards.
    
    config = DownloadConfig(
        download_dir=Path("./math_archive"),
        format_mode='best_video',
        date_after="20250101",
        max_duration=None, # No max limit
        min_duration=61,   # Filter out Shorts
        browser_cookies='chrome', # Use your logged-in session
        embed_chapters=True,
        use_sponsorblock=True
    )
    
    manager = DownloadManager(config)
    
    targets = [
        "https://www.youtube.com/@3blue1brown", # Channel URL
        "https://www.youtube.com/watch?v=dQw4w9WgXcQ" # Single Video
    ]
    
    manager.run(targets)

```

### 4. SOTA 2026 Feature List & Enhancements

To make this truly "EmptyX 2.0", ensure these specific integrations are present:

* **SponsorBlock Integration (API V3):**
* Essential for "clean" archiving. The `postprocessors` logic in the code above handles this. It modifies the file *after* download to remove segments flagged as "Sponsor" or "Intermission" by the community.


* **PhantomJS Removal / Client Impersonation:**
* Google is aggressively blocking automated requests. Ensure your `yt-dlp` is up to date. The `extractor_args` option (not fully shown above but critical) can be used to impersonate iOS or Android clients to bypass age-gating or throttling:
* `'extractor_args': {'youtube': {'player_client': ['android', 'ios']}}`


* **Thumbnail Embedding:**
* Use `Mutagen` (Python lib) under the hood if `ffmpeg` fails, but `FFmpegEmbedSubtitle` and `FFmpegMetadata` are usually sufficient.


* **Parallel Fragment Downloading:**
* For massive files (4K/8K), enable concurrent fragment downloads:
* `'concurrent_fragment_downloads': 4` (Add this to `_build_opts`).



### Next Step for You

Would you like me to write a **JSON Manifest Generator** that runs *after* the download? This would scan the downloaded files and create a structured dataset (Title, Date, Duration, FilePath) suitable for your **data analysis** projects or to feed into your **personal website**.

Kimi Resoponse:  I'll architect the functional core of EmptyX.Downloader 2.0. This is a substantial design task requiring deep knowledge of yt-dlp's 2025/2026 capabilities and resilient download architecture. Let me search for the latest yt-dlp features and best practices.  
 Based on my research of the latest yt-dlp capabilities (2025/2026), I'll architect the **EmptyX.Downloader 2.0** functional core. This design emphasizes state machine resilience, advanced filtering, and bleeding-edge yt-dlp features.

---

## 1. Python Class Architecture

### Core State Machine Design

```python
"""
EmptyX.Downloader 2.0 - Functional Core Architecture
State Machine: IDLE -> EXTRACTING -> FILTERING -> DOWNLOADING -> POST_PROCESSING -> COMPLETED
                                      |-> RETRYING (on failure) -> DOWNLOADING
                                      |-> PAUSED (persistent state)
"""

from __future__ import annotations

import json
import re
import sqlite3
import threading
import time
from dataclasses import dataclass, field, asdict
from datetime import datetime, timedelta
from enum import Enum, auto
from pathlib import Path
from typing import Any, Callable, Optional, Protocol, TypeVar, Generic
from contextlib import contextmanager
import logging

import yt_dlp
from yt_dlp.utils import DownloadError, ExtractorError


class DownloadState(Enum):
    """Finite state machine states for resilient download lifecycle"""
    IDLE = auto()
    EXTRACTING = auto()
    FILTERING = auto()
    QUEUED = auto()
    DOWNLOADING = auto()
    PAUSED = auto()
    RETRYING = auto()
    POST_PROCESSING = auto()
    COMPLETED = auto()
    FAILED = auto()
    CANCELLED = auto()


@dataclass(frozen=True)
class FilterCriteria:
    """Immutable filter configuration for deterministic playlist processing"""
    date_range: Optional[tuple[datetime, datetime]] = None
    duration_range: Optional[tuple[int, int]] = None  # seconds (min, max)
    title_regex: Optional[re.Pattern] = None
    exclude_regex: Optional[re.Pattern] = None
    min_view_count: Optional[int] = None
    max_view_count: Optional[int] = None
    channel_whitelist: Optional[set[str]] = None
    channel_blacklist: Optional[set[str]] = None
    categories: Optional[set[str]] = None
    
    def to_ytdlp_match_filter(self) -> str:
        """Compile filters into yt-dlp match-filter string"""
        conditions = []
        
        if self.duration_range:
            min_d, max_d = self.duration_range
            conditions.append(f"duration > {min_d} & duration < {max_d}")
        
        if self.date_range:
            after, before = self.date_range
            conditions.append(f"upload_date >= {after.strftime('%Y%m%d')}")
            conditions.append(f"upload_date <= {before.strftime('%Y%m%d')}")
        
        if self.min_view_count:
            conditions.append(f"view_count >= {self.min_view_count}")
        
        return " & ".join(conditions) if conditions else None


@dataclass
class MediaFormat:
    """Structured format selection with codec preferences"""
    video_codec_priority: list[str] = field(default_factory=lambda: ["av01", "vp9", "h264"])
    audio_codec_priority: list[str] = field(default_factory=lambda: ["opus", "aac", "mp3"])
    max_resolution: int = 2160  # 4K
    min_resolution: int = 720
    prefer_hdr: bool = False
    audio_quality: str = "0"  # 0-10, 0 is best
    
    def build_format_string(self) -> str:
        """Generate advanced yt-dlp format selector"""
        vcodec = "/".join(f"[vcodec^={c}]" for c in self.video_codec_priority)
        acodec = "/".join(f"[acodec^={c}]" for c in self.audio_codec_priority)
        
        return (
            f"bestvideo[height<={self.max_resolution}][height>={self.min_resolution}]{vcodec}+"
            f"bestaudio[height=0]{acodec}/"
            f"best[height<={self.max_resolution}]"
        )


@dataclass
class SubtitleConfig:
    """Granular subtitle acquisition strategy"""
    languages: list[str] = field(default_factory=lambda: ["en.*", "ja", "ko", "de", "fr"])
    auto_generated: bool = True
    manual_preferred: bool = True
    formats: list[str] = field(default_factory=lambda: ["vtt", "srt", "ass"])
    embed: bool = True
    convert_to: Optional[str] = "srt"
    
    def get_lang_string(self) -> str:
        """Generate language selector with regex support"""
        langs = ",".join(self.languages)
        if self.manual_preferred and not self.auto_generated:
            # Prefer manual, exclude auto-generated
            return f"{langs},-orig"
        return langs


@dataclass
class AudioExtractionProfile:
    """Music-mode configuration with metadata preservation"""
    enabled: bool = False
    format: str = "flac"  # flac, mp3, opus, m4a
    quality: str = "0"    # VBR quality or bitrate like "320K"
    embed_thumbnail: bool = True
    add_metadata: bool = True
    split_chapters: bool = False  # For audiobooks/live albums
    
    def to_postprocessor_opts(self) -> dict:
        """Generate ExtractAudio postprocessor configuration"""
        if not self.enabled:
            return {}
        return {
            "key": "ExtractAudio",
            "preferredcodec": self.format,
            "preferredquality": self.quality,
        }


class StatePersistenceManager:
    """
    SQLite-backed state persistence for crash recovery and pause/resume.
    Handles atomic state transitions and checkpointing.
    """
    
    def __init__(self, db_path: Path):
        self.db_path = db_path
        self._local = threading.local()
        self._init_db()
    
    def _init_db(self):
        with self._connection() as conn:
            conn.executescript("""
                CREATE TABLE IF NOT EXISTS download_state (
                    id TEXT PRIMARY KEY,
                    url TEXT NOT NULL,
                    state TEXT NOT NULL,
                    progress REAL DEFAULT 0,
                    metadata TEXT,
                    error_count INTEGER DEFAULT 0,
                    last_error TEXT,
                    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                    resumed_at TIMESTAMP
                );
                
                CREATE TABLE IF NOT EXISTS archive (
                    video_id TEXT PRIMARY KEY,
                    extractor TEXT,
                    downloaded_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                    file_path TEXT,
                    metadata_hash TEXT
                );
                
                CREATE INDEX IF NOT EXISTS idx_state ON download_state(state);
                CREATE INDEX IF NOT EXISTS idx_archive_extractor ON archive(extractor);
            """)
    
    @contextmanager
    def _connection(self):
        if not hasattr(self._local, "conn"):
            self._local.conn = sqlite3.connect(self.db_path)
            self._local.conn.row_factory = sqlite3.Row
        try:
            yield self._local.conn
        except Exception:
            self._local.conn.rollback()
            raise
    
    def checkpoint(self, entry_id: str, state: DownloadState, 
                   progress: float = 0, metadata: dict = None):
        """Atomic state checkpoint with automatic retry logic tracking"""
        with self._connection() as conn:
            conn.execute("""
                INSERT INTO download_state 
                (id, url, state, progress, metadata, updated_at)
                VALUES (?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    state=excluded.state,
                    progress=excluded.progress,
                    metadata=excluded.metadata,
                    updated_at=excluded.updated_at,
                    resumed_at=CASE 
                        WHEN excluded.state='DOWNLOADING' 
                        AND download_state.state='PAUSED' 
                        THEN CURRENT_TIMESTAMP 
                        ELSE download_state.resumed_at 
                    END
            """, (entry_id, metadata.get("url") if metadata else None,
                  state.name, progress, json.dumps(metadata) if metadata else None,
                  datetime.now().isoformat()))
            conn.commit()
    
    def is_archived(self, video_id: str) -> bool:
        """Check archive for deduplication"""
        with self._connection() as conn:
            cur = conn.execute("SELECT 1 FROM archive WHERE video_id = ?", (video_id,))
            return cur.fetchone() is not None
    
    def add_to_archive(self, video_id: str, extractor: str, 
                       file_path: Path, metadata_hash: str):
        """Idempotent archive insertion"""
        with self._connection() as conn:
            conn.execute("""
                INSERT OR IGNORE INTO archive 
                (video_id, extractor, file_path, metadata_hash)
                VALUES (?, ?, ?, ?)
            """, (video_id, extractor, str(file_path), metadata_hash))
            conn.commit()
    
    def get_resumable(self) -> list[dict]:
        """Retrieve interrupted downloads for batch recovery"""
        with self._connection() as conn:
            cur = conn.execute("""
                SELECT * FROM download_state 
                WHERE state IN ('PAUSED', 'RETRYING', 'DOWNLOADING')
                AND error_count < 5
                ORDER BY updated_at DESC
            """)
            return [dict(row) for row in cur.fetchall()]


class ResilientDownloadManager:
    """
    Core orchestrator implementing circuit breaker pattern,
    exponential backoff, and graceful degradation.
    """
    
    def __init__(
        self,
        config: DownloadConfiguration,
        state_manager: StatePersistenceManager,
        logger: Optional[logging.Logger] = None
    ):
        self.config = config
        self.state = state_manager
        self.logger = logger or logging.getLogger(__name__)
        
        # Circuit breaker state
        self._consecutive_failures = 0
        self._circuit_open_until: Optional[datetime] = None
        self._max_retries = 5
        self._base_delay = 5  # seconds
        
        # Threading
        self._lock = threading.RLock()
        self._active_downloads: dict[str, threading.Thread] = {}
        self._pause_event = threading.Event()
        self._pause_event.set()  # Initially not paused
        
        # yt-dlp instance (lazy initialization)
        self._ydl: Optional[yt_dlp.YoutubeDL] = None
    
    def _get_ydl_opts(self) -> dict:
        """Compile configuration into yt-dlp options dictionary"""
        opts = {
            # Core behavior
            "quiet": False,
            "no_warnings": False,
            "ignoreerrors": True,  # Continue on individual video errors
            "skip_download": False,
            
            # Resilience
            "retries": 10,
            "fragment_retries": 10,
            "retry_sleep": self._retry_sleep_function,
            "file_access_retries": 5,
            "skip_unavailable_fragments": True,
            "keep_fragments": False,
            
            # Performance
            "concurrent_fragments": self.config.network.concurrent_fragments,
            "buffersize": 1024 * 1024,  # 1MB
            "http_chunk_size": 10485760,  # 10MB chunks
            
            # Authentication
            "cookiefile": self.config.auth.cookie_file,
            "cookiesfrombrowser": self.config.auth.browser_cookies,
            "netrc": self.config.auth.use_netrc,
            "netrc_location": self.config.auth.netrc_path,
            
            # Output & Naming
            "outtmpl": self.config.output.template,
            "paths": self.config.output.paths,
            "restrictfilenames": False,
            "windowsfilenames": True,
            
            # Archive & Deduplication
            "download_archive": str(self.config.output.archive_file) if self.config.output.archive_file else None,
            "force_download_archive": True,
            "break_on_existing": True,  # Stop playlist processing if exists
            
            # Filtering
            "match_filter": self.config.filters.to_ytdlp_match_filter(),
            "playlist_items": self.config.playlist.item_range,
            "playlistreverse": self.config.playlist.reverse,
            "playlistrandom": self.config.playlist.randomize,
            
            # Format Selection
            "format": self.config.format.build_format_string(),
            "merge_output_format": "mkv",  # Most flexible container
            
            # Subtitles
            "writesubtitles": self.config.subtitles.manual_preferred,
            "writeautomaticsub": self.config.subtitles.auto_generated,
            "subtitleslangs": self.config.subtitles.get_lang_string(),
            "subtitlesformat": "/".join(self.config.subtitles.formats),
            "embedsubtitles": self.config.subtitles.embed and not self.config.audio.enabled,
            
            # Metadata & Thumbnails
            "writethumbnail": True,
            "embedthumbnail": self.config.metadata.embed_thumbnail,
            "writeinfojson": self.config.metadata.write_infojson,
            "embed_info_json": self.config.metadata.embed_infojson,
            "writedescription": self.config.metadata.write_description,
            "writeannotations": False,
            
            # Chapters
            "writechapters": self.config.metadata.write_chapters,
            "embed_chapters": self.config.metadata.embed_chapters,
            "split_chapters": self.config.audio.split_chapters,
            
            # Post-processors (order matters)
            "postprocessors": self._build_postprocessors(),
            
            # Hooks
            "progress_hooks": [self._progress_hook],
            "postprocessor_hooks": [self._postprocess_hook],
            
            # Extractor args for specific sites
            "extractor_args": {
                "youtube": {
                    "player_client": ["web", "android"],
                    "include_incomplete_formats": True,
                },
                "generic": {
                    "hls_split_discontinuity": True,
                }
            },
            
            # SponsorBlock integration (2026 SOTA)
            "sponsorblock_mark": self.config.sponsorblock.mark_categories,
            "sponsorblock_remove": self.config.sponsorblock.remove_categories,
            "sponsorblock_api": "https://sponsor.ajay.app",
        }
        
        # Conditional options
        if self.config.network.rate_limit:
            opts["ratelimit"] = self.config.network.rate_limit
        
        if self.config.network.proxy:
            opts["proxy"] = self.config.network.proxy
        
        return opts
    
    def _build_postprocessors(self) -> list[dict]:
        """Construct postprocessor chain based on configuration"""
        pp = []
        
        # 1. SponsorBlock chapter modification
        if self.config.sponsorblock.enabled:
            pp.append({
                "key": "SponsorBlock",
                "categories": self.config.sponsorblock.remove_categories,
                "action": "remove",
            })
            pp.append({
                "key": "ModifyChapters",
                "remove_sponsor_segments": self.config.sponsorblock.remove_categories,
                "force_keyframes": False,
            })
        
        # 2. Metadata embedding (before audio extraction to preserve in audio)
        if self.config.metadata.embed_metadata:
            pp.append({
                "key": "Metadata",
                "add_metadata": True,
                "add_chapters": self.config.metadata.embed_chapters,
                "add_infojson": self.config.metadata.embed_infojson,
            })
        
        # 3. Thumbnail embedding
        if self.config.metadata.embed_thumbnail:
            pp.append({
                "key": "EmbedThumbnail",
                "already_have_thumbnail": False,
            })
        
        # 4. Subtitle conversion and embedding
        if self.config.subtitles.convert_to:
            pp.append({
                "key": "SubtitlesConvertor",
                "format": self.config.subtitles.convert_to,
            })
        
        # 5. Audio extraction (if music mode)
        if self.config.audio.enabled:
            pp.append(self.config.audio.to_postprocessor_opts())
            # Re-embed metadata after audio extraction
            pp.append({
                "key": "Metadata",
                "add_metadata": True,
            })
        
        # 6. Chapter splitting (for audiobooks)
        if self.config.audio.split_chapters:
            pp.append({
                "key": "SplitChapters",
            })
        
        # 7. Final fixes
        pp.append({
            "key": "FixupM4a",
        })
        pp.append({
            "key": "FFmpegFixupTimestamp",
        })
        
        return pp
    
    def _retry_sleep_function(self, attempt: int, error: Exception) -> float:
        """Exponential backoff with jitter for resilience"""
        if isinstance(error, ExtractorError):
            # Don't retry extractor errors (usually permanent)
            raise error
        
        delay = min(self._base_delay * (2 ** attempt), 300)  # Max 5 minutes
        jitter = (hash(str(error)) % 10) / 10  # 0-1s jitter
        return delay + jitter
    
    def _progress_hook(self, d: dict):
        """Real-time progress tracking with pause support"""
        entry_id = d.get("info_dict", {}).get("id", "unknown")
        
        # Check for pause signal
        self._pause_event.wait()
        
        if d["status"] == "downloading":
            progress = d.get("downloaded_bytes", 0) / d.get("total_bytes", 1)
            self.state.checkpoint(entry_id, DownloadState.DOWNLOADING, progress, d)
            
        elif d["status"] == "finished":
            self.logger.info(f"Download finished: {d['filename']}")
            
        elif d["status"] == "error":
            self._handle_error(entry_id, d.get("error"))
    
    def _postprocess_hook(self, d: dict):
        """Track post-processing state"""
        entry_id = d.get("info_dict", {}).get("id", "unknown")
        if d["status"] == "started":
            self.state.checkpoint(entry_id, DownloadState.POST_PROCESSING, 0.9, d)
        elif d["status"] == "finished":
            self._register_completion(entry_id, d)
    
    def _handle_error(self, entry_id: str, error: Exception):
        """Circuit breaker pattern implementation"""
        with self._lock:
            self._consecutive_failures += 1
            if self._consecutive_failures >= 5:
                self._circuit_open_until = datetime.now() + timedelta(minutes=5)
                self.logger.error("Circuit breaker opened - too many failures")
        
        self.state.checkpoint(entry_id, DownloadState.RETRYING, 0, {"error": str(error)})
    
    def execute(self, url: str, lazy_load: bool = True) -> Iterator[DownloadResult]:
        """
        Main execution entry with lazy loading for massive playlists.
        Yields results as they complete for memory efficiency.
        """
        if self._circuit_open_until and datetime.now() < self._circuit_open_until:
            raise RuntimeError("Circuit breaker is open - too many recent failures")
        
        opts = self._get_ydl_opts()
        
        with yt_dlp.YoutubeDL(opts) as ydl:
            self._ydl = ydl
            
            # Phase 1: Extraction with lazy loading
            self.state.checkpoint(url, DownloadState.EXTRACTING)
            
            try:
                if lazy_load:
                    # Generator-based lazy extraction for massive playlists
                    for entry in self._lazy_extract(ydl, url):
                        if self._should_process(entry):
                            result = self._process_entry(ydl, entry)
                            yield result
                else:
                    # Batch extraction (memory intensive)
                    info = ydl.extract_info(url, download=False)
                    entries = info.get("entries", [info])
                    for entry in entries:
                        if entry and self._should_process(entry):
                            yield self._process_entry(ydl, entry)
                            
            except Exception as e:
                self.logger.exception("Extraction failed")
                self.state.checkpoint(url, DownloadState.FAILED, error=str(e))
                raise
    
    def _lazy_extract(self, ydl: yt_dlp.YoutubeDL, url: str):
        """
        Memory-efficient generator for large playlists.
        Uses playlist_items slicing and generator protocol.
        """
        # First, get playlist metadata without entries
        playlist_info = ydl.extract_info(url, download=False, process=False)
        
        total_entries = playlist_info.get("playlist_count", 0)
        self.logger.info(f"Lazy loading {total_entries} entries")
        
        # Process in chunks to maintain low memory footprint
        chunk_size = 100
        for start in range(1, total_entries + 1, chunk_size):
            end = min(start + chunk_size - 1, total_entries)
            
            # Temporarily set item range
            ydl.params["playlist_items"] = f"{start}-{end}"
            
            chunk_info = ydl.extract_info(url, download=False)
            for entry in chunk_info.get("entries", []):
                if entry:
                    yield entry
    
    def _should_process(self, entry: dict) -> bool:
        """Apply client-side filtering beyond yt-dlp's match_filter"""
        # Archive check
        video_id = entry.get("id")
        if self.state.is_archived(video_id):
            self.logger.debug(f"Skipping archived video: {video_id}")
            return False
        
        # Regex title filtering (client-side for complex patterns)
        title = entry.get("title", "")
        filters = self.config.filters
        
        if filters.title_regex and not filters.title_regex.search(title):
            return False
        if filters.exclude_regex and filters.exclude_regex.search(title):
            return False
        
        # Channel filtering
        channel = entry.get("channel") or entry.get("uploader", "")
        if filters.channel_whitelist and channel not in filters.channel_whitelist:
            return False
        if filters.channel_blacklist and channel in filters.channel_blacklist:
            return False
        
        return True
    
    def _process_entry(self, ydl: yt_dlp.YoutubeDL, entry: dict) -> DownloadResult:
        """Process single entry with full state management"""
        entry_id = entry["id"]
        
        try:
            self.state.checkpoint(entry_id, DownloadState.DOWNLOADING, 0, entry)
            
            # Actual download
            ydl.process_ie_result(entry, download=True)
            
            self._consecutive_failures = 0  # Reset circuit breaker
            self.state.checkpoint(entry_id, DownloadState.COMPLETED, 1.0)
            
            return DownloadResult(
                id=entry_id,
                status=DownloadState.COMPLETED,
                file_path=self._resolve_output_path(entry),
                metadata=entry
            )
            
        except Exception as e:
            self._handle_error(entry_id, e)
            return DownloadResult(
                id=entry_id,
                status=DownloadState.FAILED,
                error=str(e),
                metadata=entry
            )
    
    def pause(self):
        """Graceful pause - stops new fragments, completes current"""
        self._pause_event.clear()
        self.logger.info("Download paused")
    
    def resume(self):
        """Resume from checkpoint"""
        self._pause_event.set()
        # Resume interrupted downloads
        for item in self.state.get_resumable():
            self.logger.info(f"Resuming: {item['url']}")
            # Re-queue for processing
    
    def shutdown(self):
        """Graceful shutdown with state preservation"""
        self.pause()
        # Wait for active downloads to checkpoint
        for thread in self._active_downloads.values():
            thread.join(timeout=30)
```

---

## 2. Configuration Schema

```python
@dataclass
class NetworkConfiguration:
    concurrent_fragments: int = 4  # Multi-threaded HLS/DASH
    rate_limit: Optional[int] = None  # bytes/sec
    proxy: Optional[str] = None
    timeout: int = 30
    retries: int = 10
    
    # 2026 SOTA: Aria2c integration for HLS/DASH
    external_downloader: Optional[str] = "native"  # or "aria2c"
    external_downloader_args: list[str] = field(default_factory=list)


@dataclass
class AuthenticationConfig:
    cookie_file: Optional[Path] = None  # Netscape format
    browser_cookies: Optional[str] = None  # "firefox", "chrome", etc.
    browser_profile: Optional[str] = None
    use_netrc: bool = False
    netrc_path: Optional[Path] = None
    netrc_cmd: Optional[str] = None  # For encrypted netrc


@dataclass
class SponsorBlockConfig:
    """2026 SOTA: Automatic sponsor segment handling"""
    enabled: bool = True
    mark_categories: list[str] = field(default_factory=lambda: [
        "sponsor", "intro", "outro", "selfpromo", "preview"
    ])
    remove_categories: list[str] = field(default_factory=lambda: [
        "sponsor", "selfpromo"
    ])
    api_url: str = "https://sponsor.ajay.app"


@dataclass
class DownloadConfiguration:
    """Root configuration aggregate"""
    filters: FilterCriteria = field(default_factory=FilterCriteria)
    format: MediaFormat = field(default_factory=MediaFormat)
    subtitles: SubtitleConfig = field(default_factory=SubtitleConfig)
    audio: AudioExtractionProfile = field(default_factory=AudioExtractionProfile)
    metadata: MetadataConfig = field(default_factory=MetadataConfig)
    network: NetworkConfiguration = field(default_factory=NetworkConfiguration)
    auth: AuthenticationConfig = field(default_factory=AuthenticationConfig)
    sponsorblock: SponsorBlockConfig = field(default_factory=SponsorBlockConfig)
    output: OutputConfig = field(default_factory=OutputConfig)
    playlist: PlaylistConfig = field(default_factory=PlaylistConfig)
    
    @classmethod
    def from_yaml(cls, path: Path) -> "DownloadConfiguration":
        """Load with validation"""
        import yaml
        with open(path) as f:
            data = yaml.safe_load(f)
        return cls(**data)
```

---

## 3. SOTA 2026 Feature List

Based on the latest yt-dlp research , here are the bleeding-edge features to include:

### A. **Advanced Post-Processors (2026)**

| Feature | Implementation | yt-dlp Option |
|---------|---------------|---------------|
| **SponsorBlock Integration** | Auto-skip sponsor segments | `--sponsorblock-remove` |
| **Chapter-Aware Splitting** | Split by video chapters | `--split-chapters` |
| **Keyframe-Forced Cuts** | Clean chapter boundaries | `--force-keyframes-at-cuts` |
| **Multi-format Thumbnails** | WebP/JPG/PNG conversion | `--convert-thumbnails` |
| **FFmpeg Metadata Embedding** | Rich metadata injection | `--embed-metadata` |

### B. **Resilience & Performance**

```python
# 2026 SOTA: Fragment-level parallelization
"concurrent_fragments": 8,  # Increased from 4 in 2025

# Dynamic MPD manifest handling for DRM-free DASH
"allow_dynamic_mpd": True,

# HLS discontinuity handling (ad break removal)
"hls_split_discontinuity": True,

# Aria2c integration for HLS/DASH (experimental 2026)
"external_downloader": "aria2c",
"external_downloader_args": ["--max-concurrent-downloads=16", "--split=16"],
```

### C. **Authentication Evolution (2026)**

- **Browser Cookie Extraction**: `--cookies-from-browser firefox::container` 
- **Encrypted Netrc**: `--netrc-cmd 'gpg --decrypt ~/.auth.gpg'` 
- **Client Certificates**: For corporate/MSO authentication 

### D. **Smart Filtering (2026)**

```python
# Date math in output templates
"outtmpl": "%(upload_date>%Y-%m-%d)s - %(title)s.%(ext)s"

# Break on match filters (stop playlist when condition met)
"break_match_filter": "duration > 3600",  # Stop at long videos

# Playlist concatenation for single-show content
"concat_playlist": "multi_video",
```

### E. **Subtitle Intelligence**

```python
# Auto-generated vs manual preference hierarchy
"subtitleslangs": ["en.*", "-en-orig", "ja"],  # Exclude auto-gen if manual exists

# Manifest subtitle extraction (HLS/WebVTT)
"extractor_args": {
    "generic": {
        "manifest_subtitles": True,
    }
}
```

### F. **Plugin Architecture (2026)**

```python
# Custom extractors/postprocessors via plugin system
"plugin_dirs": ["./plugins"],
"use_postprocessor": "CustomPP:when=post_process;arg1=val1",
```

---

## 4. Usage Example

```python
# Configuration for "Music Mode" - Audio extraction with rich metadata
config = DownloadConfiguration(
    filters=FilterCriteria(
        duration_range=(120, 600),  # 2-10 minute tracks
        title_regex=re.compile(r"\(Official (Audio|Video)\)", re.I),
    ),
    audio=AudioExtractionProfile(
        enabled=True,
        format="flac",
        quality="0",
        embed_thumbnail=True,
        split_chapters=False,
    ),
    subtitles=SubtitleConfig(
        languages=["en.*", "ja", "lyrics"],
        auto_generated=False,  # Prefer official lyrics
        embed=False,  # Keep separate for music
    ),
    sponsorblock=SponsorBlockConfig(
        remove_categories=["sponsor", "selfpromo", "music_offtopic"],
    ),
    metadata=MetadataConfig(
        embed_metadata=True,
        embed_thumbnail=True,
        write_infojson=True,
    ),
)

# Initialize with SQLite persistence
state_mgr = StatePersistenceManager(Path("./downloads.db"))
manager = ResilientDownloadManager(config, state_mgr)

# Execute with lazy loading for massive playlists
for result in manager.execute("https://youtube.com/playlist?list=...", lazy_load=True):
    print(f"{result.id}: {result.status}")
```

This architecture provides **state-machine resilience**, **memory-efficient lazy loading**, and **2026-grade yt-dlp feature utilization** while maintaining clean separation of concerns for the UI layer you may add later.
<!-- PASTE END -->

---

## 📋 Antigravity Instructions
1. Read the pasted content above.
2. Cross-reference with local `.agent/lessons` and `.agent/protocols`.
3. Synthesize the findings into an `implementation_plan.md`.
4. Clear this buffer after the plan is finalized.
