"""
Account Identity Tracking (IMP-03) for EmptyX.Downloader.
Persists numeric user_id -> current_username + aliases in %APPDATA%\\EmptyX\\Downloader\\accounts.json
so creator handle renames are detected cleanly without split identity history.
"""
from datetime import datetime, timezone
import json
import os
from pathlib import Path
from typing import Dict, List, Optional, Tuple

from .schemas import AccountIdentity, model_to_dict, validate_model


def _default_accounts_path() -> Path:
    appdata = os.environ.get("APPDATA", "")
    base = Path(appdata) if appdata else Path.home()
    return base / "EmptyX" / "Downloader" / "accounts.json"


def _utc_now_iso() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


class AccountStore:
    """Persistent numeric Instagram user_id -> handle identity map."""

    def __init__(self, path: Optional[Path] = None):
        self._explicit_path = Path(path) if path is not None else None
        self._records: Dict[str, AccountIdentity] = {}
        self.load()

    @property
    def path(self) -> Path:
        return self._explicit_path if self._explicit_path is not None else _default_accounts_path()

    def load(self) -> None:
        self._records = {}
        target = self.path
        if not target.exists():
            return
        try:
            raw = json.loads(target.read_text(encoding="utf-8"))
        except Exception:
            return

        if isinstance(raw, dict):
            entries = raw.get("accounts") if isinstance(raw.get("accounts"), list) else raw.values()
        elif isinstance(raw, list):
            entries = raw
        else:
            return

        for item in entries:
            if not isinstance(item, dict):
                continue
            try:
                ident = validate_model(AccountIdentity, item)
                self._records[ident.user_id] = ident
            except Exception:
                continue

    def save(self) -> None:
        target = self.path
        target.parent.mkdir(parents=True, exist_ok=True)
        payload = {uid: model_to_dict(ident) for uid, ident in sorted(self._records.items())}
        tmp_path = target.with_suffix(".tmp")
        tmp_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False), encoding="utf-8")
        os.replace(tmp_path, target)

    def get(self, user_id: str) -> Optional[AccountIdentity]:
        return self._records.get(str(user_id).strip())

    def all(self) -> List[AccountIdentity]:
        return list(self._records.values())

    def find_by_username(self, username: str) -> Optional[AccountIdentity]:
        needle = (username or "").strip().lstrip("@").lower()
        if not needle:
            return None
        for ident in self._records.values():
            if ident.current_username.lower() == needle:
                return ident
            if any(alias.lower() == needle for alias in ident.aliases):
                return ident
        return None

    def record_identity(
        self,
        user_id: str,
        username: str,
        seen_at: Optional[str] = None,
    ) -> Tuple[AccountIdentity, Optional[str]]:
        """
        Record an observed (user_id, username) pair.
        Returns (AccountIdentity, old_username_if_renamed).
        """
        uid = str(user_id or "").strip()
        clean_user = (username or "").strip().lstrip("@")
        if not uid or not clean_user:
            raise ValueError("Both user_id and username are required.")

        timestamp = seen_at or _utc_now_iso()
        existing = self._records.get(uid)
        if existing is None:
            ident = AccountIdentity(
                user_id=uid,
                current_username=clean_user,
                aliases=[],
                last_seen_at=timestamp,
            )
            self._records[uid] = ident
            self.save()
            return (ident, None)

        old_username = existing.current_username
        renamed_from: Optional[str] = None
        if old_username.lower() != clean_user.lower():
            renamed_from = old_username
            aliases = [a for a in existing.aliases if a.lower() != clean_user.lower()]
            if not any(a.lower() == old_username.lower() for a in aliases):
                aliases.append(old_username)
            updated = AccountIdentity(
                user_id=uid,
                current_username=clean_user,
                aliases=aliases,
                last_seen_at=timestamp,
            )
        else:
            updated = AccountIdentity(
                user_id=uid,
                current_username=clean_user,
                aliases=list(existing.aliases),
                last_seen_at=timestamp,
            )

        self._records[uid] = updated
        self.save()
        return (updated, renamed_from)
