"""Canonical 3-layer EXVS design token loader (Primitive -> Semantic -> Component)."""

from __future__ import annotations

import json
import os
from pathlib import Path
from typing import Any, Dict, List, Optional

TOKENS_PATH = Path(__file__).resolve().parent / "Tokens" / "themes.json"

_FALLBACK_SERENE: Dict[str, str] = {
    "primary": "#7c9cb4",
    "secondary": "#b8a9c9",
    "accent": "#88c0d0",
    "success": "#a3be8c",
    "warning": "#ebcb8b",
    "error": "#bf616a",
    "text": "#d8dee9",
    "muted": "#4c566a",
}

_CACHE: Optional[Dict[str, Any]] = None


def _load_registry() -> Dict[str, Any]:
    global _CACHE
    if _CACHE is not None:
        return _CACHE
    try:
        raw = json.loads(TOKENS_PATH.read_text(encoding="utf-8-sig"))
        if isinstance(raw, dict) and isinstance(raw.get("themes"), dict):
            _CACHE = raw
            return _CACHE
    except Exception:
        pass
    return {"themes": {}}


def list_themes() -> List[str]:
    themes = _load_registry().get("themes", {})
    return sorted(themes.keys())


def _resolve_entry(name: Optional[str]) -> Optional[Dict[str, Any]]:
    themes = _load_registry().get("themes", {})
    target = (name or os.environ.get("EXVS_THEME") or "Serene").strip()
    if target in themes:
        return themes[target]
    target_lower = target.lower()
    for key, val in themes.items():
        if key.lower() == target_lower:
            return val
    return themes.get("Serene")


def load_theme(name: Optional[str] = None) -> Dict[str, Any]:
    """Return resolved 3-layer token dict: flat, primitive, semantic, component."""
    entry = _resolve_entry(name)
    if not entry:
        return {
            "name": "Serene",
            "description": "Fallback Serene palette",
            "primitive": dict(_FALLBACK_SERENE),
            "semantic": {},
            "component": {},
            "flat": dict(_FALLBACK_SERENE),
        }

    primitive: Dict[str, str] = dict(entry.get("primitive", {}))
    semantic: Dict[str, str] = {}
    for sem_key, prim_ref in entry.get("semantic", {}).items():
        semantic[sem_key] = primitive.get(prim_ref, prim_ref)

    component: Dict[str, str] = {}
    for comp_key, sem_ref in entry.get("component", {}).items():
        component[comp_key] = semantic.get(sem_ref, primitive.get(sem_ref, sem_ref))

    flat = {
        "primary": semantic.get("brand.primary", _FALLBACK_SERENE["primary"]),
        "secondary": semantic.get("brand.secondary", _FALLBACK_SERENE["secondary"]),
        "accent": semantic.get("brand.accent", _FALLBACK_SERENE["accent"]),
        "success": semantic.get("status.success", _FALLBACK_SERENE["success"]),
        "warning": semantic.get("status.warning", _FALLBACK_SERENE["warning"]),
        "error": semantic.get("status.error", _FALLBACK_SERENE["error"]),
        "text": semantic.get("fg.primary", _FALLBACK_SERENE["text"]),
        "muted": semantic.get("fg.muted", _FALLBACK_SERENE["muted"]),
    }
    if "bg.base" in semantic:
        flat["background"] = semantic["bg.base"]

    return {
        "name": name or os.environ.get("EXVS_THEME") or "Serene",
        "description": entry.get("description", ""),
        "primitive": primitive,
        "semantic": semantic,
        "component": component,
        "flat": flat,
    }


def resolve_flat_palette(name: Optional[str] = None) -> Dict[str, str]:
    """Return the 8-key backward-compatible flat palette dict."""
    return load_theme(name)["flat"]
