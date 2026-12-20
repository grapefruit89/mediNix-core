"""Shared helpers for HTTP API provisioning."""

from __future__ import annotations

import json
import logging
import os
import re
import sys
import urllib.error
import urllib.request
from typing import Any, Mapping, MutableMapping, Optional

logger = logging.getLogger(__name__)

_APIKEY_XML = re.compile(r"<ApiKey>([^<]+)</ApiKey>", re.IGNORECASE)
_APIKEY_INI = re.compile(
    r"^\s*(?:api_key|nzb_key|ApiKey)\s*=\s*([a-zA-Z0-9]+)",
    re.MULTILINE | re.IGNORECASE,
)


def _env_flag(name: str) -> bool:
    return os.environ.get(name, "0").strip().lower() in ("1", "true", "yes", "on")


def is_dry_run() -> bool:
    return _env_flag("ARR_PROVISION_DRY_RUN")


def prune_enabled() -> bool:
    return _env_flag("ARR_PROVISION_PRUNE")


def _http_attempts() -> int:
    try:
        value = int(os.environ.get("ARR_PROVISION_HTTP_ATTEMPTS", "3"))
    except ValueError:
        return 3
    return max(1, min(value, 5))


def read_key_file(path: str) -> Optional[str]:
    """Read plain-text (32 hex), KEY=val, INI, or *arr config.xml."""
    try:
        with open(path, encoding="utf-8") as handle:
            content = handle.read().strip()
    except OSError:
        return None

    if not content:
        return None

    # 1. XML-Check (*arr config.xml)
    match_xml = _APIKEY_XML.search(content)
    if match_xml:
        return match_xml.group(1).strip() or None

    # 2. INI / Env-Check (sabnzbd.ini oder KEY=value irgendwo in der Datei)
    match_ini = _APIKEY_INI.search(content)
    if match_ini:
        return match_ini.group(1).strip() or None

    # 3. Fallback: Reiner Plaintext-Key (z.B. aus systemd-creds)
    first_line = content.splitlines()[0].strip()
    if len(first_line) >= 20 and first_line.isalnum():
        return first_line

    return None


def http_json(
    method: str,
    url: str,
    *,
    headers: Optional[MutableMapping[str, str]] = None,
    body: Any = None,
    timeout: float = 30.0,
) -> tuple[int, Any]:
    method_upper = method.upper()
    if method_upper not in ("GET", "HEAD", "OPTIONS") and is_dry_run():
        # Never place query strings or payloads in logs during plan mode.
        logger.info("[plan] %s %s", method_upper, url.split("?", 1)[0])
        return 200, {"dryRun": True}

    payload = None
    hdrs: MutableMapping[str, str] = {"Accept": "application/json"}
    if headers:
        hdrs.update(headers)
    if body is not None:
        payload = json.dumps(body).encode("utf-8")
        hdrs.setdefault("Content-Type", "application/json")

    attempts = _http_attempts()
    for attempt in range(attempts):
        request = urllib.request.Request(url, data=payload, headers=hdrs, method=method)
        try:
            with urllib.request.urlopen(request, timeout=timeout) as response:
                raw = response.read().decode("utf-8")
                return response.status, json.loads(raw) if raw else None
        except urllib.error.HTTPError as exc:
            if exc.code >= 500 and attempt < attempts - 1:
                continue
            return exc.code, {"error": "HTTP request failed (details suppressed)"}
        except (urllib.error.URLError, TimeoutError, OSError):
            if attempt < attempts - 1:
                continue
            return 503, {"error": "HTTP transport failed after bounded retries (details suppressed)"}

    return 503, {"error": "HTTP transport failed after bounded retries (details suppressed)"}


def arr_api_base(host: str, port: int, api_version: str) -> str:
    return f"http://{host}:{port}/api/{api_version}"


def title_case_service(name: str) -> str:
    return name[:1].upper() + name[1:] if name else name
