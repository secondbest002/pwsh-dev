#!/usr/bin/env python3
"""
rich_help.py - Premium PowerShell Help Renderer
================================================
Consumes a JSON stream from PowerShell's Get-Help and renders it
using the Rich library for beautiful terminal output.

Usage (from PowerShell):
    $json | python rich_help.py
    $json | python rich_help.py --examples-only
    $json | python rich_help.py --parameters-only

JSON Schema (expected from Show-RichHelp.ps1):
    {
        "Name": "...",
        "Synopsis": "...",
        "SyntaxStr": "...",
        "DescriptionText": "...",
        "ParametersList": [ { name, description, position, type, required, aliases, defaultValue } ],
        "ExamplesList": [ { title, code, remarks, introduction } ],
        "RelatedLinksText": "..."
    }
"""

import sys
import os
import json
import re
import argparse
import textwrap

# ─────────────────────────────────────────────────────────────────────────────
# Force UTF-8 on Windows to prevent cp1252 encoding crashes
# ─────────────────────────────────────────────────────────────────────────────
if sys.platform == "win32":
    os.environ.setdefault("PYTHONIOENCODING", "utf-8")
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    if hasattr(sys.stderr, "reconfigure"):
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")

try:
    from rich.console import Console
    from rich.panel import Panel
    from rich.table import Table
    from rich.text import Text
    from rich.syntax import Syntax
    from rich.markdown import Markdown
    from rich.columns import Columns
    from rich.rule import Rule
    from rich.theme import Theme
except ImportError as exc:
    print(f"Error: 'rich' library is required for rich_help.py ({exc}). Install via 'pip install rich'.", file=sys.stderr)
    sys.exit(1)


# ─────────────────────────────────────────────────────────────────────────────
# Theme: EmptyX Serene
# ─────────────────────────────────────────────────────────────────────────────
EMPTYX_THEME = Theme({
    "info":        "dim cyan",
    "warning":     "magenta",
    "danger":      "bold red",
    "header":      "bold bright_cyan",
    "subheader":   "bold bright_white",
    "param.name":  "bold bright_green",
    "param.type":  "dim bright_yellow",
    "param.req":   "bold red",
    "param.opt":   "dim green",
    "synopsis":    "italic bright_white",
    "link":        "underline bright_blue",
    "dimmed":      "dim white",
    "cmdlet":      "bold bright_cyan",
})


class HelpRenderer:
    """Renders a PowerShell Help object using Rich."""

    def __init__(self, data: dict, console: Console):
        self.data = data
        self.console = console
        self.name = (data.get("Name") or "Unknown")
        self.synopsis = (data.get("Synopsis") or "").strip()
        self.syntax_str = (data.get("SyntaxStr") or "").strip()
        self.description = (data.get("DescriptionText") or "").strip()
        
        # Ensure collections are always lists (PS ConvertTo-Json collapses single items)
        params = data.get("ParametersList") or []
        self.parameters = params if isinstance(params, list) else [params]
        
        examples = data.get("ExamplesList") or []
        self.examples = examples if isinstance(examples, list) else [examples]
        
        self.related_links = (data.get("RelatedLinksText") or "").strip()

    # ─────────────────────────────────────────────────────────────────────
    # Header: Command Name + Synopsis
    # ─────────────────────────────────────────────────────────────────────
    def render_header(self):
        """Render the command name and synopsis as a prominent header panel."""
        header_text = Text()
        header_text.append("  ", style="bold")
        header_text.append(self.name, style="cmdlet")

        synopsis_text = Text()
        if self.synopsis:
            synopsis_text.append(self.synopsis, style="synopsis")

        content = Text.assemble(header_text, "\n", synopsis_text)

        self.console.print(Panel(
            content,
            title="[bold bright_white]  COMMAND HELP[/]",
            title_align="left",
            border_style="bright_cyan",
            padding=(1, 2),
        ))

    # ─────────────────────────────────────────────────────────────────────
    # Syntax: Parameter Sets
    # ─────────────────────────────────────────────────────────────────────
    def render_syntax(self):
        """Render syntax/parameter sets with PowerShell highlighting."""
        if not self.syntax_str:
            return

        self.console.print()
        self.console.print(Rule("[bold bright_white]  SYNTAX[/]", style="bright_cyan", align="left"))
        self.console.print()

        # Split into parameter sets (separated by double newlines in the raw string)
        raw = self.syntax_str.replace("\\r\\n", "\n").replace("\r\n", "\n")
        param_sets = [s.strip() for s in re.split(r"\n{2,}", raw) if s.strip()]

        for i, ps in enumerate(param_sets):
            # Clean up excessive type annotations for readability
            cleaned = self._simplify_syntax(ps)
            syntax_block = Syntax(
                cleaned,
                "powershell",
                theme="monokai",
                word_wrap=True,
                padding=1,
            )
            label = f"Parameter Set {i + 1}" if len(param_sets) > 1 else "Syntax"
            self.console.print(Panel(
                syntax_block,
                title=f"[dim]{label}[/]",
                title_align="left",
                border_style="dim cyan",
                expand=True,
            ))

    def _simplify_syntax(self, syntax: str) -> str:
        """Simplify verbose .NET type names in syntax strings for readability."""
        # System.Management.Automation.SwitchParameter -> [switch]
        syntax = re.sub(
            r"<System\.Management\.Automation\.SwitchParameter>",
            "",
            syntax,
        )
        # System.String[] -> [string[]]
        syntax = re.sub(r"<System\.String\[\]>", "<string[]>", syntax)
        # System.String -> [string]
        syntax = re.sub(r"<System\.String>", "<string>", syntax)
        # System.Int32 -> [int]
        syntax = re.sub(r"<System\.Int32>", "<int>", syntax)
        # System.UInt32 -> [uint]
        syntax = re.sub(r"<System\.UInt32>", "<uint>", syntax)
        # Generic System.* types -> short name
        syntax = re.sub(r"<System\.\w+\.(\w+)>", r"<\1>", syntax)
        # FlagsExpression`1[...] -> simplified
        syntax = re.sub(r"<FlagsExpression`1\[([^\]]+)\]>", r"<\1>", syntax)
        # Remaining complex generics
        syntax = re.sub(r"<Microsoft\.\w+\.Commands\.(\w+)>", r"<\1>", syntax)
        return syntax

    # ─────────────────────────────────────────────────────────────────────
    # Description
    # ─────────────────────────────────────────────────────────────────────
    def render_description(self):
        """Render the description as rich Markdown."""
        if not self.description:
            return

        self.console.print()
        self.console.print(Rule("[bold bright_white]  DESCRIPTION[/]", style="bright_cyan", align="left"))
        self.console.print()

        # Clean escaped newlines from JSON transport
        desc = self.description.replace("\\r\\n", "\n").replace("\r\n", "\n")
        md = Markdown(desc)
        self.console.print(Panel(
            md,
            border_style="dim",
            padding=(1, 2),
            expand=True,
        ))

    # ─────────────────────────────────────────────────────────────────────
    # Parameters Table
    # ─────────────────────────────────────────────────────────────────────
    def render_parameters(self):
        """Render parameters as a rich table."""
        if not self.parameters:
            return

        self.console.print()
        self.console.print(Rule("[bold bright_white]  PARAMETERS[/]", style="bright_cyan", align="left"))
        self.console.print()

        table = Table(
            show_header=True,
            header_style="bold bright_cyan",
            border_style="dim cyan",
            expand=True,
            show_lines=True,
            pad_edge=True,
            padding=(0, 1),
        )

        table.add_column("Parameter", style="param.name", min_width=14, no_wrap=True)
        table.add_column("Type", style="param.type", min_width=10, no_wrap=True)
        table.add_column("Pos", justify="center", style="dimmed", width=5)
        table.add_column("Req", justify="center", width=4)
        table.add_column("Description", ratio=3)

        for param in self.parameters:
            name = param.get("name") or "—"
            ptype = param.get("type") or "—"
            position = param.get("position") or "Named"
            required = str(param.get("required") or "false")
            desc_raw = param.get("description") or ""

            # Truncate long descriptions for the table view
            desc_clean = desc_raw.replace("\\r\\n", " ").replace("\r\n", " ").strip()
            desc_clean = re.sub(r"\s+", " ", desc_clean)
            if len(desc_clean) > 120:
                desc_clean = desc_clean[:117] + "..."

            # Required indicator
            req_style = "[param.req]*[/]" if required.lower() == "true" else "[param.opt]-[/]"

            table.add_row(
                f"-{name}",
                ptype,
                position if position != "Named" else "—",
                req_style,
                desc_clean,
            )

        self.console.print(table)

    # ─────────────────────────────────────────────────────────────────────
    # Detailed Parameters (expanded view)
    # ─────────────────────────────────────────────────────────────────────
    def render_parameters_detailed(self):
        """Render each parameter as an individual panel with full description."""
        if not self.parameters:
            return

        self.console.print()
        self.console.print(Rule("[bold bright_white]  PARAMETERS (Detailed)[/]", style="bright_cyan", align="left"))
        self.console.print()

        for param in self.parameters:
            name = param.get("name") or "—"
            ptype = param.get("type") or "—"
            position = param.get("position") or "Named"
            required = str(param.get("required") or "false")
            aliases = param.get("aliases") or "none"
            default_val = param.get("defaultValue") or "None"
            desc_raw = (param.get("description") or "").replace("\\r\\n", "\n").replace("\r\n", "\n").strip()

            # Build the metadata line
            req_label = "[bold red]Required[/]" if required.lower() == "true" else "[dim green]Optional[/]"
            meta = Text.assemble(
                ("Type: ", "dim"),
                (ptype, "param.type"),
                ("  |  ", "dim"),
                ("Position: ", "dim"),
                (position, "bright_white"),
                ("  |  ", "dim"),
            )

            content = Text()
            content.append_text(meta)
            content.append("\n")

            if desc_raw:
                # Render description as markdown within the panel
                self.console.print(Panel(
                    Markdown(desc_raw),
                    title=f"[param.name]-{name}[/]  {req_label}",
                    title_align="left",
                    subtitle=f"[dim]Aliases: {aliases} | Default: {default_val}[/]",
                    subtitle_align="right",
                    border_style="dim cyan",
                    padding=(0, 2),
                ))
            else:
                self.console.print(Panel(
                    meta,
                    title=f"[param.name]-{name}[/]  {req_label}",
                    title_align="left",
                    border_style="dim cyan",
                    padding=(0, 2),
                ))

    # ─────────────────────────────────────────────────────────────────────
    # Examples
    # ─────────────────────────────────────────────────────────────────────
    def render_examples(self):
        """Render examples with syntax-highlighted code blocks."""
        if not self.examples:
            return

        self.console.print()
        self.console.print(Rule("[bold bright_white]  EXAMPLES[/]", style="bright_cyan", align="left"))
        self.console.print()

        for i, example in enumerate(self.examples, 1):
            title = (example.get("title") or "").strip()
            # Clean up the dashed title format from Get-Help
            title = re.sub(r"^-+\s*", "", title)
            title = re.sub(r"\s*-+$", "", title)
            # Strip the generic "EXAMPLE N" pattern (Get-Help injects this)
            title = re.sub(r"^EXAMPLE\s*\d+\s*", "", title, flags=re.IGNORECASE).strip()
            # Use remaining custom title or empty string
            display_title = f"  [bright_white]{title}[/]" if title else ""

            code = (example.get("code") or "").strip()
            remarks = (example.get("remarks") or "").strip()
            introduction = (example.get("introduction") or "").strip()

            # Build example content
            parts = []

            # Always render code as a syntax-highlighted block (primary content)
            if code:
                code_clean = code.replace("\\r\\n", "\n").replace("\r\n", "\n")
                parts.append(Syntax(
                    code_clean,
                    "powershell",
                    theme="monokai",
                    word_wrap=True,
                    padding=1,
                ))

            # Render remarks as the explanation text below code
            if remarks:
                remarks_clean = remarks.replace("\\r\\n", "\n").replace("\r\n", "\n")
                parts.append(Text())  # spacer
                parts.append(Text(remarks_clean, style="dim white"))
            elif introduction:
                # Fallback: use introduction as description if no remarks
                intro_clean = introduction.replace("\\r\\n", "\n").replace("\r\n", "\n")
                if intro_clean and intro_clean not in ("PS>", "PS >", "PS C:\\>"):
                    parts.append(Text())  # spacer
                    parts.append(Text(intro_clean, style="dim white"))

            if not parts:
                parts.append(Text("(No example content available)", style="dim"))

            # Render as a panel
            from rich.console import Group
            self.console.print(Panel(
                Group(*parts),
                title=f"[bold bright_yellow]  Example {i}[/]{display_title}",
                title_align="left",
                border_style="bright_yellow",
                padding=(1, 2),
            ))

    # ─────────────────────────────────────────────────────────────────────
    # Related Links
    # ─────────────────────────────────────────────────────────────────────
    def render_related_links(self):
        """Render related links section."""
        if not self.related_links:
            return

        self.console.print()
        self.console.print(Rule("[bold bright_white]  RELATED LINKS[/]", style="bright_cyan", align="left"))
        self.console.print()

        raw = self.related_links.replace("\\r\\n", "\n").replace("\r\n", "\n")
        lines = [line.strip() for line in raw.split("\n") if line.strip()]

        for line in lines:
            # Check if line contains a URL
            if re.search(r"https?://", line):
                parts = re.split(r"\s+(https?://\S+)", line, maxsplit=1)
                if len(parts) >= 2:
                    label = parts[0].strip() or "Link"
                    url = parts[1].strip()
                    self.console.print(f"  [link]{label}[/]  ->  [underline bright_blue]{url}[/]")
                else:
                    self.console.print(f"  [link]{line}[/]")
            else:
                self.console.print(f"  [dimmed]*[/] {line}")

    # ─────────────────────────────────────────────────────────────────────
    # Full Render
    # ─────────────────────────────────────────────────────────────────────
    def render_full(self):
        """Render the complete help document."""
        self.render_header()
        self.render_syntax()
        self.render_description()
        self.render_parameters()
        self.render_examples()
        self.render_related_links()
        self.console.print()

    def render_examples_only(self):
        """Render only the examples section."""
        self.render_header()
        self.render_examples()
        self.console.print()

    def render_parameters_only(self):
        """Render only the parameters section."""
        self.render_header()
        self.render_parameters_detailed()
        self.console.print()





# ─────────────────────────────────────────────────────────────────────────────
# Main
# ─────────────────────────────────────────────────────────────────────────────
def main():
    parser = argparse.ArgumentParser(description="Rich PowerShell Help Renderer")
    parser.add_argument("--file", "-f", type=str, help="Path to JSON file (preferred over stdin)")
    parser.add_argument("--examples-only", action="store_true", help="Show only examples")
    parser.add_argument("--parameters-only", action="store_true", help="Show only parameters (detailed)")

    args = parser.parse_args()

    # Read JSON: prefer --file, fallback to stdin
    try:
        if args.file:
            with open(args.file, "r", encoding="utf-8-sig") as fh:
                raw = fh.read()
        else:
            raw = sys.stdin.read()

        if not raw.strip():
            print("Error: No input received. Use --file <path> or pipe JSON to stdin.", file=sys.stderr)
            sys.exit(1)
        data = json.loads(raw)
    except json.JSONDecodeError as e:
        print(f"Error: Invalid JSON input: {e}", file=sys.stderr)
        sys.exit(1)
    except FileNotFoundError:
        print(f"Error: File not found: {args.file}", file=sys.stderr)
        sys.exit(1)
    except Exception as e:
        print(f"Error: {e}", file=sys.stderr)
        sys.exit(1)

    # Create console
    console = Console(theme=EMPTYX_THEME, highlight=False)

    renderer = HelpRenderer(data, console)

    # Determine render function
    if args.examples_only:
        render_fn = renderer.render_examples_only
    elif args.parameters_only:
        render_fn = renderer.render_parameters_only
    else:
        render_fn = renderer.render_full

    render_fn()


if __name__ == "__main__":
    main()
