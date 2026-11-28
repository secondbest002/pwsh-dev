"""Minimalist Quiet-Precision TUI chrome builders (2-line header, 1-line keycap footer, quota bar)."""

from __future__ import annotations

from typing import Dict, List, Optional, Sequence, Tuple
from rich.table import Table
from rich.text import Text

from .tokens import load_tui_theme


def render_quota_bar(used: int, limit: int, width: int = 10, theme: Optional[Dict[str, str]] = None) -> Text:
    t = theme or load_tui_theme()
    safe_limit = max(limit, 1)
    ratio = min(max(used / safe_limit, 0.0), 1.0)
    filled = int(round(ratio * width))
    empty = max(width - filled, 0)
    color = t["error"] if ratio >= 0.9 else (t["warning"] if ratio >= 0.7 else t["success"])
    txt = Text()
    txt.append("█" * filled, style=color)
    txt.append("░" * empty, style=t["overlay0"])
    txt.append(f" {used}/{limit}", style=t["subtext1"])
    return txt


def render_telemetry_header(
    title: str,
    subtitle: str = "",
    badges: Optional[Sequence[Tuple[str, str]]] = None,
    quota: Optional[Tuple[int, int]] = None,
    theme: Optional[Dict[str, str]] = None,
) -> Table:
    """Borderless 2-line telemetry header matching Blueprint 04 minimalist ergonomics."""
    t = theme or load_tui_theme()
    grid = Table.grid(expand=True)
    grid.add_column(justify="left", ratio=3)
    grid.add_column(justify="right", ratio=2)

    left_top = Text(title, style=f"bold {t['accent']}")
    if subtitle:
        left_top.append(f"  {subtitle}", style=t["overlay0"])

    right_top = Text()
    if badges:
        for idx, (label, color_key) in enumerate(badges):
            if idx > 0:
                right_top.append("  ")
            col = t.get(color_key, t["primary"])
            right_top.append(f" {label} ", style=f"{col} on {t['surface0']}")

    grid.add_row(left_top, right_top)

    left_sub = Text("─" * 18, style=t["overlay0"])
    right_sub = render_quota_bar(quota[0], quota[1], theme=t) if quota else Text("")
    grid.add_row(left_sub, right_sub)
    return grid


def render_keycap_footer(
    bindings: Sequence[Tuple[str, str]],
    status_msg: str = "",
    theme: Optional[Dict[str, str]] = None,
) -> Table:
    """Borderless 1-line keycap footer."""
    t = theme or load_tui_theme()
    grid = Table.grid(expand=True)
    grid.add_column(justify="left", ratio=4)
    grid.add_column(justify="right", ratio=2)

    keys_text = Text()
    for idx, (key, action) in enumerate(bindings):
        if idx > 0:
            keys_text.append("  ")
        keys_text.append(f" {key} ", style=f"bold {t['base']} on {t['keycap']}")
        keys_text.append(f" {action}", style=t["subtext1"])

    status_text = Text(status_msg, style=t["subtext0"]) if status_msg else Text("")
    grid.add_row(keys_text, status_text)
    return grid
