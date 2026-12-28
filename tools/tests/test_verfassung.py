#!/usr/bin/env python3
"""Mutationstests fuer Verfassung/Invarianten-Gate (#201)."""
from __future__ import annotations

import copy
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "checks"))
import verfassung  # noqa: E402

BASIS = {
    "schema": "medinix-invarianten/v1",
    "invarianten": [{
        "id": "I1", "titel": "WAN nur mit Erlaubnis",
        "eigentuemer": "Manifest", "quelle": "medinix.manifest.*",
        "gate": "wan_policy", "beweisstufe": "ci",
        "messgroesse": "WAN ohne Erlaubnis", "schwelle": "= 0",
        "mutation": "WAN ohne wanAllowed einfuegen",
    }],
    "ausnahmen": [{
        "id": "A1", "titel": "Edge", "expires": "2027-06-30",
        "kriterium": "Gate gruen",
    }],
}


def wurzel(daten: dict) -> Path:
    tmp = Path(tempfile.mkdtemp())
    ziel = tmp / "docs" / "agents"
    ziel.mkdir(parents=True)
    (ziel / "invarianten.json").write_text(
        json.dumps(daten), encoding="utf-8")
    return tmp


class VerfassungTest(unittest.TestCase):
    def test_render_und_check_gruen(self) -> None:
        root = wurzel(copy.deepcopy(BASIS))
        self.assertEqual(verfassung.main(["--root", str(root), "--write"]), 0)
        self.assertEqual(verfassung.main(["--root", str(root), "--check"]), 0)

    def test_hand_edit_rot(self) -> None:
        root = wurzel(copy.deepcopy(BASIS))
        verfassung.main(["--root", str(root), "--write"])
        seite = root / "docs" / "VERFASSUNG.md"
        seite.write_text(seite.read_text() + "Hand\n", encoding="utf-8")
        self.assertEqual(verfassung.main(["--root", str(root), "--check"]), 1)

    def test_fehlendes_gate_rot(self) -> None:
        daten = copy.deepcopy(BASIS)
        del daten["invarianten"][0]["gate"]
        with self.assertRaises(verfassung.Fehler):
            verfassung.rendere(wurzel(daten))

    def test_ausnahme_ohne_ablauf_rot(self) -> None:
        daten = copy.deepcopy(BASIS)
        del daten["ausnahmen"][0]["expires"]
        with self.assertRaises(verfassung.Fehler):
            verfassung.rendere(wurzel(daten))

    def test_doppelte_id_rot(self) -> None:
        daten = copy.deepcopy(BASIS)
        daten["invarianten"].append(copy.deepcopy(daten["invarianten"][0]))
        with self.assertRaises(verfassung.Fehler):
            verfassung.rendere(wurzel(daten))

    def test_zwei_lauf_bytegleich(self) -> None:
        root = wurzel(copy.deepcopy(BASIS))
        self.assertEqual(verfassung.rendere(root), verfassung.rendere(root))


if __name__ == "__main__":
    unittest.main()
