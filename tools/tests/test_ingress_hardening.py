#!/usr/bin/env python3
import sys
import unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "checks"))
import ingress_hardening as ih
class TestIngress(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.caddy = ih.CADDY.read_text(); cls.pocket = ih.POCKET.read_text()
    def test_repo_green(self):
        self.assertEqual(ih.validate(self.caddy, self.pocket), [])
    def test_mutations_red(self):
        muts = [
            (self.caddy.replace("handle_errors", "handle_x"), self.pocket),
            (self.caddy.replace("persist_config off", ""), self.pocket),
            (self.caddy.replace("request>headers>Referer delete", ""), self.pocket),
            (self.caddy, self.pocket.replace('ALLOW_USER_SIGNUPS = "disabled"', 'ALLOW_USER_SIGNUPS = "open"')),
            (self.caddy, self.pocket.replace("DISABLE_RATE_LIMITING = false", "DISABLE_RATE_LIMITING = true")),
            (self.caddy, self.pocket.replace('healthPath = "/healthz"', 'healthPath = "/"')),
        ]
        for c, p in muts:
            self.assertTrue(ih.validate(c, p))
if __name__ == "__main__":
    unittest.main(verbosity=2)
