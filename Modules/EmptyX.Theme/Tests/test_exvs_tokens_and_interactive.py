import os
import re
import sys
import unittest
from pathlib import Path

PRIVATE_DIR = Path(__file__).resolve().parent.parent / "Private"
if str(PRIVATE_DIR) not in sys.path:
    sys.path.insert(0, str(PRIVATE_DIR))

import exvs_tokens  # noqa: E402
import EXVS as exvs_mod  # noqa: E402

HEX_RE = re.compile(r"^#[0-9a-fA-F]{6}$")
REQUIRED_THEMES = {"Serene", "Dracula", "Nord", "Catppuccin", "Gruvbox", "TokyoNight", "CyberArctic", "Monokai"}
REQUIRED_SEMANTIC = {
    "bg.base", "bg.mantle", "bg.surface", "bg.selection",
    "fg.primary", "fg.secondary", "fg.muted",
    "border.default", "border.active",
    "brand.primary", "brand.secondary", "brand.accent",
    "status.success", "status.warning", "status.error", "status.info",
}
REQUIRED_COMPONENT = {
    "table.header", "modal.border", "footer.keycap",
    "badge.bg", "progress.complete", "progress.finished",
}


class TestEXVSTokensAndInteractiveBP10(unittest.TestCase):
    def test_all_8_themes_have_valid_3_layer_tokens(self):
        names = set(exvs_tokens.list_themes())
        self.assertTrue(REQUIRED_THEMES.issubset(names), f"Missing themes: {REQUIRED_THEMES - names}")

        for name in REQUIRED_THEMES:
            theme = exvs_tokens.load_theme(name)
            self.assertTrue(REQUIRED_SEMANTIC.issubset(theme["semantic"].keys()), f"{name} missing semantic keys")
            self.assertTrue(REQUIRED_COMPONENT.issubset(theme["component"].keys()), f"{name} missing component keys")
            for layer in ("primitive", "semantic", "component", "flat"):
                for k, v in theme[layer].items():
                    self.assertRegex(v, HEX_RE, f"{name}.{layer}.{k} invalid hex: {v}")
            # Verify EXVS.THEME_PALETTES synced from themes.json
            self.assertIn(name.lower(), exvs_mod.THEME_PALETTES)
            self.assertEqual(exvs_mod.THEME_PALETTES[name.lower()]["primary"], theme["flat"]["primary"])

    def test_multiselect_state_machine_headless(self):
        engine = exvs_mod.EXVS()
        # Move down to index 1 ("Theme"), toggle Space, press Enter
        events = iter(["DOWN", "SPACE", "ENTER"])
        res = engine.handle_multiselect(
            {"message": "Pick", "choices": ["Core", "Theme", "Config"]},
            key_reader=lambda: next(events),
        )
        self.assertEqual(res, ["Theme"])

        # Toggle all ('a'), then Enter
        events_all = iter(["CHAR:a", "ENTER"])
        res_all = engine.handle_multiselect(
            {"message": "Pick", "choices": ["Core", "Theme"]},
            key_reader=lambda: next(events_all),
        )
        self.assertEqual(res_all, ["Core", "Theme"])

        # Escape cancels -> None
        events_esc = iter(["ESC"])
        res_esc = engine.handle_multiselect(
            {"message": "Pick", "choices": ["Core"]},
            key_reader=lambda: next(events_esc),
        )
        self.assertIsNone(res_esc)

    def test_fuzzy_select_state_machine_headless(self):
        engine = exvs_mod.EXVS()
        # Type "cat" -> filters to "Catppuccin", press Enter
        events = iter(["CHAR:c", "CHAR:a", "CHAR:t", "ENTER"])
        res = engine.handle_fuzzy_select(
            {"message": "Theme", "choices": ["Serene", "Dracula", "Catppuccin", "Monokai"]},
            key_reader=lambda: next(events),
        )
        self.assertEqual(res, "Catppuccin")

        # Type "xyz" (no match), backspace 3 times, move down to Dracula, Enter
        events2 = iter(["CHAR:x", "BACKSPACE", "DOWN", "ENTER"])
        res2 = engine.handle_fuzzy_select(
            {"message": "Theme", "choices": ["Serene", "Dracula"]},
            key_reader=lambda: next(events2),
        )
        self.assertEqual(res2, "Dracula")

    def test_markdown_handler_renders_heading_and_code(self):
        old_no_color = os.environ.get("NO_COLOR")
        try:
            os.environ["NO_COLOR"] = "1"
            engine = exvs_mod.EXVS()
            engine.console.record = True
            engine.console.width = 90
            engine.render(
                {"title": "DocPreview", "content": "# EXVS 4.0\n\n```powershell\nWrite-SereneBadge OK\n```"},
                mode="markdown",
            )
            text = engine.console.export_text()
            self.assertIn("DocPreview", text)
            self.assertIn("EXVS 4.0", text)
            self.assertIn("Write-SereneBadge OK", text)
        finally:
            if old_no_color is None:
                os.environ.pop("NO_COLOR", None)
            else:
                os.environ["NO_COLOR"] = old_no_color


if __name__ == "__main__":
    unittest.main()
