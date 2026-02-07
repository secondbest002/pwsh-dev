import asyncio
import uuid
from datetime import datetime
from typing import List, Dict, Any, Optional

class QueueItem:
    def __init__(self, url: str, quality: str = "best", options: Dict[str, Any] = None):
        self.id = str(uuid.uuid4())
        self.url = url
        self.quality = quality
        self.options = options or {}
        self.status = "Pending"
        self.started_at: Optional[datetime] = None
        self.finished_at: Optional[datetime] = None
        self.error: Optional[str] = None
        self.result: Any = None

    def to_dict(self):
        return {
            "Id": self.id,
            "Url": self.url,
            "Quality": self.quality,
            "Status": self.status,
            "StartedAt": self.started_at.isoformat() if self.started_at else None,
            "FinishedAt": self.finished_at.isoformat() if self.finished_at else None,
            "Error": self.error
        }

class QueueManager:
    def __init__(self, concurrent_limit: int = 3):
        self.items: List[QueueItem] = []
        self.semaphore = asyncio.Semaphore(concurrent_limit)
        self.is_running = False

    def add(self, url: str, quality: str = "best", options: Dict[str, Any] = None) -> str:
        item = QueueItem(url, quality, options)
        self.items.append(item)
        return item.id

    async def _process_item(self, item: QueueItem, engine_func):
        async with self.semaphore:
            item.status = "Downloading"
            item.started_at = datetime.now()
            try:
                result = await engine_func(item)
                item.status = "Completed"
                item.result = result
            except Exception as e:
                item.status = "Failed"
                item.error = str(e)
            finally:
                item.finished_at = datetime.now()

    # The actual processing logic will be bridged to engines later
