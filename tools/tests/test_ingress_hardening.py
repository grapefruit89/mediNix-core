#!/usr/bin/env python3
import hashlib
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
            # K-02 (#225): Admin-Sperre darf nicht still verschwinden/invertieren.
            (self.caddy.replace("path /api/admin/*", "path /api/*"), self.pocket),
            (self.caddy.replace("not remote_ip private_ranges", "remote_ip private_ranges"), self.pocket),
            (self.caddy.replace("respond @admin-outside 403", ""), self.pocket),
            # K-04 (#225): unsichere Callback-URLs bleiben verboten.
            (self.caddy, self.pocket.replace("ALLOW_INSECURE_CALLBACK_URLS = false", "ALLOW_INSECURE_CALLBACK_URLS = true")),
        ]
        for c, p in muts:
            self.assertTrue(ih.validate(c, p))
class TestRest212Pins(unittest.TestCase):
    """#212/#168: gepinnte Defaults statt geerbter Upstream-Werte."""
    @classmethod
    def setUpClass(cls):
        root = Path(__file__).resolve().parents[2]
        cls.oauth = (root / "5-medinix-core/51-access/517-oauth2-proxy.nix").read_text()
        cls.acme = (root / "5-medinix-core/51-access/514-acme.nix").read_text()
        cls.blocky = (root / "5-medinix-core/51-access/515-blocky.nix").read_text()
        cls.core_sec = (root / "5-medinix-core/52-security/520-core-security.nix").read_text()
    def test_oauth_pins(self):
        for needle in ("emailDomains", "email.domains = oa.emailDomains",
                       "trustedProxyIP", "127.0.0.1",
                       'code-challenge-method = "S256"'):
            self.assertIn(needle, self.oauth)
    def test_acme_pins(self):
        for needle in ("validMinDays = 30", 'renewInterval = "daily"',
                       'renewIntervalFailed = "1h"', "alert-ntfy@%p.service"):
            self.assertIn(needle, self.acme)
    def test_blocky_phishing_snapshot(self):
        snap = Path(__file__).resolve().parents[2] / "5-medinix-core/51-access/phishing-army-extended.txt"
        data = snap.read_bytes()
        self.assertEqual(len(data), 3193801)
        self.assertEqual(hashlib.sha256(data).hexdigest(), "42074b92af2618fb224bd3fa32f19605b53428c25542ed4467ee635e5069de59")
        self.assertIn(b"Phishing Army", data[:400])
        self.assertIn("phishingList = ./phishing-army-extended.txt;", self.blocky)
        self.assertNotIn("url = \"https://phishing.army/download/phishing_army_blocklist_extended.txt\";", self.blocky)
        self.assertIn("kein Laufzeit-", self.blocky)
    def test_core_security_2611(self):
        self.assertNotIn("boot.initrd.systemd.enable = true", self.core_sec)
        self.assertIn('"ssh-mldsa44-ed25519"', self.core_sec)
if __name__ == "__main__":
    unittest.main(verbosity=2)
