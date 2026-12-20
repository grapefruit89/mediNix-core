import io
import json
import os
import tempfile
import unittest
import urllib.error
from pathlib import Path
from unittest.mock import patch

from arr_provision.common import arr_api_base, http_json, read_key_file, title_case_service


class CommonHelpersTest(unittest.TestCase):
    def test_arr_api_base(self) -> None:
        self.assertEqual(arr_api_base("127.0.0.1", 5003, "v3"), "http://127.0.0.1:5003/api/v3")

    def test_title_case_service(self) -> None:
        self.assertEqual(title_case_service("sonarr"), "Sonarr")

    def test_read_key_file_missing(self) -> None:
        self.assertIsNone(read_key_file("/definitely/missing/key"))

    def test_read_key_file_xml(self) -> None:
        with tempfile.NamedTemporaryFile("w+", delete=False) as tf:
            tf.write("<Config>\n  <ApiKey>1234567890abcdef1234567890abcdef</ApiKey>\n</Config>")
            tf.flush()
            path = tf.name
        try:
            self.assertEqual(read_key_file(path), "1234567890abcdef1234567890abcdef")
        finally:
            Path(path).unlink(missing_ok=True)

    def test_read_key_file_ini_with_sections(self) -> None:
        with tempfile.NamedTemporaryFile("w+", delete=False) as tf:
            tf.write("[misc]\nport = 5390\napi_key = a1b2c3d4e5f678901234567890abcdef\nnzb_key = z9y8x7w6\n")
            tf.flush()
            path = tf.name
        try:
            self.assertEqual(read_key_file(path), "a1b2c3d4e5f678901234567890abcdef")
        finally:
            Path(path).unlink(missing_ok=True)

    def test_read_key_file_env_style(self) -> None:
        with tempfile.NamedTemporaryFile("w+", delete=False) as tf:
            tf.write("API_KEY=envkey1234567890abcdef1234567890\n")
            tf.flush()
            path = tf.name
        try:
            self.assertEqual(read_key_file(path), "envkey1234567890abcdef1234567890")
        finally:
            Path(path).unlink(missing_ok=True)

    def test_read_key_file_plaintext(self) -> None:
        with tempfile.NamedTemporaryFile("w+", delete=False) as tf:
            tf.write("32charplaintoken1234567890abcdef\n")
            tf.flush()
            path = tf.name
        try:
            self.assertEqual(read_key_file(path), "32charplaintoken1234567890abcdef")
        finally:
            Path(path).unlink(missing_ok=True)

    def test_read_key_file_empty(self) -> None:
        with tempfile.NamedTemporaryFile("w+", delete=False) as tf:
            tf.write("   \n")
            tf.flush()
            path = tf.name
        try:
            self.assertIsNone(read_key_file(path))
        finally:
            Path(path).unlink(missing_ok=True)


class _FakeResponse:
    status = 200

    def __init__(self, payload: bytes = b'{"ok": true}') -> None:
        self._payload = payload

    def read(self) -> bytes:
        return self._payload

    def __enter__(self):
        return self

    def __exit__(self, *args):
        return False


class HttpJsonRetryDryRunTest(unittest.TestCase):
    def _env(self, **extra: str):
        base = {
            "ARR_PROVISION_HTTP_ATTEMPTS": "3",
            "ARR_PROVISION_DRY_RUN": "0",
            "ARR_PROVISION_PRUNE": "0",
        }
        base.update(extra)
        return patch.dict(os.environ, base, clear=False)

    @patch("arr_provision.common.urllib.request.urlopen")
    def test_retries_5xx_then_succeeds(self, mock_open) -> None:
        err = urllib.error.HTTPError("http://x", 503, "busy", {}, None)
        mock_open.side_effect = [err, err, _FakeResponse()]
        with self._env():
            status, body = http_json("GET", "http://x/api")
        self.assertEqual(status, 200)
        self.assertEqual(body, {"ok": True})
        self.assertEqual(mock_open.call_count, 3)

    @patch("arr_provision.common.urllib.request.urlopen")
    def test_4xx_is_not_retried(self, mock_open) -> None:
        mock_open.side_effect = urllib.error.HTTPError("http://x", 404, "no", {}, None)
        with self._env():
            status, _ = http_json("GET", "http://x/api")
        self.assertEqual(status, 404)
        self.assertEqual(mock_open.call_count, 1)

    @patch("arr_provision.common.urllib.request.urlopen")
    def test_transport_error_is_bounded(self, mock_open) -> None:
        mock_open.side_effect = urllib.error.URLError("down")
        with self._env():
            status, _ = http_json("GET", "http://x/api")
        self.assertEqual(status, 503)
        self.assertEqual(mock_open.call_count, 3)

    @patch("arr_provision.common.urllib.request.urlopen")
    def test_dry_run_skips_mutating_network(self, mock_open) -> None:
        with self._env(ARR_PROVISION_DRY_RUN="1"):
            status, body = http_json("POST", "http://x/api", body={"a": 1})
        self.assertEqual(status, 200)
        self.assertEqual(body, {"dryRun": True})
        mock_open.assert_not_called()

    def test_contract_helpers_importable(self) -> None:
        self.assertEqual(json.loads('{"ok": true}')["ok"], True)


if __name__ == "__main__":
    unittest.main()