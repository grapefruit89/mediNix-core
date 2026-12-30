"""55-core Audit-Reste (#120/#27): Struktur-Invarianten, kein Host-Beweis."""
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
def read(p): return (ROOT / p).read_text(encoding="utf-8")

class Test55CoreReste(unittest.TestCase):
    def test_jellyfin12_auth_header(self):
        s = read("packages/arr-provision/arr_provision/jellyfin_setup.py")
        self.assertIn('"Authorization": f\'{_MEDIABROWSER_AUTH}, Token=', s)
        self.assertNotIn('"X-Emby-Authorization":', s)
    def test_jellyfin_setup_fail_closed(self):
        s = read("packages/arr-provision/arr_provision/jellyfin_setup.py")
        self.assertIn("provisioning fails closed", s)
        self.assertNotIn("Jellyfin not reachable — skipped", s)
    def test_legacy_auth_off_seed_and_drift(self):
        self.assertIn("<EnableLegacyAuthorization>false</EnableLegacyAuthorization>",
                      read("5-medinix-core/55-core/data/jellyfin-system.xml"))
        self.assertIn("EnableLegacyAuthorization>true</EnableLegacyAuthorization>|<EnableLegacyAuthorization>false",
                      read("5-medinix-core/55-core/551-jellyfin.nix"))
    def test_sso_secret_credential_and_folders(self):
        nix = read("5-medinix-core/55-core/551-jellyfin.nix")
        self.assertIn("clientSecretCredential", nix)
        self.assertIn("jellyfin-sso-secret:", nix)
        self.assertIn("<EnableAllFolders>true</EnableAllFolders>",
                      read("5-medinix-core/55-core/data/jellyfin-sso-auth.xml"))
    def test_seerr_no_fallback_version_gate_wal(self):
        s = read("5-medinix-core/55-core/554-seerr.nix")
        self.assertNotIn("pkgs.jellyseerr or", s)
        self.assertIn('versionAtLeast (seerrPkg.version or "0") "3.5.2"', s)
        self.assertIn("config/db/db.sqlite3", s)
        self.assertNotIn("journal_mode=WAL;\" >/dev/null 2>&1 || true", s)
    def test_bootstrap_deadlock_vhost_aware(self):
        for f, name in [("552-audiobookshelf", "audiobookshelf"), ("553-navidrome", "navidrome")]:
            s = read(f"5-medinix-core/55-core/{f}.nix")
            self.assertIn(f'ia.accessGroupOf svc "{name}" meta', s, f)
    def test_navidrome_defaults_closed(self):
        s = read("5-medinix-core/55-core/553-navidrome.nix")
        for env in ["ND_ENABLEUSEREDITING", "ND_ENABLESHARING", "ND_ENABLEINSIGHTSCOLLECTOR"]:
            self.assertIn(f'{env} = "false"', s)
        self.assertNotIn("--configfile", s.replace("Kein --configfile", ""))
    def test_droppedneedle_no_net_bind_cap(self):
        s = read("5-medinix-core/55-core/556-droppedneedle.nix")
        self.assertIn("CapabilityBoundingSet = [ ];", s)
        self.assertIn("AmbientCapabilities = [ ];", s)
    def test_audiobookshelf_dead_option_gone(self):
        self.assertNotIn("enableQuickSync", read("5-medinix-core/55-core/552-audiobookshelf.nix"))

if __name__ == "__main__":
    unittest.main()
