"""
EmptyX.Downloader 2.0 - Download Manager
Resilient orchestrator wrapping yt-dlp with state persistence,
smart filtering, and crash recovery.
"""

from __future__ import annotations

import logging
import sys
from pathlib import Path
from typing import Optional

import yt_dlp

from .download_config import DownloadConfig
from .persistence import DownloadState, PersistenceManager

# Module logger
logger = logging.getLogger("EmptyX.YouTube")


class DownloadManager:
    """
    Core download orchestrator.
    Wraps yt_dlp.YoutubeDL with hooks for state persistence,
    progress reporting, and archive deduplication.
    """

    def __init__(
        self,
        config: DownloadConfig,
        persistence: Optional[PersistenceManager] = None,
    ):
        self.config = config
        self.db = persistence or PersistenceManager()
        self._current_video_id: Optional[str] = None
        self._current_title: Optional[str] = None
        self._stats = {"downloaded": 0, "skipped": 0, "failed": 0, "total": 0}

    # --- Public API ---

    def download(self, urls: list[str]) -> dict:
        """
        Download one or more URLs (videos, playlists, channels).
        Returns a stats dict with counts.
        """
        opts = self.config.build_ydl_opts()
        opts["progress_hooks"] = [self._progress_hook]
        opts["postprocessor_hooks"] = [self._postprocess_hook]

        logger.info(f"Starting batch download: {len(urls)} URL(s)")
        logger.info(f"Output: {self.config.output_dir}")

        if self.config.archive_file:
            logger.info(f"Archive: {self.config.archive_file}")

        with yt_dlp.YoutubeDL(opts) as ydl:
            for url in urls:
                self._download_single(ydl, url)

        logger.info(
            f"Batch complete — "
            f"Downloaded: {self._stats['downloaded']}, "
            f"Skipped: {self._stats['skipped']}, "
            f"Failed: {self._stats['failed']}"
        )
        return self._stats

    def download_single(self, url: str) -> dict:
        """Convenience wrapper for a single URL."""
        return self.download([url])

    def resume(self) -> dict:
        """Resume all incomplete jobs from the database."""
        resumable = self.db.get_resumable_jobs()
        if not resumable:
            logger.info("No incomplete jobs to resume.")
            return self._stats

        urls = [job["url"] for job in resumable]
        logger.info(f"Resuming {len(urls)} incomplete job(s)")
        return self.download(urls)

    def get_stats(self) -> dict:
        """Return combined runtime + archive stats."""
        db_stats = self.db.get_stats()
        return {**self._stats, **db_stats}

    # --- Internal ---

    def _download_single(self, ydl: yt_dlp.YoutubeDL, url: str):
        """Process a single URL through extraction + download."""
        try:
            # Phase 1: Extract info (to register jobs in DB)
            logger.info(f"Extracting: {url}")
            info = ydl.extract_info(url, download=False)

            if info is None:
                logger.warning(f"Could not extract info for: {url}")
                self._stats["failed"] += 1
                return

            # Handle playlist vs single video
            entries = info.get("entries")
            if entries is not None:
                # It's a playlist/channel — process each entry
                playlist_title = info.get("title", "Unknown Playlist")
                logger.info(f"Playlist: {playlist_title}")

                entry_list = list(entries)  # Materialize for counting
                self._stats["total"] += len(entry_list)
                logger.info(f"Found {len(entry_list)} video(s) in playlist")

                for entry in entry_list:
                    if entry is None:
                        self._stats["skipped"] += 1
                        continue
                    self._process_entry(ydl, entry, url)
            else:
                # Single video
                self._stats["total"] += 1
                self._process_entry(ydl, info, url)

        except yt_dlp.utils.DownloadError as e:
            logger.error(f"Download error for {url}: {e}")
            self._stats["failed"] += 1
        except Exception as e:
            logger.exception(f"Unexpected error for {url}: {e}")
            self._stats["failed"] += 1

    def _process_entry(self, ydl: yt_dlp.YoutubeDL, entry: dict, source_url: str):
        """Process a single video entry with DB tracking."""
        video_id = entry.get("id", "unknown")
        title = entry.get("title", "Unknown")
        self._current_video_id = video_id
        self._current_title = title

        # Check archive for dedup (in addition to yt-dlp's own archive)
        if self.db.is_archived(video_id):
            logger.info(f"Skipping (archived): {title}")
            self._stats["skipped"] += 1
            return

        # Register job
        self.db.create_job(video_id, entry.get("webpage_url", source_url), title)
        self.db.update_job(video_id, DownloadState.DOWNLOADING)

        try:
            # Actual download
            ydl.process_ie_result(entry, download=True)

            # Success — archive it
            file_path = ydl.prepare_filename(entry)
            self.db.update_job(
                video_id, DownloadState.COMPLETED, progress=1.0, file_path=file_path
            )
            self.db.add_to_archive(
                video_id,
                extractor=entry.get("extractor", "youtube"),
                title=title,
                file_path=file_path,
            )
            self._stats["downloaded"] += 1
            logger.info(f"Completed: {title}")

        except yt_dlp.utils.DownloadError as e:
            self.db.update_job(
                video_id, DownloadState.FAILED, error_msg=str(e)
            )
            self._stats["failed"] += 1
            logger.error(f"Failed: {title} — {e}")
        except Exception as e:
            self.db.update_job(
                video_id, DownloadState.FAILED, error_msg=str(e)
            )
            self._stats["failed"] += 1
            logger.exception(f"Unexpected failure: {title} — {e}")

    # --- yt-dlp Hooks ---

    def _progress_hook(self, d: dict):
        """Called by yt-dlp during download progress."""
        status = d.get("status")
        info = d.get("info_dict", {})
        video_id = info.get("id") or self._current_video_id

        if status == "downloading":
            total = d.get("total_bytes") or d.get("total_bytes_estimate", 0)
            downloaded = d.get("downloaded_bytes", 0)
            if total > 0:
                progress = downloaded / total
                # Only update DB every ~10% to reduce I/O
                if int(progress * 10) > int((progress - 0.01) * 10):
                    self.db.update_job(video_id, DownloadState.DOWNLOADING, progress)

            # Console progress
            pct = d.get("_percent_str", "?%")
            speed = d.get("_speed_str", "?")
            eta = d.get("_eta_str", "?")
            title = self._current_title or video_id
            sys.stdout.write(f"\r  [{pct}] {speed} ETA {eta} — {title[:50]}")
            sys.stdout.flush()

        elif status == "finished":
            sys.stdout.write("\n")
            logger.info(f"Download finished: {d.get('filename', '?')}")

        elif status == "error":
            logger.error(f"Download error for {video_id}")

    def _postprocess_hook(self, d: dict):
        """Called by yt-dlp during post-processing."""
        status = d.get("status")
        info = d.get("info_dict", {})
        video_id = info.get("id") or self._current_video_id

        if status == "started":
            pp_name = d.get("postprocessor", "unknown")
            logger.debug(f"Post-processing ({pp_name}): {video_id}")
            if video_id:
                self.db.update_job(video_id, DownloadState.POST_PROCESSING, 0.9)

        elif status == "finished":
            logger.debug(f"Post-processing complete: {video_id}")


def setup_logging(verbose: bool = False):
    """Configure logging for the download manager."""
    level = logging.DEBUG if verbose else logging.INFO
    formatter = logging.Formatter(
        "%(asctime)s [%(levelname)s] %(name)s: %(message)s",
        datefmt="%H:%M:%S",
    )
    handler = logging.StreamHandler()
    handler.setFormatter(formatter)

    root_logger = logging.getLogger("EmptyX")
    root_logger.setLevel(level)
    root_logger.addHandler(handler)
