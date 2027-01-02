#!/usr/bin/env python3
"""Negativtests Doku-Spinnennetz (#187-#191) + Einstiegspfad-Anker (#46)."""
import json
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/checks"))
import docs_spiderweb as d  # noqa: E402


def make_root(tmp: Path, allow: list) -> Path:
    (tmp / "docs").mkdir(parents=True)
    (tmp / "tools/checks").mkdir(parents=True)
    (tmp / d.ALLOWLIST).write_text(json.dumps({"entries": allow}))
    (tmp / "docs/A.md").write_text("---\ntitle: A\nstatus: active\n---\n# A\n`tools/checks/docs_spiderweb.py`\n")
    (tmp / "tools/checks/docs_spiderweb.py").write_text("# x\n")
    (tmp / d.NAV_INDEX).write_text(d.generate_navigation(tmp))
    return tmp


def main() -> int:
    with tempfile.TemporaryDirectory() as td:
        root = make_root(Path(td), [])
        assert d.check(root) == [], d.check(root)
        # Neuer Orphan ohne Regenerierung -> rot (#187/#189)
        (root / "docs/B.md").write_text("---\ntitle: B\nstatus: active\n---\n# B\n")
        assert any("Orphan" in e or "driftet" in e for e in d.check(root))
        (root / "docs/B.md").unlink()
        # Hand-Edit am generierten Spiegel -> rot (#189)
        nav = root / d.NAV_INDEX
        nav.write_text(nav.read_text() + "hand\n")
        assert any("driftet" in e for e in d.check(root))
        nav.write_text(d.generate_navigation(root))
        # Frontmatter fehlt -> rot; allowlistet -> gruen; toter Eintrag -> rot (#190/#187)
        (root / "docs/C.md").write_text("# C ohne Frontmatter\n")
        (root / d.NAV_INDEX).write_text(d.generate_navigation(root))
        assert any("Frontmatter" in e for e in d.check(root))
        (root / d.ALLOWLIST).write_text(json.dumps({"entries": [
            {"kind": "frontmatter", "path": "docs/C.md", "reason": "Bestand"}]}))
        assert d.check(root) == [], d.check(root)
        (root / d.ALLOWLIST).write_text(json.dumps({"entries": [
            {"kind": "frontmatter", "path": "docs/WEG.md", "reason": "tot"}]}))
        assert any("toter Allowlist" in e for e in d.check(root))
        (root / "docs/C.md").unlink()
        (root / d.ALLOWLIST).write_text(json.dumps({"entries": []}))
        (root / d.NAV_INDEX).write_text(d.generate_navigation(root))
        # Toter Backlink -> rot (#191)
        (root / "docs/A.md").write_text(
            "---\ntitle: A\nstatus: active\n---\n# A\n`5-medinix-core/51-access/999-weg.nix`\n")
        assert any("Backlink" in e for e in d.check(root))
    # Echtes Repo gruen
    assert d.check(ROOT) == [], d.check(ROOT)[:5]

    # #46 Einstiegspfad: Lesereihenfolge/Zeitbudget/erster PR bleiben auffindbar,
    # veraltete Ist-Stand-Aussagen kommen nicht zurueck.
    onboarding = (ROOT / "docs/ONBOARDING.md").read_text(encoding="utf-8")
    for anker in ("Lesereihenfolge mit Zeitbudget", "Erster sicherer PR",
                  "Komplexitätsbudget", "Falsifikator", "EMERGENCY-RECOVERY.md",
                  "RELEASE-POLICY.md"):
        assert anker in onboarding, f"ONBOARDING ohne Anker {anker!r} (#46)"
    for stale in ("50-foundation/registry.nix", "Ausnahme-Standard (Prio 2)",
                  "deine-domain.tld"):
        assert stale not in onboarding, f"ONBOARDING mit Altstand {stale!r} (#46)"
    contributing = (ROOT / "CONTRIBUTING.md").read_text(encoding="utf-8")
    assert "ONBOARDING.md" in contributing and "CHANGELOG.md" in contributing
    print("OK docs_spiderweb: 7 Negativ-/Positivfaelle + Repo gruen + Einstiegspfad-Anker #46.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
