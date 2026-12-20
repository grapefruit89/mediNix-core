"""Canary-Secret-Leak-Test: Key darf nicht in argv, Umgebung oder Logs landen."""

import http.server
import os
import subprocess
import sys
import tempfile
import threading
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CANARY = "canary1234567890abcdefghij"


class _Handler(http.server.BaseHTTPRequestHandler):
    seen = threading.Event()
    release = threading.Event()
    received_key = ""

    def do_GET(self) -> None:
        self.__class__.received_key = self.headers.get("X-Api-Key", "")
        self.__class__.seen.set()
        self.__class__.release.wait(5)
        body = b'{"version": "test"}'
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args) -> None:
        return


class SecretLeakCanaryTest(unittest.TestCase):
    def test_key_not_in_child_argv_environ_or_logs(self) -> None:
        _Handler.seen.clear()
        _Handler.release.clear()
        _Handler.received_key = ""
        with tempfile.NamedTemporaryFile("w+", delete=False) as tf:
            tf.write(CANARY + "\n")
            tf.flush()
            key_path = tf.name
        server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), _Handler)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        proc = None
        try:
            env = os.environ.copy()
            env.update(
                {
                    "PYTHONPATH": str(ROOT),
                    "ARR_PROVISION_HTTP_ATTEMPTS": "1",
                    "SYNC_SONARR": "1",
                    "SYNC_RADARR": "0",
                    "SYNC_PROWLARR": "0",
                    "SYNC_SABNZBD": "0",
                    "ARR_HOST": "127.0.0.1",
                    "SONARR_HOST": "127.0.0.1",
                    "SONARR_PORT": str(server.server_port),
                    "SONARR_KEY_FILE": key_path,
                }
            )
            proc = subprocess.Popen(
                [sys.executable, "-m", "arr_provision", "keys", "--no-preflight"],
                cwd=str(ROOT),
                env=env,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
            )
            self.assertTrue(_Handler.seen.wait(8), "child hat die API nicht erreicht")
            cmdline = Path(f"/proc/{proc.pid}/cmdline").read_bytes()
            environ = Path(f"/proc/{proc.pid}/environ").read_bytes()
            self.assertNotIn(CANARY.encode(), cmdline)
            self.assertNotIn(CANARY.encode(), environ)
            self.assertEqual(_Handler.received_key, CANARY)
            _Handler.release.set()
            out, err = proc.communicate(timeout=10)
            self.assertEqual(proc.returncode, 0, err)
            self.assertNotIn(CANARY, out)
            self.assertNotIn(CANARY, err)
        finally:
            _Handler.release.set()
            if proc is not None and proc.poll() is None:
                proc.kill()
                proc.wait(timeout=5)
            server.shutdown()
            server.server_close()
            Path(key_path).unlink(missing_ok=True)


if __name__ == "__main__":
    unittest.main()
