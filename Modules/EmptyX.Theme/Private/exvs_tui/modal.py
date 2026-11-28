"""Reusable centered modal overlays (input, confirm, help) for exvs_tui apps."""

from __future__ import annotations

from typing import Dict, Optional, Sequence, Tuple
from rich import box
from rich.panel import Panel
from rich.table import Table
from rich.text import Text

from .tokens import load_tui_theme


def render_input_modal(
    title: str,
    prompt: str,
    buffer: str,
    hint: str = "Enter confirm · Esc cancel",
    theme: Optional[Dict[str, str]] = None,
) -> Panel:
    t = theme or load_tui_theme()
    body = Text()
    body.append(f"{prompt}\n\n", style=t["subtext1"])
    body.append(f"> {buffer}", style=f"bold {t['text']}")
    body.append("█", style=t["accent"])
    body.append(f"\n\n{hint}", style=t["overlay0"])
    return Panel(
        body,
        title=f"[bold {t['accent']}]{title}[/]",
        border_style=t["border_active"],
        box=box.ROUNDED,
        padding=(1, 2),
    )


def render_confirm_modal(
    title: str,
    question: str,
    hint: str = "y Confirm · n / Esc Cancel",
    theme: Optional[Dict[str, str]] = None,
) -> Panel:
    t = theme or load_tui_theme()
    body = Text()
    body.append(f"{question}\n\n", style=t["text"])
    body.append(hint, style=t["warning"])
    return Panel(
        body,
        title=f"[bold {t['warning']}]{title}[/]",
        border_style=t["warning"],
        box=box.ROUNDED,
        padding=(1, 2),
    )


def render_help_modal(
    title: str,
    shortcuts: Sequence[Tuple[str, str]],
    theme: Optional[Dict[str, str]] = None,
) -> Panel:
    t = theme or load_tui_theme()
    tbl = Table.grid(padding=(0, 2))
    tbl.add_column(justify="right", style=f"bold {t['keycap']}")
    tbl.add_column(justify="left", style=t["text"])
    for key, desc in shortcuts:
        tbl.add_row(key, desc)
    return Panel(
        tbl,
        title=f"[bold {t['accent']}]{title}[/]",
        border_style=t["border_active"],
        box=box.ROUNDED,
        padding=(1, 2),
    )
