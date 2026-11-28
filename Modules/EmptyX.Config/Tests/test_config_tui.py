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


if __name__ == "__main__":
    unittest.main()
