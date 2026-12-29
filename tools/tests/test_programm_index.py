#!/usr/bin/env python3
"""Tests fuer tools/checks/programm_index.py (#201).

Synthetische Fixture, kein Netz, keine Repo-Skripte. Mutationen
beweisen das Gate: Hand-Edit, fehlende Mindestversion, erfundenes
http-Link und fehlendes Modul werden rot statt still gruen.
"""
from __future__ import annotations

import importlib.util
import json
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location(
    "programm_index", ROOT / "tools/checks/programm_index.py"
)
assert SPEC and SPEC.loader
programm_index = importlib.util.module_from_spec(SPEC)
sys.modules["programm_index"] = programm_index
SPEC.loader.exec_module(programm_index)


def fixture(root: Path) -> None:
    (root / "5-medinix-core/50-foundation").mkdir(parents=True)
    (root / "5-medinix-core/55-core").mkdir(parents=True)
    (root / "tools/checks").mkdir(parents=True)
    (root / "docs").mkdir(parents=True)
    (root / "5-medinix-core/55-core/551-demo.nix").write_text(
        'sources = {\n  upstream = "https://example.invalid/docs/";\n'
        '  repo = "https://example.invalid/repo";\n};\n'
    )
    (root / "5-medinix-core/50-foundation/programm-register.json").write_text(json.dumps({
        "schema": "medinix-programm-register/v2",
        "ratchet": {
            "nixpkgsRev": "abc",
            "cve_politik": {"stand": "2026-12-28", "quellen": ["NVD"],
                            "regel": "mindestens", "wan_cvss_min_fail_closed": 7.0},
            "securitySystemUnits": {},
        },
        "programs": {"demo": {
            "declared": {
                "num": 551, "rolle": "dienst", "kategorie": "main",
                "package": "demo",
                "module": "5-medinix-core/55-core/551-demo.nix",
                "wan": False,
                "upstream": "https://github.com/example/demo",
                "changelog": None, "docs": None, "api": None, "security": None,
                "license": "MIT", "cve_id": {"github": "example/demo"},
            },
            "ratchet": {
                "minMajor": "1", "minVersion": "1.2", "pinnedVersion": "1.2.3",
                "securityScores": {}, "cve_policy": "mindestversion-ratsche",
            },
        }},
    }))
    (root / "tools/upstream-versions.json").write_text(json.dumps({
        "schema": "medinix-upstream-versions/v1",
        "checked_at": "2026-12-28",
        "projects": {"demo": {
            "tag": "v1.3.0", "latest_version": "1.3.0",
            "published_at": "2026-12-27T00:00:00Z",
            "url": "https://github.com/example/demo/releases/tag/v1.3.0",
            "source": "github-release",
        }},
    }))


class ProgrammIndexTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        fixture(self.root)

    def tearDown(self) -> None:
        self.tmp.cleanup()

    def test_ehrliche_null_mit_grund_und_baseline_platzhalter(self) -> None:
        daten = programm_index.baue(self.root)
        demo = daten["programme"]["demo"]
        self.assertEqual(daten["anzahl_programme"], 1)
        self.assertIsNone(demo["changelog"])
        self.assertIn("changelog", demo["fehlende_felder"])
        self.assertEqual(demo["security_baseline"]["status"], "nicht-im-eval-stack")
        self.assertEqual(demo["mindestversion"]["min_version"], "1.2")
        latest = demo["aktuellste_version"]
        self.assertEqual(latest["latest_version"], "1.3.0")
        self.assertEqual(latest["status"], "minor")
        self.assertTrue(latest["version_hinterher"])
        self.assertFalse(latest["major_hinterher"])
        self.assertEqual(latest["checked_at"], "2026-12-28")

    def test_security_scores_werden_gemessen_angezeigt(self) -> None:
        pfad = self.root / "5-medinix-core/50-foundation/programm-register.json"
        daten = json.loads(pfad.read_text())
        daten["programs"]["demo"]["ratchet"]["securityScores"] = {
            "demo.service": 1.2,
            "demo-helper.service": 3.4,
        }
        daten["ratchet"]["securitySystemUnits"] = {"nftables.service": 9.4}
        pfad.write_text(json.dumps(daten))
        out = programm_index.baue(self.root)
        sec = out["programme"]["demo"]["security_baseline"]
        self.assertEqual(sec["status"], "gemessen")
        self.assertEqual(sec["max_score"], 3.4)
        self.assertEqual(sec["predicate"], "MEDIOCRE")
        self.assertEqual(sec["units"]["demo.service"], 1.2)
        self.assertEqual(out["security_system_units"], {"nftables.service": 9.4})

    def test_deterministisch_bytegleich(self) -> None:
        eins = programm_index.serialisiere(programm_index.baue(self.root))
        zwei = programm_index.serialisiere(programm_index.baue(self.root))
        self.assertEqual(eins, zwei)

    def test_mutation_hand_edit_wird_rot(self) -> None:
        ziel = self.root / "docs/_PROGRAMME.json"
        self.assertEqual(
            programm_index.main(["--root", str(self.root), "--write"]), 0)
        ziel.write_text(ziel.read_text().replace('"1.2"', '"9.9"'))
        self.assertEqual(
            programm_index.main(["--root", str(self.root), "--check"]), 1)

    def test_mutation_fehlende_mindestversion_wird_rot(self) -> None:
        pfad = self.root / "5-medinix-core/50-foundation/programm-register.json"
        daten = json.loads(pfad.read_text())
        del daten["programs"]["demo"]["ratchet"]["minVersion"]
        pfad.write_text(json.dumps(daten))
        with self.assertRaises(programm_index.Fehler):
            programm_index.baue(self.root)

    def test_mutation_erfundener_http_link_wird_rot(self) -> None:
        pfad = self.root / "5-medinix-core/50-foundation/programm-register.json"
        daten = json.loads(pfad.read_text())
        daten["programs"]["demo"]["declared"]["changelog"] = "http://example.invalid/releases"
        pfad.write_text(json.dumps(daten))
        with self.assertRaises(programm_index.Fehler):
            programm_index.baue(self.root)

    def test_mutation_fehlendes_modul_wird_rot(self) -> None:
        (self.root / "5-medinix-core/55-core/551-demo.nix").unlink()
        with self.assertRaises(programm_index.Fehler):
            programm_index.baue(self.root)


if __name__ == "__main__":
    unittest.main()
