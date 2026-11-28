import io
import json
import os
import subprocess
import sys
import unittest
from pathlib import Path
from rich.console import Console

PRIVATE_DIR = Path(__file__).resolve().parent.parent / "Private"
EXVS_SCRIPT = PRIVATE_DIR / "EXVS.py"

if str(PRIVATE_DIR) not in sys.path:
    sys.path.insert(0, str(PRIVATE_DIR))

from exvs_tui import (  # noqa: E402
    DirtyRenderer,
    compute_viewport_rows,
    load_tui_theme,
    render_confirm_modal,
    render_help_modal,
    render_input_modal,
    render_keycap_footer,
    render_quota_bar,
    render_telemetry_header,
    resolve_glyph,
    slice_window,
)


class TestEXVSTUIAndWorkerBP11(unittest.TestCase):
    def test_tui_tokens_env_and_fallback(self):
        old = os.environ.get("EXVS_THEME")
        try:
            os.environ["EXVS_THEME"] = "TokyoNight"
            tok = load_tui_theme()
            self.assertEqual(tok["base"], "#1a1b26")
            self.assertEqual(tok["primary"], "#7aa2f7")

            fallback = load_tui_theme("NonExistentTheme999")
            self.assertEqual(fallback["primary"], "#7c9cb4")
        finally:
            if old is None:
                os.environ.pop("EXVS_THEME", None)
            else:
                os.environ["EXVS_THEME"] = old

    def test_glyphs_no_color_and_explicit_themes(self):
        self.assertEqual(resolve_glyph("success", theme="ASCII"), "[OK]")
        self.assertEqual(resolve_glyph("success", theme="Unicode"), "✔")
        old_nc = os.environ.get("NO_COLOR")
        try:
            os.environ["NO_COLOR"] = "1"
            self.assertEqual(resolve_glyph("error"), "[X]")
        finally:
            if old_nc is None:
                os.environ.pop("NO_COLOR", None)
            else:
                os.environ["NO_COLOR"] = old_nc

    def test_dirty_renderer_and_viewport_windowing(self):
        size = [100, 30]
        dr = DirtyRenderer(size_provider=lambda: (size[0], size[1]))
        updates = []

        self.assertTrue(dr.render_if_dirty(1, lambda: "frame1", updates.append))
        self.assertFalse(dr.render_if_dirty(1, lambda: "frame1", updates.append))
        size[0] = 120  # terminal resize triggers re-render
        self.assertTrue(dr.render_if_dirty(1, lambda: "frame1-resized", updates.append))
        self.assertTrue(dr.render_if_dirty(2, lambda: "frame2", updates.append))
        self.assertEqual(dr.render_count, 3)

        # Boundary checks for slice_window
        self.assertEqual(slice_window([], 0, 5), ([], 0, 0))
        self.assertEqual(slice_window(["a", "b"], 1, 5), (["a", "b"], 0, 1))
        vis, start, rel = slice_window(list(range(20)), 19, 6)
        self.assertEqual(vis, [14, 15, 16, 17, 18, 19])
        self.assertEqual(start, 14)
        self.assertEqual(rel, 5)
        self.assertEqual(compute_viewport_rows(reserved_lines=6, min_rows=4, terminal_height=20), 14)

    def test_chrome_and_modal_renderables(self):
        console = Console(file=io.StringIO(), record=True, no_color=True, width=100)
        theme = load_tui_theme("Catppuccin")
        console.print(render_telemetry_header("EmptyX TUI", "EXVS 4.0", badges=[("ACTIVE", "success")], quota=(14, 25), theme=theme))
        console.print(render_keycap_footer([("q", "Quit"), ("/", "Filter")], status_msg="Ready", theme=theme))
        console.print(render_quota_bar(24, 25, theme=theme))
        console.print(render_input_modal("Edit Key", "Enter new value:", "abc", theme=theme))
        console.print(render_confirm_modal("Confirm", "Delete item?", theme=theme))
        console.print(render_help_modal("Shortcuts", [("j/k", "Move"), ("q", "Quit")], theme=theme))

        out = console.export_text()
        for expected in ("EmptyX TUI", "ACTIVE", "14/25", "Quit", "Filter", "Edit Key", "Delete item?", "Shortcuts"):
            self.assertIn(expected, out)

    def test_ndjson_worker_10_frames_and_live_stream(self):
        env = os.environ.copy()
        env["NO_COLOR"] = "1"
        lines = []
        for i in range(1, 11):
            lines.append(json.dumps({"id": i, "mode": "text", "theme": {}, "data": {"text": f"FRAME_{i}"}}))
        lines.append(json.dumps({"cmd": "shutdown"}))
        stdin_blob = ("\n".join(lines) + "\n").encode("utf-8")

        proc = subprocess.run(
            [sys.executable, str(EXVS_SCRIPT), "--worker"],
            input=stdin_blob,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            env=env,
            timeout=20,
        )
        self.assertEqual(proc.returncode, 0, msg=proc.stderr.decode("utf-8", errors="replace"))
        out = proc.stdout.decode("utf-8", errors="replace")
        for i in range(1, 11):
            self.assertIn(f"FRAME_{i}", out)
            self.assertIn(f"__EXVS_DONE__:{i}", out)

        # Test --live-stream with 3 frames + stop
        stream_lines = [
            json.dumps({"mode": "text", "theme": {}, "data": {"text": "LIVE_1"}}),
            json.dumps({"mode": "text", "theme": {}, "data": {"text": "LIVE_2"}}),
            json.dumps({"cmd": "stop"}),
        ]
        proc_live = subprocess.run(
            [sys.executable, str(EXVS_SCRIPT), "--live-stream", "--refresh-rate", "8"],
            input=("\n".join(stream_lines) + "\n").encode("utf-8"),
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            env=env,
            timeout=20,
        )
        self.assertEqual(proc_live.returncode, 0, msg=proc_live.stderr.decode("utf-8", errors="replace"))

    def test_ndjson_worker_utf8_and_live_stream_no_color(self):
        env = os.environ.copy()
        env["NO_COLOR"] = "1"
        env["PYTHONUTF8"] = "1"
        env["PYTHONIOENCODING"] = "utf-8"

        # 1. Worker UTF-8 roundtrip with Unicode glyph and accented chars
        worker_lines = [
            json.dumps({"id": 1, "mode": "text", "theme": {}, "data": {"text": "UTF8_OK_\u2714_Caf\u00e9"}}, ensure_ascii=False),
            json.dumps({"cmd": "shutdown"}),
        ]
        proc_w = subprocess.run(
            [sys.executable, str(EXVS_SCRIPT), "--worker"],
            input=("\n".join(worker_lines) + "\n").encode("utf-8"),
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            env=env,
            timeout=20,
        )
        self.assertEqual(proc_w.returncode, 0, msg=proc_w.stderr.decode("utf-8", errors="replace"))
        w_out = proc_w.stdout.decode("utf-8", errors="replace")
        self.assertIn("UTF8_OK_\u2714_Caf\u00e9", w_out)
        self.assertIn("__EXVS_DONE__:1", w_out)

        # 2. Live-stream NO_COLOR produces zero ANSI escapes
        stream_lines = [
            json.dumps({"mode": "text", "theme": {}, "data": {"text": "NC_LIVE_1"}}),
            json.dumps({"mode": "text", "theme": {}, "data": {"text": "NC_LIVE_2"}}),
            json.dumps({"cmd": "stop"}),
        ]
        proc_l = subprocess.run(
            [sys.executable, str(EXVS_SCRIPT), "--live-stream", "--refresh-rate", "8"],
            input=("\n".join(stream_lines) + "\n").encode("utf-8"),
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            env=env,
            timeout=20,
        )
        self.assertEqual(proc_l.returncode, 0, msg=proc_l.stderr.decode("utf-8", errors="replace"))
        l_out = proc_l.stdout.decode("utf-8", errors="replace")
        self.assertNotIn("\x1b[", l_out)

        # 3. Live-stream with immediate stop (0 frames) exits cleanly
        proc_empty = subprocess.run(
            [sys.executable, str(EXVS_SCRIPT), "--live-stream", "--refresh-rate", "8"],
            input=(json.dumps({"cmd": "stop"}) + "\n").encode("utf-8"),
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            env=env,
            timeout=20,
        )
        self.assertEqual(proc_empty.returncode, 0, msg=proc_empty.stderr.decode("utf-8", errors="replace"))


if __name__ == "__main__":
    unittest.main()
