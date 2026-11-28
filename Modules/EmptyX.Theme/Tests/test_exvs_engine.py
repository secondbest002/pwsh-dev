import io
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

PRIVATE_DIR = Path(__file__).resolve().parent.parent / "Private"
EXVS_SCRIPT = PRIVATE_DIR / "EXVS.py"

if str(PRIVATE_DIR) not in sys.path:
    sys.path.insert(0, str(PRIVATE_DIR))

import EXVS as exvs_mod  # noqa: E402


class TestEXVSEngineBP09(unittest.TestCase):
    def tearDown(self):
        exvs_mod._CUSTOM_HANDLERS.pop("bp09_custom", None)

    def test_stdin_transport_handles_large_payload_over_50kb(self):
        large_rows = [[f"key_{i}", "x" * 120] for i in range(450)]
        envelope = {
            "theme": {"primary": "#7c9cb4", "accent": "#88c0d0", "text": "#d8dee9", "muted": "#4c566a"},
            "data": {
                "title": "Large Table",
                "columns": [{"header": "Key"}, {"header": "Val"}],
                "rows": large_rows,
            },
        }
        raw_json = json.dumps(envelope)
        self.assertGreater(len(raw_json), 50_000)

        env = os.environ.copy()
        env["NO_COLOR"] = "1"
        proc = subprocess.run(
            [sys.executable, str(EXVS_SCRIPT), "table", "--stdin"],
            input=raw_json.encode("utf-8"),
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            env=env,
            timeout=20,
        )
        self.assertEqual(proc.returncode, 0, msg=proc.stderr.decode("utf-8", errors="replace"))
        out = proc.stdout.decode("utf-8", errors="replace")
        self.assertIn("Large Table", out)
        self.assertIn("key_449", out)
        self.assertNotIn("\x1b[", out)

    def test_payload_file_transport_and_malformed_error(self):
        envelope = {
            "theme": {"accent": "#88c0d0", "text": "#d8dee9"},
            "data": {"text": "Hello from file", "style": "accent"},
        }
        with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False, encoding="utf-8") as tmp:
            json.dump(envelope, tmp)
            tmp_path = tmp.name

        try:
            env = os.environ.copy()
            env["NO_COLOR"] = "1"
            proc = subprocess.run(
                [sys.executable, str(EXVS_SCRIPT), "text", "--payload-file", tmp_path],
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                env=env,
                timeout=15,
            )
            self.assertEqual(proc.returncode, 0, msg=proc.stderr.decode("utf-8", errors="replace"))
            out = proc.stdout.decode("utf-8", errors="replace")
            self.assertIn("Hello from file", out)
            self.assertNotIn("\x1b[", out)
        finally:
            if os.path.exists(tmp_path):
                os.remove(tmp_path)

        # Missing file must exit non-zero cleanly
        proc_bad = subprocess.run(
            [sys.executable, str(EXVS_SCRIPT), "text", "--payload-file", tmp_path + ".missing"],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            timeout=15,
        )
        self.assertNotEqual(proc_bad.returncode, 0)

    def test_register_handler_dispatches_in_render(self):
        captured = []

        def custom_handler(instance, payload):
            captured.append(payload)
            instance.console.print(f"CUSTOM_OK:{payload.get('msg')}")

        exvs_mod.register_handler("bp09_custom", custom_handler)
        engine = exvs_mod.EXVS()
        engine.console.record = True
        engine.render({"msg": "works"}, mode="bp09_custom")

        self.assertEqual(len(captured), 1)
        self.assertIn("CUSTOM_OK:works", engine.console.export_text())

    def test_no_color_env_disables_ansi(self):
        old_no_color = os.environ.get("NO_COLOR")
        old_force = os.environ.get("EXVS_FORCE_COLOR")
        try:
            os.environ["NO_COLOR"] = "1"
            os.environ.pop("EXVS_FORCE_COLOR", None)
            engine = exvs_mod.EXVS()
            self.assertTrue(engine.console.no_color)
            self.assertIsNone(engine.console.color_system)
        finally:
            if old_no_color is None:
                os.environ.pop("NO_COLOR", None)
            else:
                os.environ["NO_COLOR"] = old_no_color
            if old_force is not None:
                os.environ["EXVS_FORCE_COLOR"] = old_force

    def test_hidden_handlers_tree_syntax_json_columns(self):
        old_no_color = os.environ.get("NO_COLOR")
        try:
            os.environ["NO_COLOR"] = "1"
            engine = exvs_mod.EXVS()
            engine.console.record = True
            engine.console.width = 100

            # 1. Tree
            engine.render({"label": "RootDir", "children": ["alpha.ps1", {"label": "Sub", "children": ["beta.py"]}]}, mode="tree")
            # 2. Syntax with line_numbers=False
            engine.render({"code": "Write-Output 'hi'", "lexer": "powershell", "title": "Snippet", "line_numbers": False}, mode="syntax")
            # 3. JSON
            engine.render({"title": "Meta", "json": {"version": "4.0", "ok": True}}, mode="syntax_json")
            # 4. Columns with title
            engine.render({"title": "GridTitle", "items": ["One", "Two", "Three"], "cards": False}, mode="columns")

            exported = engine.console.export_text()
            self.assertIn("RootDir", exported)
            self.assertIn("alpha.ps1", exported)
            self.assertIn("Snippet", exported)
            self.assertIn("Write-Output 'hi'", exported)
            self.assertIn("Meta", exported)
            self.assertIn("4.0", exported)
            self.assertIn("GridTitle", exported)
            self.assertIn("One", exported)
        finally:
            if old_no_color is None:
                os.environ.pop("NO_COLOR", None)
            else:
                os.environ["NO_COLOR"] = old_no_color


class TestEXVSEngineBP14(unittest.TestCase):
    def test_handle_fallback_escapes_rich_markup_in_preview(self):
        old_no_color = os.environ.get("NO_COLOR")
        try:
            os.environ["NO_COLOR"] = "1"
            engine = exvs_mod.EXVS()
            engine.console.record = True
            engine.handle_fallback([1, 2, "[/bad][bold"])
            exported = engine.console.export_text()
            self.assertIn("[/bad][bold", exported)
        finally:
            if old_no_color is None:
                os.environ.pop("NO_COLOR", None)
            else:
                os.environ["NO_COLOR"] = old_no_color

    def test_handle_export_creates_missing_parent_directories(self):
        old_no_color = os.environ.get("NO_COLOR")
        try:
            os.environ["NO_COLOR"] = "1"
            engine = exvs_mod.EXVS()
            engine.console.record = True
            with tempfile.TemporaryDirectory() as tmpdir:
                out_svg = os.path.join(tmpdir, "nested", "deep", "out.svg")
                engine.handle_export({
                    "path": out_svg,
                    "content": {"text": "Hello BP14"},
                    "content_mode": "text",
                    "title": "BP14 Export",
                })
                self.assertTrue(os.path.isfile(out_svg))
                self.assertGreater(os.path.getsize(out_svg), 0)
        finally:
            if old_no_color is None:
                os.environ.pop("NO_COLOR", None)
            else:
                os.environ["NO_COLOR"] = old_no_color

    def test_handle_live_renders_markup_text_and_escapes_errors(self):
        old_no_color = os.environ.get("NO_COLOR")
        try:
            os.environ["NO_COLOR"] = "1"
            engine = exvs_mod.EXVS()
            engine.console.record = True

            def raising_handler(_instance, _payload):
                raise RuntimeError("[/broken] err")

            exvs_mod.register_handler("bp14_raise", raising_handler)
            import time as _time
            orig_sleep = _time.sleep
            _time.sleep = lambda _s: None
            try:
                engine.handle_live({"mode": "bp14_raise", "content": {"x": 1}, "duration": 0.01})
            finally:
                _time.sleep = orig_sleep
                exvs_mod._CUSTOM_HANDLERS.pop("bp14_raise", None)

            exported = engine.console.export_text()
            self.assertIn("[/broken] err", exported)
            self.assertNotIn("[error]", exported)
        finally:
            if old_no_color is None:
                os.environ.pop("NO_COLOR", None)
            else:
                os.environ["NO_COLOR"] = old_no_color

    def test_theme_palettes_trimmed_and_tokens_loaded(self):
        self.assertIn("serene", exvs_mod.THEME_PALETTES)
        self.assertGreaterEqual(len(exvs_mod.THEME_PALETTES), 8)
        self.assertIn("tokyonight", exvs_mod.THEME_PALETTES)


if __name__ == "__main__":
    unittest.main()
