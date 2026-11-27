import json
import os
from datetime import datetime
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple


class History:
    """Persistent download history store with (Platform, VideoId) deduplication."""

    def __init__(self, config):
        self.config = config
        path_str = self.config.get("HistoryPath")
        if path_str:
            self.path = Path(path_str)
        else:
            self.path = Path(os.environ.get("APPDATA", "")) / "EmptyX" / "Downloader" / "history.json"

        self.data: List[Dict[str, Any]] = []
        self._last_mtime_ns: Optional[int] = None
        self.load()

    @staticmethod
    def _record_key(item: Dict[str, Any]) -> Optional[Tuple[str, str]]:
        """Build canonical (platform_lower, identifier) key, falling back when VideoId is absent."""
        platform = str(item.get("Platform") or "").strip().lower()
        ident = item.get("VideoId") or item.get("Account") or item.get("Url")
        if ident is None:
            return None
        ident_str = str(ident).strip()
        if not ident_str:
            return None
        return (platform, ident_str)

    def _sync_from_disk(self) -> None:
        """Reload history.json if modified externally on disk."""
        if self.path.exists():
            try:
                cur_mtime = self.path.stat().st_mtime_ns
            except OSError:
                return
            if cur_mtime != self._last_mtime_ns:
                self.load()
        elif self._last_mtime_ns is not None:
            self.data = []
            self._last_mtime_ns = None

    def load(self) -> None:
        if self.path.exists():
            try:
                with open(self.path, "r", encoding="utf-8") as f:
                    loaded = json.load(f)
                self.data = list(loaded) if isinstance(loaded, list) else []
                self._last_mtime_ns = self.path.stat().st_mtime_ns
            except Exception as e:
                print(f"[Python-History] Warning: Failed to load history: {e}")
                self.data = []
                self._last_mtime_ns = None
        else:
            self.data = []
            self._last_mtime_ns = None

    def add(self, item: Dict[str, Any]) -> None:
        """Add or update a download record deduplicated by (Platform, VideoId)."""
        self._sync_from_disk()
        record = dict(item)
        if "DownloadedAt" not in record:
            record["DownloadedAt"] = datetime.now().isoformat()

        if "Success" not in record:
            record["Success"] = True
        else:
            record["Success"] = bool(record["Success"])

        if record["Success"]:
            record.setdefault("ErrorCategory", None)
        else:
            record.setdefault("ErrorCategory", "EXECUTION_ERROR")

        key = self._record_key(record)
        if key is not None:
            self.data = [i for i in self.data if self._record_key(i) != key]

        self.data.append(record)
        self.save()

    def contains(
        self,
        video_id: str,
        platform: Optional[str] = None,
        require_success: bool = True,
    ) -> bool:
        """Return True if a matching record exists (excluding explicit failures when require_success=True)."""
        self._sync_from_disk()
        target_id = str(video_id or "").strip()
        if not target_id:
            return False
        target_platform = str(platform).strip().lower() if platform is not None else None

        for entry in self.data:
            entry_id = str(entry.get("VideoId") or entry.get("Account") or "").strip()
            if entry_id != target_id:
                continue
            if target_platform is not None:
                entry_platform = str(entry.get("Platform") or "").strip().lower()
                if entry_platform != target_platform:
                    continue
            if require_success and entry.get("Success") is False:
                continue
            return True
        return False

    def save(self) -> None:
        self.path.parent.mkdir(parents=True, exist_ok=True)
        try:
            with open(self.path, "w", encoding="utf-8") as f:
                json.dump(self.data, f, indent=4)
            self._last_mtime_ns = self.path.stat().st_mtime_ns
        except Exception as e:
            print(f"[Python-History] Error: Failed to save history: {e}")


# Note: We'll initialize history with the config instance
from .config import config
history = History(config)
