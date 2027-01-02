#!/usr/bin/env python3
"""Negativtests zu tools/checks/ingress_reste.py (#205/#234)."""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "checks"))
import ingress_reste as ir


class TestIngressReste(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.args = list(ir.load())

    def mutated(self, index, old, new):
        args = list(self.args)
        self.assertIn(old, args[index], f"Mutation greift nicht: {old!r}")
        args[index] = args[index].replace(old, new, 1)
        return args

    def test_repo_green(self):
        self.assertEqual(ir.validate(*self.args), [])

    def test_mutations_red(self):
        cases = [
            self.mutated(0, 'accessGroupOf name m == "public"', 'accessGroupOf name m == "stream"'),
            self.mutated(0, "not remote_ip private_ranges", "remote_ip private_ranges"),
            self.mutated(0, "admin unix//run/caddy/admin.sock", "admin 0.0.0.0:2019"),
            self.mutated(0, "persist_config off", "persist_config on"),
            self.mutated(1, 'default = [ "127.0.0.1:53" ]', 'default = [ "0.0.0.0:53" ]'),
            self.mutated(1, "listenAddresses must not be a wildcard", "wildcard ok"),
            self.mutated(2, 'lib.hasPrefix "https://" oa.oidcIssuerUrl', 'lib.hasPrefix "http://" oa.oidcIssuerUrl'),
            self.mutated(2, "511-caddy.nix#_1-access", "511-caddy.nix"),
            self.mutated(4, "ALLOW_INSECURE_CALLBACK_URLS = false", "ALLOW_INSECURE_CALLBACK_URLS = true"),
        ]
        for args in cases:
            self.assertTrue(ir.validate(*args))
        # Callback-Drift + unbekannte accessGroup ueber nix_texts
        args = list(self.args)
        args[5] = dict(args[5], **{"x.nix": 'cb = "http://evil.test/oauth2/callback";'})
        self.assertTrue(ir.validate(*args))
        args = list(self.args)
        args[5] = dict(args[5], **{"x.nix": 'accessGroup = "wan-offen";'})
        self.assertTrue(ir.validate(*args))
        # localhost-Callback bleibt erlaubt
        args = list(self.args)
        args[5] = dict(args[5], **{"x.nix": 'cb = "http://localhost:8080/oauth2/callback";'})
        self.assertEqual(ir.validate(*args), [])


if __name__ == "__main__":
    unittest.main()
