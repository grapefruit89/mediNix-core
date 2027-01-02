#!/usr/bin/env python3
"""Buendel-1-Meta-Gate: #201 P2, #210, #202, #45.

Eine Stufe SSO -> Sicht, messbar und deterministisch:
- #202: Doku-Allowlist nur mit Grund + Ablauf, Zaehler-Ratsche (38/19/25).
- #45: Doku-Drift-Ratsche, abgeloeste Begriffe in normativen Texten rot
  (Gesetz/Profil/Handoff + docs/adr/ADR-*.md; #40/#264-Fragen bleiben offen).
- #201: Invarianten/Ausnahmen mit Ablauf + Kriterium, Register-Lebenszyklus,
  generierte Sichten als generiert markiert.
- #210: registry_ssot in verify + Gate-Registry verdrahtet, D10 im Register.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ALLOWLIST_MAX = {"frontmatter": 38, "backlink": 19, "orphan": 25}
# Abgeloeste Begriffe: Begriff -> Grund (Ratsche, nur erweitern).
DRIFT_TERMS = {
    "medien_dekaden": "durch D5/PR #39 abgeschafft (#45)",
}
NORMATIVE = ("docs/gesetz/00-gesetz.md", "docs/gesetz/05-profil.md", "docs/ADMIN-HANDOFF.md")
# #45: ADRs sind normative Texte (Issue-Files docs/adr/), Drift-Begriffe auch dort rot.
NORMATIVE_GLOBS = ("docs/adr/ADR-*.md",)
DATE = re.compile(r"^\d{4}-\d{2}-\d{2}$")


def check_allowlist(entries: list[dict]) -> list[str]:
    errors: list[str] = []
    counts: dict[str, int] = {}
    for entry in entries:
        kind = entry.get("kind", "?")
        counts[kind] = counts.get(kind, 0) + 1
        if not entry.get("reason"):
            errors.append(f"Allowlist ohne Grund: {kind} {entry.get('path')}")
        if not DATE.match(str(entry.get("expires", ""))):
            errors.append(f"Allowlist ohne Ablauf: {kind} {entry.get('path')}")
    for kind, maximum in ALLOWLIST_MAX.items():
        if counts.get(kind, 0) > maximum:
            errors.append(f"Allowlist-Ratsche {kind}: {counts[kind]} > {maximum}")
    return errors


def check_drift(texts: dict[str, str]) -> list[str]:
    return [
        f"Drift-Begriff {term!r} in {path} ({reason})"
        for path, text in texts.items()
        for term, reason in DRIFT_TERMS.items()
        if term in text
    ]


def check_invarianten(data: dict) -> list[str]:
    errors: list[str] = []
    ids = [i.get("id") for i in data.get("invarianten", [])]
    if len(ids) != len(set(ids)) or not ids:
        errors.append(f"Invarianten-IDs nicht eindeutig/leer: {ids}")
    for inv in data.get("invarianten", []):
        for field in ("eigentuemer", "gate", "beweisstufe", "messgroesse", "schwelle"):
            if not inv.get(field):
                errors.append(f"Invariante {inv.get('id')} ohne {field}")
    for aus in data.get("ausnahmen", []):
        if not DATE.match(str(aus.get("expires", ""))) or not aus.get("kriterium"):
            errors.append(f"Ausnahme {aus.get('id')} ohne Ablauf/Kriterium")
    return errors


def check_register(data: dict) -> list[str]:
    errors: list[str] = []
    register = data.get("register", [])
    ids = {e.get("id") for e in register}
    for entry in register:
        if entry.get("status") not in ("proposed", "accepted", "superseded"):
            errors.append(f"Register {entry.get('id')} Status ungueltig")
        sup = entry.get("superseded_by")
        if sup is not None and sup not in ids:
            errors.append(f"Register {entry.get('id')} superseded_by {sup} fehlt")
        if entry.get("beweisstufe") not in ("code", "ci", "host", "betrieb"):
            errors.append(f"Register {entry.get('id')} Beweisstufe ungueltig")
    if "D10" not in ids:
        errors.append("Register D10 (Registry-SSOT, #210) fehlt")
    return errors


def check(root: Path = ROOT) -> list[str]:
    errors: list[str] = []
    allow = json.loads((root / "tools/checks/docs-spiderweb-allowlist.json").read_text(encoding="utf-8"))
    errors += check_allowlist(allow["entries"])
    texts = {p: (root / p).read_text(encoding="utf-8", errors="ignore") for p in NORMATIVE}
    for pattern in NORMATIVE_GLOBS:
        for adr in sorted(root.glob(pattern)):
            texts[str(adr.relative_to(root))] = adr.read_text(encoding="utf-8", errors="ignore")
    errors += check_drift(texts)
    inv = json.loads((root / "docs/agents/invarianten.json").read_text(encoding="utf-8"))
    errors += check_invarianten(inv)
    reg = json.loads((root / "docs/agents/entscheidungsregeln.json").read_text(encoding="utf-8"))
    errors += check_register(reg)
    verify = (root / "tools/verify.sh").read_text(encoding="utf-8")
    for needle in ("registry_ssot", "bundle1_meta"):
        if needle not in verify:
            errors.append(f"verify.sh ohne {needle} (#210)")
    gate_reg = (root / "tools/gate/registry.json").read_text(encoding="utf-8")
    for needle in ("governance.registry-ssot", "governance.bundle1-meta"):
        if needle not in gate_reg:
            errors.append(f"Gate-Registry ohne {needle} (#210)")
    for doc in ("docs/VERFASSUNG.md", "docs/LANDKARTE.md"):
        if "Generiert aus" not in (root / doc).read_text(encoding="utf-8"):
            errors.append(f"{doc} nicht als generiert markiert (#201)")
    return errors


def main() -> int:
    errors = check()
    for err in errors:
        print(f"FAIL: {err}")
    if errors:
        return 1
    print("OK bundle1_meta: Allowlist-Ratsche, Drift, Invarianten, Register, Verdrahtung")
    return 0


if __name__ == "__main__":
    sys.exit(main())
