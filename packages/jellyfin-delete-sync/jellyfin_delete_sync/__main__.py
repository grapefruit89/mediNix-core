"""HTTP entrypoint: loopback webhook receiver for Jellyfin ItemDeleted.

Config via environment (URLs, host-agnostic) and systemd credentials
(CREDENTIALS_DIRECTORY: webhook-secret, radarr-api-key, sonarr-api-key,
seerr-api-key). No secrets in argv, env values, or logs.
"""

from __future__ import annotations

import hmac
import json
import logging
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from .core import PayloadError, Targets, handle_payload

log = logging.getLogger("jellyfin-delete-sync")


def _credential(name: str) -> str:
    cred_dir = os.environ.get("CREDENTIALS_DIRECTORY", "")
    if not cred_dir:
        return ""
    path = Path(cred_dir) / name
    try:
        return path.read_text(encoding="utf-8").strip()
    except OSError:
        return ""


def load_targets() -> Targets:
    return Targets(
        radarr_url=os.environ.get("RADARR_URL", "").rstrip("/"),
        radarr_key=_credential("radarr-api-key"),
        sonarr_url=os.environ.get("SONARR_URL", "").rstrip("/"),
        sonarr_key=_credential("sonarr-api-key"),
        seerr_url=os.environ.get("SEERR_URL", "").rstrip("/"),
        seerr_key=_credential("seerr-api-key"),
    )


def make_handler(secret: str, targets: Targets):
    class Handler(BaseHTTPRequestHandler):
        def log_message(self, fmt, *args):  # keep journal clean, no payloads
            log.info("%s %s", self.command, self.path)

        def do_GET(self):
            if self.path == "/health":
                self._reply(200, {"ok": True})
            else:
                self._reply(404, {"ok": False})

        def do_POST(self):
            provided = self.headers.get("X-Medinix-Secret", "") or self.headers.get(
                "Authorization", ""
            ).removeprefix("Bearer ")
            if not secret or not hmac.compare_digest(provided, secret):
                log.warning("webhook rejected: bad or missing secret")
                self._reply(401, {"ok": False})
                return
            try:
                length = int(self.headers.get("Content-Length") or 0)
            except ValueError:
                length = 0
            if length <= 0 or length > 1_000_000:
                self._reply(400, {"ok": False, "error": "bad length"})
                return
            try:
                payload = json.loads(self.rfile.read(length))
                done = handle_payload(payload, targets)
            except PayloadError as exc:
                log.warning("webhook rejected: %s", exc)
                self._reply(400, {"ok": False, "error": str(exc)})
                return
            except json.JSONDecodeError:
                self._reply(400, {"ok": False, "error": "invalid json"})
                return
            except Exception:
                log.exception("webhook processing failed")
                self._reply(500, {"ok": False, "error": "internal error"})
                return
            self._reply(200, {"ok": True, "cleaned": done})

        def _reply(self, status: int, body: dict):
            data = json.dumps(body).encode()
            self.send_response(status)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

    return Handler


def main() -> int:
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    secret = _credential("webhook-secret")
    if not secret:
        log.error("webhook-secret credential missing; refusing to start (fail closed)")
        return 1
    host = os.environ.get("LISTEN_HOST", "127.0.0.1")
    port = int(os.environ.get("LISTEN_PORT", "5790"))
    server = ThreadingHTTPServer((host, port), make_handler(secret, load_targets()))
    log.info("listening on %s:%s", host, port)
    server.serve_forever()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
