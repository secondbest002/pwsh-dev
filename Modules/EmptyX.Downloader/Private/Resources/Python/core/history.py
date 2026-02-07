import json
import os
from pathlib import Path
from datetime import datetime
from typing import List, Dict, Any, Optional

class History:
    def __init__(self, config):
        self.config = config
        path_str = self.config.get('HistoryPath')
        if path_str:
            self.path = Path(path_str)
        else:
            self.path = Path(os.environ.get('APPDATA', '')) / 'EmptyX' / 'Downloader' / 'history.json'
        
        self.data: List[Dict[str, Any]] = []
        self.load()

    def load(self):
        if self.path.exists():
            try:
                with open(self.path, 'r', encoding='utf-8') as f:
                    self.data = json.load(f)
            except Exception as e:
                print(f"[Python-History] Warning: Failed to load history: {e}")
                self.data = []
        else:
            self.data = []

    def add(self, item: Dict[str, Any]):
        """Adds a download record to history."""
        if 'DownloadedAt' not in item:
            item['DownloadedAt'] = datetime.now().isoformat()
        
        # Deduplication check
        video_id = item.get('VideoId')
        if video_id:
            self.data = [i for i in self.data if i.get('VideoId') != video_id]
            
        self.data.append(item)
        self.save()

    def contains(self, video_id: str) -> bool:
        return any(i.get('VideoId') == video_id for i in self.data)

    def save(self):
        self.path.parent.mkdir(parents=True, exist_ok=True)
        try:
            with open(self.path, 'w', encoding='utf-8') as f:
                json.dump(self.data, f, indent=4)
        except Exception as e:
            print(f"[Python-History] Error: Failed to save history: {e}")

# Note: We'll initialize history with the config instance
from .config import config
history = History(config)
