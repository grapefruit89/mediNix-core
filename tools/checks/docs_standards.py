#!/usr/bin/env python3
"""Doku-Standards-Gate: Zielgroessen-Ratsche (#72) + Metadaten schlank (#56).

#72: Zielgroessen je Dokumenttyp als messbare Decken (Zeilen). Bestand
ueber der Decke ist in docs-size-baseline.json eingefroren; rot wird nur
Verschlechterung: neues Dokument ueber Decke, Wachstum eines
eingefrorenen Dokuments, oder veralteter Baseline-Eintrag (Datei weg
oder inzwischen unter der Decke -> Eintrag streichen, Ratsche zieht an).
Keine Massen-Edits: Schrumpfen ist freiwillig, Wachsen ist der Fehler.

Ausgenommen mit Grund: Gesetz/Verfassung (Ausnahme laut #72), Archiv und
Audit (Belege, keine Leser-Doku), agents/anchors (eigene Schemata,
wie im Spiderweb-Gate), generierte Spiegel (_-Dateien, NAVIGATION-INDEX).

#56: Metadaten nur, was Gates wirklich lesen. Pflicht bleibt das
Spiderweb-Minimum (title + status). id/ref.code werden geprueft, WENN
sie dastehen (Eindeutigkeit bzw. Ziel existiert); eine neue Pflicht fuer
alle Dokumente gibt es bewusst nicht (kein Leser, Massen-Edit ohne
Nutzen). ADR-ids prueft bereits tools/checks/graph.py, provides/requires
leben in den nixmeta-Headern. Bekannte id-Dubletten sind in der Baseline
eingefroren; neue Dubletten werden rot.

Verdrahtung: docs_spiderweb.check() ruft check() hier auf, sobald diese
Datei im Repo liegt (verify --fast); Baseline fehlt dann = rot.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BASELINE = "tools/checks/docs-size-baseline.json"
EXEMPT_DIRS = {"archive", "audit", "agents", "anchors"}
# Zielgroessen aus #72 (Zeilen): ADR 1-2 Seiten, README 100-300,
# Runbook 200-500, Architektur 300-600, sonstige Doku 400.
CAPS = {"adr": 160, "readme": 300, "runbook": 500, "arch": 600, "docs": 400}


def classify(rel: str) -> str | None:
    """Dokumenttyp oder None (ausgenommen). Nur docs/ + README.md im Scope."""
    parts = rel.split("/")
    name = parts[-1]
    if name.startswith("_") or rel == "docs/NAVIGATION-INDEX.md":
        return None
    if parts[0] == "docs" and len(parts) > 2 and parts[1] in EXEMPT_DIRS:
        return None
    if rel.startswith("docs/gesetz/"):
        return None
    if rel.startswith("docs/adr/"):
        return "adr"
    if "runbook" in name.lower():
        return "runbook"
    if name == "README.md":
        return "readme"
    if rel.startswith("docs/arch/"):
        return "arch"
    if parts[0] == "docs":
        return "docs"
    return None


def scope_files(root: Path) -> list[str]:
    out = []
    for path in sorted(root.rglob("*.md")):
        rel = path.relative_to(root).as_posix()
        if ".git" in path.parts:
            continue
        if rel.startswith("docs/") or path.name == "README.md":
            if classify(rel) is not None:
                out.append(rel)
    return out


def frontmatter(text: str) -> str:
    if not text.startswith("---"):
        return ""
    end = text.find("\n---", 3)
    return text[3:end] if end >= 0 else ""


def check(root: Path = ROOT) -> list[str]:
    errors: list[str] = []
    baseline_path = root / BASELINE
    if not baseline_path.is_file():
        return [f"Doku-Standards (#72): {BASELINE} fehlt (fail-closed)"]
    try:
        baseline = json.loads(baseline_path.read_text(encoding="utf-8"))
    except ValueError as exc:
        return [f"Doku-Standards (#72): Baseline unlesbar: {exc}"]
    frozen = {e["path"]: e for e in baseline.get("overCap", [])}
    known_dupes = baseline.get("knownDuplicateIds", {})

    ids: dict[str, list[str]] = {}
    seen_over: set[str] = set()
    for rel in scope_files(root):
        text = (root / rel).read_text(encoding="utf-8", errors="ignore")
        kind = classify(rel)
        cap = CAPS[kind]
        lines = len(text.splitlines())
        if lines > cap:
            seen_over.add(rel)
            entry = frozen.get(rel)
            if entry is None:
                errors.append(
                    f"Zielgroesse (#72): {rel} {lines} Zeilen > Decke {cap} ({kind}); "
                    "kuerzen/teilen statt Baseline erweitern"
                )
            elif lines > entry["lines"]:
                errors.append(
                    f"Zielgroesse (#72): {rel} gewachsen {entry['lines']} -> {lines} "
                    f"Zeilen (Decke {cap}); Wachstum ist die Verschlechterung"
                )
        # #56: Metadaten nur pruefen, wenn vorhanden.
        fm = frontmatter(text)
        m = re.search(r"^id:\s*(.+?)\s*$", fm, re.M)
        if m:
            ids.setdefault(m.group(1).strip("\"'"), []).append(rel)
        for ref in re.findall(r"^\s*ref\.code:\s*(.+?)\s*$", fm, re.M):
            for target in re.findall(r"[A-Za-z0-9_./-]+", ref):
                if "/" in target and not (root / target).exists():
                    errors.append(f"Metadaten (#56): {rel} ref.code zeigt auf fehlendes {target}")
    for rel, entry in frozen.items():
        if rel not in seen_over:
            if not (root / rel).exists():
                errors.append(f"Zielgroesse (#72): toter Baseline-Eintrag {rel}")
            else:
                errors.append(
                    f"Zielgroesse (#72): {rel} inzwischen unter der Decke; "
                    "Baseline-Eintrag streichen (Ratsche)"
                )
        if not entry.get("reason"):
            errors.append(f"Zielgroesse (#72): Baseline-Eintrag ohne Grund: {rel}")
    for doc_id, paths in sorted(ids.items()):
        if len(paths) > 1 and sorted(paths) != sorted(known_dupes.get(doc_id, [])):
            errors.append(f"Metadaten (#56): id {doc_id!r} doppelt: {sorted(paths)}")
    for doc_id, paths in known_dupes.items():
        if sorted(ids.get(doc_id, [])) != sorted(paths):
            errors.append(
                f"Metadaten (#56): eingefrorene id-Dublette {doc_id!r} veraendert; "
                "Baseline nachziehen (Ratsche)"
            )
    return errors


def main() -> int:
    errors = check()
    for err in errors[:40]:
        print(f"FAIL: {err}")
    if errors:
        return 1
    print(f"OK docs_standards: {len(scope_files(ROOT))} Dokumente in Zielgroesse/Baseline, Metadaten schlank geprueft.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
