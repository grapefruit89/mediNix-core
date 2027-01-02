#!/usr/bin/env python3
import hashlib
import re
import sys
from datetime import date
import unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "checks"))
import ingress_hardening as ih
class TestIngress(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.caddy = ih.caddy_source(); cls.pocket = ih.POCKET.read_text()
        cls.deploy = ih.DEPLOY.read_text()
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
            (self.caddy.replace("unauthenticatedPathsOf n m) != [ ]", "vhostBypassPathsOf n m) != [ ]"), self.pocket),
            (self.caddy.replace("handle_response @unauth", "handle_response @x"), self.pocket),
            (self.caddy.replace("redir * /oauth2/sign_in?rd={scheme}://{host}{uri} 302", "redir * /x"), self.pocket),
            (self.caddy.replace("request>headers>X-Emby-Token delete", ""), self.pocket),
            (self.caddy.replace("header_up X-Forwarded-Uri {uri}", ""), self.pocket),
            (self.caddy.replace("${stripAuthHeaders}\n                reverse_proxy ${ing.auth.forwardAuthUpstream}", "reverse_proxy ${ing.auth.forwardAuthUpstream}"), self.pocket),
            (self.caddy.replace("${tlsDirective}\n            ${baselineHeaders}\n            respond", "${tlsDirective}\n            respond"), self.pocket),
            (self.caddy.replace("port = m.port or null;", "port = null;"), self.pocket),
            (self.caddy.replace('lib.mkIf (cfg.hostIntegration.firewall == "managed")', 'lib.mkIf (!useGlobal && cfg.hostIntegration.firewall == "managed")'), self.pocket),
            (self.caddy.replace('ing.mode != "standalone" || !config.services.caddy.enable', 'true'), self.pocket),
            # K-02 (#225): Admin-Sperre darf nicht still verschwinden/invertieren.
            (self.caddy.replace("path /api/admin/*", "path /api/*"), self.pocket),
            (self.caddy.replace("not remote_ip private_ranges", "remote_ip private_ranges"), self.pocket),
            (self.caddy.replace("respond @admin-outside 403", ""), self.pocket),
            # K-04 (#225): unsichere Callback-URLs bleiben verboten.
            (self.caddy, self.pocket.replace("ALLOW_INSECURE_CALLBACK_URLS = false", "ALLOW_INSECURE_CALLBACK_URLS = true")),
            # K-02 strukturell: Bedingung aufweichen / Sperre hinter Proxy schieben.
            (self.caddy.replace('(!isLocal && accessGroupOf name m == "idp")', '(accessGroupOf name m == "idp")'), self.pocket),
            (self.caddy.replace("${adminBlock}", "").replace("reverse_proxy ${upstream}", "reverse_proxy ${upstream}\n              ${adminBlock}"), self.pocket),
            # K-03: APP_URL-Issuer darf nicht auf pocketid driften.
            (self.caddy, self.pocket.replace("https://pocket-id.${cfg.host.domain}", "https://pocketid.${cfg.host.domain}")),
        ]
        for c, p in muts:
            self.assertTrue(ih.validate(c, p))
    def test_reload_mutations_red(self):
        self.assertEqual(ih.validate_reload(self.deploy), [])
        for mutated in (
            self.deploy.replace("elif /run/current-system/sw/bin/systemctl is-active --quiet caddy.service; then\n      exec /run/current-system/sw/bin/systemctl reload caddy.service", ""),
            self.deploy.replace("exit 1\n    fi", "true\n    fi"),
        ):
            self.assertTrue(ih.validate_reload(mutated))
class TestRest212Pins(unittest.TestCase):
    """#212/#168: gepinnte Defaults statt geerbter Upstream-Werte."""
    @classmethod
    def setUpClass(cls):
        root = Path(__file__).resolve().parents[2]
        cls.oauth = (root / "5-medinix-core/51-access/517-oauth2-proxy.nix").read_text()
        cls.policies = (root / "5-medinix-core/50-foundation/503-policies.nix").read_text()
        cls.factory = (root / "5-medinix-core/lib/service-factory.nix").read_text()
        cls.acme = (root / "5-medinix-core/51-access/514-acme.nix").read_text()
        cls.blocky = (root / "5-medinix-core/51-access/515-blocky.nix").read_text()
        cls.core_sec = (root / "5-medinix-core/52-security/520-core-security.nix").read_text()
    def test_oauth_pins(self):
        for needle in ("emailDomains", "email.domains = oa.emailDomains",
                       "trustedProxyIP", "127.0.0.1",
                       'code-challenge-method = "S256"',
                       "client-secret-file = \"%d/client-secret\"",
                       "cookie-secret-file = \"%d/cookie-secret\""):
            self.assertIn(needle, self.oauth)
    # #234: structural pins beyond substring presence. The eval-level pins
    # (rendered unit, UPG identity, %d paths) live in the flake check
    # mediNix-oauth2-proxy-upg; these guard the module contract that eval
    # fixtures do not see (exact trust list, hardening single source).
    def test_oauth_trusted_proxy_exact(self):
        block = self.oauth.split("trustedProxyIP = [", 1)[1].split("];", 1)[0]
        entries = [ln.strip().strip('",') for ln in block.splitlines() if ln.strip()]
        self.assertEqual(entries, ["127.0.0.1", "::1/128"])
    def test_oauth_uds_only_listener(self):
        self.assertIn('httpAddress = "unix://${sockPath}";', self.oauth)
        self.assertIn('transport = "uds";', self.oauth)
        self.assertIn('RuntimeDirectoryMode = "0770";', self.oauth)
        self.assertIn('StateDirectoryMode = "0700";', self.oauth)
        self.assertIn('RestartSec = "2s";', self.oauth)
    def test_oauth_https_issuer_no_http_exception(self):
        self.assertIn('lib.hasPrefix "https://" oa.oidcIssuerUrl', self.oauth)
        self.assertNotIn('lib.hasPrefix "http://" oa.oidcIssuerUrl', self.oauth)
        self.assertIn("oa.emailDomains != [ ]", self.oauth)
    def test_oauth_hardening_single_source(self):
        # 517 applies the 503 `network` profile via the factory (like 512),
        # sectioned like 511; it must not hand-mirror profile fields again.
        for needle in ('profile = "network";', "hardeningOnly = true;",
                       "sectioned = true;", "ownsAccount = false;",
                       "hardening.carrier.serviceConfig",
                       "hardening.security.serviceConfig",
                       "hardening.maintenance.serviceConfig",
                       'hardeningProfile = "network";'):
            self.assertIn(needle, self.oauth)
        for key in ("ProtectSystem", "ProtectHome", "PrivateTmp",
                    "NoNewPrivileges", "SocketBindDeny", "RestrictFileSystems"):
            self.assertNotIn(f"serviceConfig.{key}", self.oauth)
        oauth_code = "\n".join(
            ln for ln in self.oauth.splitlines() if not ln.lstrip().startswith("#")
        )
        self.assertNotIn("CAP_NET_BIND_SERVICE", oauth_code)
        # Deliberate tightenings over the profile stay pinned in extraConfig.
        for needle in ('UMask = "0007";', 'CapabilityBoundingSet = [ "" ];',
                       'AmbientCapabilities = [ "" ];', "PrivateUsers = false;"):
            self.assertIn(needle, self.oauth)
        # The profile itself still carries the sandbox fields 517 relies on.
        network = self.policies.split("network =", 1)[1].split("client =", 1)[0]
        for needle in ("RestrictFileSystems", "networkPolicy.confined"):
            self.assertIn(needle, network)
        base = self.policies.split("base = {", 1)[1].split("dotnet =", 1)[0]
        for needle in ('ProtectSystem = "strict";', "ProtectHome = true;",
                       "PrivateTmp = true;", "NoNewPrivileges = true;"):
            self.assertIn(needle, base)
        # UDS bind ban is derived by the factory from transport = "uds".
        self.assertIn('SocketBindDeny = [ "any" ];', self.factory)
        # Auth proxy keeps the ingress/auth OOM class, not the +200 default.
        self.assertIn("oauth2-proxy = mkLimits {", self.policies)
    def test_oauth_credentials_sealed_only(self):
        self.assertIn("LoadCredentialEncrypted", self.oauth)
        self.assertIn("lib.optional (oa.clientSecretCredential != null)", self.oauth)
        self.assertIn("lib.optional (oa.cookieSecretCredential != null)", self.oauth)
        self.assertNotIn("clientSecretFile =", self.oauth)
        self.assertNotIn("secretFile =", self.oauth)
    def test_acme_pins(self):
        for needle in ("validMinDays = 30", 'renewInterval = "daily"',
                       'renewIntervalFailed = "1h"', "alert-ntfy@%p.service"):
            self.assertIn(needle, self.acme)
    # #168: denylist pin/fallback gate. Pure checker so mutations can be
    # fed in as negative tests (hash drift, moving tag, stale snapshot).
    @staticmethod
    def _denylist_errors(blocky, data, today):
        errs = []
        if "@" + "latest" in blocky:
            errs.append("moving latest tag")
        pins = re.findall(r'hageziPin = "([0-9a-f]{40})";', blocky)
        if len(pins) != 1:
            errs.append("hageziPin not exactly one 40-hex commit")
        section = blocky.split("defaultDenylists = {", 1)[1].split("effectiveDenylists", 1)[0]
        urls = re.findall(r'"(https://[^"]+)"', section)
        expect = ["wildcard/tif.mini.txt", "wildcard/fake.txt", "wildcard/light.txt"]
        if len(urls) != 3 or sorted(u.rsplit("/", 2)[-2] + "/" + u.rsplit("/", 1)[-1] for u in urls) != sorted(expect):
            errs.append("default denylist URL set drifted")
        for u in urls:
            if not u.startswith("https://cdn.jsdelivr.net/gh/hagezi/dns-blocklists@${hageziPin}/"):
                errs.append(f"unpinned denylist URL {u}")
        for needle in ("GPL-3.0", "https://phishing.army/license/", "CC BY-NC 4.0",
                       'strategy = "fast";', 'cachePath = "/var/lib/blocky/lists";',
                       'timeout = "60s";', "attempts = 5;", "maxErrorsPerSource = 5;",
                       "urls != [ ]", "phishingSnapshot = ./phishing-army-extended.txt;",
                       'pkgs.runCommand "phishing-army-wildcard.txt"', "no runtime fetch"):
            if needle not in blocky:
                errs.append(f"missing {needle}")
        for banned in ("gambling.medium.txt", "popupads.txt", "ads = [ ]",
                       'url = "https://phishing.army/download/phishing_army_blocklist_extended.txt";',
                       'strategy = "failOnError";'):
            if banned in blocky:
                errs.append(f"banned {banned}")
        if len(data) != 3193801:
            errs.append("snapshot size drift")
        if hashlib.sha256(data).hexdigest() != "42074b92af2618fb224bd3fa32f19605b53428c25542ed4467ee635e5069de59":
            errs.append("snapshot sha256 drift")
        head = data[:1200].decode(errors="replace")
        m = re.search(r"# Generated: (\d{4}-\d{2}-\d{2})T", head)
        e = re.search(r"# Entries: (\d+)", head)
        if not m or not e:
            errs.append("snapshot header missing Generated/Entries")
        else:
            gen = date.fromisoformat(m.group(1))
            if (today - gen).days > 31:
                errs.append(f"snapshot stale: generated {gen}, update PR due (#168)")
            entries = sum(1 for ln in data.splitlines() if ln and not ln.startswith(b"#"))
            if entries != int(e.group(1)):
                errs.append("snapshot entry count drift")
        return errs
    def test_blocky_phishing_snapshot(self):
        snap = Path(__file__).resolve().parents[2] / "5-medinix-core/51-access/phishing-army-extended.txt"
        data = snap.read_bytes()
        self.assertEqual(self._denylist_errors(self.blocky, data, date.today()), [])
    def test_blocky_denylist_mutations_red(self):
        snap = Path(__file__).resolve().parents[2] / "5-medinix-core/51-access/phishing-army-extended.txt"
        data = snap.read_bytes()
        today = date.today()
        muts = [
            (self.blocky.replace("${hageziPin}", "@" + "latest"), data, today),
            (self.blocky.replace("e3ecf06ea1f0fb55d552796dcfc1ac38c73a4bef", "main"), data, today),
            (self.blocky.replace("wildcard/light.txt", "wildcard/gambling.medium.txt"), data, today),
            (self.blocky.replace('strategy = "fast";', 'strategy = "failOnError";'), data, today),
            (self.blocky.replace("urls != [ ]", "true"), data, today),
            (self.blocky.replace("GPL-3.0", "unknown"), data, today),
            (self.blocky, data[:-2] + b"x\n", today),          # hash drift
            (self.blocky, data, date(2027, 3, 1)),              # stale snapshot
        ]
        for blocky, blob, day in muts:
            self.assertTrue(self._denylist_errors(blocky, blob, day))
    def test_core_security_2611(self):
        self.assertNotIn("boot.initrd.systemd.enable = true", self.core_sec)
        self.assertIn('"ssh-mldsa44-ed25519"', self.core_sec)
class TestPocketId225(unittest.TestCase):
    """#225 Reste: kanonischer Issuer pocket-id (Register-3.5.0 erst mit flake.lock-Bump, PC)."""
    @classmethod
    def setUpClass(cls):
        cls.root = Path(__file__).resolve().parents[2]
    def test_no_pocketid_issuer_drift(self):
        for rel in ("5-medinix-core/55-core/551-jellyfin.nix",
                    "5-medinix-core/55-core/555-readmeabook.nix",
                    "5-medinix-core/55-core/556-droppedneedle.nix",
                    "5-medinix-core/55-core/README.md"):
            text = (self.root / rel).read_text()
            self.assertNotIn("pocketid.", text, rel)
            self.assertNotIn("http://pocket-id.lan", text, rel)
        jelly = (self.root / "5-medinix-core/55-core/551-jellyfin.nix").read_text()
        self.assertIn("https://pocket-id.${svc.domain}/.well-known/openid-configuration", jelly)
        self.assertIn('lib.hasPrefix "https://" cfg.sso.oidcEndpoint', jelly)
if __name__ == "__main__":
    unittest.main(verbosity=2)
