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
    def test_blocky_phishing_snapshot(self):
        snap = Path(__file__).resolve().parents[2] / "5-medinix-core/51-access/phishing-army-extended.txt"
        data = snap.read_bytes()
        self.assertEqual(len(data), 3193801)
        self.assertEqual(hashlib.sha256(data).hexdigest(), "42074b92af2618fb224bd3fa32f19605b53428c25542ed4467ee635e5069de59")
        self.assertIn(b"Phishing Army", data[:400])
        self.assertIn("phishingList = ./phishing-army-extended.txt;", self.blocky)
        self.assertNotIn("url = \"https://phishing.army/download/phishing_army_blocklist_extended.txt\";", self.blocky)
        self.assertIn("no runtime fetch", self.blocky)
    def test_core_security_2611(self):
        self.assertNotIn("boot.initrd.systemd.enable = true", self.core_sec)
        self.assertIn('"ssh-mldsa44-ed25519"', self.core_sec)
class TestWanScope257(unittest.TestCase):
    """#257: WAN-Zielscope exakt 55-core (551-556) + Edge/IdP 511/512.

    Die Eval-Beweise stehen in den flake-Negativchecks; hier die
    strukturellen Pins, die ein Refactor nicht still aufweichen darf.
    """
    @classmethod
    def setUpClass(cls):
        root = Path(__file__).resolve().parents[2]
        cls.ia = (root / "5-medinix-core/lib/ingress-access.nix").read_text()
        cls.caddy = (root / "5-medinix-core/51-access/511-caddy.nix").read_text()
        cls.guard = (root / "5-medinix-core/51-access/519-ingress-guardrails.nix").read_text()
        cls.oauth = (root / "5-medinix-core/51-access/517-oauth2-proxy.nix").read_text()
        cls.flake = (root / "flake.nix").read_text()
    def test_core_range_exactly_551_556(self):
        self.assertIn("num >= 551 && num <= 556", self.ia)
        self.assertNotIn("num >= 550", self.ia)
    def test_core_completeness_gate(self):
        self.assertIn("coreNotWan", self.ia)
        self.assertIn("wanGate.coreNotWan == [ ]", self.guard)
        self.assertIn("not WAN-capable", self.guard)
    def test_wan_tls_excludes_internal(self):
        block = self.ia.split("wanTlsEnabledOf =", 1)[1].split(";", 1)[0]
        self.assertIn('ing.tls.mode == "custom"', block)
        self.assertNotIn('"internal"', block)
        self.assertIn("assertion = (wanEnabled == { }) || wanTlsEnabled;", self.caddy)
    def test_oauth2_proxy_never_direct_wan(self):
        self.assertIn('accessGroup = "none";', self.oauth)
        self.assertNotIn("wanAllowed = true", self.oauth)
    def test_flake_negative_checks_present(self):
        for name in ("mediNix-negative-core-not-wan-capable",
                     "mediNix-negative-wan-oauth2-proxy-direct",
                     "mediNix-negative-wan-core-slot-outside",
                     "mediNix-negative-wan-internal-tls",
                     "mediNix-negative-wan-non-core",
                     "mediNix-negative-core-wan-manifest"):
            self.assertIn(name, self.flake)

class TestTrustedCidrs250(unittest.TestCase):
    """#250: LAN/WG trustedCidrs-Enge, accessGroup none, lanAbort-Deny."""
    @classmethod
    def setUpClass(cls):
        cls.ia = ih.INGRESS_ACCESS.read_text()
        cls.render = ih.CADDY_RENDER.read_text()
        cls.doc = ih.SERVICE_DOC.read_text()
    def test_repo_green(self):
        self.assertEqual(ih.validate_trusted_cidrs(self.ia, self.render, self.doc), [])
    def test_mutations_red(self):
        muts = [
            # CGNAT wieder pauschal /10 erlaubt.
            (self.ia.replace("o2 <= 127 && prefix >= 16", "o2 <= 127 && prefix >= 10"), self.render, self.doc),
            # Kanonik-Pruefung entfernt (Host-Bits wieder erlaubt).
            (self.ia.replace("&& canonicalV4", ""), self.render, self.doc),
            # accessGroup none wieder gerendert.
            (self.ia.replace('accessGroupOf cfg n m != "none"', "true"), self.render, self.doc),
            # Loopback-/Gateway-Deny aus lanAbort entfernt.
            (self.ia, self.render.replace('"127.0.0.0/8"', '"127.0.0.0/9"'), self.doc),
            (self.ia, self.render.replace("lib.optional (lanGateway != null) lanGateway", ""), self.doc),
            # CIDR-Abort invertiert/entfernt.
            (self.ia, self.render.replace("@blocked not remote_ip", "@blocked remote_ip"), self.doc),
            # Doku-Vertrag aufgeweicht.
            (self.ia, self.render, self.doc.replace("blanket `100.64.0.0/10` is a build error", "blanket CGNAT is fine")),
            (self.ia, self.render, self.doc.replace("grapefruit89/nix-private#20", "the host repo")),
        ]
        for ia, render, doc in muts:
            self.assertTrue(ih.validate_trusted_cidrs(ia, render, doc))
if __name__ == "__main__":
    unittest.main(verbosity=2)
