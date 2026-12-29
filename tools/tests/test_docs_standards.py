#!/usr/bin/env python3
"""Negativtests Doku-Standards: AGENTS-Ratsche (#216), Zielgroessen (#72),
schlanke Metadaten (#56). Verdrahtung des Gates selbst laeuft ueber
test_docs_spiderweb.py (verify --fast); diese Datei ist der Einzeltest:
python3 -B tools/tests/test_docs_standards.py
"""
import json
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/checks"))
import docs_standards as ds  # noqa: E402
import governance  # noqa: E402

checks = 0


def expect(name: str, cond: bool) -> None:
    global checks
    checks += 1
    assert cond, name


def make_root(tmp: Path, over: list, dupes: dict | None = None) -> Path:
    (tmp / "docs/adr").mkdir(parents=True)
    (tmp / "tools/checks").mkdir(parents=True)
    (tmp / ds.BASELINE).write_text(json.dumps(
        {"overCap": over, "knownDuplicateIds": dupes or {}}))
    return tmp


def doc(root: Path, rel: str, lines: int, fm: str = "") -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    head = f"---\n{fm}---\n" if fm else ""
    path.write_text(head + "# T\n" + "x\n" * max(0, lines - 1 - head.count("\n")))


def main() -> int:
    # #216 Cockpit: echtes Repo gruen, Anker-/Budget-Verlust rot.
    expect("cockpit-repo-gruen", governance.cockpit_errors(ROOT) == [])
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        (root / "AGENTS.md").write_text("# x\n")
        (root / "map.md").write_text("# m\n")
        (root / "CLAUDE.md").write_text("x")
        (root / "GEMINI.md").write_text("x")
        errs = governance.cockpit_errors(root)
        expect("cockpit-anker-fehlen-rot", len(errs) == len(governance.AGENTS_ANCHORS))
        (root / "AGENTS.md").write_text("x" * 6000)
        expect("cockpit-decke-5850-rot",
               any("6000/5850" in e for e in governance.cockpit_errors(root)))

    # #72 Zielgroessen: neu ueber Decke rot, eingefroren gruen,
    # Wachstum rot, unter Decke gefallen -> Baseline-Eintrag rot,
    # toter Eintrag rot, fehlende Baseline rot (fail-closed).
    with tempfile.TemporaryDirectory() as td:
        root = make_root(Path(td), [])
        doc(root, "docs/adr/ADR-1.md", 161)
        expect("adr-ueber-decke-rot", any("Zielgroesse" in e for e in ds.check(root)))
        doc(root, "docs/adr/ADR-1.md", 160)
        expect("adr-an-decke-gruen", ds.check(root) == [])
        doc(root, "docs/GROSS.md", 401)
        expect("docs-ueber-decke-rot", any("GROSS" in e for e in ds.check(root)))
        (root / "docs/GROSS.md").unlink()
        doc(root, "docs/adr/ADR-1.md", 200)
        (root / ds.BASELINE).write_text(json.dumps({"overCap": [
            {"path": "docs/adr/ADR-1.md", "lines": 200, "reason": "Bestand"}],
            "knownDuplicateIds": {}}))
        expect("eingefroren-gruen", ds.check(root) == [])
        doc(root, "docs/adr/ADR-1.md", 201)
        expect("wachstum-rot", any("gewachsen" in e for e in ds.check(root)))
        doc(root, "docs/adr/ADR-1.md", 100)
        expect("unter-decke-baseline-rot",
               any("streichen" in e for e in ds.check(root)))
        (root / "docs/adr/ADR-1.md").unlink()
        expect("toter-eintrag-rot", any("toter" in e for e in ds.check(root)))
        (root / ds.BASELINE).unlink()
        expect("baseline-fehlt-rot", any("fehlt" in e for e in ds.check(root)))

    # #56 Metadaten: ohne id/ref.code gruen (keine neue Pflicht),
    # doppelte id rot, eingefrorene Dublette gruen, totes ref.code rot.
    with tempfile.TemporaryDirectory() as td:
        root = make_root(Path(td), [])
        doc(root, "docs/A.md", 5, "title: A\nstatus: active\n")
        expect("ohne-id-gruen", ds.check(root) == [])
        doc(root, "docs/B.md", 5, "title: B\nstatus: active\nid: dup\n")
        doc(root, "docs/C.md", 5, "title: C\nstatus: active\nid: dup\n")
        expect("id-doppelt-rot", any("doppelt" in e for e in ds.check(root)))
        (root / ds.BASELINE).write_text(json.dumps({"overCap": [],
            "knownDuplicateIds": {"dup": ["docs/B.md", "docs/C.md"]}}))
        expect("id-dublette-eingefroren-gruen", ds.check(root) == [])
        doc(root, "docs/D.md", 5,
            "title: D\nstatus: active\nref.code: tools/checks/gibtsnicht.py\n")
        expect("refcode-tot-rot", any("ref.code" in e for e in ds.check(root)))
        doc(root, "docs/D.md", 5,
            "title: D\nstatus: active\nref.code: docs/A.md\n")
        expect("refcode-lebt-gruen", ds.check(root) == [])

    expect("repo-gruen", ds.check(ROOT) == [])
    print(f"OK docs_standards: {checks} Checks (#216 Anker/Decke, #72 Ratsche, #56 Metadaten) + Repo gruen.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
