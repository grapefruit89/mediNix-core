#!/usr/bin/env python3
"""Tests fuer tools/checks/version_watch.py (Upstream-Versionswaechter)."""
from __future__ import annotations

import importlib.util
import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location(
    "version_watch", ROOT / "tools/checks/version_watch.py"
)
assert SPEC and SPEC.loader
version_watch = importlib.util.module_from_spec(SPEC)
sys.modules["version_watch"] = version_watch
SPEC.loader.exec_module(version_watch)


def fixture(root: Path) -> None:
    (root / "5-medinix-core/50-foundation").mkdir(parents=True)
    (root / "tools/checks").mkdir(parents=True)
    (root / "tools/upstream-sources.json").write_text(json.dumps({
        "projects": {"demo": {"upstream": "https://github.com/example/demo"}}
    }))
    (root / "5-medinix-core/50-foundation/version-ratchet.json").write_text(json.dumps({
        "programs": {"demo": {"pinnedVersion": "1.2.3"}}
    }))
    (root / "tools/upstream-versions.json").write_text(json.dumps({
        "schema": "medinix-upstream-versions/v1",
        "checked_at": "2026-12-28",
        "projects": {"demo": {
            "tag": "v1.3.0", "latest_version": "1.3.0", "published_at": None,
            "url": "https://github.com/example/demo/releases/tag/v1.3.0",
            "source": "github-release",
        }},
    }))


class VersionWatchTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        fixture(self.root)

    def tearDown(self) -> None:
        self.tmp.cleanup()

    def test_tag_normalisierung_und_vergleich(self) -> None:
        self.assertEqual(version_watch.normalize_tag("v3.5.0"), "3.5.0")
        self.assertTrue(version_watch.version_gt("1.3.0", "1.2.3"))
        self.assertFalse(version_watch.version_gt("1.2", "1.2.0"))

    def test_major_drift_wird_erkannt(self) -> None:
        d = version_watch.drift({"pinnedVersion": "8.8.1"}, {"latest_version": "9.3.0"})
        self.assertEqual(d["status"], "major")
        self.assertTrue(d["major_hinterher"])

    def test_check_gruen(self) -> None:
        self.assertEqual(version_watch.main(["--root", str(self.root), "--check"]), 0)

    def test_check_mutation_fehlendes_projekt_rot(self) -> None:
        p = self.root / "tools/upstream-versions.json"
        d = json.loads(p.read_text())
        del d["projects"]["demo"]
        p.write_text(json.dumps(d))
        self.assertEqual(version_watch.main(["--root", str(self.root), "--check"]), 1)

    def test_check_mutation_http_url_rot(self) -> None:
        p = self.root / "tools/upstream-versions.json"
        d = json.loads(p.read_text())
        d["projects"]["demo"]["url"] = "http://example.invalid/x"
        p.write_text(json.dumps(d))
        self.assertEqual(version_watch.main(["--root", str(self.root), "--check"]), 1)

    def test_report_fail_on_drift(self) -> None:
        self.assertEqual(version_watch.main(
            ["--root", str(self.root), "--report", "--fail-on-drift"]), 1)

    def test_update_nutzt_release_und_fallback_tag(self) -> None:
        with mock.patch.object(version_watch, "fetch_latest", side_effect=[
            {"tag": "v1.3.0", "latest_version": "1.3.0", "published_at": None,
             "url": "https://github.com/example/demo/releases/tag/v1.3.0",
             "source": "github-release"}
        ]):
            data = version_watch.update(self.root)
        self.assertEqual(data["projects"]["demo"]["latest_version"], "1.3.0")

    def test_fetch_fallback_auf_tags(self) -> None:
        with mock.patch.object(version_watch, "_github_json", side_effect=[
            (404, {"message": "Not Found"}),
            (200, [{"name": "v2.0.0"}]),
        ]):
            out = version_watch.fetch_latest("example/demo")
        self.assertEqual(out["source"], "github-tag")
        self.assertEqual(out["latest_version"], "2.0.0")

    def test_update_fail_closed_bei_fehler(self) -> None:
        with mock.patch.object(version_watch, "fetch_latest",
                               side_effect=version_watch.Fehler("kaputt")):
            with self.assertRaises(version_watch.Fehler):
                version_watch.update(self.root)


if __name__ == "__main__":
    unittest.main()
