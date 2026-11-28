"""Shared input, URL, integer-bound, and path validation for EmptyX.Downloader Python engines."""

from __future__ import annotations

import json
import re
from pathlib import Path
from typing import Any, Optional
from urllib.parse import urlparse

_CONTROL_CHAR_RE = re.compile(r"[\x00-\x1f\x7f]")
_ALLOWED_PROXY_SCHEMES = frozenset({"http", "https", "socks5", "socks5h"})


def _check_no_control_chars(value: str, name: str) -> None:
    if _CONTROL_CHAR_RE.search(value):
        raise ValueError(f"Invalid {name}: contains control characters or NUL bytes.")


def validate_doh_url(url: str) -> str:
    """Validate that a DNS-over-HTTPS URL uses https:// with a non-empty hostname."""
    if not isinstance(url, str) or not url.strip():
        raise ValueError("Invalid doh_url: must be a non-empty https:// URL.")
    cleaned = url.strip()
    _check_no_control_chars(cleaned, "doh_url")
    parsed = urlparse(cleaned)
    if parsed.scheme.lower() != "https" or not parsed.hostname:
        raise ValueError(
            f"Invalid doh_url '{cleaned}': must use 'https://' scheme with a valid hostname."
        )
    return cleaned


def validate_proxy_url(proxy: Optional[str]) -> Optional[str]:
    """Validate optional proxy URL (http, https, socks5, socks5h) with a non-empty hostname."""
    if proxy is None:
        return None
    if not isinstance(proxy, str):
        raise ValueError("Invalid proxy: must be a string.")
    cleaned = proxy.strip()
    if not cleaned:
        return None
    _check_no_control_chars(cleaned, "proxy")
    parsed = urlparse(cleaned)
    if parsed.scheme.lower() not in _ALLOWED_PROXY_SCHEMES or not parsed.hostname:
        raise ValueError(
            f"Invalid proxy '{cleaned}': allowed schemes are http, https, socks5, socks5h with a valid hostname."
        )
    return cleaned


def clamp_int(value: int, minimum: int, maximum: int, name: str) -> int:
    """Clamp an integer parameter to [minimum, maximum]."""
    try:
        int_val = int(value)
    except (TypeError, ValueError) as exc:
        raise ValueError(f"Invalid {name}: expected integer.") from exc
    if int_val < minimum:
        return minimum
    if int_val > maximum:
        return maximum
    return int_val


def resolve_safe_path(path_str: str, must_exist: bool = False) -> Path:
    """Resolve a canonical filesystem Path while rejecting NUL bytes and control characters."""
    if not isinstance(path_str, str) or not path_str.strip():
        raise ValueError("Invalid path: must be a non-empty string.")
    _check_no_control_chars(path_str, "path")
    cleaned = path_str.strip()
    return Path(cleaned).expanduser().resolve(strict=must_exist)


def write_validation_error(
    json_file: Optional[str],
    message: str,
    extra: Optional[dict[str, Any]] = None,
) -> None:
    """Write a structured INVALID_INPUT JSON payload if json_file is provided."""
    if not json_file:
        return
    try:
        target = resolve_safe_path(json_file, must_exist=False)
        target.parent.mkdir(parents=True, exist_ok=True)
        payload: dict[str, Any] = {
            "success": False,
            "error_category": "INVALID_INPUT",
            "error": message,
        }
        if extra:
            payload.update(extra)
        target.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
    except Exception:
        pass
