#!/usr/bin/env python3
"""Mutationstests fuer Landkarte/Register-Lebenszyklus (#201 P1)."""
from __future__ import annotations

import copy
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "checks"))
import landkarte  # noqa: E402

REGISTER = {
    "schema": "medinix-entscheidungsregeln/v1",
    "register": [
        {"id": "D1", "datum": "2026-12-27",
         "entscheidung": "Alt", "grundlage": "E2",
         "quellen": ["#1"], "status": "superseded",
         "superseded_by": "D2", "beweisstufe": "ci"},
        {"id": "D2", "datum": "2026-12-28",
         "entscheidung": "Neu", "grundlage": "E2",
         "quellen": ["#201"], "status": "accepted",
         "superseded_by": None, "beweisstufe": "host"},
        {"id": "D3", "datum": "2026-12-28",
         "entscheidung": "Vorschlag", "grundlage": "E2",
         "quellen": ["#201"], "status": "proposed",
         "superseded_by": None, "beweisstufe": "code"},
    ],
}
INVARIANTEN = {"schema": "medinix-invarianten/v1",
               "invarianten": [{"id": "I1", "beweisstufe": "ci"}],
               "ausnahmen": []}
GATES = {"inventory": {"verify": {"fast": {"a": []},
                                  "eval": {"b": []},
                                  "full": {"a": [], "b": []}}}}


def wurzel(register=None) -> Path:
    tmp = Path(tempfile.mkdtemp())
    (tmp / "docs" / "agents").mkdir(parents=True)
    (tmp / "tools" / "gate").mkdir(parents=True)
    (tmp / "docs/agents/entscheidungsregeln.json").write_text(
        json.dumps(register or copy.deepcopy(REGISTER)),
        encoding="utf-8")
    (tmp / "docs/agents/invarianten.json").write_text(
        json.dumps(INVARIANTEN), encoding="utf-8")
    (tmp / "tools/gate/registry.json").write_text(
        json.dumps(GATES), encoding="utf-8")
    return tmp


class LandkarteTest(unittest.TestCase):
    def test_render_und_check_gruen(self) -> None:
        root = wurzel()
        self.assertEqual(
            landkarte.main(["--root", str(root), "--write"]), 0)
        self.assertEqual(
            landkarte.main(["--root", str(root), "--check"]), 0)
        text = (root / "docs/LANDKARTE.md").read_text(
            encoding="utf-8")
        self.assertIn("proposed=1, accepted=1, superseded=1", text)
        self.assertIn("fast=1, eval=2, full=2", text)
        self.assertIn("Input-Hash:", text)

    def test_hand_edit_rot(self) -> None:
        root = wurzel()
        landkarte.main(["--root", str(root), "--write"])
        seite = root / "docs" / "LANDKARTE.md"
        seite.write_text(seite.read_text() + "Handzaehler 99\n",
                         encoding="utf-8")
        self.assertEqual(
            landkarte.main(["--root", str(root), "--check"]), 1)

    def test_zwei_lauf_bytegleich(self) -> None:
        root = wurzel()
        self.assertEqual(landkarte.rendere(root),
                         landkarte.rendere(root))

    def test_status_fehlt_rot(self) -> None:
        daten = copy.deepcopy(REGISTER)
        del daten["register"][1]["status"]
        with self.assertRaises(landkarte.Fehler):
            landkarte.rendere(wurzel(daten))

    def test_superseded_ohne_ziel_rot(self) -> None:
        daten = copy.deepcopy(REGISTER)
        daten["register"][0]["superseded_by"] = None
        with self.assertRaises(landkarte.Fehler):
            landkarte.rendere(wurzel(daten))

    def test_superseded_ziel_unbekannt_rot(self) -> None:
        daten = copy.deepcopy(REGISTER)
        daten["register"][0]["superseded_by"] = "D99"
        with self.assertRaises(landkarte.Fehler):
            landkarte.rendere(wurzel(daten))

    def test_accepted_mit_superseded_by_rot(self) -> None:
        daten = copy.deepcopy(REGISTER)
        daten["register"][1]["superseded_by"] = "D3"
        with self.assertRaises(landkarte.Fehler):
            landkarte.rendere(wurzel(daten))

    def test_kette_im_kreis_rot(self) -> None:
        daten = copy.deepcopy(REGISTER)
        daten["register"][1]["status"] = "superseded"
        daten["register"][1]["superseded_by"] = "D1"
        with self.assertRaises(landkarte.Fehler):
            landkarte.rendere(wurzel(daten))

    def test_beweisstufe_ungueltig_rot(self) -> None:
        daten = copy.deepcopy(REGISTER)
        daten["register"][1]["beweisstufe"] = "gefuehlt"
        with self.assertRaises(landkarte.Fehler):
            landkarte.rendere(wurzel(daten))

    def test_doppelte_id_rot(self) -> None:
        daten = copy.deepcopy(REGISTER)
        daten["register"].append(copy.deepcopy(daten["register"][1]))
        with self.assertRaises(landkarte.Fehler):
            landkarte.rendere(wurzel(daten))


if __name__ == "__main__":
    unittest.main()
