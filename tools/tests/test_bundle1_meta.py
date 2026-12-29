#!/usr/bin/env python3
"""Tests Buendel 1 (#201 #210 #202 #45), inkl. Mutationen."""
from __future__ import annotations

import copy
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/checks"))
import bundle1_meta as gate  # noqa: E402


def test_real() -> None:
    assert gate.check(ROOT) == []


def test_allowlist_mutations() -> None:
    ok = [{"kind": "frontmatter", "path": "docs/X.md", "reason": "r", "expires": "2027-06-30"}]
    assert gate.check_allowlist(ok) == []
    bad = copy.deepcopy(ok)
    del bad[0]["expires"]
    assert gate.check_allowlist(bad)
    many = [dict(ok[0], path=f"docs/{i}.md") for i in range(39)]
    assert gate.check_allowlist(many)


def test_drift_mutation() -> None:
    assert gate.check_drift({"docs/gesetz/05-profil.md": "sauber"}) == []
    assert gate.check_drift({"docs/gesetz/05-profil.md": "medien_dekaden: [3,4,5,7]"})
    # #45: ADR-Texte sind normativ und muessen in der Drift-Ratsche haengen.
    assert gate.NORMATIVE_GLOBS == ("docs/adr/ADR-*.md",)
    assert gate.check_drift({"docs/adr/ADR-0001-x.md": "medien_dekaden"})


def test_invarianten_mutation() -> None:
    data = {
        "invarianten": [{"id": "I1", "eigentuemer": "Manifest", "gate": "g",
                         "beweisstufe": "ci", "messgroesse": "m", "schwelle": "= 0"}],
        "ausnahmen": [{"id": "A1", "expires": "2027-06-30", "kriterium": "k"}],
    }
    assert gate.check_invarianten(data) == []
    bad = copy.deepcopy(data)
    bad["ausnahmen"][0]["expires"] = ""
    assert gate.check_invarianten(bad)


def test_register_mutation() -> None:
    data = {"register": [{"id": "D10", "status": "proposed", "superseded_by": None,
                          "beweisstufe": "ci"}]}
    assert gate.check_register(data) == []
    bad = copy.deepcopy(data)
    bad["register"][0]["superseded_by"] = "D99"
    assert gate.check_register(bad)
    assert gate.check_register({"register": []})


if __name__ == "__main__":
    test_real()
    test_allowlist_mutations()
    test_drift_mutation()
    test_invarianten_mutation()
    test_register_mutation()
    print("OK bundle1_meta: 5 Tests inkl. 7 Mutationen")
