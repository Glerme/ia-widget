#!/usr/bin/env python3
"""Unified local & cloud LLM usage collector for AI Usage Hub (KDE Plasma 6).

Collects real-time quota windows (5h / weekly), reset timestamps, model
breakdowns, local activity stats, and running Ollama models in parallel.
Outputs a single JSON document to stdout. Never prints credentials or tokens.
"""

from __future__ import annotations

import argparse
import base64
import concurrent.futures
import json
import os
import shutil
import sqlite3
import subprocess
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

HOME = Path.home()
CACHE_DIR = HOME / ".cache" / "ia-widget"
CACHE_FILE = CACHE_DIR / "latest.json"
HISTORY_FILE = CACHE_DIR / "history.json"
REFRESH_STAMP_FILE = CACHE_DIR / "claude_refresh.stamp"

FIVE_HOURS_SEC = 5 * 3600
SEVEN_DAYS_SEC = 7 * 86400
HISTORY_MAX_AGE_SEC = 7 * 86400
HISTORY_MIN_INTERVAL_SEC = 10 * 60


def now_ts() -> float:
    return time.time()


def iso_to_epoch(value: str | None) -> int | None:
    if not value or not isinstance(value, str):
        return None
    try:
        cleaned = value.strip()
        if cleaned.endswith("Z"):
            cleaned = cleaned[:-1] + "+00:00"
        dt = datetime.fromisoformat(cleaned)
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return int(dt.timestamp())
    except Exception:
        return None


def compute_elapsed_pct(reset_epoch: int | None, window_seconds: int, now: float | None = None) -> float | None:
    """Return elapsed percentage (0..100) of a rolling/fixed window from reset_at."""
    if reset_epoch is None or window_seconds <= 0:
        return None
    current = now if now is not None else now_ts()
    remaining = reset_epoch - current
    if remaining <= 0:
        return 100.0
    elapsed = window_seconds - remaining
    if elapsed < 0:
        return 0.0
    return round(min(100.0, max(0.0, (elapsed / window_seconds) * 100.0)), 1)


def http_get_json(url: str, headers: dict[str, str] | None = None, timeout: float = 10.0) -> tuple[int, Any, dict[str, str]]:
    req = urllib.request.Request(url, headers=headers or {}, method="GET")
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            raw = resp.read().decode("utf-8", errors="replace")
            resp_headers = {k.lower(): v for k, v in resp.headers.items()}
            try:
                body = json.loads(raw) if raw.strip() else {}
            except json.JSONDecodeError:
                body = {"raw": raw[:300]}
            return resp.status, body, resp_headers
    except urllib.error.HTTPError as exc:
        resp_headers = {k.lower(): v for k, v in exc.headers.items()} if exc.headers else {}
        try:
            raw = exc.read().decode("utf-8", errors="replace")
            body = json.loads(raw) if raw.strip() else {}
        except Exception:
            body = {}
        return exc.code, body, resp_headers
    except Exception as exc:
        return 0, {"error": str(exc)}, {}


def find_binary(name: str, extra_paths: list[Path] | None = None) -> str | None:
    found = shutil.which(name)
    if found:
        return found
    candidates = [
        HOME / ".local" / "bin" / name,
        HOME / ".gemini" / "antigravity-cli" / "bin" / name,
        Path("/usr/local/bin") / name,
        Path("/usr/bin") / name,
    ]
    if extra_paths:
        candidates.extend(extra_paths)
    for path in candidates:
        if path.is_file() and os.access(path, os.X_OK):
            return str(path)
    return None


def decode_jwt_payload(token: str) -> dict[str, Any]:
    """Decode unverified JWT payload solely to read non-secret display metadata (email/plan)."""
    try:
        parts = token.split(".")
        if len(parts) < 2:
            return {}
        payload_b64 = parts[1]
        payload_b64 += "=" * (-len(payload_b64) % 4)
        decoded = base64.urlsafe_b64decode(payload_b64.encode("ascii"))
        data = json.loads(decoded.decode("utf-8"))
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}


def format_plan_label(raw: str | None) -> str:
    if not raw:
        return ""
    lower = raw.strip().lower()
    mapping = {
        "pro": "Pro",
        "plus": "Plus",
        "max": "Max",
        "team": "Team",
        "enterprise": "Enterprise",
        "free": "Free",
        "default_claude_max_5x": "Max 5x",
        "default_claude_max_20x": "Max 20x",
        "default_claude_pro": "Pro",
    }
    if lower in mapping:
        return mapping[lower]
    if "max_20x" in lower:
        return "Max 20x"
    if "max_5x" in lower:
        return "Max 5x"
    if "max" in lower:
        return "Max"
    if "pro" in lower:
        return "Pro"
    if "plus" in lower:
        return "Plus"
    return raw.replace("_", " ").title()


def make_window(
    window_id: str,
    label: str,
    used_percent: float | None,
    window_seconds: int,
    reset_epoch: int | None,
    group: str = "",
) -> dict[str, Any]:
    clamped = None if used_percent is None else round(min(100.0, max(0.0, float(used_percent))), 1)
    remaining = None if clamped is None else round(100.0 - clamped, 1)
    return {
        "id": window_id,
        "label": label,
        "group": group,
        "usedPercent": clamped,
        "remainingPercent": remaining,
        "windowSeconds": window_seconds,
        "resetAt": reset_epoch,
        "elapsedPercent": compute_elapsed_pct(reset_epoch, window_seconds),
    }


def run_claude_silent_refresh() -> bool:
    """Attempt a throttled silent OAuth refresh (max once every 10 minutes)."""
    try:
        CACHE_DIR.mkdir(parents=True, exist_ok=True)
        if REFRESH_STAMP_FILE.exists():
            age = now_ts() - REFRESH_STAMP_FILE.stat().st_mtime
            if age < 600:
                return False
        REFRESH_STAMP_FILE.write_text(str(int(now_ts())), encoding="utf-8")
        script_path = Path(__file__).with_name("claude_silent_refresh.sh")
        if script_path.exists():
            subprocess.run(["sh", str(script_path)], timeout=18, check=False)
            return True
    except Exception:
        pass
    return False


def collect_claude(allow_refresh: bool = True) -> dict[str, Any]:
    claude_dir = Path(os.environ.get("CLAUDE_CONFIG_DIR", str(HOME / ".claude")))
    creds_path = claude_dir / ".credentials.json"
    claude_json_path = HOME / ".claude.json"
    binary = find_binary("claude")

    provider: dict[str, Any] = {
        "id": "claude",
        "name": "Claude",
        "kind": "quota",
        "icon": "claude",
        "accent": "#D97757",
        "installed": bool(binary or creds_path.exists()),
        "connected": False,
        "status": "offline",
        "plan": "",
        "account": "",
        "version": "",
        "error": "",
        "errorType": "",
        "windows": [],
        "groups": [],
        "modelBreakdown": [],
        "extraUsage": None,
        "details": [],
    }

    if claude_json_path.exists():
        try:
            meta = json.loads(claude_json_path.read_text(encoding="utf-8"))
            oa = meta.get("oauthAccount") or {}
            provider["account"] = oa.get("emailAddress") or ""
        except Exception:
            pass

    if not creds_path.exists():
        provider["status"] = "disconnected" if provider["installed"] else "not_installed"
        return provider

    def read_claude_creds() -> tuple[str, str]:
        try:
            data = json.loads(creds_path.read_text(encoding="utf-8"))
            oauth = data.get("claudeAiOauth") or {}
            token = oauth.get("accessToken") or ""
            plan = oauth.get("subscriptionType") or oauth.get("rateLimitTier") or ""
            return str(token).strip(), format_plan_label(plan)
        except Exception:
            return "", ""

    token, plan = read_claude_creds()
    provider["plan"] = plan
    if not token:
        provider["status"] = "disconnected"
        provider["error"] = "Token OAuth não encontrado"
        provider["errorType"] = "auth"
        return provider

    provider["connected"] = True
    headers = {
        "Authorization": f"Bearer {token}",
        "anthropic-beta": "oauth-2025-04-20",
        "Content-Type": "application/json",
        "User-Agent": "ia-widget/1.0",
    }
    code, body, resp_headers = http_get_json("https://api.anthropic.com/api/oauth/usage", headers=headers, timeout=12.0)

    if code == 401 and allow_refresh and run_claude_silent_refresh():
        token, plan = read_claude_creds()
        if plan:
            provider["plan"] = plan
        if token:
            headers["Authorization"] = f"Bearer {token}"
            code, body, resp_headers = http_get_json("https://api.anthropic.com/api/oauth/usage", headers=headers, timeout=12.0)

    if code != 200 or not isinstance(body, dict):
        provider["status"] = "error"
        if code == 401:
            provider["error"] = "Sessão expirada — abra o Claude CLI"
            provider["errorType"] = "auth"
        elif code == 429:
            retry_after = resp_headers.get("retry-after", "")
            provider["error"] = f"Limite de consultas (429){' · aguarde ' + retry_after + 's' if retry_after else ''}"
            provider["errorType"] = "rate_limit"
        elif code == 0:
            provider["error"] = "Sem conexão com api.anthropic.com"
            provider["errorType"] = "network"
        else:
            provider["error"] = f"Erro HTTP {code}"
            provider["errorType"] = "http"
        return provider

    provider["status"] = "ok"
    five_h = body.get("five_hour") or {}
    seven_d = body.get("seven_day") or {}

    windows = [
        make_window(
            "session_5h",
            "5h",
            five_h.get("utilization"),
            FIVE_HOURS_SEC,
            iso_to_epoch(five_h.get("resets_at")),
        ),
        make_window(
            "weekly_7d",
            "Semanal",
            seven_d.get("utilization"),
            SEVEN_DAYS_SEC,
            iso_to_epoch(seven_d.get("resets_at")),
        ),
    ]
    provider["windows"] = windows

    # Per-model weekly breakdown (dynamic keys like seven_day_opus, seven_day_sonnet)
    known_model_labels = {
        "seven_day_opus": "Opus (7d)",
        "seven_day_sonnet": "Sonnet (7d)",
        "seven_day_oauth_apps": "Apps OAuth (7d)",
        "seven_day_cowork": "Cowork (7d)",
    }
    models = []
    for key, label in known_model_labels.items():
        val = body.get(key)
        if isinstance(val, dict) and val.get("utilization") is not None:
            models.append(
                {
                    "name": label,
                    "usedPercent": round(float(val["utilization"]), 1),
                    "resetAt": iso_to_epoch(val.get("resets_at")),
                }
            )
    provider["modelBreakdown"] = models

    extra = body.get("extra_usage")
    if isinstance(extra, dict) and extra.get("is_enabled"):
        used_cents = float(extra.get("used_credits") or 0)
        limit_cents = float(extra.get("monthly_limit") or 0)
        provider["extraUsage"] = {
            "enabled": True,
            "usedUsd": round(used_cents / 100.0, 2),
            "limitUsd": round(limit_cents / 100.0, 2),
            "usedPercent": round(float(extra.get("utilization") or 0), 1),
        }

    if binary:
        try:
            proc = subprocess.run([binary, "--version"], capture_output=True, text=True, timeout=2.0, check=False)
            ver = (proc.stdout or proc.stderr or "").strip().splitlines()
            if ver:
                provider["version"] = ver[0].split()[0]
        except Exception:
            pass

    return provider


def collect_codex() -> dict[str, Any]:
    codex_dir = HOME / ".codex"
    auth_path = codex_dir / "auth.json"
    binary = find_binary("codex")

    provider: dict[str, Any] = {
        "id": "codex",
        "name": "Codex",
        "kind": "quota",
        "icon": "codex",
        "accent": "#10A37F",
        "installed": bool(binary or auth_path.exists()),
        "connected": False,
        "status": "offline",
        "plan": "",
        "account": "",
        "version": "",
        "error": "",
        "errorType": "",
        "windows": [],
        "groups": [],
        "modelBreakdown": [],
        "extraUsage": None,
        "details": [],
    }

    version_path = codex_dir / "version.json"
    if version_path.exists():
        try:
            vdata = json.loads(version_path.read_text(encoding="utf-8"))
            provider["version"] = str(vdata.get("latest_version") or vdata.get("version") or "")
        except Exception:
            pass

    if not auth_path.exists():
        provider["status"] = "disconnected" if provider["installed"] else "not_installed"
        return provider

    try:
        auth = json.loads(auth_path.read_text(encoding="utf-8"))
        tokens = auth.get("tokens") or {}
        access_token = str(tokens.get("access_token") or "").strip()
        account_id = str(tokens.get("account_id") or "").strip()
        id_token = str(tokens.get("id_token") or "").strip()
    except Exception:
        provider["status"] = "error"
        provider["error"] = "Falha ao ler ~/.codex/auth.json"
        provider["errorType"] = "auth"
        return provider

    if id_token:
        claims = decode_jwt_payload(id_token)
        provider["account"] = claims.get("email") or ""
        auth_claims = claims.get("https://api.openai.com/auth") or {}
        if isinstance(auth_claims, dict) and auth_claims.get("chatgpt_plan_type"):
            provider["plan"] = format_plan_label(auth_claims.get("chatgpt_plan_type"))

    if not access_token:
        provider["status"] = "disconnected"
        provider["error"] = "Token do Codex não encontrado"
        provider["errorType"] = "auth"
        return provider

    provider["connected"] = True
    headers = {
        "Authorization": f"Bearer {access_token}",
        "User-Agent": "codex-cli",
        "Accept": "application/json",
    }
    if account_id:
        headers["ChatGPT-Account-Id"] = account_id

    code, body, _ = http_get_json("https://chatgpt.com/backend-api/wham/usage", headers=headers, timeout=12.0)
    if code != 200 or not isinstance(body, dict):
        provider["status"] = "error"
        if code in (401, 403):
            provider["error"] = "Sessão expirada — execute codex login"
            provider["errorType"] = "auth"
        elif code == 429:
            provider["error"] = "Limite de consultas (429)"
            provider["errorType"] = "rate_limit"
        elif code == 0:
            provider["error"] = "Sem conexão com chatgpt.com"
            provider["errorType"] = "network"
        else:
            provider["error"] = f"Erro HTTP {code}"
            provider["errorType"] = "http"
        return provider

    provider["status"] = "ok"
    if body.get("email"):
        provider["account"] = body["email"]
    if body.get("plan_type"):
        provider["plan"] = format_plan_label(body["plan_type"])

    rate = body.get("rate_limit") or {}
    primary = rate.get("primary_window") or {}
    secondary = rate.get("secondary_window") or {}

    windows = []
    if primary:
        win_sec = int(primary.get("limit_window_seconds") or FIVE_HOURS_SEC)
        reset_at = primary.get("reset_at")
        if not reset_at and primary.get("reset_after_seconds"):
            reset_at = int(now_ts() + int(primary["reset_after_seconds"]))
        label = f"{win_sec // 3600}h" if win_sec < 86400 else "Sessão"
        windows.append(make_window("session_5h", label, primary.get("used_percent"), win_sec, int(reset_at) if reset_at else None))

    if secondary:
        win_sec = int(secondary.get("limit_window_seconds") or SEVEN_DAYS_SEC)
        reset_at = secondary.get("reset_at")
        if not reset_at and secondary.get("reset_after_seconds"):
            reset_at = int(now_ts() + int(secondary["reset_after_seconds"]))
        windows.append(make_window("weekly_7d", "Semanal", secondary.get("used_percent"), win_sec, int(reset_at) if reset_at else None))

    provider["windows"] = windows

    # Optional model-specific cooldowns & credits
    details = []
    model_usage = body.get("model_usage") or {}
    if isinstance(model_usage, dict):
        for model_name, info in model_usage.items():
            if not isinstance(info, dict):
                continue
            avail = info.get("available")
            avail_at = iso_to_epoch(info.get("available_at"))
            if avail is False:
                details.append(
                    {
                        "label": model_name,
                        "value": "Em cooldown",
                        "resetAt": avail_at,
                        "tone": "warning",
                    }
                )
    credits = body.get("credits") or {}
    if isinstance(credits, dict) and (credits.get("has_credits") or credits.get("unlimited")):
        val = "Ilimitado" if credits.get("unlimited") else f"${credits.get('balance', '0')}"
        details.append({"label": "Créditos extras", "value": val, "tone": "neutral"})

    provider["details"] = details
    return provider


def collect_gemini_antigravity() -> dict[str, Any]:
    agy_bin = find_binary("agy")
    token_file = HOME / ".gemini" / "antigravity-cli" / "antigravity-oauth-token"

    provider: dict[str, Any] = {
        "id": "gemini",
        "name": "Gemini",
        "subtitle": "Antigravity",
        "kind": "quota",
        "icon": "gemini",
        "accent": "#4285F4",
        "installed": bool(agy_bin or token_file.exists()),
        "connected": False,
        "status": "offline",
        "plan": "Antigravity",
        "account": "",
        "version": "",
        "error": "",
        "errorType": "",
        "windows": [],
        "groups": [],
        "modelBreakdown": [],
        "extraUsage": None,
        "details": [],
    }

    if token_file.exists():
        try:
            tdata = json.loads(token_file.read_text(encoding="utf-8"))
            provider["account"] = tdata.get("id_token_email") or ""
            provider["connected"] = True
        except Exception:
            pass

    if not agy_bin:
        provider["status"] = "not_installed"
        return provider

    try:
        proc = subprocess.run(
            [agy_bin, "usage", "--json"],
            capture_output=True,
            text=True,
            timeout=15.0,
            check=False,
        )
    except subprocess.TimeoutExpired:
        provider["status"] = "error"
        provider["error"] = "Tempo esgotado ao consultar agy usage"
        provider["errorType"] = "network"
        return provider
    except Exception as exc:
        provider["status"] = "error"
        provider["error"] = str(exc)
        provider["errorType"] = "http"
        return provider

    if proc.returncode != 0 or not proc.stdout.strip():
        provider["status"] = "error"
        provider["error"] = (proc.stderr or "Falha ao executar agy usage").strip()[:140]
        provider["errorType"] = "auth" if "login" in provider["error"].lower() else "http"
        return provider

    try:
        payload = json.loads(proc.stdout)
    except json.JSONDecodeError:
        provider["status"] = "error"
        provider["error"] = "Resposta JSON inválida do agy usage"
        provider["errorType"] = "http"
        return provider

    cmd_data = ((payload.get("command") or {}).get("data")) or {}
    raw_groups = cmd_data.get("groups") or []
    if not raw_groups:
        provider["status"] = "error"
        provider["error"] = "Nenhum dado de cota retornado"
        provider["errorType"] = "http"
        return provider

    provider["connected"] = True
    provider["status"] = "ok"

    parsed_groups = []
    primary_windows = []

    for idx, grp in enumerate(raw_groups):
        grp_name = grp.get("name") or f"Grupo {idx + 1}"
        grp_desc = grp.get("description") or ""
        models_list = []
        if ":" in grp_desc:
            models_list = [m.strip() for m in grp_desc.split(":", 1)[1].split(",") if m.strip()]

        buckets = grp.get("buckets") or []
        win_5h = None
        win_wk = None
        for b in buckets:
            rem_frac = b.get("remaining_fraction")
            used_pct = None if rem_frac is None else round((1.0 - float(rem_frac)) * 100.0, 1)
            reset_ep = iso_to_epoch(b.get("reset_time"))
            win_type = (b.get("window") or "").lower()
            if win_type == "5h":
                win_5h = make_window(b.get("id") or "5h", "5h", used_pct, FIVE_HOURS_SEC, reset_ep, group=grp_name)
            elif win_type == "weekly":
                win_wk = make_window(b.get("id") or "weekly", "Semanal", used_pct, SEVEN_DAYS_SEC, reset_ep, group=grp_name)

        grp_windows = [w for w in (win_5h, win_wk) if w is not None]
        parsed_groups.append(
            {
                "name": grp_name,
                "models": models_list,
                "windows": grp_windows,
            }
        )
        if idx == 0:
            primary_windows = grp_windows

    provider["groups"] = parsed_groups
    provider["windows"] = primary_windows
    return provider


def collect_opencode() -> dict[str, Any]:
    binary = find_binary("opencode")
    db_path = HOME / ".local" / "share" / "opencode" / "opencode.db"
    cfg_path = HOME / ".config" / "opencode" / "opencode.json"

    provider: dict[str, Any] = {
        "id": "opencode",
        "name": "OpenCode",
        "kind": "activity",
        "icon": "opencode",
        "accent": "#6366F1",
        "installed": bool(binary or db_path.exists()),
        "connected": False,
        "status": "offline",
        "plan": "Local CLI",
        "account": "",
        "version": "",
        "error": "",
        "errorType": "",
        "windows": [],
        "groups": [],
        "modelBreakdown": [],
        "extraUsage": None,
        "details": [],
        "activity": {
            "sessions5h": 0,
            "tokens5h": 0,
            "cost5h": 0.0,
            "sessions7d": 0,
            "prompts7d": 0,
            "steps7d": 0,
            "tokens7d": 0,
            "inputTokens7d": 0,
            "outputTokens7d": 0,
            "reasoningTokens7d": 0,
            "cacheRead7d": 0,
            "cost7d": 0.0,
            "activeDays7d": 0,
            "streak": 0,
            "models": [],
            "configuredProviders": [],
        },
    }

    if not provider["installed"]:
        provider["status"] = "not_installed"
        return provider

    if cfg_path.exists():
        try:
            cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
            provs = cfg.get("provider") or {}
            if isinstance(provs, dict):
                provider["activity"]["configuredProviders"] = list(provs.keys())
        except Exception:
            pass

    now_ms = int(now_ts() * 1000)
    cut_5h = now_ms - (FIVE_HOURS_SEC * 1000)
    cut_7d = now_ms - (SEVEN_DAYS_SEC * 1000)

    got_data = False
    if db_path.exists():
        try:
            conn = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True, timeout=2.0)
            try:
                row_5h = conn.execute(
                    """
                    SELECT COUNT(*),
                           COALESCE(SUM(tokens_input + tokens_output + tokens_reasoning + tokens_cache_read + tokens_cache_write), 0),
                           COALESCE(SUM(cost), 0)
                    FROM session_v2
                    WHERE time_updated >= ?
                    """,
                    (cut_5h,),
                ).fetchone()
                if row_5h:
                    provider["activity"]["sessions5h"] = int(row_5h[0] or 0)
                    provider["activity"]["tokens5h"] = int(row_5h[1] or 0)
                    provider["activity"]["cost5h"] = round(float(row_5h[2] or 0.0), 4)

                row_7d = conn.execute(
                    """
                    SELECT COUNT(*),
                           COALESCE(SUM(tokens_input), 0),
                           COALESCE(SUM(tokens_output), 0),
                           COALESCE(SUM(tokens_reasoning), 0),
                           COALESCE(SUM(tokens_cache_read), 0),
                           COALESCE(SUM(cost), 0)
                    FROM session_v2
                    WHERE time_updated >= ?
                    """,
                    (cut_7d,),
                ).fetchone()
                if row_7d:
                    inp, outp, reas, cread = int(row_7d[1] or 0), int(row_7d[2] or 0), int(row_7d[3] or 0), int(row_7d[4] or 0)
                    provider["activity"]["sessions7d"] = int(row_7d[0] or 0)
                    provider["activity"]["inputTokens7d"] = inp
                    provider["activity"]["outputTokens7d"] = outp
                    provider["activity"]["reasoningTokens7d"] = reas
                    provider["activity"]["cacheRead7d"] = cread
                    provider["activity"]["tokens7d"] = inp + outp + reas + cread
                    provider["activity"]["cost7d"] = round(float(row_7d[5] or 0.0), 4)
                got_data = True
            finally:
                conn.close()
        except Exception:
            pass

    if binary:
        try:
            proc = subprocess.run(
                [binary, "stats", "--json", "--days", "7", "--models", "--cost"],
                capture_output=True,
                text=True,
                timeout=8.0,
                check=False,
            )
            if proc.returncode == 0 and proc.stdout.strip():
                stats = json.loads(proc.stdout)
                tok = stats.get("tokens") or {}
                cache = tok.get("cache") or {}
                inp = int(tok.get("input") or 0)
                outp = int(tok.get("output") or 0)
                reas = int(tok.get("reasoning") or 0)
                cread = int(cache.get("read") or 0)
                cwrite = int(cache.get("write") or 0)

                provider["activity"]["sessions7d"] = int(stats.get("sessions") or provider["activity"]["sessions7d"])
                provider["activity"]["prompts7d"] = int(stats.get("prompts") or 0)
                provider["activity"]["steps7d"] = int(stats.get("steps") or 0)
                provider["activity"]["inputTokens7d"] = inp
                provider["activity"]["outputTokens7d"] = outp
                provider["activity"]["reasoningTokens7d"] = reas
                provider["activity"]["cacheRead7d"] = cread
                provider["activity"]["tokens7d"] = inp + outp + reas + cread + cwrite
                provider["activity"]["cost7d"] = round(float(stats.get("cost") or 0.0), 4)
                provider["activity"]["activeDays7d"] = int(stats.get("activeDays") or 0)
                provider["activity"]["streak"] = int(stats.get("streak") or 0)

                models_out = []
                for entry in stats.get("models") or []:
                    m = entry.get("model") or {}
                    mtok = entry.get("tokens") or {}
                    mcache = mtok.get("cache") or {}
                    total_m = (
                        int(mtok.get("input") or 0)
                        + int(mtok.get("output") or 0)
                        + int(mtok.get("reasoning") or 0)
                        + int(mcache.get("read") or 0)
                        + int(mcache.get("write") or 0)
                    )
                    models_out.append(
                        {
                            "name": m.get("id") or "desconhecido",
                            "provider": m.get("providerID") or "",
                            "steps": int(entry.get("steps") or 0),
                            "tokens": total_m,
                            "cost": round(float(entry.get("cost") or 0.0), 4),
                        }
                    )
                models_out.sort(key=lambda x: x["tokens"], reverse=True)
                provider["activity"]["models"] = models_out[:8]
                got_data = True
        except Exception:
            pass

    provider["connected"] = got_data
    provider["status"] = "ok" if got_data else "offline"
    return provider


def collect_ollama(base_url: str = "http://127.0.0.1:11434") -> dict[str, Any]:
    binary = find_binary("ollama")
    base_url = (base_url or os.environ.get("OLLAMA_HOST") or "http://127.0.0.1:11434").rstrip("/")
    if not base_url.startswith(("http://", "https://")):
        base_url = "http://" + base_url

    provider: dict[str, Any] = {
        "id": "ollama",
        "name": "Ollama",
        "kind": "local",
        "icon": "ollama",
        "accent": "#0EA5E9",
        "installed": bool(binary or (HOME / ".ollama").exists()),
        "connected": False,
        "status": "offline",
        "plan": "Local",
        "account": base_url.replace("http://", "").replace("https://", ""),
        "version": "",
        "error": "",
        "errorType": "",
        "windows": [],
        "groups": [],
        "modelBreakdown": [],
        "extraUsage": None,
        "details": [],
        "ollama": {
            "online": False,
            "modelCount": 0,
            "runningCount": 0,
            "totalDiskBytes": 0,
            "totalVramBytes": 0,
            "runningModels": [],
            "installedModels": [],
        },
    }

    if not provider["installed"]:
        provider["status"] = "not_installed"
        return provider

    code_tags, tags_body, _ = http_get_json(f"{base_url}/api/tags", timeout=3.0)
    if code_tags != 200 or not isinstance(tags_body, dict):
        provider["status"] = "offline"
        provider["error"] = "Serviço Ollama parado"
        provider["errorType"] = "offline"
        return provider

    provider["connected"] = True
    provider["status"] = "ok"
    provider["ollama"]["online"] = True

    code_ver, ver_body, _ = http_get_json(f"{base_url}/api/version", timeout=2.0)
    if code_ver == 200 and isinstance(ver_body, dict):
        provider["version"] = str(ver_body.get("version") or "")

    installed = []
    total_disk = 0
    for m in tags_body.get("models") or []:
        size = int(m.get("size") or 0)
        total_disk += size
        det = m.get("details") or {}
        installed.append(
            {
                "name": m.get("name") or m.get("model") or "",
                "sizeBytes": size,
                "paramSize": det.get("parameter_size") or "",
                "quantization": det.get("quantization_level") or "",
                "family": det.get("family") or "",
            }
        )
    installed.sort(key=lambda x: x["sizeBytes"], reverse=True)
    provider["ollama"]["installedModels"] = installed
    provider["ollama"]["modelCount"] = len(installed)
    provider["ollama"]["totalDiskBytes"] = total_disk

    code_ps, ps_body, _ = http_get_json(f"{base_url}/api/ps", timeout=3.0)
    running = []
    total_vram = 0
    if code_ps == 200 and isinstance(ps_body, dict):
        for m in ps_body.get("models") or []:
            vram = int(m.get("size_vram") or 0)
            size = int(m.get("size") or 0)
            total_vram += vram
            running.append(
                {
                    "name": m.get("name") or m.get("model") or "",
                    "sizeBytes": size,
                    "vramBytes": vram,
                    "expiresAt": iso_to_epoch(m.get("expires_at")),
                    "contextLength": int(m.get("context_length") or 0),
                }
            )
    provider["ollama"]["runningModels"] = running
    provider["ollama"]["runningCount"] = len(running)
    provider["ollama"]["totalVramBytes"] = total_vram
    return provider


def collect_cursor() -> dict[str, Any]:
    binary = find_binary("cursor")
    db_path = HOME / ".config" / "Cursor" / "User" / "globalStorage" / "state.vscdb"

    provider: dict[str, Any] = {
        "id": "cursor",
        "name": "Cursor",
        "kind": "status",
        "icon": "cursor",
        "accent": "#8B5CF6",
        "installed": bool(binary or db_path.exists()),
        "connected": False,
        "status": "disconnected",
        "plan": "",
        "account": "",
        "version": "",
        "error": "",
        "errorType": "",
        "windows": [],
        "groups": [],
        "modelBreakdown": [],
        "extraUsage": None,
        "details": [],
    }

    if not provider["installed"]:
        provider["status"] = "not_installed"
        return provider

    if db_path.exists():
        try:
            conn = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True, timeout=1.5)
            try:
                rows = dict(
                    conn.execute(
                        "SELECT key, value FROM ItemTable WHERE key IN ('cursorAuth/cachedEmail', 'cursorAuth/stripeMembershipType')"
                    ).fetchall()
                )
                email = (rows.get("cursorAuth/cachedEmail") or "").strip().strip('"')
                plan = (rows.get("cursorAuth/stripeMembershipType") or "").strip().strip('"')
                if email:
                    provider["account"] = email
                    provider["plan"] = format_plan_label(plan) if plan else "Conectado"
                    provider["connected"] = True
                    provider["status"] = "ok"
            finally:
                conn.close()
        except Exception:
            pass

    return provider


def update_history(providers: list[dict[str, Any]], timestamp: float) -> dict[str, list[dict[str, Any]]]:
    """Append compact usage samples (max 1 every 10 min per provider, 7d rolling window)."""
    history: dict[str, list[dict[str, Any]]] = {}
    try:
        CACHE_DIR.mkdir(parents=True, exist_ok=True)
        if HISTORY_FILE.exists():
            raw = json.loads(HISTORY_FILE.read_text(encoding="utf-8"))
            if isinstance(raw, dict):
                history = raw
    except Exception:
        history = {}

    cutoff = int(timestamp - HISTORY_MAX_AGE_SEC)
    changed = False

    for p in providers:
        if p.get("kind") != "quota" or p.get("status") != "ok":
            continue
        pid = p["id"]
        wins = p.get("windows") or []
        s5 = next((w.get("usedPercent") for w in wins if "5h" in (w.get("id") or "") or w.get("label") == "5h"), None)
        s7 = next((w.get("usedPercent") for w in wins if "week" in (w.get("id") or "") or w.get("label") == "Semanal"), None)
        if s5 is None and s7 is None:
            continue

        samples = [s for s in history.get(pid, []) if isinstance(s, dict) and int(s.get("t", 0)) >= cutoff]
        should_add = True
        if samples:
            last = samples[-1]
            dt = timestamp - float(last.get("t", 0))
            if dt < HISTORY_MIN_INTERVAL_SEC and last.get("s") == s5 and last.get("w") == s7:
                should_add = False
        if should_add:
            samples.append({"t": int(timestamp), "s": s5 if s5 is not None else 0, "w": s7 if s7 is not None else 0})
            changed = True
        history[pid] = samples[-1200:]

    if changed:
        try:
            tmp = HISTORY_FILE.with_suffix(".tmp")
            tmp.write_text(json.dumps(history, separators=(",", ":")), encoding="utf-8")
            tmp.replace(HISTORY_FILE)
        except Exception:
            pass

    return history


def merge_cached_on_error(providers: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Keep last known quota numbers marked stale if a transient network/429 error occurs."""
    if not CACHE_FILE.exists():
        return providers
    try:
        prev = json.loads(CACHE_FILE.read_text(encoding="utf-8"))
        prev_map = {p["id"]: p for p in prev.get("providers", []) if isinstance(p, dict) and p.get("id")}
    except Exception:
        return providers

    for p in providers:
        if p.get("status") == "error" and p.get("errorType") in ("network", "rate_limit"):
            old = prev_map.get(p["id"])
            if old and old.get("status") == "ok" and old.get("windows"):
                p["windows"] = old["windows"]
                p["groups"] = old.get("groups", [])
                p["modelBreakdown"] = old.get("modelBreakdown", [])
                p["stale"] = True
    return providers


def collect_all(ollama_url: str = "http://127.0.0.1:11434", allow_refresh: bool = True, write_cache: bool = True) -> dict[str, Any]:
    started = now_ts()
    tasks = {
        "claude": lambda: collect_claude(allow_refresh=allow_refresh),
        "codex": collect_codex,
        "gemini": collect_gemini_antigravity,
        "opencode": collect_opencode,
        "ollama": lambda: collect_ollama(ollama_url),
        "cursor": collect_cursor,
    }
    order = ["claude", "codex", "gemini", "opencode", "ollama", "cursor"]
    results: dict[str, dict[str, Any]] = {}

    with concurrent.futures.ThreadPoolExecutor(max_workers=len(tasks)) as pool:
        future_map = {pool.submit(fn): key for key, fn in tasks.items()}
        for fut in concurrent.futures.as_completed(future_map):
            key = future_map[fut]
            try:
                results[key] = fut.result()
            except Exception as exc:
                results[key] = {
                    "id": key,
                    "name": key.title(),
                    "kind": "quota",
                    "icon": key,
                    "accent": "#64748B",
                    "installed": True,
                    "connected": False,
                    "status": "error",
                    "error": str(exc),
                    "errorType": "internal",
                    "windows": [],
                    "groups": [],
                }

    ordered = [results[k] for k in order if k in results]
    ordered = merge_cached_on_error(ordered)
    ts = now_ts()
    history = update_history(ordered, ts) if write_cache else {}

    for p in ordered:
        p["history"] = history.get(p["id"], [])

    payload = {
        "schemaVersion": 1,
        "fetchedAt": int(ts),
        "durationMs": int((ts - started) * 1000),
        "providers": ordered,
    }

    if write_cache:
        try:
            CACHE_DIR.mkdir(parents=True, exist_ok=True)
            tmp = CACHE_FILE.with_suffix(".tmp")
            tmp.write_text(json.dumps(payload, ensure_ascii=False), encoding="utf-8")
            tmp.replace(CACHE_FILE)
        except Exception:
            pass

    return payload


def main() -> int:
    parser = argparse.ArgumentParser(description="Collect LLM usage for AI Usage Hub KDE Plasma widget")
    parser.add_argument("--ollama-url", default="http://127.0.0.1:11434")
    parser.add_argument("--cached", action="store_true", help="Print last cached payload immediately if available")
    parser.add_argument("--no-refresh", action="store_true", help="Disable silent OAuth refresh attempts")
    args = parser.parse_args()

    if args.cached:
        if CACHE_FILE.exists():
            try:
                sys.stdout.write(CACHE_FILE.read_text(encoding="utf-8"))
                return 0
            except Exception:
                pass
        sys.stdout.write(json.dumps({"schemaVersion": 1, "fetchedAt": 0, "providers": []}))
        return 0

    data = collect_all(ollama_url=args.ollama_url, allow_refresh=not args.no_refresh, write_cache=True)
    sys.stdout.write(json.dumps(data, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
