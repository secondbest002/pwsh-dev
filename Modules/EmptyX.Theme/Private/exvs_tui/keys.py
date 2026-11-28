"""Cross-platform / Windows msvcrt non-blocking keyboard reader."""

from __future__ import annotations

import sys
from typing import Optional

KEYS = {
    "UP": b"H",
    "DOWN": b"P",
    "LEFT": b"K",
    "RIGHT": b"M",
    "ENTER": b"\r",
    "TAB": b"\t",
    "ESC": b"\x1b",
    "BACKSPACE": b"\x08",
    "DELETE": b"S",
}


def read_key_nonblocking() -> Optional[str]:
    """Return normalized key string if pressed, otherwise None."""
    if sys.platform != "win32":
        return None
    import msvcrt

    if not msvcrt.kbhit():
        return None
    ch = msvcrt.getwch()
    if ch in ("\x00", "\xe0"):
        ext = msvcrt.getwch()
        return {"H": "UP", "P": "DOWN", "K": "LEFT", "M": "RIGHT", "S": "DELETE"}.get(ext)
    if ch == "\r":
        return "ENTER"
    if ch == "\t":
        return "TAB"
    if ch == "\x1b":
        return "ESC"
    if ch == "\x08":
        return "BACKSPACE"
    if ch == " ":
        return "SPACE"
    return ch
