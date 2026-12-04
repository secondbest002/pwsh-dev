import argparse
import json
import os
import sys
import time
from pathlib import Path
from typing import Any, Callable, Dict, List, Optional, Tuple

if sys.platform == "win32":
    import msvcrt
else:
    msvcrt = None

# Import Rich
try:
    from rich import box
    from rich.align import Align
    from rich.console import Console
    from rich.layout import Layout
    from rich.live import Live
    from rich.markup import escape as rich_escape
    from rich.panel import Panel
    from rich.table import Table
    from rich.text import Text
except ImportError:
    print("Error: 'rich' library is required. Please install it.")
    sys.exit(1)

# Ensure shared exvs_tui toolkit is importable
_EXVS_PRIVATE = Path(__file__).resolve().parents[2] / "EmptyX.Theme" / "Private"
if _EXVS_PRIVATE.is_dir() and str(_EXVS_PRIVATE) not in sys.path:
    sys.path.insert(0, str(_EXVS_PRIVATE))

try:
    from exvs_tui import (
        DirtyRenderer,
        compute_viewport_rows,
        load_tui_theme,
        read_key_nonblocking,
        render_confirm_modal,
        render_help_modal,
        render_input_modal,
        render_keycap_footer,
        render_telemetry_header,
        slice_window,
    )
    _HAS_EXVS_TUI = True
except Exception:
    _HAS_EXVS_TUI = False
    load_tui_theme = None
    render_telemetry_header = None
    render_keycap_footer = None
    render_input_modal = None
    render_confirm_modal = None
    render_help_modal = None

    def compute_viewport_rows(reserved_lines: int = 6, min_rows: int = 4, terminal_height: Optional[int] = None) -> int:
        height = terminal_height if terminal_height is not None else 30
        return max(min_rows, height - reserved_lines)

    def slice_window(items, cursor: int, viewport_rows: int):
        total = len(items)
        if total == 0:
            return items[0:0], 0, 0
        rows = max(1, viewport_rows)
        clamped = min(max(cursor, 0), total - 1)
        if total <= rows:
            return items, 0, clamped
        start = max(0, min(clamped - rows // 2, total - rows))
        return items[start : start + rows], start, clamped - start

    def read_key_nonblocking() -> Optional[str]:
        return None

    class DirtyRenderer:  # type: ignore[no-redef]
        def __init__(self, size_provider=None) -> None:
            self._size_provider = size_provider or (lambda: (100, 30))
            self._last_key = None
            self.render_count = 0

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
            update_fn(build_fn())
            self.render_count += 1
            return True

# =============================================================================
# CONSTANTS & THEME (Inherits active EXVS theme via exvs_tui, fallback Catppuccin)
# =============================================================================

_DEFAULT_THEME: Dict[str, str] = {
    # Base (backgrounds & structure)
    "base": "#1e1e2e",
    "mantle": "#181825",
    "surface0": "#313244",
    "surface1": "#45475a",
    "overlay0": "#6c7086",
    # Text hierarchy
    "text": "#cdd6f4",
    "subtext1": "#bac2de",
    "subtext0": "#a6adc8",
    # Semantic / exvs_tui tokens
    "primary": "#89b4fa",
    "accent": "#89b4fa",
    "success": "#a6e3a1",
    "warning": "#f9e2af",
    "error": "#f38ba8",
    "border_active": "#94e2d5",
    "keycap": "#89b4fa",
    # Accent colors (functional)
    "blue": "#89b4fa",
    "lavender": "#b4befe",
    "teal": "#94e2d5",
    "green": "#a6e3a1",
    "yellow": "#f9e2af",
    "peach": "#fab387",
    "mauve": "#cba6f7",
    "red": "#f38ba8",
    "pink": "#f5c2e7",
}


def _load_theme() -> Dict[str, str]:
    merged = dict(_DEFAULT_THEME)
    try:
        if load_tui_theme is not None:
            merged.update(load_tui_theme())
    except Exception:
        pass
    return merged


THEME = _load_theme()

MODULE_ICONS = {
    "AI": "󰚩",
    "Theme": "󰛨",
    "Logging": "󰔏",
    "Media": "󰋊",
    "Version": "󰏗",
    "[+ New Module]": "󰐕",
    "default": "󰒓",
}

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

_ILLEGAL_PATH_CHARS = set('<>"|?*')
_PATH_KEY_SUFFIXES = ("path", "dir", "directory", "file")


def validate_config_value(key: str, raw_value: str, existing_value: Any) -> Tuple[bool, Any, str]:
    """Validate edited value against inferred schema type (bool, int, path, or str)."""
    if isinstance(existing_value, bool):
        lowered = raw_value.strip().lower()
        if lowered == "true":
            return True, True, ""
        if lowered == "false":
            return True, False, ""
        return False, None, f"Invalid boolean for '{key}': expected 'true' or 'false'"

    if isinstance(existing_value, int):
        try:
            return True, int(raw_value.strip()), ""
        except ValueError:
            return False, None, f"Invalid integer for '{key}': '{raw_value}' is not a whole number"

    if key.lower().endswith(_PATH_KEY_SUFFIXES) and raw_value.strip():
        if any(ch in _ILLEGAL_PATH_CHARS for ch in raw_value):
            return False, None, f"Invalid path for '{key}': contains illegal path characters"

    return True, raw_value, ""


# =============================================================================
# STATE MANAGEMENT
# =============================================================================

class AppState:
    def __init__(self, data: Dict[str, Any]):
        self.original_data = data
        self.data = json.loads(json.dumps(data))  # Deep copy

        self.modules = sorted(list(self.data.get("Modules", {}).keys()))
        self.modules.append("[+ New Module]")

        self.selected_module_idx = 0
        self.selected_key_idx = 0
        self.active_pane = "sidebar"  # sidebar, content

        self.modal_open: Optional[str] = None  # None, 'edit', 'add_key', 'add_module', 'help'
        self.modal_input_buffer = ""
        self.modal_target_key = ""
        self.modal_target_type = ""
        self.modal_error = ""

        self.filter_mode = False
        self.filter_text = ""

        self.show_secrets = False
        self.dirty = False
        self.status_msg = "Ready"
        self.version = 0

    def mark_dirty(self) -> None:
        self.version += 1

    def get_current_module(self) -> Optional[str]:
        if 0 <= self.selected_module_idx < len(self.modules):
            return self.modules[self.selected_module_idx]
        return None

    def get_current_keys(self) -> List[Dict[str, Any]]:
        mod = self.get_current_module()
        if not mod or mod == "[+ New Module]":
            return []

        items: List[Dict[str, Any]] = []
        mod_data = self.data["Modules"][mod]

        config_data = mod_data.get("Config", {})
        if isinstance(config_data, dict):
            for k, v in config_data.items():
                items.append({"key": k, "value": v, "type": "Config"})
        elif config_data:
            items.append({"key": "_value", "value": config_data, "type": "Config"})

        secrets_data = mod_data.get("Secrets", {})
        if isinstance(secrets_data, dict):
            for k, v in secrets_data.items():
                items.append({"key": k, "value": v, "type": "Secret"})
        elif secrets_data:
            items.append({"key": "_value", "value": secrets_data, "type": "Secret"})

        items.sort(key=lambda x: x["key"])

        if self.filter_text:
            needle = self.filter_text.lower()
            items = [
                item
                for item in items
                if needle in str(item["key"]).lower() or needle in str(item["value"]).lower()
            ]
        return items


# =============================================================================
# RENDER LOGIC
# =============================================================================

class ConfigTUI:
    def __init__(self):
        self.console = Console()
        self.layout = Layout()
        self.running = True
        self.renderer = DirtyRenderer(
            size_provider=lambda: (self.console.size.width, self.console.size.height)
        )

    def setup_layout(self):
        self.layout.split(
            Layout(name="header", size=2),
            Layout(name="body"),
            Layout(name="footer", size=2),
        )
        self.layout["body"].split_row(
            Layout(name="sidebar", ratio=1),
            Layout(name="content", ratio=2),
        )

    def render_header(self, state: AppState):
        mod = state.get_current_module() or "-"
        key_count = len(state.get_current_keys())
        badges: List[Tuple[str, str]] = [(f"{key_count} keys", "primary")]
        if state.dirty:
            badges.append(("UNSAVED", "warning"))
        if state.filter_text:
            badges.append((f"/{state.filter_text}", "accent"))

        if render_telemetry_header is not None:
            return render_telemetry_header(
                title="EmptyX Config Manager",
                subtitle=f"Module: {mod}",
                badges=badges,
                theme=THEME,
            )

        grid = Table.grid(expand=True)
        grid.add_column(justify="left", ratio=1)
        grid.add_column(justify="right", ratio=1)
        grid.add_row(
            Text("EmptyX Config Manager", style=f"bold {THEME.get('accent', THEME['teal'])}"),
            Text(f"Module: {mod} ({key_count})", style=THEME["subtext0"]),
        )
        return grid

    def render_sidebar(self, state: AppState):
        table = Table(box=None, expand=True, show_header=False, padding=(0, 1))
        table.add_column("Module")

        viewport_rows = compute_viewport_rows(reserved_lines=8, terminal_height=self.console.size.height)
        visible_mods, start_idx, _ = slice_window(state.modules, state.selected_module_idx, viewport_rows)

        for offset, mod in enumerate(visible_mods):
            idx = start_idx + offset
            icon = MODULE_ICONS.get(mod, MODULE_ICONS["default"])
            safe_mod = rich_escape(str(mod))

            if idx == state.selected_module_idx:
                if state.active_pane == "sidebar":
                    style = f"bold {THEME['text']} on {THEME['surface1']}"
                    prefix = f"󰄾 {icon} "
                else:
                    style = f"bold {THEME['lavender']}"
                    prefix = f"  {icon} "
            else:
                style = THEME["subtext0"]
                prefix = f"  {icon} "

            table.add_row(f"[{style}]{prefix}{safe_mod}[/]")

        border_style = THEME["teal"] if state.active_pane == "sidebar" else THEME["surface0"]
        return Panel(
            table,
            title=f"[bold {THEME['blue']}]Modules[/]",
            border_style=border_style,
            box=box.ROUNDED,
        )

    def render_content(self, state: AppState):
        mod = state.get_current_module() or ""
        mod_icon = MODULE_ICONS.get(mod, MODULE_ICONS["default"])
        safe_mod = rich_escape(str(mod))

        if mod == "[+ New Module]":
            return Panel(
                Align.center(f"[{THEME['subtext0']}]Press Enter to create a new module configuration[/]"),
                title=f"[bold {THEME['pink']}]New Module[/]",
                border_style=THEME["surface0"],
                box=box.ROUNDED,
            )

        items = state.get_current_keys()
        if items:
            state.selected_key_idx = min(max(state.selected_key_idx, 0), len(items) - 1)
        else:
            state.selected_key_idx = 0

        viewport_rows = compute_viewport_rows(reserved_lines=9, terminal_height=self.console.size.height)
        visible_items, start_idx, _ = slice_window(items, state.selected_key_idx, viewport_rows)

        table = Table(box=None, expand=True, show_header=True, padding=(0, 1))
        table.add_column(f"[{THEME['subtext1']}]Key[/]", ratio=1)
        table.add_column(f"[{THEME['subtext1']}]Value[/]", ratio=2)
        table.add_column(f"[{THEME['subtext1']}]Type[/]", width=10)

        if not items:
            empty_msg = (
                f"No keys matching '/{rich_escape(state.filter_text)}'"
                if state.filter_text
                else "No configuration keys found"
            )
            table.add_row(f"[{THEME['overlay0']}]{empty_msg}[/]", "", "")

        for offset, item in enumerate(visible_items):
            idx = start_idx + offset
            prefix = "  "

            if idx == state.selected_key_idx:
                if state.active_pane == "content":
                    key_style = f"bold {THEME['text']} on {THEME['surface1']}"
                    val_style = f"{THEME['text']} on {THEME['surface1']}"
                    prefix = "󰄾 "
                else:
                    key_style = THEME["subtext0"]
                    val_style = THEME["subtext0"]
            else:
                key_style = THEME["text"]
                val_style = THEME["subtext1"]

            display_val = str(item["value"])
            if item["type"] == "Secret" and not state.show_secrets:
                display_val = "••••••••"

            safe_key = rich_escape(str(item["key"]))
            safe_val = rich_escape(display_val)

            if item["type"] == "Config":
                type_badge = f"[{THEME['peach']}]Config[/]"
            else:
                type_badge = f"[{THEME['mauve']}]Secret[/]"

            table.add_row(
                f"[{key_style}]{prefix}{safe_key}[/]",
                f"[{val_style}]{safe_val}[/]",
                type_badge,
            )

        border_style = THEME["teal"] if state.active_pane == "content" else THEME["surface0"]
        scroll_suffix = ""
        if len(items) > len(visible_items):
            scroll_suffix = f" [{THEME['subtext0']}]({start_idx + 1}-{start_idx + len(visible_items)} of {len(items)})[/]"
        filter_suffix = f" [{THEME.get('accent', THEME['teal'])}][/{rich_escape(state.filter_text)}][/]" if state.filter_text else ""
        title = f"[bold {THEME['blue']}]{mod_icon} {safe_mod}[/]{filter_suffix}{scroll_suffix}"

        return Panel(
            table,
            title=title,
            border_style=border_style,
            box=box.ROUNDED,
        )

    def render_footer(self, state: AppState):
        if state.filter_mode:
            bindings = [("Type", "Filter"), ("Enter", "Keep"), ("Esc", "Clear")]
            status = f"Filter: /{state.filter_text}"
        else:
            bindings = [
                ("Tab", "Pane"),
                ("/", "Filter"),
                ("Enter", "Edit"),
                ("A", "Add"),
                ("D", "Del"),
                ("S", "Secrets"),
                ("Q", "Save & Quit"),
            ]
            status = state.status_msg

        if render_keycap_footer is not None:
            return render_keycap_footer(bindings=bindings, status_msg=status, theme=THEME)

        grid = Table.grid(expand=True)
        grid.add_column(justify="left", ratio=3)
        grid.add_column(justify="right", ratio=1)
        grid.add_row(
            Text("  ".join(f"[{k}] {v}" for k, v in bindings), style=THEME["subtext1"]),
            Text(status, style=THEME["yellow"]),
        )
        return grid

    def render_modal(self, state: AppState):
        if not state.modal_open:
            return None

        accent = THEME.get("accent", THEME["teal"])
        safe_buf = rich_escape(state.modal_input_buffer)
        safe_err = rich_escape(state.modal_error) if state.modal_error else ""
        error_line = f"\n\n[bold {THEME['red']}]Error: {safe_err}[/]" if safe_err else ""

        if state.modal_open == "help" and render_help_modal is not None:
            panel = render_help_modal(
                title="ConfigTUI Shortcuts",
                shortcuts=[
                    ("Tab", "Switch sidebar / content pane"),
                    ("/", "Live filter keys"),
                    ("Enter", "Edit selected key or add module"),
                    ("A / D", "Add or delete key/module"),
                    ("S", "Toggle secret visibility"),
                    ("Q / Esc", "Save and exit"),
                ],
                theme=THEME,
            )
            return Align.center(panel, vertical="middle")

        title = ""
        prompt = ""
        if state.modal_open == "edit":
            safe_target = rich_escape(state.modal_target_key)
            title = f"Edit: {safe_target}"
            items = state.get_current_keys()
            cur_val = ""
            for item in items:
                if item["key"] == state.modal_target_key and item["type"] == state.modal_target_type:
                    cur_val = str(item["value"])
                    break
            prompt = f"Current Value: {cur_val}"
        elif state.modal_open == "add_key":
            title = "Add New Key"
            prompt = "Format: KeyName=Value (prefix Value with ! for Secret)"
        elif state.modal_open == "add_module":
            title = "New Module"
            prompt = "Enter Module Name (e.g. MyTool):"

        if render_input_modal is not None and not safe_err:
            panel = render_input_modal(
                title=title,
                prompt=prompt,
                buffer=state.modal_input_buffer,
                theme=THEME,
            )
            return Align.center(panel, vertical="middle")

        body = (
            f"[{THEME['subtext1']}]{rich_escape(prompt)}[/]\n\n"
            f"Input: [bold underline]{safe_buf}[/]{error_line}\n\n"
            f"[{THEME['overlay0']}]Enter confirm · Esc cancel[/]"
        )
        panel = Panel(
            body,
            title=f"[bold {accent}]{title}[/]",
            border_style=accent,
            box=box.ROUNDED,
            width=64,
            padding=(1, 2),
        )
        return Align.center(panel, vertical="middle")

    def build_layout(self, state: AppState) -> Layout:
        self.layout["header"].update(self.render_header(state))

        modal = self.render_modal(state)
        if modal is not None:
            self.layout["body"].update(modal)
        else:
            if not self.layout["body"].children:
                self.layout["body"].split_row(
                    Layout(name="sidebar", ratio=1),
                    Layout(name="content", ratio=2),
                )
            self.layout["sidebar"].update(self.render_sidebar(state))
            self.layout["content"].update(self.render_content(state))

        self.layout["footer"].update(self.render_footer(state))
        return self.layout

    def render_frame_if_dirty(self, state: AppState, update_fn: Callable[[Layout], None]) -> bool:
        return self.renderer.render_if_dirty(
            state.version,
            lambda: self.build_layout(state),
            update_fn,
        )

    def run(self, input_data: Dict[str, Any]):
        state = AppState(input_data)
        self.setup_layout()

        with Live(self.build_layout(state), console=self.console, screen=True, auto_refresh=False) as live:
            self.render_frame_if_dirty(state, lambda layout: (live.update(layout), live.refresh()))
            while self.running:
                key = read_key_nonblocking()
                if key is not None:
                    self.handle_key(key, state)
                    self.render_frame_if_dirty(state, lambda layout: (live.update(layout), live.refresh()))
                else:
                    time.sleep(0.03)
                    self.render_frame_if_dirty(state, lambda layout: (live.update(layout), live.refresh()))

        output_data = json.dumps(state.data, indent=2)
        output_path = os.environ.get("EXVS_CONFIG_OUTPUT")

        if output_path:
            with open(output_path, "w", encoding="utf-8") as f:
                f.write(output_data)
        else:
            print("__EXVS_JSON_START__")
            print(output_data)
            print("__EXVS_JSON_END__")

    def handle_input(self, ch: bytes, state: AppState):
        """Backward-compatible raw bytes input handler delegating to handle_key."""
        if ch in (b"\x00", b"\xe0") and msvcrt is not None:
            ext = msvcrt.getch()
            mapped = {b"H": "UP", b"P": "DOWN", b"K": "LEFT", b"M": "RIGHT", b"S": "DELETE"}.get(ext)
            if mapped:
                self.handle_key(mapped, state)
            return

        byte_map = {
            b"\r": "ENTER",
            b"\t": "TAB",
            b"\x1b": "ESC",
            b"\x08": "BACKSPACE",
            b" ": "SPACE",
        }
        if ch in byte_map:
            self.handle_key(byte_map[ch], state)
        elif ch.isascii() and ch not in (b"\n",):
            try:
                self.handle_key(ch.decode("utf-8"), state)
            except Exception:
                pass

    def handle_key(self, key: str, state: AppState):
        # Modal Input Handling
        if state.modal_open:
            if key == "ESC":
                state.modal_open = None
                state.modal_error = ""
                state.status_msg = "Cancelled"
            elif key == "ENTER":
                self.handle_modal_submit(state)
            elif key == "BACKSPACE":
                state.modal_input_buffer = state.modal_input_buffer[:-1]
                state.modal_error = ""
            elif key == "SPACE":
                state.modal_input_buffer += " "
                state.modal_error = ""
            elif len(key) == 1 and key.isprintable():
                state.modal_input_buffer += key
                state.modal_error = ""
            state.mark_dirty()
            return

        # Live Filter Mode Handling
        if state.filter_mode:
            if key == "ESC":
                state.filter_mode = False
                state.filter_text = ""
                state.selected_key_idx = 0
                state.status_msg = "Filter cleared"
            elif key == "ENTER":
                state.filter_mode = False
                state.status_msg = f"Filtered: /{state.filter_text}" if state.filter_text else "Ready"
            elif key == "BACKSPACE":
                state.filter_text = state.filter_text[:-1]
                state.selected_key_idx = 0
            elif key == "SPACE":
                state.filter_text += " "
                state.selected_key_idx = 0
            elif len(key) == 1 and key.isprintable():
                state.filter_text += key
                state.selected_key_idx = 0
            state.mark_dirty()
            return

        # Normal Navigation & Actions
        if key == "UP":
            self.move_cursor(state, -1)
        elif key == "DOWN":
            self.move_cursor(state, 1)
        elif key == "TAB":
            state.active_pane = "content" if state.active_pane == "sidebar" else "sidebar"
            state.status_msg = f"Focused: {state.active_pane.title()}"
        elif key == "/":
            state.active_pane = "content"
            state.filter_mode = True
            state.status_msg = "Type to filter keys (Esc to clear)"
        elif key in ("q", "Q", "ESC"):
            self.running = False
        elif key == "ENTER":
            self.trigger_action(state)
        elif key in ("s", "S"):
            state.show_secrets = not state.show_secrets
            state.status_msg = "Secrets " + ("Visible" if state.show_secrets else "Hidden")
        elif key in ("a", "A"):
            if state.active_pane == "sidebar":
                state.modal_open = "add_module"
            else:
                state.modal_open = "add_key"
            state.modal_input_buffer = ""
            state.modal_error = ""
        elif key in ("d", "D", "DELETE"):
            self.trigger_delete(state)
        elif key == "?":
            state.modal_open = "help"
            state.modal_error = ""
        else:
            return
        state.mark_dirty()

    def move_cursor(self, state: AppState, delta: int):
        if state.active_pane == "sidebar":
            new_idx = state.selected_module_idx + delta
            if 0 <= new_idx < len(state.modules):
                state.selected_module_idx = new_idx
                state.selected_key_idx = 0
                state.filter_text = ""
                state.filter_mode = False
        else:
            items = state.get_current_keys()
            new_idx = state.selected_key_idx + delta
            if 0 <= new_idx < len(items):
                state.selected_key_idx = new_idx

    def trigger_action(self, state: AppState):
        mod = state.get_current_module()
        if mod == "[+ New Module]":
            state.modal_open = "add_module"
            state.modal_input_buffer = ""
            state.modal_error = ""
            return

        if state.active_pane == "content":
            items = state.get_current_keys()
            if not items:
                return

            target = items[state.selected_key_idx]
            state.modal_target_key = target["key"]
            state.modal_target_type = target["type"]
            state.modal_open = "edit"
            state.modal_input_buffer = ""
            state.modal_error = ""

    def handle_modal_submit(self, state: AppState):
        mod = state.get_current_module()

        if state.modal_open == "edit" and mod and mod != "[+ New Module]":
            key = state.modal_target_key
            raw_val = state.modal_input_buffer
            section = "Secrets" if state.modal_target_type == "Secret" else "Config"

            if section not in state.data["Modules"][mod]:
                state.data["Modules"][mod][section] = {}

            existing_val = state.data["Modules"][mod][section].get(key)
            ok, coerced_val, err = validate_config_value(key, raw_val, existing_val)
            if not ok:
                state.modal_error = err
                state.status_msg = err
                state.mark_dirty()
                return

            state.data["Modules"][mod][section][key] = coerced_val
            state.dirty = True
            state.status_msg = f"Updated {key}"

        elif state.modal_open == "add_module":
            name = state.modal_input_buffer.strip()
            if name and name not in state.modules:
                state.data["Modules"][name] = {"Config": {}, "Secrets": {}}
                state.modules = sorted(list(state.data["Modules"].keys()))
                state.modules.append("[+ New Module]")
                state.dirty = True
                state.status_msg = f"Added module {name}"

        elif state.modal_open == "add_key" and mod and mod != "[+ New Module]":
            inp = state.modal_input_buffer.strip()
            if "=" in inp:
                k, v = inp.split("=", 1)
                k = k.strip()
                v = v.strip()
                is_secret = v.startswith("!")
                if is_secret:
                    v = v[1:]

                ok, coerced_val, err = validate_config_value(k, v, None)
                if not ok:
                    state.modal_error = err
                    state.status_msg = err
                    state.mark_dirty()
                    return

                section = "Secrets" if is_secret else "Config"
                if mod not in state.data["Modules"]:
                    state.data["Modules"][mod] = {"Config": {}, "Secrets": {}}
                if section not in state.data["Modules"][mod]:
                    state.data["Modules"][mod][section] = {}

                state.data["Modules"][mod][section][k] = coerced_val
                state.dirty = True
                state.status_msg = f"Added {k}"

        state.modal_open = None
        state.modal_error = ""
        state.mark_dirty()

    def trigger_delete(self, state: AppState):
        if state.active_pane == "content":
            items = state.get_current_keys()
            if not items:
                return

            target = items[state.selected_key_idx]
            mod = state.get_current_module()
            if not mod:
                return
            section = "Secrets" if target["type"] == "Secret" else "Config"

            if section in state.data["Modules"][mod] and target["key"] in state.data["Modules"][mod][section]:
                del state.data["Modules"][mod][section][target["key"]]
                state.dirty = True
                state.status_msg = f"Deleted {target['key']}"


# =============================================================================
# MAIN
# =============================================================================

def load_input_data(raw_input: str, demo: bool = False) -> Dict[str, Any]:
    """Parse JSON config payload from stdin; only allow demo data when --demo is passed."""
    text = raw_input.strip() if isinstance(raw_input, str) else ""
    if not text:
        if demo:
            return {
                "Modules": {
                    "ExampleModule": {
                        "Config": {"Theme": "Dark", "Version": "1.0"},
                        "Secrets": {"ApiKey": "sk-123456"},
                    }
                }
            }
        raise ValueError("No JSON configuration received on stdin. Pass --demo for sample data.")
    return json.loads(text)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="EmptyX Interactive Config TUI")
    parser.add_argument(
        "--demo",
        action="store_true",
        help="Launch with built-in ExampleModule sample data when stdin is empty.",
    )
    args = parser.parse_args()

    try:
        import io

        stdin_reader = io.TextIOWrapper(sys.stdin.buffer, encoding="utf-8-sig")
        input_str = stdin_reader.read().strip()
    except Exception as exc:
        print(f"Error reading stdin: {exc}", file=sys.stderr)
        input_str = ""

    try:
        data = load_input_data(input_str, demo=args.demo)
    except (ValueError, json.JSONDecodeError) as exc:
        print(f"Error: {exc}", file=sys.stderr)
        sys.exit(1)

    app = ConfigTUI()
    app.run(data)
