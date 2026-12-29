#!/usr/bin/env python3
"""Klassifikations-Konsistenz LEGACY-VAULT-KLASSIFIKATION (Refs #7/#101/#102).

Prueft die Bilanz gegen sich selbst: 18 Deep-Dive-Themen mit Status,
Summen 3+12+1+2=18, Quellen-Zahlen 67/217, keine Schliess-Keywords,
keine Secret-/Domain-Werte, Frontmatter fuer das Spiderweb-Gate.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DOC = ROOT / "docs/meta/LEGACY-VAULT-KLASSIFIKATION.md"
STATUSES = ("übernommen", "teilweise", "offen", "Halde/Host")


def check(text: str) -> list[str]:
    errors: list[str] = []
    if not text.startswith("---\ntitle: LEGACY-VAULT-KLASSIFIKATION"):
        errors.append("Frontmatter title fehlt")
    if "\nstatus: active\n" not in text:
        errors.append("Frontmatter status fehlt")
    rows = re.findall(
        r"^\| #(\d+) [^|]+\| (übernommen|teilweise|offen|Halde/Host) \|",
        text, re.M)
    if len(rows) != 18:
        errors.append(f"Deep-Dive-Zeilen {len(rows)} != 18")
    counts = {s: 0 for s in STATUSES}
    for _num, status in rows:
        status = status.strip()
        if status not in counts:
            errors.append(f"unbekannter Status {status!r}")
        else:
            counts[status] += 1
    expected = {"übernommen": 3, "teilweise": 12, "offen": 1, "Halde/Host": 2}
    if counts != expected:
        errors.append(f"Status-Summen {counts} != {expected}")
    if "3 übernommen + 12 teilweise + 1 offen + 2 Halde/Host = 18" not in text:
        errors.append("Summenzeile #7 fehlt oder falsch")
    for needle in ("67 Dateien", "217 Dateien", "67/67", "217/217",
                   "10 Fundgruppen", "19 Gruppen", "14 Antipattern-Gruppen",
                   "3 Domänen", "nicht-prüfbar", "Keine Löschung"):
        if needle not in text:
            errors.append(f"Bilanz-Angabe fehlt: {needle}")
    for ref in ("Refs #7", "Refs #101", "Refs #102"):
        if ref not in text:
            errors.append(f"{ref} fehlt")
    if re.search(r"\b(Closes|Fixes|Resolves)\s+#", text):
        errors.append("Schliess-Keyword verboten (nur Refs)")
    if re.search(r"(?i)(password|passwd|api[_-]?key|secret)\s*[:=]\s*\S+", text):
        errors.append("moeglicher Secret-Wert in der Klassifikation")
    return errors


def main() -> int:
    text = DOC.read_text(encoding="utf-8")
    errors = check(text)
    assert errors == [], errors
    # Negativfaelle: jede Mutation muss rot werden.
    mutations = [
        text.replace("| #3 `media.slice` + ManagedOOM | offen |",
                     "| #3 `media.slice` + ManagedOOM | übernommen |"),
        text.replace("217 Dateien", "200 Dateien"),
        text + "\nCloses #7\n",
        text.replace("status: active", "status: unbekannt"),
        "\n".join(l for l in text.splitlines() if not l.startswith("| #9 ")),
    ]
    for i, mutated in enumerate(mutations):
        assert check(mutated), f"Negativfall {i} blieb gruen"
    print("OK legacy_vault_klassifikation: 18 Themen (3/12/1/2), "
          "67+217 Dateien, 5 Negativfaelle rot.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
