import argparse
import sys
import json
if sys.platform == "win32":
    import msvcrt
else:
    msvcrt = None
import os
from typing import Dict, Any, List, Optional

# Import Rich
try:
    from rich.console import Console
    from rich.layout import Layout
    from rich.panel import Panel
    from rich.table import Table
    from rich.live import Live
    from rich.text import Text
    from rich.style import Style
    from rich.align import Align
    from rich import box
except ImportError:
    print("Error: 'rich' library is required. Please install it.")
    sys.exit(1)

# =============================================================================
# CONSTANTS & THEME (Inherits active EXVS theme via exvs_tui, fallback Catppuccin)
# =============================================================================

_DEFAULT_THEME = {
    # Base (backgrounds & structure)
    "base": "#1e1e2e",       # Main background
    "mantle": "#181825",     # Darker panels
    "surface0": "#313244",   # Elevated elements
    "surface1": "#45475a",   # Selection highlight
    "overlay0": "#6c7086",   # Disabled/muted
    
    # Text hierarchy
    "text": "#cdd6f4",        # Primary text
    "subtext1": "#bac2de",    # Secondary text
    "subtext0": "#a6adc8",    # Tertiary/dim
    
    # Accent colors (functional)
    "blue": "#89b4fa",        # Primary action, headers
    "lavender": "#b4befe",    # Secondary highlight
    "teal": "#94e2d5",        # Active panel border
    "green": "#a6e3a1",       # Success states
    "yellow": "#f9e2af",      # Warnings, status
    "peach": "#fab387",       # Config type badge
    "mauve": "#cba6f7",       # Secret type badge
    "red": "#f38ba8",         # Errors
    "pink": "#f5c2e7",        # Special accents
}

def _load_theme() -> Dict[str, str]:
    try:
        from pathlib import Path
        exvs_private = Path(__file__).resolve().parents[2] / "EmptyX.Theme" / "Private"
        if exvs_private.is_dir() and str(exvs_private) not in sys.path:
            sys.path.insert(0, str(exvs_private))
        from exvs_tui.tokens import load_tui_theme
        merged = dict(_DEFAULT_THEME)
        merged.update(load_tui_theme())
        return merged
    except Exception:
        return dict(_DEFAULT_THEME)

THEME = _load_theme()

# NerdFont icons for module types
MODULE_ICONS = {
    "AI": "󰚩",           # nf-md-brain
    "Theme": "󰛨",        # nf-md-palette
    "Logging": "󰔏",      # nf-md-file_document
    "Media": "󰋊",        # nf-md-video
    "Version": "󰏗",      # nf-md-tag
    "[+ New Module]": "󰐕",  # nf-md-plus
    "default": "󰒓",      # nf-md-cog (generic settings)
}

KEYS = {
    "UP": b'H',
    "DOWN": b'P',
    "LEFT": b'K',
    "RIGHT": b'M',
    "ENTER": b'\r',
    "TAB": b'\t',
    "ESC": b'\x1b',
    "BACKSPACE": b'\x08',
    "DELETE": b'S',
}

# =============================================================================
# STATE MANAGEMENT
# =============================================================================

class AppState:
    def __init__(self, data: Dict[str, Any]):
        self.original_data = data
        self.data = json.loads(json.dumps(data)) # Deep copy
        
        # Extract Module List
        self.modules = sorted(list(self.data.get("Modules", {}).keys()))
        self.modules.append("[+ New Module]") # Special entry
        
        # Navigation State
        self.selected_module_idx = 0
        self.selected_key_idx = 0
        self.active_pane = "sidebar" # sidebar, content, modal
        
        # Modal State
        self.modal_open = None # None, 'edit', 'add', 'confirm', 'help'
        self.modal_input_buffer = ""
        self.modal_target_key = ""
        self.modal_target_type = "" # Config or Secret
        
        # Secret Visibility
        self.show_secrets = False
        self.status_msg = "Ready"

    def get_current_module(self):
        if 0 <= self.selected_module_idx < len(self.modules):
            return self.modules[self.selected_module_idx]
        return None

    def get_current_keys(self):
        mod = self.get_current_module()
        if not mod or mod == "[+ New Module]":
            return []
            
        # Combine Config and Secrets into a flat list of tuples
        # (Key, Value, Type)
        items = []
        mod_data = self.data["Modules"][mod]
        
        # Handle Config - may be dict or scalar value
        config_data = mod_data.get("Config", {})
        if isinstance(config_data, dict):
            for k, v in config_data.items():
                items.append({"key": k, "value": v, "type": "Config"})
        elif config_data:
            # Scalar value (e.g., "1.0.0") - display as special entry
            items.append({"key": "_value", "value": config_data, "type": "Config"})
            
        # Handle Secrets - may be dict or scalar value
        secrets_data = mod_data.get("Secrets", {})
        if isinstance(secrets_data, dict):
            for k, v in secrets_data.items():
                items.append({"key": k, "value": v, "type": "Secret"})
        elif secrets_data:
            items.append({"key": "_value", "value": secrets_data, "type": "Secret"})
            
        return sorted(items, key=lambda x: x["key"])

# =============================================================================
# RENDER LOGIC
# =============================================================================

class ConfigTUI:
    def __init__(self):
        self.console = Console()
        self.layout = Layout()
        self.running = True
        
    def setup_layout(self):
        self.layout.split(
            Layout(name="header", size=3),
            Layout(name="body"),
            Layout(name="footer", size=3)
        )
        self.layout["body"].split_row(
            Layout(name="sidebar", ratio=1),
            Layout(name="content", ratio=2)
        )

    def render_header(self, state: AppState):
        grid = Table.grid(expand=True)
        grid.add_column(justify="left", ratio=1)
        grid.add_column(justify="right", ratio=1)
        grid.add_row(
            f"[bold {THEME['teal']}]󰒓  EmptyX Config Manager[/]",
            f"[{THEME['subtext0']}]v1.0.0[/]"
        )
        return Panel(
            grid,
            border_style=THEME['surface0'],
            box=box.ROUNDED,
            padding=(0, 1)
        )

    def render_sidebar(self, state: AppState):
        table = Table(box=None, expand=True, show_header=False, padding=(0, 1))
        table.add_column("Module")
        
        for idx, mod in enumerate(state.modules):
            # Get icon for module
            icon = MODULE_ICONS.get(mod, MODULE_ICONS["default"])
            
            if idx == state.selected_module_idx:
                if state.active_pane == "sidebar":
                    # Active selection: teal bg highlight
                    style = f"bold {THEME['text']} on {THEME['surface1']}"
                    prefix = f"󰄾 {icon} "
                else:
                    # Selected but not focused
                    style = f"bold {THEME['lavender']}"
                    prefix = f"  {icon} "
            else:
                style = THEME['subtext0']
                prefix = f"  {icon} "
            
            table.add_row(f"[{style}]{prefix}{mod}[/]")
            
        border_style = THEME['teal'] if state.active_pane == "sidebar" else THEME['surface0']
        return Panel(
            table,
            title=f"[bold {THEME['blue']}]󰏗 Modules[/]",
            border_style=border_style,
            box=box.ROUNDED
        )

    def render_content(self, state: AppState):
        mod = state.get_current_module()
        mod_icon = MODULE_ICONS.get(mod, MODULE_ICONS["default"])
        
        if mod == "[+ New Module]":
            return Panel(
                Align.center(f"[{THEME['subtext0']}]Press Enter to create a new module configuration[/]"),
                title=f"[bold {THEME['pink']}]󰐕 New Module[/]",
                border_style=THEME['surface0'],
                box=box.ROUNDED
            )
            
        items = state.get_current_keys()
        
        table = Table(box=None, expand=True, show_header=True, padding=(0, 1))
        table.add_column(f"[{THEME['subtext1']}]Key[/]", ratio=1)
        table.add_column(f"[{THEME['subtext1']}]Value[/]", ratio=2)
        table.add_column(f"[{THEME['subtext1']}]Type[/]", width=10)
        
        if not items:
            table.add_row(f"[{THEME['overlay0']}]No configuration keys found[/]", "", "")
        
        for idx, item in enumerate(items):
            prefix = "  "
            
            if idx == state.selected_key_idx:
                if state.active_pane == "content":
                    # Active selection: surface1 bg
                    key_style = f"bold {THEME['text']} on {THEME['surface1']}"
                    val_style = f"{THEME['text']} on {THEME['surface1']}"
                    prefix = "󰄾 "
                else:
                    key_style = THEME['subtext0']
                    val_style = THEME['subtext0']
            else:
                key_style = THEME['text']
                val_style = THEME['subtext1']
            
            display_val = str(item["value"])
            if item["type"] == "Secret" and not state.show_secrets:
                display_val = "••••••••"
            
            # Type badge with icon
            if item["type"] == "Config":
                type_badge = f"[{THEME['peach']}]󰒓 Config[/]"
            else:
                type_badge = f"[{THEME['mauve']}]󰌆 Secret[/]"
                
            table.add_row(
                f"[{key_style}]{prefix}{item['key']}[/]",
                f"[{val_style}]{display_val}[/]",
                type_badge
            )

        border_style = THEME['teal'] if state.active_pane == "content" else THEME['surface0']
        title = f"[bold {THEME['blue']}]{mod_icon} {mod}[/]"
        
        return Panel(
            table,
            title=title,
            border_style=border_style,
            box=box.ROUNDED
        )

    def render_footer(self, state: AppState):
        status = state.status_msg
        
        # NerdFont icon shortcuts
        shortcuts = [
            ("󰌌", "Tab"),
            ("󰏫", "Enter"),
            ("󱇬", "A"),
            ("󰆴", "D"),
            ("󰈈", "S"),
            ("󰩈", "Q"),
        ]
        
        shortcut_text = "  ".join([
            f"[{THEME['blue']}]{icon}[/][{THEME['subtext0']}] {key}[/]" 
            for icon, key in shortcuts
        ])
        
        # Status with icon
        status_icon = "󱘎" if status == "Ready" else "󰏫"
        
        grid = Table.grid(expand=True)
        grid.add_column(justify="left", ratio=1)
        grid.add_column(justify="right", ratio=1)
        grid.add_row(
            shortcut_text, 
            f"[{THEME['green']}]{status_icon}[/] [{THEME['yellow']}]{status}[/]"
        )
        
        return Panel(
            grid,
            border_style=THEME['surface0'],
            box=box.ROUNDED,
            padding=(0, 1)
        )

    def render_modal(self, state: AppState):
        if not state.modal_open:
            return None
            
        content = ""
        title = ""
        
        if state.modal_open == "edit":
            title = f"Edit: {state.modal_target_key}"
            content = f"Current Value: [dim]{state.get_current_keys()[state.selected_key_idx]['value']}[/]\n\n"
            content += f"New Value: [bold underline]{state.modal_input_buffer}[/]"
            
        elif state.modal_open == "add_key":
            title = "Add New Key"
            content = "Format: [KeyName]=[Value] (Prefix with ! for Secret)\nExample: ApiKey=!sec_123 or Theme=Dark\n\n"
            content += f"Input: [bold underline]{state.modal_input_buffer}[/]"
            
        elif state.modal_open == "add_module":
            title = "New Module"
            content = "Enter Module Name (e.g. MyTool):\n\n"
            content += f"Input: [bold underline]{state.modal_input_buffer}[/]"

        panel = Panel(
            content,
            title=f"[bold {THEME['accent']}]{title}[/]",
            border_style=THEME['accent'],
            box=box.DOUBLE, # Distinct look
            width=60,
            padding=(1, 2)
        )
        return Align.center(Align.vertical_center(panel))

    def run(self, input_data: Dict[str, Any]):
        state = AppState(input_data)
        self.setup_layout()
        
        with Live(self.layout, console=self.console, screen=True, refresh_per_second=20) as live:
            while self.running:
                # 1. Update Layout
                self.layout["header"].update(self.render_header(state))
                
                # Check if modal is blocking
                modal = self.render_modal(state)
                if modal:
                    # Overlay modal (trick: replace body temporarily or use layout stack)
                    # Rich Layout doesn't support Z-index easily. We will replace 'body' content.
                    self.layout["body"].update(modal)
                else:
                    # Restore body
                    if not isinstance(self.layout["body"].split_row, list): # Safety check if we replaced it
                        self.layout["body"].split_row(
                            Layout(name="sidebar", ratio=1),
                            Layout(name="content", ratio=2)
                        )
                    self.layout["sidebar"].update(self.render_sidebar(state))
                    self.layout["content"].update(self.render_content(state))

                self.layout["footer"].update(self.render_footer(state))
                live.refresh()
                
                # 2. Handle Input
                if msvcrt.kbhit():
                    ch = msvcrt.getch()
                    self.handle_input(ch, state)

        # Finished - Output JSON
        # We check for EXVS_CONFIG_OUTPUT env var to write safely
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
        # Modal Input Handling
        if state.modal_open:
            if ch == KEYS["ESC"]:
                state.modal_open = None
                state.status_msg = "Cancelled"
            elif ch == KEYS["ENTER"]:
                self.handle_modal_submit(state)
            elif ch == KEYS["BACKSPACE"]:
                state.modal_input_buffer = state.modal_input_buffer[:-1]
            elif ch.isascii() and ch not in [b'\t', b'\r', b'\n']:
                try:
                    state.modal_input_buffer += ch.decode("utf-8")
                except: pass
            return

        # Special Meta handling (Arrow keys return 2 bytes: 0x00/0xe0 then code)
        if ch in [b'\x00', b'\xe0']:
            ch = msvcrt.getch()
            if ch == KEYS["UP"]:
                self.move_cursor(state, -1)
            elif ch == KEYS["DOWN"]:
                self.move_cursor(state, 1)
            return

        # Normal Keys
        if ch == KEYS["TAB"]:
            state.active_pane = "content" if state.active_pane == "sidebar" else "sidebar"
            state.status_msg = f"Focused: {state.active_pane.title()}"
            
        elif ch in [b'q', b'Q', KEYS["ESC"]]:
            self.running = False
            
        elif ch == KEYS["ENTER"]:
            self.trigger_action(state)
            
        elif ch in [b's', b'S']:
            state.show_secrets = not state.show_secrets
            state.status_msg = "Secrets " + ("Visible" if state.show_secrets else "Hidden")
            
        elif ch in [b'a', b'A']:
            if state.active_pane == "sidebar":
                state.modal_open = "add_module"
            else:
                state.modal_open = "add_key"
            state.modal_input_buffer = ""
            
        elif ch in [b'd', b'D']:
            self.trigger_delete(state)

    def move_cursor(self, state: AppState, delta: int):
        if state.active_pane == "sidebar":
            new_idx = state.selected_module_idx + delta
            if 0 <= new_idx < len(state.modules):
                state.selected_module_idx = new_idx
                state.selected_key_idx = 0 # Reset key selection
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
            return

        if state.active_pane == "content":
            items = state.get_current_keys()
            if not items: return
            
            target = items[state.selected_key_idx]
            state.modal_target_key = target["key"]
            state.modal_target_type = target["type"]
            state.modal_open = "edit"
            state.modal_input_buffer = "" # Start empty, or we could pre-fill
            
    def handle_modal_submit(self, state: AppState):
        mod = state.get_current_module()
        
        if state.modal_open == "edit":
            key = state.modal_target_key
            val = state.modal_input_buffer
            section = "Secrets" if state.modal_target_type == "Secret" else "Config"
            
            if section not in state.data["Modules"][mod]:
                state.data["Modules"][mod][section] = {}
            state.data["Modules"][mod][section][key] = val
            state.status_msg = f"Updated {key}"
            
        elif state.modal_open == "add_module":
            name = state.modal_input_buffer.strip()
            if name and name not in state.modules:
                state.data["Modules"][name] = {"Config": {}, "Secrets": {}}
                state.modules = sorted(list(state.data["Modules"].keys()))
                state.modules.append("[+ New Module]")
                state.status_msg = f"Added module {name}"
                
        elif state.modal_open == "add_key":
            inp = state.modal_input_buffer.strip()
            if "=" in inp:
                k, v = inp.split("=", 1)
                k = k.strip()
                v = v.strip()
                is_secret = v.startswith("!")
                if is_secret: v = v[1:]
                
                section = "Secrets" if is_secret else "Config"
                if mod not in state.data["Modules"]:
                     state.data["Modules"][mod] = {"Config": {}, "Secrets": {}}
                if section not in state.data["Modules"][mod]:
                    state.data["Modules"][mod][section] = {}
                    
                state.data["Modules"][mod][section][k] = v
                state.status_msg = f"Added {k}"

        state.modal_open = None

    def trigger_delete(self, state: AppState):
        if state.active_pane == "content":
            items = state.get_current_keys()
            if not items: return
            
            target = items[state.selected_key_idx]
            mod = state.get_current_module()
            section = "Secrets" if target["type"] == "Secret" else "Config"
            
            if section in state.data["Modules"][mod]:
                del state.data["Modules"][mod][section][target["key"]]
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
        # Use utf-8-sig encoding to automatically strip BOM (PowerShell adds this)
        import io
        stdin_reader = io.TextIOWrapper(sys.stdin.buffer, encoding='utf-8-sig')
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

