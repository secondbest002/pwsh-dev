import json
import os
from pathlib import Path
from typing import Any, Dict, Optional

class Config:
    def __init__(self):
        self.path = Path(os.environ.get('APPDATA', '')) / 'EmptyX' / 'Downloader' / 'config.json'
        self.data: Dict[str, Any] = {}
        self.load()

    def load(self):
        if self.path.exists():
            try:
                with open(self.path, 'r', encoding='utf-8') as f:
                    self.data = json.load(f)
            except Exception as e:
                print(f"[Python-Config] Warning: Failed to load config: {e}")
                self.data = {}
        else:
            self.data = {}

    def get(self, key: str, default: Any = None) -> Any:
        return self.data.get(key, default)

    def set(self, key: str, value: Any):
        self.data[key] = value
        self.save()

    def save(self):
        self.path.parent.mkdir(parents=True, exist_ok=True)
        try:
            with open(self.path, 'w', encoding='utf-8') as f:
                json.dump(self.data, f, indent=4)
        except Exception as e:
            print(f"[Python-Config] Error: Failed to save config: {e}")

config = Config()
