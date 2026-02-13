"""
EmptyX.Downloader 2.0 - Download Configuration
Structured dataclasses that compile into yt-dlp option dicts.
"""

from __future__ import annotations

import re
from dataclasses import dataclass, field
from pathlib import Path
from typing import Optional


@dataclass
class FilterCriteria:
    """Smart filtering: date ranges, duration, title regex."""
    date_after: Optional[str] = None       # YYYYMMDD
    date_before: Optional[str] = None      # YYYYMMDD
    min_duration: Optional[int] = None     # seconds
    max_duration: Optional[int] = None     # seconds
    match_title: Optional[str] = None      # regex pattern
    reject_title: Optional[str] = None     # regex pattern
    min_views: Optional[int] = None
    max_views: Optional[int] = None

    def to_match_filter_func(self):
        """Return a callable for yt-dlp's match_filter option."""
        def _filter(info_dict, *, incomplete):
            title = info_dict.get("title", "")
            duration = info_dict.get("duration")
            view_count = info_dict.get("view_count")

            if self.match_title:
                if not re.search(self.match_title, title, re.IGNORECASE):
                    return f"Title '{title}' does not match /{self.match_title}/"

            if self.reject_title:
                if re.search(self.reject_title, title, re.IGNORECASE):
                    return f"Title '{title}' matches reject pattern /{self.reject_title}/"

            if duration is not None:
                if self.min_duration and duration < self.min_duration:
                    return f"Duration {duration}s < minimum {self.min_duration}s"
                if self.max_duration and duration > self.max_duration:
                    return f"Duration {duration}s > maximum {self.max_duration}s"

            if view_count is not None:
                if self.min_views and view_count < self.min_views:
                    return f"View count {view_count} < minimum {self.min_views}"
                if self.max_views and view_count > self.max_views:
                    return f"View count {view_count} > maximum {self.max_views}"

            return None  # Accept
        return _filter


@dataclass
class SubtitleConfig:
    """Subtitle acquisition strategy."""
    enabled: bool = False
    languages: list[str] = field(default_factory=lambda: ["en", "id"])
    auto_generated: bool = True
    embed: bool = True
    format: str = "srt"


@dataclass
class SponsorBlockConfig:
    """SponsorBlock integration for clean archiving."""
    enabled: bool = False
    remove_categories: list[str] = field(default_factory=lambda: [
        "sponsor", "selfpromo"
    ])
    mark_categories: list[str] = field(default_factory=lambda: [
        "intro", "outro", "preview"
    ])


@dataclass
class DownloadConfig:
    """
    Root configuration for a download job.
    Compiles into a yt-dlp options dict via build_ydl_opts().
    """
    # --- Output ---
    output_dir: str = "."
    output_template: str = "%(title)s.%(ext)s"
    archive_file: Optional[str] = None  # Path to download archive (skip existing)

    # --- Mode ---
    quality: str = "best"
    audio_only: bool = False
    audio_format: str = "mp3"
    audio_quality: str = "192"

    # --- Resilience ---
    retries: int = 10
    fragment_retries: int = 10
    concurrent_fragments: int = 4
    continue_dl: bool = True  # Resume partial downloads

    # --- Authentication ---
    cookies_file: Optional[str] = None
    browser_cookies: Optional[str] = None  # "chrome", "firefox", etc.

    # --- Metadata ---
    embed_thumbnail: bool = True
    embed_metadata: bool = True
    embed_chapters: bool = True
    write_info_json: bool = False

    # --- Sub-configs ---
    filters: FilterCriteria = field(default_factory=FilterCriteria)
    subtitles: SubtitleConfig = field(default_factory=SubtitleConfig)
    sponsorblock: SponsorBlockConfig = field(default_factory=SponsorBlockConfig)

    # --- Playlist ---
    playlist_items: Optional[str] = None  # e.g., "1-10", "1,3,5"
    playlist_reverse: bool = False
    break_on_existing: bool = False  # Stop when hitting already-downloaded video

    # --- Advanced ---
    proxy: Optional[str] = None
    rate_limit: Optional[str] = None  # e.g., "5M" for 5MB/s
    external_downloader: Optional[str] = None  # "aria2c"

    # Format map for quality presets
    QUALITY_MAP: dict = field(default_factory=lambda: {
        "best":  "bestvideo+bestaudio/best",
        "2160p": "bestvideo[height<=2160]+bestaudio/best[height<=2160]",
        "1440p": "bestvideo[height<=1440]+bestaudio/best[height<=1440]",
        "1080p": "bestvideo[height<=1080]+bestaudio/best[height<=1080]",
        "720p":  "bestvideo[height<=720]+bestaudio/best[height<=720]",
        "480p":  "bestvideo[height<=480]+bestaudio/best[height<=480]",
        "360p":  "bestvideo[height<=360]+bestaudio/best[height<=360]",
    }, repr=False)

    def build_ydl_opts(self) -> dict:
        """Compile this config into yt-dlp's options dictionary."""
        # --- Format selection ---
        if self.audio_only:
            format_spec = "bestaudio/best"
        else:
            format_spec = self.QUALITY_MAP.get(self.quality, self.QUALITY_MAP["best"])

        # --- Output template ---
        outtmpl = str(Path(self.output_dir) / self.output_template)

        opts: dict = {
            # Core
            "format": format_spec,
            "outtmpl": outtmpl,
            "merge_output_format": "mkv" if not self.audio_only else None,
            "restrictfilenames": False,
            "windowsfilenames": True,

            # Resilience
            "retries": self.retries,
            "fragment_retries": self.fragment_retries,
            "concurrent_fragment_downloads": self.concurrent_fragments,
            "continuedl": self.continue_dl,
            "ignoreerrors": True,
            "no_overwrites": True,

            # Metadata
            "writethumbnail": self.embed_thumbnail,
            "writeinfojson": self.write_info_json,

            # Post-processors (built below)
            "postprocessors": [],

            # Quiet mode (we handle output ourselves)
            "quiet": False,
            "no_warnings": False,
            "noprogress": False,
        }

        # --- Archive ---
        if self.archive_file:
            opts["download_archive"] = self.archive_file
        if self.break_on_existing:
            opts["break_on_existing"] = True

        # --- Authentication ---
        if self.cookies_file:
            opts["cookiefile"] = self.cookies_file
        elif self.browser_cookies:
            opts["cookiesfrombrowser"] = (self.browser_cookies,)

        # --- Proxy / Rate limit ---
        if self.proxy:
            opts["proxy"] = self.proxy
        if self.rate_limit:
            opts["ratelimit"] = self.rate_limit

        # --- External downloader ---
        if self.external_downloader:
            opts["external_downloader"] = self.external_downloader
            if self.external_downloader == "aria2c":
                opts["external_downloader_args"] = [
                    "--min-split-size=1M",
                    "--max-connection-per-server=16",
                    "--split=16",
                ]

        # --- Filters ---
        if self.filters.date_after:
            opts["dateafter"] = self.filters.date_after
        if self.filters.date_before:
            opts["datebefore"] = self.filters.date_before

        # Client-side match filter (duration, title regex, views)
        has_client_filters = any([
            self.filters.min_duration, self.filters.max_duration,
            self.filters.match_title, self.filters.reject_title,
            self.filters.min_views, self.filters.max_views,
        ])
        if has_client_filters:
            opts["match_filter"] = self.filters.to_match_filter_func()

        # --- Playlist ---
        if self.playlist_items:
            opts["playlist_items"] = self.playlist_items
        if self.playlist_reverse:
            opts["playlistreverse"] = True

        # --- Subtitles ---
        if self.subtitles.enabled:
            opts["writesubtitles"] = True
            opts["writeautomaticsub"] = self.subtitles.auto_generated
            opts["subtitleslangs"] = self.subtitles.languages
            opts["subtitlesformat"] = self.subtitles.format

        # --- Post-processors ---
        pp = opts["postprocessors"]

        # Audio extraction
        if self.audio_only:
            pp.append({
                "key": "FFmpegExtractAudio",
                "preferredcodec": self.audio_format,
                "preferredquality": self.audio_quality,
            })

        # Metadata embedding
        if self.embed_metadata:
            pp.append({
                "key": "FFmpegMetadata",
                "add_chapters": self.embed_chapters,
            })

        # Thumbnail embedding
        if self.embed_thumbnail:
            pp.append({"key": "EmbedThumbnail"})

        # Subtitle embedding
        if self.subtitles.enabled and self.subtitles.embed and not self.audio_only:
            pp.append({"key": "FFmpegEmbedSubtitle"})

        # Subtitle conversion
        if self.subtitles.enabled and self.subtitles.format:
            pp.append({
                "key": "FFmpegSubtitlesConvertor",
                "format": self.subtitles.format,
            })

        # SponsorBlock
        if self.sponsorblock.enabled:
            pp.append({
                "key": "SponsorBlock",
                "categories": self.sponsorblock.remove_categories,
            })
            pp.append({
                "key": "ModifyChapters",
                "remove_sponsor_segments": self.sponsorblock.remove_categories,
            })

        # Extractor args for resilience against YouTube throttling
        opts["extractor_args"] = {
            "youtube": {
                "player_client": ["web", "android"],
            }
        }

        # Clean None values
        opts = {k: v for k, v in opts.items() if v is not None}

        return opts
