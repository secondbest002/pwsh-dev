"""Adaptive glyph resolver (NerdFonts -> Unicode -> ASCII) synced with EXVS_GLYPH_THEME."""

from __future__ import annotations

import os
from typing import Dict, Optional

_GLYPHS: Dict[str, Dict[str, str]] = {
    "NerdFonts": {
        "success": "",
        "error": "",
        "warning": "",
        "info": "",
        "pointer": "❯",
        "folder": "",
        "search": "",
        "download": "",
        "config": "",
        "checked": "󰄬",
        "unchecked": "󰄱",
    },
    "Unicode": {
        "success": "✔",
        "error": "✖",
        "warning": "⚠",
        "info": "ℹ",
        "pointer": "›",
        "folder": "📁",
        "search": "⌕",
        "download": "↓",
        "config": "⚙",
        "checked": "●",
        "unchecked": "○",
    },
    "ASCII": {
        "success": "[OK]",
        "error": "[X]",
        "warning": "[!]",
        "info": "[i]",
        "pointer": ">",
        "folder": "[D]",
        "search": "[?]",
        "download": "[v]",
        "config": "[#]",
        "checked": "[x]",
        "unchecked": "[ ]",
    },
}


def get_glyph_theme(explicit: Optional[str] = None) -> str:
    if explicit and explicit in _GLYPHS:
        return explicit
    if os.environ.get("NO_COLOR"):
        return "ASCII"
    env_theme = os.environ.get("EXVS_GLYPH_THEME", "Unicode")
    for k in _GLYPHS:
        if k.lower() == env_theme.lower():
            return k
    return "Unicode"


def resolve_glyph(name: str, theme: Optional[str] = None) -> str:
    active = get_glyph_theme(theme)
    key = name.lower()
    if key in _GLYPHS[active]:
        return _GLYPHS[active][key]
    if key in _GLYPHS["Unicode"]:
        return _GLYPHS["Unicode"][key]
    return _GLYPHS["ASCII"].get(key, "*")
