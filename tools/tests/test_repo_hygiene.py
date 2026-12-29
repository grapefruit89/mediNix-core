#!/usr/bin/env python3
"""Negativtests zur Repo-Hygiene-Ratsche (#238)."""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "checks"))
import repo_hygiene as rh

C = "5-medinix-core"
GREEN = {
    f"{C}/55-core/551-jellyfin.nix": 34035,          # Baseline-Decke exakt
    f"{C}/55-core/552-audiobookshelf.nix": 9000,     # Sweetspot
    f"{C}/56-player/562-youtube.nix": 1091,          # klein, aber nummeriert
    f"{C}/host-examples/server.nix": 1618,           # klein, Example
    f"{C}/55-core/AGENTS.md": 9474,                  # generiert
    f"{C}/55-core/_MAP.md": 5992,                    # generiert
    f"{C}/55-core/README.md": 7170,                  # Hand-MD-Baseline
    f"{C}/53-ingestion/data/README.md": 493,         # Provenienz
    f"{C}/53-ingestion/data/radarr-custom-formats.json": 234832,  # data/
    f"{C}/51-access/phishing-army-extended.txt": 3193801,         # Baseline
    f"{C}/59-guardrails/disko-guard.sh": 655,        # Baseline
    f"{C}/50-foundation/bloat.json": 345,            # legitim, bleibt
}


class TestRepoHygiene(unittest.TestCase):
    def test_green_baseline(self):
        self.assertEqual(rh.validate(GREEN), [])

    def test_real_repo_green(self):
        files, texts = rh.collect(rh.ROOT)
        self.assertEqual(rh.validate(files, texts), [])

    def test_mutations_red(self):
        mutations = [
            {**GREEN, f"{C}/55-core/neu-wissen.md": 500},                 # Hand-MD neu
            {**GREEN, f"{C}/55-core/559-neu.nix": 21 * 1024},             # >20 KiB neu
            {**GREEN, f"{C}/55-core/559-neu.nix": 31 * 1024},             # >30 KiB neu
            {**GREEN, f"{C}/55-core/551-jellyfin.nix": 34036},            # Decke +1 B
            {**GREEN, f"{C}/lib/winzig.nix": 900},                        # klein unbegruendet
            {**GREEN, f"{C}/55-core/helper.sh": 300},                     # .sh neu
            {**GREEN, f"{C}/55-core/blob.bin": 300},                      # Endung neu
            {**GREEN, f"{C}/55-core/riesig.txt": 200 * 1024},             # gross ausserhalb data/
        ]
        for m in mutations:
            self.assertTrue(rh.validate(m), m)

    def test_small_justified_green(self):
        files = {**GREEN, f"{C}/lib/winzig.nix": 900}
        for text in ("# repo-hygiene: small-ok nur ein Konsument, bewusst klein",
                     "{ lib, ... }: { options.x = lib.mkOption {}; }",
                     "{ ... }: { systemd.services.x = {}; }"):
            self.assertEqual(rh.validate(files, {f"{C}/lib/winzig.nix": text}), [])


if __name__ == "__main__":
    unittest.main(verbosity=2)
