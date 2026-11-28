import importlib.util
import json
import subprocess
import sys
import tempfile
import unittest
from io import StringIO
from pathlib import Path

RICH_HELP_PATH = Path(__file__).resolve().parent.parent / "scripts" / "rich_help.py"


def _load_rich_help_module():
    spec = importlib.util.spec_from_file_location("rich_help_under_test", RICH_HELP_PATH)
    module = importlib.util.module_from_spec(spec)
    assert spec and spec.loader
    spec.loader.exec_module(module)
    return module


class TestRichHelpNullSafetyAndBom(unittest.TestCase):
    def test_renderer_handles_null_fields_cleanly(self):
        mod = _load_rich_help_module()
        data = {
            "Name": "Get-TestItem",
            "Synopsis": None,
            "SyntaxStr": None,
            "DescriptionText": None,
            "ParametersList": [
                {
                    "name": "Path",
                    "type": None,
                    "position": None,
                    "required": None,
                    "aliases": None,
                    "defaultValue": None,
                    "description": None,
                }
            ],
            "ExamplesList": [
                {
                    "title": None,
                    "code": None,
                    "remarks": None,
                    "introduction": None,
                }
            ],
            "RelatedLinksText": None,
        }
        buf = StringIO()
        console = mod.Console(file=buf, theme=mod.EMPTYX_THEME, force_terminal=False, highlight=False)
        renderer = mod.HelpRenderer(data, console)
        renderer.render_full()
        self.assertIn("Get-TestItem", buf.getvalue())

    def test_cli_reads_utf8_bom_file_with_null_fields(self):
        payload = {
            "Name": "Test-BomCmd",
            "Synopsis": None,
            "SyntaxStr": None,
            "DescriptionText": None,
            "ParametersList": [],
            "ExamplesList": [],
            "RelatedLinksText": None,
        }
        with tempfile.NamedTemporaryFile("w", encoding="utf-8-sig", suffix=".json", delete=False) as tmp:
            json.dump(payload, tmp)
            tmp_path = Path(tmp.name)

        try:
            proc = subprocess.run(
                [sys.executable, str(RICH_HELP_PATH), "--file", str(tmp_path)],
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=15,
            )
            self.assertEqual(proc.returncode, 0, f"stderr: {proc.stderr}")
            self.assertIn("Test-BomCmd", proc.stdout)
        finally:
            tmp_path.unlink(missing_ok=True)


if __name__ == "__main__":
    unittest.main()
