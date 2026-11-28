"""Active theme token loader for exvs_tui apps (reads Private/Tokens/themes.json)."""

from __future__ import annotations

import os
import sys
from pathlib import Path
from typing import Any, Dict, List, Optional

_PRIVATE_DIR = Path(__file__).resolve().parent.parent
if str(_PRIVATE_DIR) not in sys.path:
    sys.path.insert(0, str(_PRIVATE_DIR))

try:
    import exvs_tokens as _tokens
except ImportError:
    _tokens = None


def list_themes() -> List[str]:
    if _tokens is not None:
        return _tokens.list_themes()
    return ["Serene"]


def load_tui_theme(name: Optional[str] = None) -> Dict[str, str]:
    """Return a TUI-ready flat palette combining semantic surfaces, text hierarchy, and accents."""
    target = name or os.environ.get("EXVS_THEME") or "Serene"
    if _tokens is not None:
        resolved = _tokens.load_theme(target)
        sem = resolved.get("semantic", {})
        prim = resolved.get("primitive", {})
        comp = resolved.get("component", {})
        flat = resolved.get("flat", {})
        return {
            "base": sem.get("bg.base", prim.get("base", "#1b1f27")),
            "mantle": sem.get("bg.mantle", prim.get("mantle", "#15181f")),
            "surface0": sem.get("bg.surface", prim.get("surface0", "#252b36")),
            "surface1": sem.get("bg.selection", prim.get("surface1", "#343c4a")),
            "overlay0": sem.get("fg.muted", flat.get("muted", "#4c566a")),
            "text": sem.get("fg.primary", flat.get("text", "#d8dee9")),
            "subtext1": sem.get("fg.secondary", prim.get("subtext1", "#bac2de")),
            "subtext0": prim.get("subtext0", "#8f9aa8"),
            "primary": sem.get("brand.primary", flat.get("primary", "#7c9cb4")),
            "secondary": sem.get("brand.secondary", flat.get("secondary", "#b8a9c9")),
            "accent": sem.get("brand.accent", flat.get("accent", "#88c0d0")),
            "success": sem.get("status.success", flat.get("success", "#a3be8c")),
            "warning": sem.get("status.warning", flat.get("warning", "#ebcb8b")),
            "error": sem.get("status.error", flat.get("error", "#bf616a")),
            "border": sem.get("border.default", flat.get("muted", "#4c566a")),
            "border_active": sem.get("border.active", flat.get("accent", "#88c0d0")),
            "keycap": comp.get("footer.keycap", flat.get("primary", "#7c9cb4")),
            "badge_bg": comp.get("badge.bg", prim.get("surface0", "#252b36")),
            # Legacy Catppuccin-style aliases for zero-friction consumer migration
            "blue": sem.get("brand.primary", flat.get("primary", "#7c9cb4")),
            "lavender": sem.get("brand.secondary", flat.get("secondary", "#b8a9c9")),
            "teal": sem.get("brand.accent", flat.get("accent", "#88c0d0")),
            "green": sem.get("status.success", flat.get("success", "#a3be8c")),
            "yellow": sem.get("status.warning", flat.get("warning", "#ebcb8b")),
            "peach": sem.get("status.warning", flat.get("warning", "#ebcb8b")),
            "mauve": sem.get("brand.secondary", flat.get("secondary", "#b8a9c9")),
            "red": sem.get("status.error", flat.get("error", "#bf616a")),
            "pink": sem.get("brand.secondary", flat.get("secondary", "#b8a9c9")),
        }

    return {
        "base": "#1b1f27", "mantle": "#15181f", "surface0": "#252b36", "surface1": "#343c4a",
        "overlay0": "#4c566a", "text": "#d8dee9", "subtext1": "#bac2de", "subtext0": "#8f9aa8",
        "primary": "#7c9cb4", "secondary": "#b8a9c9", "accent": "#88c0d0", "success": "#a3be8c",
        "warning": "#ebcb8b", "error": "#bf616a", "border": "#4c566a", "border_active": "#88c0d0",
        "keycap": "#7c9cb4", "badge_bg": "#252b36",
        "blue": "#7c9cb4", "lavender": "#b8a9c9", "teal": "#88c0d0", "green": "#a3be8c",
        "yellow": "#ebcb8b", "peach": "#ebcb8b", "mauve": "#b8a9c9", "red": "#bf616a", "pink": "#b8a9c9",
    }
