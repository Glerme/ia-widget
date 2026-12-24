import importlib.util
import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

SCRIPT_PATH = Path(__file__).resolve().parent.parent / "package" / "contents" / "scripts" / "collect_usage.py"
spec = importlib.util.spec_from_file_location("collect_usage", SCRIPT_PATH)
cu = importlib.util.module_from_spec(spec)
assert spec and spec.loader
spec.loader.exec_module(cu)


class CollectorUnitTests(unittest.TestCase):
    def test_iso_to_epoch_and_elapsed(self):
        ep = cu.iso_to_epoch("2026-12-25T16:00:00+00:00")
        self.assertIsInstance(ep, int)
        # Halfway through a 5h window
        half = cu.compute_elapsed_pct(ep, 18000, now=ep - 9000)
        self.assertEqual(half, 50.0)
        # Already reset
        self.assertEqual(cu.compute_elapsed_pct(ep, 18000, now=ep + 10), 100.0)

    def test_format_plan_label(self):
        self.assertEqual(cu.format_plan_label("default_claude_max_5x"), "Max 5x")
        self.assertEqual(cu.format_plan_label("plus"), "Plus")
        self.assertEqual(cu.format_plan_label("pro"), "Pro")

    def test_collect_claude_parses_usage(self):
        with tempfile.TemporaryDirectory() as td:
            td_path = Path(td)
            (td_path / ".credentials.json").write_text(
                json.dumps({"claudeAiOauth": {"accessToken": "sk-ant-test", "subscriptionType": "pro"}}),
                encoding="utf-8",
            )
            fake_body = {
                "five_hour": {"utilization": 22.5, "resets_at": "2026-12-24T22:00:00Z"},
                "seven_day": {"utilization": 85.0, "resets_at": "2026-12-27T16:00:00Z"},
                "seven_day_opus": {"utilization": 40.0, "resets_at": "2026-12-27T16:00:00Z"},
                "extra_usage": {"is_enabled": True, "used_credits": 350, "monthly_limit": 1000, "utilization": 35.0},
            }
            with mock.patch.dict(cu.os.environ, {"CLAUDE_CONFIG_DIR": td}), \
                 mock.patch.object(cu, "HOME", td_path), \
                 mock.patch.object(cu, "find_binary", return_value=None), \
                 mock.patch.object(cu, "http_get_json", return_value=(200, fake_body, {})):
                res = cu.collect_claude(allow_refresh=False)

            self.assertEqual(res["status"], "ok")
            self.assertEqual(res["plan"], "Pro")
            self.assertEqual(len(res["windows"]), 2)
            self.assertEqual(res["windows"][0]["usedPercent"], 22.5)
            self.assertEqual(res["windows"][1]["usedPercent"], 85.0)
            self.assertEqual(len(res["modelBreakdown"]), 1)
            self.assertEqual(res["extraUsage"]["usedUsd"], 3.5)

    def test_collect_codex_parses_wham_usage(self):
        with tempfile.TemporaryDirectory() as td:
            td_path = Path(td)
            codex_dir = td_path / ".codex"
            codex_dir.mkdir()
            (codex_dir / "auth.json").write_text(
                json.dumps({"tokens": {"access_token": "tok", "account_id": "acc1"}}),
                encoding="utf-8",
            )
            fake_body = {
                "email": "dev@example.com",
                "plan_type": "plus",
                "rate_limit": {
                    "primary_window": {"used_percent": 100, "limit_window_seconds": 18000, "reset_at": 1798152510},
                    "secondary_window": {"used_percent": 83, "limit_window_seconds": 604800, "reset_at": 1798486211},
                },
                "model_usage": {"gpt-6-astra": {"available": False, "available_at": "2026-12-24T22:48:30Z"}},
            }
            with mock.patch.object(cu, "HOME", td_path), \
                 mock.patch.object(cu, "find_binary", return_value=None), \
                 mock.patch.object(cu, "http_get_json", return_value=(200, fake_body, {})):
                res = cu.collect_codex()

            self.assertEqual(res["status"], "ok")
            self.assertEqual(res["plan"], "Plus")
            self.assertEqual(res["account"], "dev@example.com")
            self.assertEqual(res["windows"][0]["usedPercent"], 100.0)
            self.assertEqual(res["windows"][1]["usedPercent"], 83.0)
            self.assertEqual(len(res["details"]), 1)

    def test_collect_gemini_parses_agy_json(self):
        fake_stdout = json.dumps(
            {
                "command": {
                    "name": "usage",
                    "data": {
                        "groups": [
                            {
                                "name": "Gemini Models",
                                "description": "Models within this group: Gemini Neon, Gemini Carbon",
                                "buckets": [
                                    {"id": "gemini-weekly", "window": "weekly", "remaining_fraction": 0.25, "reset_time": "2026-12-27T11:55:12Z"},
                                    {"id": "gemini-5h", "window": "5h", "remaining_fraction": 0.80, "reset_time": "2026-12-24T23:30:26Z"},
                                ],
                            },
                            {
                                "name": "Claude and GPT models",
                                "description": "Models within this group: Claude Opus 5.5",
                                "buckets": [
                                    {"id": "3p-weekly", "window": "weekly", "remaining_fraction": 1.0},
                                    {"id": "3p-5h", "window": "5h", "remaining_fraction": 1.0},
                                ],
                            },
                        ]
                    },
                }
            }
        )
        fake_proc = mock.Mock(returncode=0, stdout=fake_stdout, stderr="")
        with mock.patch.object(cu, "find_binary", return_value="/usr/local/bin/agy"), \
             mock.patch.object(cu.subprocess, "run", return_value=fake_proc):
            res = cu.collect_gemini_antigravity()

        self.assertEqual(res["status"], "ok")
        self.assertEqual(len(res["groups"]), 2)
        self.assertEqual(res["windows"][0]["label"], "5h")
        self.assertEqual(res["windows"][0]["usedPercent"], 20.0)
        self.assertEqual(res["windows"][1]["label"], "Semanal")
        self.assertEqual(res["windows"][1]["usedPercent"], 75.0)
        self.assertEqual(res["groups"][0]["models"], ["Gemini Neon", "Gemini Carbon"])

    def test_collect_ollama_parses_tags_and_ps(self):
        def fake_http(url, **kwargs):
            if url.endswith("/api/tags"):
                return 200, {"models": [{"name": "qwen3.5:4b", "size": 3300000000, "details": {"parameter_size": "4B", "quantization_level": "Q4_K_M"}}]}, {}
            if url.endswith("/api/ps"):
                return 200, {"models": [{"name": "qwen3.5:4b", "size": 3300000000, "size_vram": 3300000000}]}, {}
            if url.endswith("/api/version"):
                return 200, {"version": "0.6.2"}, {}
            return 404, {}, {}

        with mock.patch.object(cu, "find_binary", return_value="/usr/local/bin/ollama"), \
             mock.patch.object(cu, "http_get_json", side_effect=fake_http):
            res = cu.collect_ollama("http://127.0.0.1:11434")

        self.assertEqual(res["status"], "ok")
        self.assertTrue(res["ollama"]["online"])
        self.assertEqual(res["ollama"]["modelCount"], 1)
        self.assertEqual(res["ollama"]["runningCount"], 1)
        self.assertEqual(res["version"], "0.6.2")


if __name__ == "__main__":
    unittest.main()
