import copy
import importlib.util
import json
import subprocess
import sys
import unittest
from pathlib import Path

CONFIG_TUI_PATH = Path(__file__).resolve().parent.parent / "Private" / "ConfigTUI.py"


def _load_config_tui_module():
    spec = importlib.util.spec_from_file_location("config_tui_under_test", CONFIG_TUI_PATH)
    module = importlib.util.module_from_spec(spec)
    assert spec and spec.loader
    spec.loader.exec_module(module)
    return module


class TestConfigTUIInputHandling(unittest.TestCase):
    def test_empty_stdin_without_demo_exits_with_code_1(self):
        try:
            proc = subprocess.run(
                [sys.executable, str(CONFIG_TUI_PATH)],
                input="",
                text=True,
                capture_output=True,
                timeout=15,
            )
        except subprocess.TimeoutExpired:
            self.fail("ConfigTUI hung on empty stdin instead of exiting with code 1")

        self.assertEqual(proc.returncode, 1, f"Expected exit code 1, got {proc.returncode}")
        self.assertNotIn("ExampleModule", proc.stdout)
        self.assertTrue(proc.stderr.strip(), "Expected an error message on stderr")

    def test_help_flag_exposes_demo_option(self):
        try:
            proc = subprocess.run(
                [sys.executable, str(CONFIG_TUI_PATH), "--help"],
                input="",
                text=True,
                capture_output=True,
                timeout=15,
            )
        except subprocess.TimeoutExpired:
            self.fail("ConfigTUI hung on --help")

        self.assertEqual(proc.returncode, 0)
        self.assertIn("--demo", proc.stdout)

    def test_valid_json_stdin_parses_cleanly_without_mutating_original(self):
        mod = _load_config_tui_module()
        self.assertTrue(
            hasattr(mod, "load_input_data"),
            "ConfigTUI must expose load_input_data(raw_input, demo=False)",
        )
        original = {
            "Modules": {
                "EmptyX.Core": {
                    "Config": {"Theme": "Nord"},
                    "Secrets": {"Token": "abc-123"},
                }
            }
        }
        snapshot = copy.deepcopy(original)
        raw = json.dumps(original)

        parsed = mod.load_input_data(raw, demo=False)
        self.assertEqual(parsed, snapshot)
        self.assertEqual(original, snapshot)

        with self.assertRaises(ValueError):
            mod.load_input_data("", demo=False)

        demo_data = mod.load_input_data("", demo=True)
        self.assertIn("ExampleModule", demo_data["Modules"])


class TestConfigTUIWave2HardeningAndExvsTui(unittest.TestCase):
    def _sample_data(self):
        return {
            "Modules": {
                "EmptyX.Core": {
                    "Config": {
                        "RetryCount": 3,
                        "DebugMode": False,
                        "OutputPath": "C:/Temp/out",
                        "BadMarkup": "[red]inject[/red] [broken",
                    },
                    "Secrets": {"ApiKey": "[secret[broken"},
                }
            }
        }

    def test_default_theme_has_accent_and_modal_renders_without_keyerror(self):
        from rich.console import Console

        mod = _load_config_tui_module()
        self.assertIn("accent", mod._DEFAULT_THEME)
        orig_theme = mod.THEME
        try:
            mod.THEME = dict(mod._DEFAULT_THEME)
            app = mod.ConfigTUI()
            state = mod.AppState(self._sample_data())
            state.active_pane = "content"
            state.modal_open = "edit"
            state.modal_target_key = "RetryCount"
            state.modal_target_type = "Config"
            state.modal_input_buffer = "5"
            panel = app.render_modal(state)
            self.assertIsNotNone(panel)
            console = Console(width=100, height=30, record=True, file=__import__("io").StringIO())
            console.print(panel)
        finally:
            mod.THEME = orig_theme

    def test_rich_markup_injection_in_values_and_buffers_renders_cleanly(self):
        from rich.console import Console

        mod = _load_config_tui_module()
        app = mod.ConfigTUI()
        data = {
            "Modules": {
                "[Mod[Broken": {
                    "Config": {"[Key]": "[red]inject[/red] [broken"},
                    "Secrets": {"Sec": "[bold]raw[/bold] [unclosed"},
                }
            }
        }
        state = mod.AppState(data)
        state.show_secrets = True
        state.status_msg = "[err[broken"
        state.filter_text = "[filt[broken"
        state.modal_open = "edit"
        state.modal_target_key = "[Key]"
        state.modal_target_type = "Config"
        state.modal_input_buffer = "[red]inject[/red] [broken"

        console = Console(width=100, height=30, record=True, file=__import__("io").StringIO())
        console.print(app.render_header(state))
        console.print(app.render_sidebar(state))
        console.print(app.render_content(state))
        console.print(app.render_modal(state))
        console.print(app.render_footer(state))
        rendered = console.export_text()
        self.assertIn("[broken", rendered)

    def test_live_slash_filter_narrows_keys_and_resets_on_esc(self):
        mod = _load_config_tui_module()
        app = mod.ConfigTUI()
        state = mod.AppState(self._sample_data())
        state.active_pane = "content"

        full_keys = [item["key"] for item in state.get_current_keys()]
        self.assertEqual(len(full_keys), 5)

        app.handle_key("/", state)
        self.assertTrue(state.filter_mode)
        for ch in "retry":
            app.handle_key(ch, state)
        filtered_keys = [item["key"] for item in state.get_current_keys()]
        self.assertEqual(filtered_keys, ["RetryCount"])

        app.handle_key("ESC", state)
        self.assertFalse(state.filter_mode)
        self.assertEqual(state.filter_text, "")
        self.assertEqual(len(state.get_current_keys()), 5)

    def test_schema_validation_rejects_invalid_int_and_bool_and_accepts_valid(self):
        mod = _load_config_tui_module()
        app = mod.ConfigTUI()
        state = mod.AppState(self._sample_data())
        state.active_pane = "content"

        # Invalid int -> rejected, data unchanged
        state.modal_open = "edit"
        state.modal_target_key = "RetryCount"
        state.modal_target_type = "Config"
        state.modal_input_buffer = "abc"
        app.handle_modal_submit(state)
        self.assertEqual(state.data["Modules"]["EmptyX.Core"]["Config"]["RetryCount"], 3)
        self.assertEqual(state.modal_open, "edit")
        self.assertTrue(state.modal_error)

        # Valid int -> accepted
        state.modal_input_buffer = "42"
        app.handle_modal_submit(state)
        self.assertEqual(state.data["Modules"]["EmptyX.Core"]["Config"]["RetryCount"], 42)
        self.assertIsNone(state.modal_open)

        # Invalid bool -> rejected
        state.modal_open = "edit"
        state.modal_target_key = "DebugMode"
        state.modal_target_type = "Config"
        state.modal_input_buffer = "maybe"
        app.handle_modal_submit(state)
        self.assertEqual(state.data["Modules"]["EmptyX.Core"]["Config"]["DebugMode"], False)
        self.assertEqual(state.modal_open, "edit")

        # Valid bool -> accepted
        state.modal_input_buffer = "true"
        app.handle_modal_submit(state)
        self.assertEqual(state.data["Modules"]["EmptyX.Core"]["Config"]["DebugMode"], True)
        self.assertIsNone(state.modal_open)

    def test_dirty_renderer_skips_redundant_refreshes_when_unchanged(self):
        mod = _load_config_tui_module()
        app = mod.ConfigTUI()
        state = mod.AppState(self._sample_data())
        app.setup_layout()
        updates = []

        first = app.render_frame_if_dirty(state, lambda layout: updates.append(layout))
        second = app.render_frame_if_dirty(state, lambda layout: updates.append(layout))
        self.assertTrue(first)
        self.assertFalse(second)
        self.assertEqual(len(updates), 1)

        state.mark_dirty()
        third = app.render_frame_if_dirty(state, lambda layout: updates.append(layout))
        self.assertTrue(third)
        self.assertEqual(len(updates), 2)


if __name__ == "__main__":
    unittest.main()
