"""
Typed Pydantic v2 schemas (with clean stdlib dataclass fallback) for EmptyX.Downloader IPC,
account identity tracking (IMP-03), and declarative watchlists (IMP-10).
"""
from dataclasses import asdict, dataclass, field, is_dataclass
from datetime import datetime, timezone
from typing import Any, Dict, List, Optional, Type, TypeVar

T = TypeVar("T")


def _utc_now_iso() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def _normalize_required_str(value: Any, field_name: str, strip_at: bool = False) -> str:
    if value is None:
        raise ValueError(f"{field_name} must not be empty.")
    text = str(value).strip()
    if strip_at:
        text = text.lstrip("@").strip()
    if not text:
        raise ValueError(f"{field_name} must not be empty.")
    return text


try:
    from pydantic import BaseModel, ConfigDict, Field, field_validator

    PYDANTIC_AVAILABLE = True

    class _BaseSchema(BaseModel):
        model_config = ConfigDict(extra="ignore")

    class AccountResult(_BaseSchema):
        """Outcome metrics and diagnostics for a single Instagram target."""

        target: str
        kind: str
        history_id: str
        success: bool
        error_category: str
        exit_code: int
        downloaded: int = 0
        skipped: int = 0
        simulated: int = 0
        duration_seconds: float = 0.0
        hint: str = ""
        user_id: Optional[str] = None

    class RunSummary(_BaseSchema):
        """Top-level JSON IPC payload consumed by Get-Instagram.ps1."""

        schema_version: int = 1
        exit_code: int
        error_category: str
        accounts: List[AccountResult] = Field(default_factory=list)
        totals: Dict[str, int] = Field(default_factory=dict)

    class AccountIdentity(_BaseSchema):
        """Persistent numeric Instagram user_id -> username/aliases mapping."""

        user_id: str
        current_username: str
        aliases: List[str] = Field(default_factory=list)
        last_seen_at: str = Field(default_factory=_utc_now_iso)

        @field_validator("user_id")
        @classmethod
        def _validate_user_id(cls, value: Any) -> str:
            return _normalize_required_str(value, "user_id")

        @field_validator("current_username")
        @classmethod
        def _validate_current_username(cls, value: Any) -> str:
            return _normalize_required_str(value, "current_username", strip_at=True)

    class WatchlistDefaults(_BaseSchema):
        """Default sync settings inherited by watchlist entries."""

        content_types: List[str] = Field(default_factory=lambda: ["posts", "reels"])
        smart_update: bool = True
        account_delay: float = 5.0

    class WatchlistEntry(_BaseSchema):
        """Per-account declarative sync entry in ig_watchlist.json."""

        username: str
        user_id: Optional[str] = None
        content_types: Optional[List[str]] = None
        enabled: bool = True
        tags: List[str] = Field(default_factory=list)
        last_synced_at: Optional[str] = None
        last_error_category: Optional[str] = None
        last_error_at: Optional[str] = None
        consecutive_failures: int = 0

        @field_validator("username")
        @classmethod
        def _validate_username(cls, value: Any) -> str:
            return _normalize_required_str(value, "username", strip_at=True)

    class WatchlistConfig(_BaseSchema):
        """Root declarative watchlist document (%APPDATA%\\EmptyX\\Downloader\\ig_watchlist.json)."""

        defaults: WatchlistDefaults = Field(default_factory=WatchlistDefaults)
        accounts: List[WatchlistEntry] = Field(default_factory=list)

except ImportError:
    PYDANTIC_AVAILABLE = False

    class _FallbackMixin:
        def model_dump(self) -> Dict[str, Any]:
            return asdict(self)

    @dataclass
    class AccountResult(_FallbackMixin):
        """Outcome metrics and diagnostics for a single Instagram target."""

        target: str
        kind: str
        history_id: str
        success: bool
        error_category: str
        exit_code: int
        downloaded: int = 0
        skipped: int = 0
        simulated: int = 0
        duration_seconds: float = 0.0
        hint: str = ""
        user_id: Optional[str] = None

        @classmethod
        def model_validate(cls, data: Any) -> "AccountResult":
            if isinstance(data, cls):
                return data
            if not isinstance(data, dict):
                raise ValueError("AccountResult expects a dict.")
            allowed = {
                k: v for k, v in data.items()
                if k in cls.__dataclass_fields__
            }
            return cls(**allowed)

    @dataclass
    class RunSummary(_FallbackMixin):
        """Top-level JSON IPC payload consumed by Get-Instagram.ps1."""

        exit_code: int
        error_category: str
        accounts: List[AccountResult] = field(default_factory=list)
        totals: Dict[str, int] = field(default_factory=dict)
        schema_version: int = 1

        @classmethod
        def model_validate(cls, data: Any) -> "RunSummary":
            if isinstance(data, cls):
                return data
            if not isinstance(data, dict):
                raise ValueError("RunSummary expects a dict.")
            raw = dict(data)
            raw_accounts = raw.get("accounts") or []
            raw["accounts"] = [AccountResult.model_validate(a) for a in raw_accounts]
            allowed = {k: v for k, v in raw.items() if k in cls.__dataclass_fields__}
            return cls(**allowed)

    @dataclass
    class AccountIdentity(_FallbackMixin):
        """Persistent numeric Instagram user_id -> username/aliases mapping."""

        user_id: str
        current_username: str
        aliases: List[str] = field(default_factory=list)
        last_seen_at: str = field(default_factory=_utc_now_iso)

        def __post_init__(self) -> None:
            self.user_id = _normalize_required_str(self.user_id, "user_id")
            self.current_username = _normalize_required_str(
                self.current_username, "current_username", strip_at=True
            )
            self.aliases = [str(a).strip() for a in (self.aliases or []) if str(a).strip()]

        @classmethod
        def model_validate(cls, data: Any) -> "AccountIdentity":
            if isinstance(data, cls):
                return data
            if not isinstance(data, dict):
                raise ValueError("AccountIdentity expects a dict.")
            allowed = {k: v for k, v in data.items() if k in cls.__dataclass_fields__}
            return cls(**allowed)

    @dataclass
    class WatchlistDefaults(_FallbackMixin):
        """Default sync settings inherited by watchlist entries."""

        content_types: List[str] = field(default_factory=lambda: ["posts", "reels"])
        smart_update: bool = True
        account_delay: float = 5.0

        @classmethod
        def model_validate(cls, data: Any) -> "WatchlistDefaults":
            if isinstance(data, cls):
                return data
            if not isinstance(data, dict):
                raise ValueError("WatchlistDefaults expects a dict.")
            allowed = {k: v for k, v in data.items() if k in cls.__dataclass_fields__}
            return cls(**allowed)

    @dataclass
    class WatchlistEntry(_FallbackMixin):
        """Per-account declarative sync entry in ig_watchlist.json."""

        username: str
        user_id: Optional[str] = None
        content_types: Optional[List[str]] = None
        enabled: bool = True
        tags: List[str] = field(default_factory=list)
        last_synced_at: Optional[str] = None
        last_error_category: Optional[str] = None
        last_error_at: Optional[str] = None
        consecutive_failures: int = 0

        def __post_init__(self) -> None:
            self.username = _normalize_required_str(self.username, "username", strip_at=True)
            self.tags = [str(t).strip() for t in (self.tags or []) if str(t).strip()]
            self.consecutive_failures = int(self.consecutive_failures or 0)

        @classmethod
        def model_validate(cls, data: Any) -> "WatchlistEntry":
            if isinstance(data, cls):
                return data
            if not isinstance(data, dict):
                raise ValueError("WatchlistEntry expects a dict.")
            allowed = {k: v for k, v in data.items() if k in cls.__dataclass_fields__}
            return cls(**allowed)

    @dataclass
    class WatchlistConfig(_FallbackMixin):
        """Root declarative watchlist document (%APPDATA%\\EmptyX\\Downloader\\ig_watchlist.json)."""

        defaults: WatchlistDefaults = field(default_factory=WatchlistDefaults)
        accounts: List[WatchlistEntry] = field(default_factory=list)

        @classmethod
        def model_validate(cls, data: Any) -> "WatchlistConfig":
            if isinstance(data, cls):
                return data
            if not isinstance(data, dict):
                raise ValueError("WatchlistConfig expects a dict.")
            raw_defaults = data.get("defaults")
            defaults = (
                WatchlistDefaults.model_validate(raw_defaults)
                if raw_defaults is not None
                else WatchlistDefaults()
            )
            raw_accounts = data.get("accounts") or []
            accounts = [WatchlistEntry.model_validate(item) for item in raw_accounts]
            return cls(defaults=defaults, accounts=accounts)


def model_to_dict(obj: Any) -> Dict[str, Any]:
    """Serialize either a Pydantic BaseModel or stdlib dataclass instance to dict."""
    if hasattr(obj, "model_dump"):
        return obj.model_dump()
    if is_dataclass(obj):
        return asdict(obj)
    if isinstance(obj, dict):
        return dict(obj)
    raise TypeError(f"Unsupported schema object: {type(obj).__name__}")


def validate_model(model_cls: Type[T], data: Any) -> T:
    """Validate raw mapping into a schema instance across Pydantic and fallback mode."""
    if hasattr(model_cls, "model_validate"):
        return model_cls.model_validate(data)
    if isinstance(data, model_cls):
        return data
    return model_cls(**data)
