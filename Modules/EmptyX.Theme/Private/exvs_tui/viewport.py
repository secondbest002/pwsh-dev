"""Dynamic viewport windowing and zero-idle-CPU dirty-checked renderer."""

from __future__ import annotations

import shutil
from typing import Any, Callable, Optional, Sequence, Tuple, TypeVar

T = TypeVar("T")


def compute_viewport_rows(reserved_lines: int = 6, min_rows: int = 4, terminal_height: Optional[int] = None) -> int:
    height = terminal_height if terminal_height is not None else shutil.get_terminal_size((100, 30)).lines
    return max(min_rows, height - reserved_lines)


def slice_window(items: Sequence[T], cursor: int, viewport_rows: int) -> Tuple[Sequence[T], int, int]:
    """Return (visible_slice, start_index, relative_cursor) clamped cleanly to bounds."""
    total = len(items)
    if total == 0:
        return items[0:0], 0, 0
    rows = max(1, viewport_rows)
    clamped_cursor = min(max(cursor, 0), total - 1)
    if total <= rows:
        return items, 0, clamped_cursor
    half = rows // 2
    start = max(0, min(clamped_cursor - half, total - rows))
    end = start + rows
    return items[start:end], start, clamped_cursor - start


class DirtyRenderer:
    """Tracks (version, cols, rows) and skips redundant Rich Live updates."""

    def __init__(self, size_provider: Optional[Callable[[], Tuple[int, int]]] = None) -> None:
        self._size_provider = size_provider or (lambda: (shutil.get_terminal_size((100, 30)).columns, shutil.get_terminal_size((100, 30)).lines))
        self._last_key: Optional[Tuple[Any, int, int]] = None
        self.render_count: int = 0

    def should_render(self, version: Any) -> bool:
        cols, rows = self._size_provider()
        key = (version, cols, rows)
        if key == self._last_key:
            return False
        self._last_key = key
        return True

    def render_if_dirty(self, version: Any, build_fn: Callable[[], Any], update_fn: Callable[[Any], None]) -> bool:
        if not self.should_render(version):
            return False
        renderable = build_fn()
        update_fn(renderable)
        self.render_count += 1
        return True
