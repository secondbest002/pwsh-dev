import os
import sys
import json
import base64
import argparse
import traceback
from pathlib import Path
from typing import Dict, Any, Optional, Callable, Union, List

from rich.console import Console, Group
from rich.theme import Theme
from rich.table import Table
from rich.panel import Panel
from rich.markdown import Markdown
from rich.tree import Tree
from rich.columns import Columns
from rich.text import Text
from rich.syntax import Syntax
from rich.json import JSON
from rich.layout import Layout
from rich.bar import Bar
from rich.progress_bar import ProgressBar
from rich.rule import Rule
from rich.markup import escape
from rich import box
import re

try:
    import exvs_tokens as _exvs_tokens
except ImportError:
    _exvs_tokens = None

# =============================================================================
# EXVS (EmptyX Visual System) v3.0
# A comprehensive terminal UI framework for PowerShell
# =============================================================================

__version__ = "3.0.0"
__author__ = "EmptyX Team"
__description__ = "Smart CLI rendering engine with analytics, dashboards, and interactive elements"

# Force UTF-8 environment for Windows (Safe)
if sys.platform == "win32":
    for _stream_name, _errs in (("stdin", "strict"), ("stdout", "replace"), ("stderr", "replace")):
        try:
            getattr(sys, _stream_name).reconfigure(encoding="utf-8", errors=_errs)
        except Exception:
            pass

# =============================================================================
# THEME PALETTES REGISTRY
# =============================================================================

THEME_PALETTES: Dict[str, Dict[str, str]] = {
    "serene": {
        "primary": "#7c9cb4",    # Steel Blue (emergency fallback when exvs_tokens unavailable)
        "secondary": "#b8a9c9",  # Lavender Mist
        "accent": "#88c0d0",     # Frost Cyan
        "success": "#a3be8c",    # Sage Green
        "warning": "#ebcb8b",    # Warm Sand
        "error": "#bf616a",      # Dusty Rose
        "text": "#d8dee9",       # Soft White
        "muted": "#4c566a",      # Slate Grey
    },
}

if _exvs_tokens is not None:
    for _tname in _exvs_tokens.list_themes():
        THEME_PALETTES[_tname.lower()] = _exvs_tokens.resolve_flat_palette(_tname)

# =============================================================================
# RENDER REGISTRY (Plugin System)
# =============================================================================

# Custom handler registry - allows external registration of handlers
_CUSTOM_HANDLERS: Dict[str, Callable] = {}

def register_handler(name: str, handler: Callable) -> None:
    """
    Register a custom render handler.
    
    Args:
        name: Handler name (used as mode in Invoke-EXVS)
        handler: Callable that takes (exvs_instance, data) and renders output
    
    Example:
        def my_handler(exvs, data):
            exvs.console.print(f"Custom: {data}")
        
        register_handler("custom", my_handler)
    """
    _CUSTOM_HANDLERS[name] = handler

def get_registered_handlers() -> List[str]:
    """Returns list of all registered custom handler names."""
    return list(_CUSTOM_HANDLERS.keys())

# =============================================================================
# EXVS CLASS
# =============================================================================

class EXVS:
    """
    EmptyX Visual System (EXVS) v3.0
    
    A comprehensive terminal UI framework providing:
    
    DISPLAY HANDLERS:
    - handle_table: Rich tables with styling
    - handle_panel: Boxed content panels
    - handle_tree: Hierarchical tree views
    - handle_columns: Grid/column layouts
    - handle_text: Styled text output
    - handle_syntax: Code with syntax highlighting
    - handle_syntax_json: JSON pretty printing
    
    ANALYTICS HANDLERS:
    - handle_chart: Horizontal bar charts
    - handle_breakdown: Progress bar breakdowns
    - handle_dashboard: Multi-widget layouts
    
    INTERACTIVE HANDLERS (Phase 2):
    - handle_prompt: Text input with validation
    - handle_confirm: Y/N confirmations
    - handle_select: List selection
    
    DIFF & REVIEW HANDLERS (Phase 3):
    - handle_diff: Git-style diffs
    - handle_compare: Side-by-side comparison
    
    LIVE RENDERING HANDLERS (Phase 4):
    - handle_live: Live-updating display
    - handle_stream: Character streaming
    - handle_status: Status messages
    
    VISUAL HANDLERS:
    - handle_rule: Horizontal dividers
    - handle_spinner: Animated spinners
    - handle_progress: Progress bars
    
    EXPORT HANDLERS:
    - handle_export: SVG/HTML export
    
    Attributes:
        theme_data: Current theme colors
        console: Rich Console instance
    """
    
    # Extended spinner styles (12 patterns)
    SPINNER_STYLES: Dict[str, str] = {
        "dots": "dots",           # ⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏
        "dots2": "dots2",         # ⣾⣽⣻⢿⡿⣟⣯⣷
        "dots3": "dots3",         # ⠋⠙⠚⠞⠖⠦⠴⠲⠳⠓
        "line": "line",           # -\|/
        "line2": "line2",         # ⠂-–—–-
        "arrow": "arrow",         # ←↖↑↗→↘↓↙
        "arrow2": "arrow2",       # ⬆️⬈➡️⬊⬇️⬋⬅️⬉
        "circle": "circle",       # ◐◓◑◒
        "arc": "arc",             # ◜◠◝◞◡◟
        "bounce": "bouncingBar",  # ▐▀▌▄
        "pulse": "point",         # ∙●
        "aesthetic": "aesthetic", # ▰▱
    }
    
    # Valid semantic colors from theme
    VALID_COLORS: set = {
        "primary", "secondary", "accent", "success", 
        "warning", "error", "text", "muted", "dim"
    }
    
    def __init__(self, theme_data: Optional[Dict[str, str]] = None) -> None:
        """
        Initialize EXVS with optional theme data.
        
        Args:
            theme_data: Dictionary of color values for theming
        """
        self.theme_data: Dict[str, str] = theme_data or {}
        self.console: Console = self._setup_console()
        self.prompt_console: Console = self._setup_console(stderr=True)
    
    @classmethod
    def get_version(cls) -> str:
        """Returns the EXVS version string."""
        return __version__
    
    @classmethod
    def get_available_themes(cls) -> List[str]:
        """Returns list of available theme palette names."""
        return list(THEME_PALETTES.keys())
    
    @classmethod
    def get_theme_palette(cls, name: str) -> Dict[str, str]:
        """
        Get a theme palette by name.
        
        Args:
            name: Theme name (serene, nord, dracula, monokai)
            
        Returns:
            Dictionary of color values
        """
        return THEME_PALETTES.get(name.lower(), THEME_PALETTES["serene"])
    
    @staticmethod
    def validate_color(color: str) -> str:
        """
        Validates and normalizes a color value.
        Accepts: hex colors (#rrggbb), semantic names, or rich style names.
        Returns: The validated color or 'text' as fallback.
        """
        if not color:
            return "text"
        
        color = str(color).strip().lower()
        
        # Check if it's a valid semantic color
        if color in EXVS.VALID_COLORS:
            return color
        
        # Check if it's a valid hex color
        if re.match(r'^#[0-9a-f]{6}$', color):
            return color
        
        # Map common color names to semantic colors
        color_aliases = {
            "cyan": "accent",
            "blue": "primary",
            "green": "success",
            "yellow": "warning",
            "red": "error",
            "white": "text",
            "gray": "muted",
            "grey": "muted",
        }
        
        return color_aliases.get(color, "text")

    def _setup_console(self, stderr: bool = False):
        # Serene/Calm Palette (replacing Dracula)
        primary = self.theme_data.get("primary", "#7c9cb4")    # Steel Blue
        muted = self.theme_data.get("muted", "#4c566a")        # Slate Grey
        
        custom_theme = Theme({
            "primary": primary,                                          # Steel Blue
            "secondary": self.theme_data.get("secondary", "#b8a9c9"),   # Lavender Mist
            "accent": self.theme_data.get("accent", "#88c0d0"),         # Frost Cyan
            "success": self.theme_data.get("success", "#a3be8c"),       # Sage Green
            "warning": self.theme_data.get("warning", "#ebcb8b"),       # Warm Sand
            "error": self.theme_data.get("error", "#bf616a"),           # Dusty Rose
            "text": self.theme_data.get("text", "#d8dee9"),             # Soft White
            "muted": muted,                                              # Slate Grey
            "dim": "dim #4c566a",
            "header": f"bold {primary}",
            "border": muted,
            "bar.back": muted,
            "bar.complete": self.theme_data.get("accent", "#88c0d0"),
            "bar.finished": self.theme_data.get("success", "#a3be8c"),
            "bar.pulse": self.theme_data.get("secondary", "#b8a9c9"),
        })
        
        no_color = bool(os.environ.get("NO_COLOR"))
        force_color = os.environ.get("EXVS_FORCE_COLOR") == "1"
        stream = sys.stderr if stderr else sys.stdout
        is_tty = bool(getattr(stream, "isatty", lambda: False)())
        use_terminal = force_color or (is_tty and not no_color)

        return Console(
            force_terminal=use_terminal,
            no_color=no_color,
            color_system=None if no_color else ("truecolor" if use_terminal else "auto"),
            safe_box=not use_terminal,
            stderr=stderr,
            theme=custom_theme
        )

    def resolve_renderer(self, data, explicit_mode=None):
        """Smartly decides which render handler to use."""
        # 1. Explicit overrides
        if explicit_mode and explicit_mode != "smart":
            return explicit_mode
        
        # 2. Embedded directive
        if isinstance(data, dict) and "_mode" in data:
            return data["_mode"]

        # 3. Type Inference
        if isinstance(data, list):
            if len(data) > 0 and isinstance(data[0], dict):
                # Check if it looks like dashboard widgets
                if all("_type" in item for item in data):
                    return "dashboard"
                return "table" # List of records -> Table
            return "columns" # List of strings -> Columns/Grid
        
        if isinstance(data, dict):
            # Check for specific keys that hint at structure
            if "widgets" in data:
                return "dashboard"
            if "rows" in data and "columns" in data:
                return "table"
            if "children" in data:
                return "tree"
            if "content" in data:
                return "panel"
            if "bars" in data or "values" in data:
                return "chart"
            if "breakdown" in data or "progress" in data:
                return "breakdown"
            # Default fallback for random dicts -> JSON Syntax
            return "syntax_json"

        if isinstance(data, str):
            if data.strip().startswith("{") or data.strip().startswith("["):
                try:
                    json.loads(data)
                    return "syntax_json"
                except (json.JSONDecodeError, TypeError, ValueError):
                    pass
            if "\n" in data or len(data) > 100:
                return "panel" # Markdown/Text
            
        return "text"

    def render(self, data, mode=None):
        renderer_name = self.resolve_renderer(data, mode)
        custom = _CUSTOM_HANDLERS.get(renderer_name)
        if custom is not None:
            handler = lambda payload: custom(self, payload)
        else:
            handler = getattr(self, f"handle_{renderer_name}", self.handle_fallback)
        try:
            handler(data)
        except Exception as e:
            # Escape exception message to prevent cascading markup errors
            from rich.markup import escape
            safe_error = escape(str(e))
            self.console.print(f"[error]󰅚 Render Error ({renderer_name}):[/error] {safe_error}")
    
    # --- PHASE 1: QUICK WINS ---
    
    def handle_rule(self, data):
        """
        Renders a horizontal divider/rule with optional label.
        
        Payload:
            label (str): Optional text to display in the rule
            style (str): Color style (default: 'muted')
            align (str): 'left', 'center', or 'right' (default: 'center')
            characters (str): Character(s) to use for the rule (default: '─')
        
        Example:
            {"label": "Section Title", "style": "accent"}
        """
        if isinstance(data, str):
            # Simple string = just the label
            data = {"label": data}
        
        label = data.get("label", "")
        style = self.validate_color(data.get("style", "muted"))
        align = data.get("align", "center")
        characters = data.get("characters", "─")
        
        # Add icon if label is provided
        if label:
            icon = data.get("icon", "󰇜")  # Default rule icon
            label = f"{icon} {label}"
        
        rule = Rule(
            title=label if label else None,
            style=style,
            align=align,
            characters=characters
        )
        
        return rule if data.get("_return") else self.console.print(rule)
    
    # --- PHASE 2: INTERACTIVE CORE ---
    
    def handle_prompt(self, data):
        """
        Renders a text input prompt and returns user input.
        
        Payload:
            message (str): The prompt message to display
            default (str): Default value if user just presses Enter
            password (bool): If True, hide input (for passwords)
            validate (str): Validation type: 'nonempty', 'email', 'number', or None
        
        Output:
            Prints __EXVS_RESULT__:<value> for PowerShell to capture
        
        Example:
            {"message": "Enter your name", "default": "User"}
        """
        from rich.prompt import Prompt
        
        if isinstance(data, str):
            data = {"message": data}
        
        message = data.get("message", "Input")
        default = data.get("default", "")
        password = data.get("password", False)
        validate = data.get("validate")
        
        # Build styled prompt with icon
        icon = "󰏫" if password else "󰋼"  # Lock icon for password, info for normal
        styled_message = f"[accent]{icon}[/accent] [text]{message}[/text]"
        
        while True:
            result = Prompt.ask(
                styled_message,
                default=default if default else None,
                password=password,
                console=self.prompt_console
            )
            
            # Validation
            if validate == "nonempty" and not result.strip():
                self.prompt_console.print("[warning]󰀦 Input cannot be empty. Please try again.[/warning]")
                continue
            elif validate == "email" and "@" not in result:
                self.prompt_console.print("[warning]󰀦 Please enter a valid email address.[/warning]")
                continue
            elif validate == "number":
                try:
                    float(result)
                except ValueError:
                    self.prompt_console.print("[warning]󰀦 Please enter a valid number.[/warning]")
                    continue
            
            break
        
        # Output result for PowerShell to capture
        print(f"__EXVS_RESULT__:{result}")
        return result
    
    def handle_confirm(self, data):
        """
        Renders a Y/N confirmation prompt.
        
        Payload:
            message (str): The question to ask
            default (bool): Default value if user just presses Enter (True/False)
        
        Output:
            Prints __EXVS_RESULT__:True or __EXVS_RESULT__:False
        
        Example:
            {"message": "Continue with installation?", "default": true}
        """
        from rich.prompt import Confirm
        
        if isinstance(data, str):
            data = {"message": data}
        
        message = data.get("message", "Continue?")
        default = data.get("default", True)
        
        # Build styled prompt with icon
        icon = "󰋗"  # Question mark icon
        styled_message = f"[accent]{icon}[/accent] [text]{message}[/text]"
        
        result = Confirm.ask(
            styled_message,
            default=default,
            console=self.prompt_console
        )
        
        # Output result for PowerShell to capture
        print(f"__EXVS_RESULT__:{result}")
        return result
    
    def handle_select(self, data):
        """
        Renders a selection prompt with choices.
        
        Payload:
            message (str): The prompt message
            choices (list): List of choices (strings or dicts with 'label' and 'value')
            default (str): Default choice value
        
        Output:
            Prints __EXVS_RESULT__:<selected_value>
        
        Example:
            {"message": "Select environment", "choices": ["dev", "staging", "prod"], "default": "dev"}
        """
        from rich.prompt import Prompt
        
        if isinstance(data, str):
            data = {"message": data, "choices": []}
        
        message = data.get("message", "Select an option")
        raw_choices = data.get("choices", [])
        default = data.get("default")
        
        # Normalize choices to dict format
        choices = []
        choice_map = {}  # For mapping display -> value
        for i, c in enumerate(raw_choices, 1):
            if isinstance(c, dict):
                label = c.get("label", str(c))
                value = c.get("value", label)
            else:
                label = str(c)
                value = str(c)
            choices.append((str(i), label, value))
            choice_map[str(i)] = value
        
        # Display choices as a mini table
        icon = "󰒉"  # Menu icon
        self.prompt_console.print(f"[accent]{icon}[/accent] [text]{message}[/text]")
        self.prompt_console.print()
        
        for num, label, value in choices:
            marker = "[success]󰄬[/success]" if value == default else "[muted]󰄱[/muted]"
            self.prompt_console.print(f"  {marker} [accent]{num}[/accent] [text]{label}[/text]")
        
        self.prompt_console.print()
        
        # Build valid choices list
        valid_keys = [c[0] for c in choices]
        
        # Determine default display
        default_key = None
        if default:
            for num, label, value in choices:
                if value == default:
                    default_key = num
                    break
        
        while True:
            selection = Prompt.ask(
                "[muted]Enter number[/muted]",
                default=default_key,
                console=self.prompt_console
            )
            
            if selection in valid_keys:
                result = choice_map[selection]
                break
            else:
                self.prompt_console.print(f"[warning]󰀦 Please enter a number between 1 and {len(choices)}[/warning]")
        
        # Show confirmation
        self.prompt_console.print(f"[success]󰄬 Selected:[/success] [text]{result}[/text]")
        
        # Output result for PowerShell to capture
        print(f"__EXVS_RESULT__:{result}")
        return result

    @staticmethod
    def _read_key_event(key_reader=None) -> str:
        """Read a normalized key event ('UP','DOWN','SPACE','ENTER','ESC','BACKSPACE','CHAR:<c>')."""
        if key_reader is not None:
            return key_reader()
        if sys.platform == "win32":
            import msvcrt
            ch = msvcrt.getwch()
            if ch in ("\x00", "\xe0"):
                ext = msvcrt.getwch()
                return {"H": "UP", "P": "DOWN", "K": "LEFT", "M": "RIGHT"}.get(ext, "")
            if ch == "\r":
                return "ENTER"
            if ch == "\x1b":
                return "ESC"
            if ch == " ":
                return "SPACE"
            if ch == "\x08":
                return "BACKSPACE"
            return f"CHAR:{ch}"
        line = sys.stdin.readline()
        return "ENTER" if not line else f"CHAR:{line.strip()}"

    def handle_multiselect(self, data, key_reader=None):
        """Interactive checkbox multi-select (UP/DOWN, Space toggle, 'a' all, Enter confirm, Esc cancel)."""
        if isinstance(data, str):
            data = {"message": data, "choices": []}
        message = data.get("message", "Select items")
        raw_choices = data.get("choices", [])
        preselected = set(data.get("selected", []))

        items = []
        for c in raw_choices:
            if isinstance(c, dict):
                label = str(c.get("label", c.get("value", "")))
                value = str(c.get("value", label))
            else:
                label = str(c)
                value = str(c)
            items.append((label, value))

        if not items:
            print("__EXVS_RESULT_JSON__:[]")
            return []

        selected = {i for i, (_, val) in enumerate(items) if val in preselected}
        cursor = 0

        def render_state():
            lines = [f"[accent]󰒉[/accent] [text]{message}[/text] [muted](↑/↓ move · Space toggle · a all · Enter ok · Esc cancel)[/muted]"]
            for idx, (label, _) in enumerate(items):
                pointer = "[accent]❯[/accent]" if idx == cursor else " "
                box_glyph = "[success]󰄬[/success]" if idx in selected else "[muted]󰄱[/muted]"
                lines.append(f" {pointer} {box_glyph} [text]{label}[/text]")
            return "\n".join(lines)

        def step(ev):
            nonlocal cursor, selected
            if ev == "UP":
                cursor = (cursor - 1) % len(items)
            elif ev == "DOWN":
                cursor = (cursor + 1) % len(items)
            elif ev == "SPACE":
                if cursor in selected:
                    selected.remove(cursor)
                else:
                    selected.add(cursor)
            elif ev.lower() == "char:a":
                if len(selected) == len(items):
                    selected.clear()
                else:
                    selected = set(range(len(items)))
            elif ev == "ENTER":
                result = [items[i][1] for i in sorted(selected)]
                print(f"__EXVS_RESULT_JSON__:{json.dumps(result)}")
                return True, result
            elif ev == "ESC":
                print("__EXVS_RESULT_JSON__:null")
                return True, None
            return False, None

        if key_reader is not None:
            while True:
                done, val = step(self._read_key_event(key_reader))
                if done:
                    return val

        from rich.live import Live
        with Live(Text.from_markup(render_state()), console=self.prompt_console, transient=True, refresh_per_second=12) as live:
            while True:
                done, val = step(self._read_key_event())
                if done:
                    return val
                live.update(Text.from_markup(render_state()))

    def handle_fuzzy_select(self, data, key_reader=None):
        """Interactive live-filter fuzzy/substring selector (type to filter, UP/DOWN, Enter, Esc)."""
        if isinstance(data, str):
            data = {"message": data, "choices": []}
        message = data.get("message", "Filter & select")
        raw_choices = data.get("choices", [])
        items = []
        for c in raw_choices:
            if isinstance(c, dict):
                label = str(c.get("label", c.get("value", "")))
                value = str(c.get("value", label))
            else:
                label = str(c)
                value = str(c)
            items.append((label, value))

        if not items:
            print("__EXVS_RESULT__:")
            return None

        query = ""
        cursor = 0

        def filtered_items():
            q = query.lower()
            if not q:
                return items
            return [it for it in items if q in it[0].lower() or q in it[1].lower()]

        def render_state():
            cur_list = filtered_items()
            lines = [
                f"[accent]󰍉[/accent] [text]{message}[/text] [muted](type to filter · ↑/↓ move · Enter ok · Esc cancel)[/muted]",
                f"  [primary]Filter:[/primary] [text]{query}[/text][accent]_[/accent]",
            ]
            if not cur_list:
                lines.append("  [muted](no matches)[/muted]")
            else:
                for idx, (label, _) in enumerate(cur_list[:15]):
                    pointer = "[accent]❯[/accent]" if idx == cursor else " "
                    lines.append(f" {pointer} [text]{label}[/text]")
            return "\n".join(lines)

        def step(ev):
            nonlocal query, cursor
            cur_list = filtered_items()
            if ev == "UP" and cur_list:
                cursor = (cursor - 1) % len(cur_list)
            elif ev == "DOWN" and cur_list:
                cursor = (cursor + 1) % len(cur_list)
            elif ev == "BACKSPACE":
                query = query[:-1]
                cursor = 0
            elif ev.startswith("CHAR:"):
                ch = ev[5:]
                if ch.isprintable():
                    query += ch
                    cursor = 0
            elif ev == "ENTER":
                if cur_list:
                    val = cur_list[min(cursor, len(cur_list) - 1)][1]
                    print(f"__EXVS_RESULT__:{val}")
                    return True, val
                return True, None
            elif ev == "ESC":
                return True, None
            return False, None

        if key_reader is not None:
            while True:
                done, val = step(self._read_key_event(key_reader))
                if done:
                    return val

        from rich.live import Live
        with Live(Text.from_markup(render_state()), console=self.prompt_console, transient=True, refresh_per_second=12) as live:
            while True:
                done, val = step(self._read_key_event())
                if done:
                    return val
                live.update(Text.from_markup(render_state()))

    def handle_markdown(self, data):
        """Dedicated Markdown renderer with syntax highlighting and optional pager."""
        if isinstance(data, str):
            data = {"content": data}
        content = data.get("content", "")
        code_theme = data.get("code_theme", "nord")
        use_pager = bool(data.get("pager", False))
        md = Markdown(content, code_theme=code_theme)
        title = data.get("title")
        renderable = self._wrap_in_panel(md, {"title": title, "box": data.get("box", "ROUNDED"), "_return": True}) if title else md
        if data.get("_return"):
            return renderable
        if use_pager:
            with self.console.pager(styles=not self.console.no_color):
                self.console.print(renderable)
        else:
            self.console.print(renderable)
    
    # --- PHASE 3: DIFF & REVIEW ---
    
    def handle_diff(self, data):
        """
        Renders a diff with git-style +/- coloring.
        
        Payload:
            diff (str): The diff text (unified diff format)
            old (str): Original text (if generating diff)
            new (str): New text (if generating diff)
            title (str): Optional title
            language (str): Language for syntax highlighting (default: 'diff')
        
        Example:
            {"diff": "- old line\\n+ new line"}
            OR
            {"old": "original", "new": "modified"}
        """
        import difflib
        
        if isinstance(data, str):
            data = {"diff": data}
        
        diff_text = data.get("diff", "")
        
        # Generate diff if old/new provided
        if not diff_text and "old" in data and "new" in data:
            old_lines = data["old"].splitlines(keepends=True)
            new_lines = data["new"].splitlines(keepends=True)
            diff_text = "".join(difflib.unified_diff(
                old_lines, new_lines,
                fromfile=data.get("old_label", "original"),
                tofile=data.get("new_label", "modified")
            ))
        
        if not diff_text:
            self.console.print("[muted]No diff content provided.[/muted]")
            return
        
        title = data.get("title", "Diff")
        icon = "󰦓"  # Git diff icon
        
        # Use Syntax with diff lexer for proper coloring
        syntax = Syntax(
            diff_text,
            "diff",
            theme="monokai",
            line_numbers=True,
            word_wrap=data.get("word_wrap", False)
        )
        
        panel = Panel(
            syntax,
            title=Text.from_markup(f"[accent]{icon}[/accent] [text]{title}[/text]"),
            border_style="muted",
            box=box.ROUNDED,
            padding=(1, 2),
            expand=data.get("expand", True)
        )
        
        return panel if data.get("_return") else self.console.print(panel)
    
    def handle_compare(self, data):
        """
        Renders a side-by-side comparison of two texts.
        
        Payload:
            left (str): Left text
            right (str): Right text
            left_title (str): Title for left panel
            right_title (str): Title for right panel
        
        Example:
            {"left": "old code", "right": "new code", "left_title": "Before", "right_title": "After"}
        """
        left = data.get("left", "")
        right = data.get("right", "")
        left_title = data.get("left_title", "Original")
        right_title = data.get("right_title", "Modified")
        language = data.get("language", "text")
        
        # Create two panels side by side
        left_syntax = Syntax(left, language, theme="monokai", line_numbers=True) if language != "text" else Text(left)
        right_syntax = Syntax(right, language, theme="monokai", line_numbers=True) if language != "text" else Text(right)
        
        left_panel = Panel(
            left_syntax,
            title=f"[error]󰍴[/error] {left_title}",
            border_style="error",
            box=box.ROUNDED,
            padding=(1, 1)
        )
        
        right_panel = Panel(
            right_syntax,
            title=f"[success]󰐕[/success] {right_title}",
            border_style="success",
            box=box.ROUNDED,
            padding=(1, 1)
        )
        
        # Use Columns for side-by-side
        comparison = Columns([left_panel, right_panel], expand=True, equal=True)
        
        return comparison if data.get("_return") else self.console.print(comparison)
    
    # --- PHASE 4: LIVE RENDERING ---
    
    def handle_live(self, data):
        """
        Renders a live-updating display (refreshes in place).
        
        Payload:
            content (dict): Content to render (any EXVS mode)
            mode (str): Render mode for content
            refresh_rate (float): Refresh rate in Hz (default: 4)
            duration (float): How long to run (seconds, default: 5)
        
        Note: For true live updates, content should be provided via stdin.
        This demo version shows a static display with refresh capability.
        """
        from rich.live import Live
        import time
        
        content = data.get("content", {})
        mode = data.get("mode", "auto")
        refresh_rate = data.get("refresh_rate", 4)
        duration = data.get("duration", 2.0)
        
        # Resolve the renderer for the content
        if mode == "auto":
            mode = self.resolve_renderer(content)
        
        # Get the handler and render content
        custom = _CUSTOM_HANDLERS.get(mode)
        if custom is not None:
            handler = lambda payload: custom(self, payload)
        else:
            handler = getattr(self, f"handle_{mode}", self.handle_fallback)
        
        # Set _return flag to get renderable instead of printing
        if isinstance(content, dict):
            content["_return"] = True
        
        try:
            renderable = handler(content)
            if not renderable:
                renderable = Text.from_markup("[muted]No content to display[/muted]")
        except Exception as e:
            renderable = Text.from_markup(f"[error]Error: {escape(str(e))}[/error]")
        
        # Use Live context for refresh
        with Live(renderable, console=self.console, refresh_per_second=refresh_rate, transient=False) as live:
            time.sleep(duration)
        
        self.console.print("[success]󰄬[/success] [muted]Live display ended[/muted]")
    
    def handle_stream(self, data):
        """
        Streams text token by token (for AI output effect).
        
        Payload:
            text (str): Text to stream
            delay (float): Delay between tokens in seconds (default: 0.02)
            style (str): Text style (default: 'text')
        
        Example:
            {"text": "Hello, this is streaming text!", "delay": 0.05}
        """
        import time
        
        if isinstance(data, str):
            data = {"text": data}
        
        text = data.get("text", "")
        delay = data.get("delay", 0.02)
        style = self.validate_color(data.get("style", "text"))
        
        # Stream character by character
        for char in text:
            self.console.print(f"[{style}]{char}[/{style}]", end="")
            time.sleep(delay)
        
        # Final newline
        self.console.print()
    
    def handle_status(self, data):
        """
        Renders a status bar/line with icon and message.
        
        Payload:
            message (str): Status message
            status (str): Status type: 'info', 'success', 'warning', 'error', 'loading'
            detail (str): Optional detail text
        
        Example:
            {"message": "Processing files...", "status": "loading", "detail": "42 remaining"}
        """
        if isinstance(data, str):
            data = {"message": data}
        
        message = data.get("message", "Status")
        status = data.get("status", "info")
        detail = data.get("detail", "")
        
        # Status icons and styles
        status_config = {
            "info": ("󰋼", "accent"),
            "success": ("󰄬", "success"),
            "warning": ("󰀦", "warning"),
            "error": ("󰅚", "error"),
            "loading": ("󰦖", "primary"),
        }
        
        icon, style = status_config.get(status, ("󰋼", "accent"))
        
        # Build status line
        status_text = f"[{style}]{icon}[/{style}] [text]{message}[/text]"
        if detail:
            status_text += f" [muted]({detail})[/muted]"
        
        self.console.print(Text.from_markup(status_text))

    # --- CORE HANDLERS ---

    def handle_table(self, data):
        # Normalize: If data is just a list, treat it as rows config
        if isinstance(data, list):
            data = {"rows": data}
            
        box_style = getattr(box, data.get("box", "ROUNDED").upper(), box.ROUNDED)
        
        # Add NerdFont icon to title if not already present
        raw_title = data.get("title", "")
        title = f"󰓫 {raw_title}" if raw_title and not raw_title.startswith("󰓫") else raw_title
        
        table = Table(
            title=title or None,
            box=box_style,
            header_style="header",
            border_style="border",
            show_header=data.get("show_header", True),
            show_lines=data.get("show_lines", False),
            pad_edge=True,
            expand=data.get("expand", True),
            title_style="primary bold",
            caption_style="dim",
            row_styles=["text", "dim"]  # Alternating row shading
        )

        # Normalize Columns & Rows
        raw_cols = data.get("columns", [])
        rows = data.get("rows", [])
        
        # Auto-discover columns from rows if they are dicts
        if not raw_cols and len(rows) > 0 and isinstance(rows[0], dict):
             raw_cols = list(rows[0].keys())
             rows = [list(d.values()) for d in rows]
            
        for col in raw_cols:
            if isinstance(col, str):
                table.add_column(col)
            else:
                col_style = col.get("style", "")
                if col_style in ["cyan", "blue", "magenta"]: col_style = "secondary"
                if col_style in ["white", "gray"]: col_style = "text"
                
                table.add_column(
                    header=col.get("header", ""),
                    style=col_style,
                    justify=col.get("justify", "left"),
                    width=col.get("width", None),
                    no_wrap=col.get("no_wrap", False)
                )

        for row in rows:
            row_items = []
            if isinstance(row, dict):
                 if raw_cols:
                      col_names = [c if isinstance(c, str) else c.get("header") for c in raw_cols]
                      for name in col_names:
                          row_items.append(str(row.get(name, "")))
                 else:
                      row_items = [str(v) for v in row.values()]
            elif isinstance(row, list):
                 row_items = [str(item) if item is not None else "" for item in row]
            else:
                 row_items = [str(row)]
            table.add_row(*row_items)

        return table if data.get("_return") else self.console.print(table)

    def handle_panel(self, data):
        if isinstance(data, str):
            content = data
            data = {}
        else:
            content = data.get("content", "")

        if isinstance(content, list):
            content = "\n".join(str(c) for c in content)
        else:
            content = str(content) if content else ""
        
        # Determine rendering mode
        use_markdown = data.get("markdown", False)
        use_markup = data.get("markup", False)  # Opt-in markup parsing for intentional Rich tags
        
        if use_markdown:
            renderable = Markdown(content)
        elif use_markup:
            # Explicit markup mode - user intends to use Rich style tags
            renderable = Text.from_markup(content)
        else:
            # DEFAULT: Safe mode - escape brackets to prevent MarkupError injection
            # This fixes the bug where titles like "[PC]" crash Rich's parser
            renderable = Text(escape(content))
        
        base_style = data.get("style", "text")
        style_map = {"cyan": "accent", "green": "success", "yellow": "warning", "red": "error", "white": "text"}
        final_style = style_map.get(base_style, base_style)
        
        # Use ROUNDED box by default (like SereneTable)
        box_name = data.get("box", "ROUNDED").upper()
        box_style = getattr(box, box_name, box.ROUNDED)
        
        # Get title directly (PSM1 already adds icon)
        # Escape title/subtitle to prevent MarkupError from user content with brackets
        raw_title = data.get("title")
        raw_subtitle = data.get("subtitle")
        safe_title = escape(raw_title) if raw_title else None
        safe_subtitle = escape(raw_subtitle) if raw_subtitle else None

        panel = Panel(
            renderable,
            title=safe_title,
            subtitle=safe_subtitle,
            style=final_style,
            border_style="muted",
            box=box_style,
            expand=data.get("expand", True),  # Expand like Table by default
            padding=data.get("padding", (1, 2))
        )
        return panel if data.get("_return") else self.console.print(panel)

    def handle_tree(self, data):
        """Renders a hierarchical tree with NerdFont icons (ranger/lazygit style)."""
        
        def get_node_icon(label, has_children):
            """Infer icon based on node type with expanded NerdFont library."""
            label_lower = label.lower() if isinstance(label, str) else ""
            
            # === FOLDER ICONS (semantic detection) ===
            if has_children:
                # Specific folder types
                if any(x in label_lower for x in ['src', 'source', 'lib']):
                    return "󰴉", "secondary"  # Source folder
                if any(x in label_lower for x in ['test', 'tests', 'spec']):
                    return "󰙨", "warning"  # Test folder
                if any(x in label_lower for x in ['doc', 'docs', 'documentation']):
                    return "󱂷", "accent"  # Docs folder
                if any(x in label_lower for x in ['config', 'cfg', 'settings']):
                    return "󰒓", "muted"  # Config folder
                if any(x in label_lower for x in ['build', 'dist', 'out', 'bin']):
                    return "󰏗", "muted"  # Build folder
                if any(x in label_lower for x in ['node_modules', 'vendor', '.git']):
                    return "󰉋", "dim"  # Hidden/vendor folder
                if any(x in label_lower for x in ['public', 'static', 'assets']):
                    return "󰉏", "accent"  # Assets folder
                return "󰉋", "secondary"  # Generic folder
            
            # === FILE ICONS (extension detection) ===
            # Python
            if label_lower.endswith('.py'):
                return "", "warning"
            if label_lower.endswith('.pyw'):
                return "", "warning"
            # PowerShell
            if label_lower.endswith('.ps1') or label_lower.endswith('.psm1') or label_lower.endswith('.psd1'):
                return "󰨊", "accent"
            # JavaScript/TypeScript
            if label_lower.endswith('.js') or label_lower.endswith('.mjs'):
                return "󰌞", "warning"
            if label_lower.endswith('.ts'):
                return "󰛦", "accent"
            if label_lower.endswith('.jsx') or label_lower.endswith('.tsx'):
                return "󰌞", "accent"
            # Web
            if label_lower.endswith('.html') or label_lower.endswith('.htm'):
                return "󰌝", "secondary"
            if label_lower.endswith('.css'):
                return "󰌜", "accent"
            if label_lower.endswith('.scss') or label_lower.endswith('.sass'):
                return "󰌜", "secondary"
            # Data
            if label_lower.endswith('.json'):
                return "󰘦", "warning"
            if label_lower.endswith('.yaml') or label_lower.endswith('.yml'):
                return "󰠅", "secondary"
            if label_lower.endswith('.xml'):
                return "󰗀", "secondary"
            if label_lower.endswith('.csv'):
                return "󰈙", "success"
            # Documentation
            if label_lower.endswith('.md') or label_lower.endswith('.markdown'):
                return "󰍜", "accent"
            if label_lower.endswith('.txt'):
                return "󰈙", "text"
            if label_lower.endswith('.pdf'):
                return "󰈦", "error"
            # Config
            if label_lower.endswith('.env') or label_lower.startswith('.env'):
                return "󰗫", "success"
            if label_lower.endswith('.toml'):
                return "󰦕", "secondary"
            if label_lower.endswith('.ini') or label_lower.endswith('.cfg'):
                return "󰒓", "muted"
            # Git
            if label_lower in ['.gitignore', '.gitattributes', '.gitmodules']:
                return "󰊢", "secondary"
            # Lock files
            if 'lock' in label_lower or label_lower.endswith('.lock'):
                return "󰌾", "muted"
            # Images
            if any(label_lower.endswith(ext) for ext in ['.png', '.jpg', '.jpeg', '.gif', '.svg', '.ico', '.webp']):
                return "󰋩", "secondary"
            # Archives
            if any(label_lower.endswith(ext) for ext in ['.zip', '.tar', '.gz', '.rar', '.7z']):
                return "󰗄", "warning"
            # Executables
            if label_lower.endswith('.exe') or label_lower.endswith('.msi'):
                return "󰘔", "success"
            if label_lower.endswith('.sh') or label_lower.endswith('.bash'):
                return "󰆍", "success"
            if label_lower.endswith('.bat') or label_lower.endswith('.cmd'):
                return "󰑷", "muted"
            # License/Readme
            if 'license' in label_lower:
                return "󰿃", "warning"
            if 'readme' in label_lower:
                return "󰂺", "accent"
            # Default file
            return "󰈔", "text"
        
        def get_styled_node(label, icon_data, is_folder=False):
            """Apply icon and color styling to node label."""
            icon, color = icon_data if isinstance(icon_data, tuple) else (icon_data, "text")
            return f"[{color}]{icon}[/{color}] [text]{label}[/text]"
        
        def add_children(node, children, depth=0):
            for child in children:
                if isinstance(child, str):
                    icon_data = get_node_icon(child, False)
                    styled = get_styled_node(child, icon_data)
                    node.add(Text.from_markup(styled))
                elif isinstance(child, dict):
                    raw_label = child.get("label", "Node")
                    child_children = child.get("children", [])
                    
                    # Ensure child_children is a list
                    if isinstance(child_children, str):
                        child_children = [child_children]
                    
                    has_kids = len(child_children) > 0
                    
                    # Get icon and style based on depth/type
                    icon_data = child.get("icon") or get_node_icon(raw_label, has_kids)
                    if isinstance(icon_data, tuple):
                        icon, color = icon_data
                    else:
                        icon, color = icon_data, "text"
                    
                    styled = f"[{color}]{icon}[/{color}] [text]{raw_label}[/text]"
                    label = Text.from_markup(styled)
                    branch = node.add(label)
                    add_children(branch, child_children, depth + 1)

        # Root label with tree icon
        raw_root = data.get("label", "Root")
        root_icon = data.get("icon", "󰙅")  # Tree icon
        root_label = Text.from_markup(f"[primary bold]{root_icon} {raw_root}[/primary bold]")
        
        # Ensure children is a list (PowerShell may pass single item as string)
        children = data.get("children", [])
        if isinstance(children, str):
            children = [children]
        
        tree = Tree(root_label, guide_style="muted")
        add_children(tree, children)
        return tree if data.get("_return") else self.console.print(tree)

    def _wrap_in_panel(self, renderable, data):
        title = data.get("title")
        box_style = getattr(box, data.get("box", "ROUNDED").upper(), box.ROUNDED)
        
        panel = Panel(
            renderable,
            title=title,
            subtitle=data.get("subtitle"),
            border_style="muted",
            box=box_style,
            padding=data.get("padding", (1, 2))
        )
        return panel if data.get("_return") else self.console.print(panel)

    def handle_syntax(self, data):
        """Renders code with syntax highlighting (neovim/bat inspired)."""
        code = data.get("code", "") if isinstance(data, dict) else str(data)
        lexer = data.get("lexer", "python") if isinstance(data, dict) else "python"
        # Use nord theme for serene aesthetic (fallback to monokai if nord unavailable)
        theme = data.get("theme", "nord")
        
        # NerdFont icon based on language
        lang_icons = {
            "python": "",
            "javascript": "󰌞",
            "typescript": "󰛦",
            "powershell": "󰨊",
            "bash": "󰆍",
            "json": "󰘦",
            "yaml": "󰠅",
            "html": "󰌝",
            "css": "󰌜",
            "sql": "󰆼",
            "rust": "󱘗",
            "go": "󰟓",
            "java": "",
            "csharp": "󰌛",
        }
        icon = lang_icons.get(lexer.lower(), "󰅩")  # Default code icon
        
        syntax = Syntax(
            code, 
            lexer, 
            theme=theme, 
            line_numbers=data.get("line_numbers", True) if isinstance(data, dict) else True,
            line_range=data.get("line_range") if isinstance(data, dict) else None,
            word_wrap=data.get("word_wrap", False) if isinstance(data, dict) else False,
            background_color=None  # Use theme default
        )
        
        # Build title with icon
        raw_title = data.get("title", f"{lexer.capitalize()} Code")
        title = f"[accent]{icon}[/accent] [text]{raw_title}[/text]"
        
        panel = Panel(
            syntax,
            title=Text.from_markup(title),
            subtitle=data.get("subtitle"),
            border_style="muted",
            box=box.ROUNDED,
            padding=(1, 2),
            expand=data.get("expand", True)
        )
        return panel if data.get("_return") else self.console.print(panel)

    def handle_syntax_json(self, data):
        """Renders JSON with syntax highlighting (jq/fx inspired)."""
        json_obj = data.get("json", data) if isinstance(data, dict) and "json" in data else data
        if isinstance(json_obj, (dict, list)):
            json_str = json.dumps(json_obj, indent=2)
        else:
            json_str = str(json_obj)
        
        # Use Rich's JSON renderer with theme colors
        syntax = JSON(json_str)
        
        # Build title with JSON icon
        raw_title = data.get("title", "JSON Data") if isinstance(data, dict) else "JSON Data"
        icon = "󰘦"  # JSON icon
        title = f"[warning]{icon}[/warning] [text]{raw_title}[/text]"
        
        panel = Panel(
            syntax,
            title=Text.from_markup(title),
            subtitle=data.get("subtitle") if isinstance(data, dict) else None,
            border_style="muted",
            box=box.ROUNDED,
            padding=(1, 2),
            expand=data.get("expand", True) if isinstance(data, dict) else True
        )
        return panel if isinstance(data, dict) and data.get("_return") else self.console.print(panel)

    def handle_columns(self, data):
        """Renders items in a grid layout with optional card styling (btop style)."""
        items = data if isinstance(data, list) else data.get("items", [])
        use_cards = data.get("cards", False) if isinstance(data, dict) else False
        
        renderables = []
        for item in items:
            if isinstance(item, dict):
                # Item with icon and label
                icon = item.get("icon", "󰋼")
                label = item.get("label", str(item))
                styled = Text.from_markup(f"[accent]{icon}[/accent] [text]{label}[/text]")
            else:
                styled = Text.from_markup(f"[text]{item}[/text]")
            
            if use_cards:
                # Wrap in mini panel for card effect
                card = Panel(
                    styled,
                    border_style="muted",
                    box=box.ROUNDED,
                    padding=(0, 1)
                )
                renderables.append(card)
            else:
                renderables.append(styled)
        
        cols = Columns(renderables, expand=True, equal=True, padding=(0, 2))
        if isinstance(data, dict) and data.get("title"):
            return self._wrap_in_panel(cols, data)
        return cols if isinstance(data, dict) and data.get("_return") else self.console.print(cols)

    def handle_text(self, data):
        """Renders styled text output (systemd-style)."""
        if isinstance(data, dict):
            val = data.get("text", str(data))
            style = data.get("style", "text")
            icon = data.get("icon")
            
            # Auto-detect semantic icons based on keywords
            if not icon:
                val_lower = val.lower()
                if any(x in val_lower for x in ['success', 'complete', 'done', 'ok']):
                    icon = "󰄬"  # Success
                    style = "success"
                elif any(x in val_lower for x in ['error', 'fail', 'critical']):
                    icon = "󰅚"  # Error
                    style = "error"
                elif any(x in val_lower for x in ['warning', 'warn', 'caution']):
                    icon = "󰀦"  # Warning
                    style = "warning"
                elif any(x in val_lower for x in ['info', 'note', 'hint']):
                    icon = "󰋼"  # Info
                    style = "accent"
            
            if icon:
                output = f"[{style}]{icon}[/{style}] [text]{val}[/text]"
            else:
                output = f"[{style}]{val}[/{style}]"
            
            self.console.print(Text.from_markup(output))
        else:
            self.console.print(f"[text]{data}[/text]")

    # --- ANALYTICS HANDLERS ---

    def handle_chart(self, data):
        """Renders a horizontal bar chart (btop/glances inspired)."""
        title = data.get("title", "Chart")
        values = data.get("values", data.get("bars", {}))
        
        if not values:
            msg = "[dim]No chart data provided.[/dim]"
            if data.get("_return"): return Panel(msg, border_style="dim")
            self.console.print(msg)
            return

        # Find max value for scaling
        max_val = max(values.values()) if values else 1
        bar_width = self.console.width - 35  # Leave space for labels and values
        if bar_width < 20:
            bar_width = 20

        # Serene color cycle (calmer than original)
        color_cycle = ["accent", "success", "secondary", "warning", "primary"]
        
        # Use softer bar characters
        bar_filled = "▓"
        bar_empty = "░"
        
        # Build chart as a Group of Text lines with breathing room
        chart_lines = []
        
        for idx, (label, value) in enumerate(values.items()):
            pct = value / max_val if max_val > 0 else 0
            filled = int(pct * bar_width)
            color = color_cycle[idx % len(color_cycle)]
            
            bar_str = f"[{color}]{bar_filled * filled}[/{color}][dim]{bar_empty * (bar_width - filled)}[/dim]"
            value_str = f"[muted]{value}[/muted]"
            line = Text.from_markup(f"  {label:>14} {bar_str} {value_str}")
            chart_lines.append(line)
            # Add breathing room between bars
            if idx < len(values) - 1:
                chart_lines.append(Text(""))

        chart_group = Group(*chart_lines)
        
        # NerdFont chart icon replacing emoji
        icon = "󰄪"
        styled_title = Text.from_markup(f"[primary]{icon}[/primary] [text]{title}[/text]")
        
        panel = Panel(
            chart_group,
            title=styled_title,
            border_style="muted",
            box=box.ROUNDED,
            padding=(1, 2),
            expand=data.get("expand", True)
        )
        return panel if data.get("_return") else self.console.print(panel)

    def handle_breakdown(self, data):
        """Renders a percentage breakdown using progress bars (btop inspired)."""
        title = data.get("title", "Breakdown")
        items = data.get("breakdown", data.get("progress", []))
        
        if not items:
            msg = "[dim]No breakdown data provided.[/dim]"
            if data.get("_return"): return Panel(msg, border_style="dim")
            self.console.print(msg)
            return

        breakdown_lines = []
        # Serene color cycle for progress bars
        color_cycle = ["accent", "success", "secondary", "warning", "primary"]
        color_map = {
            "low": "success",
            "medium": "warning",
            "high": "error",
            "default": "accent"
        }
        
        for idx, item in enumerate(items):
            label = item.get("label", "Item")
            value = item.get("value", 0)
            total = item.get("total", 100)
            pct = (value / total * 100) if total > 0 else 0
            
            # Determine color based on threshold, explicit, or cycle
            color = item.get("color", "cycle")
            if color == "auto":
                if pct < 50:
                    color = "low"
                elif pct < 80:
                    color = "medium"
                else:
                    color = "high"
                style = color_map.get(color, "accent")
            elif color == "cycle":
                style = color_cycle[idx % len(color_cycle)]
            else:
                style = color_map.get(color, color)
            
            bar = ProgressBar(total=total, completed=value, width=40, complete_style=style)
            label_text = Text.from_markup(f"  {label:>16} ")
            pct_text = Text.from_markup(f" [muted]{pct:.1f}%[/muted]")
            breakdown_lines.append(Group(label_text, bar, pct_text))
            
            # Add breathing room between items
            if idx < len(items) - 1:
                breakdown_lines.append(Text(""))

        # NerdFont breakdown icon replacing emoji
        icon = "󰕮"
        styled_title = Text.from_markup(f"[primary]{icon}[/primary] [text]{title}[/text]")
        
        panel = Panel(
            Group(*breakdown_lines),
            title=styled_title,
            border_style="muted",
            box=box.ROUNDED,
            padding=(1, 2),
            expand=data.get("expand", True)
        )
        return panel if data.get("_return") else self.console.print(panel)

    def handle_dashboard(self, data):
        """Renders multiple widgets in a structured layout."""
        title = data.get("title", "Dashboard")
        widgets = data.get("widgets", data if isinstance(data, list) else [])
        layout_mode = data.get("layout", "vertical")  # vertical, horizontal, grid
        
        if not widgets:
            self.console.print("[dim]No dashboard widgets provided.[/dim]")
            return

        # Render each widget and collect
        renderables = []
        for widget in widgets:
            widget_type = widget.get("_type", "panel")
            widget["_return"] = True  # Tell handlers to return instead of print
            
            handler = getattr(self, f"handle_{widget_type}", self.handle_fallback)
            try:
                rendered = handler(widget)
                if rendered:
                    renderables.append(rendered)
            except Exception as e:
                renderables.append(Panel(f"[error]Widget Error: {escape(str(e))}[/error]", border_style="error"))

        # Compose based on layout
        if layout_mode == "horizontal" and len(renderables) <= 3:
            # Use Columns for side-by-side
            composed = Columns(renderables, expand=True, equal=True)
        elif layout_mode == "grid" and len(renderables) == 4:
            # 2x2 Grid using Layout
            layout = Layout()
            layout.split_column(
                Layout(name="top"),
                Layout(name="bottom")
            )
            layout["top"].split_row(
                Layout(renderables[0], name="tl"),
                Layout(renderables[1], name="tr")
            )
            layout["bottom"].split_row(
                Layout(renderables[2], name="bl"),
                Layout(renderables[3], name="br")
            )
            composed = layout
        else:
            # Default: Vertical Stack
            composed = Group(*renderables)

        # Wrap in a main panel with NerdFont icon and elegant styling
        icon = "󰕰"
        styled_title = Text.from_markup(f"[primary bold]{icon}[/primary bold] [text]{title}[/text]")
        
        main_panel = Panel(
            composed,
            title=styled_title,
            border_style="primary",
            box=box.HEAVY_HEAD,
            padding=(1, 2),
            expand=True
        )
        self.console.print(main_panel)

    def handle_spinner(self, data):
        """Renders an animated spinner with message (ora/cli-spinners style)."""
        import time
        from rich.spinner import Spinner
        from rich.live import Live
        
        message = data.get("message", "Loading...")
        style = data.get("style", "dots")
        duration = data.get("duration", 2.0)  # How long to spin (for demo)
        
        # Use class-level spinner styles (12 patterns)
        # Available: dots, dots2, dots3, line, line2, arrow, arrow2,
        #            circle, arc, bounce, pulse, aesthetic
        
        spinner_name = self.SPINNER_STYLES.get(style, "dots")
        
        # Build styled message with icon
        icon = "󰦖"  # Spinner icon
        styled_text = f"[accent]{icon}[/accent] [text]{message}[/text]"
        
        spinner = Spinner(spinner_name, text=styled_text, style="primary")
        
        with Live(spinner, console=self.console, refresh_per_second=10, transient=True):
            time.sleep(duration)
        
        # Show completion
        done_icon = "󰄬"  # Success icon
        self.console.print(f"[success]{done_icon}[/success] [text]{message}[/text] [dim]Done[/dim]")

    def handle_progress(self, data):
        """Renders a progress bar with percentage and optional ETA (htop/btop style)."""
        from rich.progress import Progress, BarColumn, TextColumn, TaskProgressColumn, TimeRemainingColumn
        import time
        
        current = data.get("current", 0)
        total = data.get("total", 100)
        label = data.get("label", "Progress")
        show_eta = data.get("eta", True)
        color = data.get("color", "accent")
        duration = data.get("duration", 0)  # For animated demo
        
        # Color mapping
        color_map = {
            "accent": "accent",
            "success": "success", 
            "warning": "warning",
            "primary": "primary",
            "auto": None  # Will be determined by percentage
        }
        bar_color = color_map.get(color, "accent")
        
        # Auto color based on percentage
        if color == "auto":
            pct = (current / total * 100) if total > 0 else 0
            if pct < 50:
                bar_color = "accent"
            elif pct < 80:
                bar_color = "warning"
            else:
                bar_color = "success"
        
        # Build progress columns
        columns = [
            TextColumn(f"[text]{label}[/text]"),
            BarColumn(bar_width=40, complete_style=bar_color, finished_style="success"),
            TaskProgressColumn(),
        ]
        if show_eta:
            columns.append(TimeRemainingColumn())
        
        # If duration > 0, animate the progress
        if duration > 0:
            with Progress(*columns, console=self.console, transient=False) as progress:
                task = progress.add_task(label, total=total)
                step_time = duration / total if total > 0 else 0.01
                for i in range(int(current), int(total) + 1):
                    progress.update(task, completed=i)
                    time.sleep(step_time)
        else:
            # Static display
            with Progress(*columns, console=self.console, transient=False) as progress:
                task = progress.add_task(label, total=total, completed=current)
                time.sleep(0.1)  # Brief display

    def handle_export(self, data):
        """Exports rendered content to SVG or HTML file."""
        from rich.console import Console
        import os
        
        path = data.get("path", "export.svg")
        content = data.get("content", {})
        content_mode = data.get("content_mode", "auto")
        title = data.get("title", "EmptyX Export")
        
        # Determine format from path extension
        ext = os.path.splitext(path)[1].lower()
        is_svg = ext == ".svg"
        
        # Create recording console
        export_console = Console(
            record=True,
            force_terminal=True,
            color_system="truecolor",
            width=data.get("width", 100)
        )
        
        # Create a temporary EXVS instance with recording console
        temp_exvs = EXVS(self.theme_data)
        temp_exvs.console = export_console
        
        # Render the content
        if content:
            if content_mode == "auto":
                content_mode = temp_exvs.resolve_renderer(content)
            
            handler = getattr(temp_exvs, f"handle_{content_mode}", temp_exvs.handle_fallback)
            handler(content)
        else:
            # If no content, just show a demo
            export_console.print(f"[bold primary]󰋼 {title}[/bold primary]")
            export_console.print("[text]No content provided for export.[/text]")
        
        # Export to file
        try:
            parent_dir = Path(path).parent
            if str(parent_dir):
                parent_dir.mkdir(parents=True, exist_ok=True)
            if is_svg:
                export_console.save_svg(path, title=title)
            else:
                export_console.save_html(path)
            
            # Confirm export
            icon = "󰄬"
            self.console.print(f"[success]{icon}[/success] [text]Exported to:[/text] [accent]{escape(str(path))}[/accent]")
        except Exception as e:
            self.console.print(f"[error]󰅚 Export failed:[/error] {escape(str(e))}")

    def handle_fallback(self, data):
        """
        Fallback handler with improved error messages and hints.
        """
        data_type = type(data).__name__
        
        # Build helpful error message
        self.console.print()
        self.console.print(f"[error]󰅚 EXVS Render Error[/error]")
        self.console.print(f"[muted]   Unable to auto-detect renderer for type:[/muted] [text]{data_type}[/text]")
        
        # Provide hints based on data type
        hints = []
        if isinstance(data, dict):
            hints.append("For tables, include 'rows' and 'columns' keys")
            hints.append("For panels, include 'content' key")
            hints.append("For trees, include 'children' key")
            hints.append("Or specify mode explicitly: Invoke-EXVS -Mode 'table'")
        elif isinstance(data, list):
            hints.append("Lists render as columns by default")
            hints.append("For tables, use: @{rows = $list}")
        elif isinstance(data, str):
            hints.append("Strings render as text by default")
            hints.append("For panels with markdown: @{content = $text; markdown = $true}")
        
        if hints:
            self.console.print(f"[accent]󰋼 Hints:[/accent]")
            for hint in hints:
                self.console.print(f"[muted]   • {hint}[/muted]")
        
        self.console.print()
        
        # Still show the raw data for debugging
        if data:
            self.console.print(f"[dim]Raw data preview:[/dim]")
            preview = str(data)[:200]
            if len(str(data)) > 200:
                preview += "..."
            self.console.print(f"[dim]{escape(preview)}[/dim]")
        
        return None

def _run_worker_loop():
    """Persistent NDJSON worker loop for low-latency repeated Invoke-EXVS calls."""
    cached_exvs = None
    cached_theme = None
    for raw_line in sys.stdin:
        line = raw_line.lstrip("\ufeff").strip()
        if not line:
            continue
        try:
            msg = json.loads(line)
        except Exception as exc:
            sys.stderr.write(f"EXVS Worker JSON Error: {exc}\n")
            sys.stderr.flush()
            continue

        if isinstance(msg, dict) and msg.get("cmd") == "shutdown":
            break

        req_id = msg.get("id", 0) if isinstance(msg, dict) else 0
        theme_cfg = msg.get("theme", {}) if isinstance(msg, dict) else {}
        payload = msg.get("data") if isinstance(msg, dict) else msg
        mode = msg.get("mode") if isinstance(msg, dict) else None
        if mode == "smart":
            mode = None

        if cached_exvs is None or theme_cfg != cached_theme:
            cached_exvs = EXVS(theme_cfg)
            cached_theme = theme_cfg

        try:
            cached_exvs.render(payload, mode=mode)
        except Exception as exc:
            cached_exvs.console.print(f"[error]Worker Render Error:[/error] {escape(str(exc))}")
        finally:
            sys.stdout.write(f"__EXVS_DONE__:{req_id}\n")
            sys.stdout.flush()


def _run_live_stream_loop(refresh_rate: int = 4):
    """Stream NDJSON frames from stdin into a single in-place Rich Live context."""
    from rich.live import Live

    exvs = None
    cached_theme = None
    live = None
    try:
        for raw_line in sys.stdin:
            line = raw_line.lstrip("\ufeff").strip()
            if not line:
                continue
            try:
                msg = json.loads(line)
            except Exception:
                continue
            if isinstance(msg, dict) and msg.get("cmd") == "stop":
                break
            theme_cfg = msg.get("theme", {}) if isinstance(msg, dict) else {}
            payload = msg.get("data", msg) if isinstance(msg, dict) else msg
            mode = msg.get("mode", "auto") if isinstance(msg, dict) else "auto"
            if exvs is None or theme_cfg != cached_theme:
                exvs = EXVS(theme_cfg)
                cached_theme = theme_cfg
            if mode in (None, "auto", "smart"):
                mode = exvs.resolve_renderer(payload)
            custom = _CUSTOM_HANDLERS.get(mode)
            handler = (lambda p: custom(exvs, p)) if custom is not None else getattr(exvs, f"handle_{mode}", exvs.handle_fallback)
            if isinstance(payload, dict):
                payload["_return"] = True
            try:
                renderable = handler(payload)
                if live is None:
                    live = Live(
                        renderable if renderable is not None else Text(""),
                        console=exvs.console,
                        refresh_per_second=max(1, refresh_rate),
                        transient=False,
                    )
                    live.start()
                elif renderable is not None:
                    live.update(renderable)
            except Exception as exc:
                if live is None:
                    live = Live(
                        Text(""),
                        console=exvs.console,
                        refresh_per_second=max(1, refresh_rate),
                        transient=False,
                    )
                    live.start()
                live.update(Text(f"Live stream error: {exc}"))
    finally:
        if live is not None:
            live.stop()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("mode", nargs="?", default="smart", help="Render mode (optional check)")
    parser.add_argument("payload", nargs="?", default=None, help="Base64 or JSON payload (or '-' for stdin)")
    parser.add_argument("--stdin", action="store_true", help="Read UTF-8 JSON envelope from stdin")
    parser.add_argument("--payload-file", dest="payload_file", default=None, help="Path to UTF-8 JSON envelope file")
    parser.add_argument("--worker", action="store_true", help="Run persistent NDJSON worker daemon over stdin/stdout")
    parser.add_argument("--live-stream", dest="live_stream", action="store_true", help="Stream NDJSON frames into Rich Live")
    parser.add_argument("--refresh-rate", dest="refresh_rate", type=int, default=4, help="Refresh rate for --live-stream")
    args = parser.parse_args()

    if args.worker:
        _run_worker_loop()
        return

    if args.live_stream:
        _run_live_stream_loop(refresh_rate=args.refresh_rate)
        return
    
    temp_console = Console(stderr=True, no_color=bool(os.environ.get("NO_COLOR")))
    
    try:
        if args.payload_file:
            with open(args.payload_file, "r", encoding="utf-8-sig") as f:
                raw_text = f.read().strip()
            if not raw_text:
                raise ValueError("Payload file is empty.")
            raw_data = json.loads(raw_text)
        elif args.stdin or args.payload == "-":
            raw_text = sys.stdin.buffer.read().decode("utf-8-sig").strip()
            if not raw_text:
                raise ValueError("Stdin payload is empty.")
            raw_data = json.loads(raw_text)
        elif args.payload:
            if args.payload.startswith("{") or args.payload.startswith("["):
                raw_data = json.loads(args.payload)
            else:
                decoded_bytes = base64.b64decode(args.payload)
                raw_data = json.loads(decoded_bytes.decode('utf-8'))
        else:
            raw_data = {}
            
    except Exception as e:
        temp_console.print(f"[bold red]EXVS Init Error:[/bold red] {escape(str(e))}")
        sys.exit(1)

    # [Smart Envelope Unleashing]
    if isinstance(raw_data, dict) and "data" in raw_data and "theme" in raw_data:
        theme_config = raw_data.get("theme", {})
        actual_payload = raw_data.get("data")
    elif isinstance(raw_data, dict):
        theme_config = raw_data.pop("theme", {})
        actual_payload = raw_data
    else:
        theme_config = {}
        actual_payload = raw_data
    
    exvs = EXVS(theme_config)
    mode_to_use = args.mode if args.mode and args.mode != "smart" else None
    exvs.render(actual_payload, mode=mode_to_use)

if __name__ == "__main__":
    try:
        main()
    except Exception:
        traceback.print_exc()
