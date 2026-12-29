#!/usr/bin/env python3
"""Doku-Spinnennetz-Gate (#187-#191).

Ein Gate, fuenf Faden:
- #187 Orphan: jede aktive Doku ist ueber die generierte Navigation
  erreichbar; Archiv/generiert nur per Allowlist mit Grund.
- #188 Doku-Spalte: Karten-Spalte wird in tools/gesetz/karte.py aus
  Header + Doku-Backlinks abgeleitet (Drift faengt karte.py --check).
- #189 Navigation: docs/NAVIGATION-INDEX.md wird aus Frontmatter/H1
  generiert; Hand-Edit am Spiegel ist Drift und wird rot.
- #190 Frontmatter-Minimum: Kern-Doku braucht title + gueltigen status;
  Bestand nur per Allowlist (Ratsche), neue Doku ohne -> rot.
- #191 Backlink Doku -> Nix: referenzierte Repo-Pfade muessen existieren;
  historische Pfade nur per Allowlist mit Grund.

Allowlist: tools/checks/docs-spiderweb-allowlist.json, Eintraege
{kind, path, reason}. Tote Eintraege (Datei weg) werden rot.
- #72/#56 Doku-Standards: Zielgroessen-Ratsche + schlanke Metadaten
  (tools/checks/docs_standards.py), hier mitverdrahtet.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ALLOWLIST = "tools/checks/docs-spiderweb-allowlist.json"
NAV_INDEX = "docs/NAVIGATION-INDEX.md"
EXCLUDED_DIRS = {"archive"}  # explizit dokumentiert, #187/#189
FRONTMATTER_EXEMPT_DIRS = {"archive", "agents", "anchors"}  # eigene Schemata
REQUIRED_FIELDS = ("title", "status")
VALID_STATUS = {"active", "draft", "historical", "archived", "superseded", "accepted"}
PATH_REF = re.compile(r"`((?:5-medinix-core|tools|packages)/[A-Za-z0-9_./-]+\.(?:nix|py|sh|json|md))`")
LINK = re.compile(r"\[[^\]]*\]\(([^)\s]+)\)")


def frontmatter(text: str) -> dict[str, str]:
    if not text.startswith("---"):
        return {}
    end = text.find("\n---", 3)
    if end < 0:
        return {}
    return dict(re.findall(r"^([A-Za-z_]+):\s*(.+?)\s*$", text[3:end], re.M))


def title_of(path: Path, text: str) -> str:
    fm = frontmatter(text)
    if fm.get("title"):
        return fm["title"].strip("\"'")
    m = re.search(r"^#\s+(.+)$", text, re.M)
    return m.group(1).strip() if m else path.stem


def docs(root: Path) -> list[Path]:
    return sorted((root / "docs").rglob("*.md"))


def is_active(root: Path, path: Path) -> bool:
    rel = path.relative_to(root)
    if rel.as_posix() == NAV_INDEX:
        return False
    return not (len(rel.parts) > 2 and rel.parts[1] in EXCLUDED_DIRS)


def generate_navigation(root: Path) -> str:
    groups: dict[str, list[str]] = {}
    for path in docs(root):
        if not is_active(root, path):
            continue
        rel = path.relative_to(root)
        text = path.read_text(encoding="utf-8", errors="ignore")
        fm = frontmatter(text)
        status = fm.get("status", "—").strip("\"'")
        group = rel.parts[1] if len(rel.parts) > 2 else "(root)"
        link = rel.relative_to("docs").as_posix()
        groups.setdefault(group, []).append(
            f"- [{title_of(path, text)}]({link}) — `{rel.as_posix()}` · Status: {status}"
        )
    lines = [
        "---",
        "title: NAVIGATION-INDEX — generierte Doku-Navigation",
        "status: active",
        "---",
        "",
        "# NAVIGATION-INDEX — generierte Doku-Navigation",
        "",
        "<!-- generiert: python3 -B tools/checks/docs_spiderweb.py --write · nicht von Hand bearbeiten -->",
        "",
        "Jede aktive Doku unter `docs/` ist hier verlinkt (#187/#189).",
        "Archiv (`docs/archive/`) ist ausgenommen und per Allowlist begruendet.",
        "",
    ]
    for group in sorted(groups):
        lines += [f"## {group}", ""] + sorted(groups[group]) + [""]
    return "\n".join(lines).rstrip() + "\n"


def load_allowlist(root: Path) -> list[dict]:
    path = root / ALLOWLIST
    if not path.exists():
        return []
    return json.loads(path.read_text(encoding="utf-8"))["entries"]


def check(root: Path = ROOT) -> list[str]:
    errors: list[str] = []
    allow = load_allowlist(root)
    allowed = {(e["kind"], e["path"]) for e in allow}
    for entry in allow:
        if not entry.get("reason"):
            errors.append(f"Allowlist ohne Grund: {entry}")
        # Tote Eintraege rot (#187); backlink-Pfade duerfen fehlen (historisch).
        if entry["kind"] in ("orphan", "frontmatter") and not (root / entry["path"]).exists():
            errors.append(f"toter Allowlist-Eintrag: {entry['kind']} {entry['path']}")

    # #189 Navigation generiert + Drift, #187 Orphan = aktive Doku fehlt dort.
    nav_path = root / NAV_INDEX
    expected = generate_navigation(root)
    if not nav_path.exists():
        errors.append(f"{NAV_INDEX} fehlt; generieren mit docs_spiderweb.py --write")
        nav_text = ""
    else:
        nav_text = nav_path.read_text(encoding="utf-8")
        if nav_text != expected:
            errors.append(
                f"{NAV_INDEX} driftet gegen Generator (Hand-Edit oder neue Doku); "
                "regenerieren mit docs_spiderweb.py --write"
            )
    linked = set()
    for target in LINK.findall(nav_text):
        linked.add((Path("docs") / target.split("#")[0]).as_posix())
    for path in docs(root):
        rel = path.relative_to(root).as_posix()
        if is_active(root, path) and rel not in linked and ("orphan", rel) not in allowed:
            errors.append(f"Orphan (#187): {rel} nicht in {NAV_INDEX} verlinkt")

    # #190 Frontmatter-Minimum Kern-Doku.
    for path in docs(root):
        rel = path.relative_to(root)
        if len(rel.parts) > 2 and rel.parts[1] in FRONTMATTER_EXEMPT_DIRS:
            continue
        if rel.as_posix() == NAV_INDEX:
            continue
        fm = frontmatter(path.read_text(encoding="utf-8", errors="ignore"))
        missing = [f for f in REQUIRED_FIELDS if not fm.get(f)]
        status = fm.get("status", "").strip("\"'").lower()
        if status and status not in VALID_STATUS:
            missing.append(f"status={status!r} ungueltig")
        if missing and ("frontmatter", rel.as_posix()) not in allowed:
            errors.append(f"Frontmatter (#190): {rel.as_posix()} fehlt {missing}")

    # #191 Backlink Doku -> Nix/Pfade.
    for path in docs(root):
        rel = path.relative_to(root).as_posix()
        if len(path.relative_to(root).parts) > 2 and path.relative_to(root).parts[1] in EXCLUDED_DIRS:
            continue
        text = path.read_text(encoding="utf-8", errors="ignore")
        for ref in sorted(set(PATH_REF.findall(text))):
            if not (root / ref).exists() and ("backlink", ref) not in allowed:
                errors.append(f"Backlink (#191): {rel} referenziert fehlenden Pfad {ref}")

    # #72/#56: Standards-Gate mitlaufen lassen, sobald es im Repo liegt;
    # fehlende Baseline ist dann rot (fail-closed, kein stilles Aus).
    if (root / "tools/checks/docs_standards.py").is_file():
        sys.path.insert(0, str(Path(__file__).resolve().parent))
        import docs_standards

        errors.extend(docs_standards.check(root))
    return errors


def main() -> int:
    if "--write" in sys.argv[1:]:
        (ROOT / NAV_INDEX).write_text(generate_navigation(ROOT), encoding="utf-8")
        print(f"{NAV_INDEX} generiert")
        return 0
    errors = check()
    if errors:
        for err in errors[:40]:
            print(f"FAIL: {err}")
        if len(errors) > 40:
            print(f"FAIL: ... {len(errors) - 40} weitere")
        return 1
    active = sum(1 for p in docs(ROOT) if is_active(ROOT, p))
    print(f"OK docs_spiderweb: {active} aktive Doku verlinkt, Frontmatter/Backlinks geprueft.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
