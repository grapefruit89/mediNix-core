#!/usr/bin/env python3
"""Gate zu Issue #66: Legacy-Secrets-Rotationsregister ehrlich halten.

- Status nur aus Enum; Status != unknown verlangt Datum + Beleg.
- Keine Secret-Muster im Register (Werte sind verboten, nur Kategorien).
- Ratsche: unknown-Zeilen duerfen nur sinken (Baseline), nie still gruen:
  die offene Zahl wird immer ausgegeben.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
REGISTER = ROOT / "docs" / "LEGACY-SECRETS-ROTATION.md"
BASELINE_UNKNOWN = 5
STATUSES = {"unknown", "rotated", "revoked", "proven-invalid", "justified-uncritical"}
SECRET_PATTERNS = [
    r"BEGIN [A-Z ]*PRIVATE KEY",
    r"ENC\[",
    r"AGE-SECRET-KEY-",
    r"ghp_[A-Za-z0-9]{20,}",
    r"sk-[A-Za-z0-9]{20,}",
]


def parse_rows(text):
    rows = []
    for line in text.splitlines():
        if not line.startswith("|") or "---" in line or "Quelle" in line:
            continue
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if len(cells) == 6:
            rows.append(cells)
    return rows


def check(text):
    errors = []
    for pat in SECRET_PATTERNS:
        if re.search(pat, text):
            errors.append(f"Secret-Muster im Register: {pat}")
    rows = parse_rows(text)
    if not rows:
        errors.append("keine Register-Zeilen gefunden")
    unknown = 0
    for quelle, kat, _weg, status, datum, beleg in rows:
        if status not in STATUSES:
            errors.append(f"{quelle}/{kat}: Status '{status}' nicht im Enum")
            continue
        if status == "unknown":
            unknown += 1
        else:
            if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", datum):
                errors.append(f"{quelle}/{kat}: Status {status} ohne Datum YYYY-MM-DD")
            if not beleg:
                errors.append(f"{quelle}/{kat}: Status {status} ohne Beleg")
    if unknown > BASELINE_UNKNOWN:
        errors.append(f"unknown-Ratsche gerissen: {unknown} > Baseline {BASELINE_UNKNOWN}")
    return errors, unknown, len(rows)


def main():
    text = REGISTER.read_text(encoding="utf-8")
    errors, unknown, total = check(text)
    # Negativtests (Mutationen muessen rot werden)
    mut = text.replace("| unknown | | |", "| rotated | | |", 1)
    assert check(mut)[0], "Mutation rotated ohne Datum/Beleg nicht rot"
    mut = text + "\nENC[secret]\n"
    assert check(mut)[0], "Mutation ENC[ nicht rot"
    mut = text + "| x | y | z | unknown | | |\n"
    assert check(mut)[0], "Mutation unknown ueber Baseline nicht rot"
    mut = text.replace("| unknown | | |", "| erledigt | 2026-12-29 | #66 |", 1)
    assert check(mut)[0], "Mutation Status ausserhalb Enum nicht rot"
    print(f"legacy-secrets-rotation: {total} Zeilen, {unknown} unknown (Baseline {BASELINE_UNKNOWN}), 4 Mutationen rot")
    if errors:
        print("FAIL:", *errors, sep="\n  ")
        return 1
    print("OK (offene Rotation bleibt sichtbar, nicht still gruen)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
