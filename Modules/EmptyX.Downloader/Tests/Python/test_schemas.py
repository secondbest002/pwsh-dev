#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Offline unit tests for core/schemas.py (Wave 2 TDD).
"""

import builtins
import importlib
import sys
import unittest
from pathlib import Path
from unittest import mock

if hasattr(sys.stdout, "reconfigure"):
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

PYTHON_ROOT = Path(__file__).resolve().parent.parent.parent / "Private" / "Resources" / "Python"
if str(PYTHON_ROOT) not in sys.path:
    sys.path.insert(0, str(PYTHON_ROOT))

import core.schemas as schemas  # noqa: E402


class TestSchemas(unittest.TestCase):
    def test_pydantic_available_and_run_summary_ipc_contract(self):
        self.assertTrue(schemas.PYDANTIC_AVAILABLE)
        acc = schemas.AccountResult(
            target="nasa",
            kind="profile",
            history_id="nasa",
            success=True,
            error_category="OK",
            exit_code=0,
            downloaded=3,
            skipped=1,
            simulated=0,
            duration_seconds=1.25,
            hint="",
            user_id="123456",
        )
        summary = schemas.RunSummary(
            exit_code=0,
            error_category="OK",
            accounts=[acc],
            totals={"accounts": 1, "succeeded": 1, "failed": 0, "downloaded": 3, "skipped": 1, "simulated": 0},
        )
        payload = schemas.model_to_dict(summary)
        self.assertEqual(payload["exit_code"], 0)
        self.assertEqual(payload["error_category"], "OK")
        self.assertEqual(payload["schema_version"], 1)
        self.assertEqual(len(payload["accounts"]), 1)
        self.assertEqual(payload["accounts"][0]["target"], "nasa")
        self.assertEqual(payload["accounts"][0]["user_id"], "123456")
        self.assertEqual(payload["totals"]["downloaded"], 3)

    def test_account_identity_and_watchlist_validation(self):
        ident = schemas.validate_model(
            schemas.AccountIdentity,
            {
                "user_id": "123456789",
                "current_username": "example_handle",
                "aliases": ["old_handle"],
                "last_seen_at": "2026-11-27T00:00:00Z",
            },
        )
        self.assertEqual(ident.user_id, "123456789")
        self.assertEqual(ident.aliases, ["old_handle"])

        cfg = schemas.validate_model(
            schemas.WatchlistConfig,
            {
                "defaults": {"content_types": ["posts", "reels"], "smart_update": True, "account_delay": 5.0},
                "accounts": [
                    {"username": "creator_one", "tags": ["daily"], "enabled": True},
                ],
            },
        )
        self.assertEqual(cfg.defaults.content_types, ["posts", "reels"])
        self.assertEqual(cfg.accounts[0].username, "creator_one")
        self.assertIsNone(cfg.accounts[0].last_synced_at)

        with self.assertRaises(ValueError):
            schemas.validate_model(schemas.WatchlistEntry, {"username": "   "})

        with self.assertRaises(ValueError):
            schemas.validate_model(schemas.AccountIdentity, {"user_id": "", "current_username": "nasa"})

    def test_clean_fallback_when_pydantic_missing(self):
        orig_import = builtins.__import__

        def _no_pydantic(name, globals=None, locals=None, fromlist=(), level=0):
            if name == "pydantic" or name.startswith("pydantic."):
                raise ImportError("mocked missing pydantic")
            return orig_import(name, globals, locals, fromlist, level)

        with mock.patch.object(builtins, "__import__", side_effect=_no_pydantic):
            reloaded = importlib.reload(schemas)
            self.assertFalse(reloaded.PYDANTIC_AVAILABLE)
            cfg = reloaded.validate_model(
                reloaded.WatchlistConfig,
                {"accounts": [{"username": "fallback_user", "tags": ["weekly"]}]},
            )
            dumped = reloaded.model_to_dict(cfg)
            self.assertEqual(dumped["accounts"][0]["username"], "fallback_user")
            self.assertEqual(dumped["defaults"]["content_types"], ["posts", "reels"])

        # Restore pydantic-backed module for remaining test suite
        importlib.reload(schemas)
        self.assertTrue(schemas.PYDANTIC_AVAILABLE)


if __name__ == "__main__":
    unittest.main(verbosity=2)
