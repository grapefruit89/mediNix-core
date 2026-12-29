#!/usr/bin/env python3
"""Negative/positive tests for tools/checks/bearer_token_gate.py (#252).

The negative fixtures reproduce the pre-#252 shapes (Nix interpolation of
the token into a store script, token in curl argv) with a fake token and
must be flagged; the sanctioned credential + ``--config -`` shape and the
public local default must stay green.
"""

from __future__ import annotations

import importlib.util
import re
import unittest
from pathlib import Path

GATE = Path(__file__).resolve().parents[1] / "checks" / "bearer_token_gate.py"
spec = importlib.util.spec_from_file_location("bearer_token_gate", GATE)
gate = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gate)

FAKE = "fake-token-do-not-use-252"


class TestBearerTokenGate(unittest.TestCase):
    def names(self, text: str) -> list[str]:
        return [name for _, name, _ in gate.scan_text(text)]

    def test_negative_nix_interpolation_old_582_shape(self) -> None:
        old = (
            "curl -fsS -X POST -G "
            '-H ${lib.escapeShellArg "Authorization: Bearer ${shOpt.token}"} '
            "--data-urlencode \"success=$success\""
        )
        self.assertIn("bearer-nix-interpolation", self.names(old))
        self.assertIn("bearer-curl-argv-header", self.names(old))

    def test_negative_literal_token(self) -> None:
        self.assertIn(
            "bearer-literal-token",
            self.names(f'header = "Authorization: Bearer {FAKE}"'),
        )

    def test_negative_shell_variable_in_argv(self) -> None:
        # Even a runtime variable leaks via /proc/<pid>/cmdline.
        self.assertIn(
            "bearer-curl-argv-header",
            self.names('curl -H "Authorization: Bearer $token" https://example.invalid'),
        )
        self.assertIn(
            "bearer-curl-argv-oauth2",
            self.names('curl --oauth2-bearer "$token" https://example.invalid'),
        )

    def test_positive_credential_via_curl_config_stdin(self) -> None:
        new = (
            'token="$(cat "$CREDENTIALS_DIRECTORY/gatus-storage-token")"\n'
            "printf 'header = \"Authorization: Bearer %s\"\\n' \"$token\" "
            "| curl --config - -fsS -X POST -G "
            '--data-urlencode "success=$success" '
            '"http://127.0.0.1:5820/api/v1/endpoints/storage_x/external"'
        )
        self.assertEqual([], gate.scan_text(new))

    def test_positive_public_default_assignment(self) -> None:
        # The asserted public local default is not a bearer header literal.
        self.assertEqual([], gate.scan_text('token="mediNix-dashboard-local"'))

    def test_repo_tree_is_green(self) -> None:
        root = Path(__file__).resolve().parents[2]
        hits = gate.scan_root(root)
        self.assertEqual([], [(str(p), n, name) for p, n, name, _ in hits])


class TestStorageTokenCharset(unittest.TestCase):
    """582 charset guard: base64 padding accepted, quote injection rejected."""

    def test_charset_from_582(self) -> None:
        root = Path(__file__).resolve().parents[2]
        src = (root / "5-medinix-core/58-observability/582-gatus.nix").read_text()
        match = re.search(r"\[\!([^\]]+)\]", src)
        self.assertIsNotNone(match)
        allowed = re.compile(rf"^[{match.group(1)}]+$")
        # Standard base64 (openssl rand -base64) incl. padding must pass,
        # otherwise the push is silently skipped (review #258).
        self.assertRegex("abcDEF123+/==", allowed)
        self.assertRegex("mediNix-dashboard-local", allowed)
        for bad in ('abc"def', "abc'def", "abc def", "abc;rm", "abc$(id)", ""):
            self.assertNotRegex(bad, allowed)


if __name__ == "__main__":
    unittest.main()
