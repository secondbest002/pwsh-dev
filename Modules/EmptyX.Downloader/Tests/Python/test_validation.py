import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

MODULE_ROOT = Path(__file__).resolve().parents[2]
PYTHON_ROOT = MODULE_ROOT / "Private" / "Resources" / "Python"
MISSAV_ENGINE = MODULE_ROOT / "Private" / "Engines" / "JAV" / "missav_engine.py"
LEAKGALLERY_ENGINE = MODULE_ROOT / "Private" / "Engines" / "LeakGallery" / "leakgallery_engine.py"

if str(PYTHON_ROOT) not in sys.path:
    sys.path.insert(0, str(PYTHON_ROOT))


class TestValidationHelpers(unittest.TestCase):
    def test_validate_doh_url_accepts_https(self):
        from core.validation import validate_doh_url

        self.assertEqual(
            validate_doh_url("https://cloudflare-dns.com/dns-query"),
            "https://cloudflare-dns.com/dns-query",
        )

    def test_validate_doh_url_rejects_insecure_and_invalid(self):
        from core.validation import validate_doh_url

        for bad in [
            "",
            "http://cloudflare-dns.com/dns-query",
            "file:///etc/passwd",
            "https://",
            "https://dns.example\n--evil",
        ]:
            with self.subTest(bad=bad):
                with self.assertRaises(ValueError):
                    validate_doh_url(bad)

    def test_validate_proxy_url(self):
        from core.validation import validate_proxy_url

        self.assertIsNone(validate_proxy_url(None))
        self.assertIsNone(validate_proxy_url("   "))
        self.assertEqual(
            validate_proxy_url("socks5://proxy.example.local:1080"),
            "socks5://proxy.example.local:1080",
        )
        self.assertEqual(
            validate_proxy_url("http://proxy.example.local:8080"),
            "http://proxy.example.local:8080",
        )

        for bad in ["file:///tmp/proxy", "ftp://proxy.local:21", "http://", "not-a-url"]:
            with self.subTest(bad=bad):
                with self.assertRaises(ValueError):
                    validate_proxy_url(bad)

    def test_clamp_int_bounds(self):
        from core.validation import clamp_int

        self.assertEqual(clamp_int(0, 1, 32, "threads"), 1)
        self.assertEqual(clamp_int(999, 1, 32, "threads"), 32)
        self.assertEqual(clamp_int(8, 1, 32, "threads"), 8)
        self.assertEqual(clamp_int(-5, 1, 100, "max_pages"), 1)
        self.assertEqual(clamp_int(500, 1, 100, "max_pages"), 100)

    def test_resolve_safe_path(self):
        from core.validation import resolve_safe_path

        with tempfile.TemporaryDirectory() as tmpdir:
            resolved = resolve_safe_path(tmpdir, must_exist=True)
            self.assertEqual(resolved, Path(tmpdir).resolve())

        with self.assertRaises(ValueError):
            resolve_safe_path("C:\\temp\\bad\x00path")
        with self.assertRaises(ValueError):
            resolve_safe_path("C:\\temp\\bad\npath")


class TestEngineCLIValidation(unittest.TestCase):
    def _run_engine(self, script_path: Path, extra_args: list[str]):
        env = os.environ.copy()
        env["PYTHONPATH"] = str(PYTHON_ROOT)
        return subprocess.run(
            [sys.executable, str(script_path), *extra_args],
            capture_output=True,
            text=True,
            env=env,
            timeout=45,
        )

    def test_missav_cli_rejects_insecure_doh_url_with_exit_2_and_json(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            json_out = Path(tmpdir) / "missav_err.json"
            proc = self._run_engine(
                MISSAV_ENGINE,
                ["SSIS-123", "--doh-url", "http://insecure.local", "--json-file", str(json_out)],
            )
            self.assertEqual(proc.returncode, 2, msg=f"stderr={proc.stderr}")
            self.assertTrue(json_out.exists(), "Expected structured JSON error file")
            payload = json.loads(json_out.read_text(encoding="utf-8"))
            self.assertFalse(payload.get("success", True))
            self.assertEqual(payload.get("error_category"), "INVALID_INPUT")
            self.assertIn("doh", payload.get("error", "").lower())

    def test_leakgallery_cli_rejects_insecure_doh_url_with_exit_2_and_json(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            json_out = Path(tmpdir) / "lg_err.json"
            proc = self._run_engine(
                LEAKGALLERY_ENGINE,
                ["creator1", "--doh-url", "http://insecure.local", "--json-file", str(json_out)],
            )
            self.assertEqual(proc.returncode, 2, msg=f"stderr={proc.stderr}")
            self.assertTrue(json_out.exists(), "Expected structured JSON error file")
            payload = json.loads(json_out.read_text(encoding="utf-8"))
            self.assertFalse(payload.get("success", True))
            self.assertEqual(payload.get("error_category"), "INVALID_INPUT")
            self.assertIn("doh", payload.get("error", "").lower())


if __name__ == "__main__":
    unittest.main()
