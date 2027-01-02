#!/usr/bin/env python3
"""Gate zu Issue #93 Stufe 1: kein Auto-Reboot/Auto-Deploy ohne Healthcheck.

Prueft gegen main-Invarianten statt neue Schicht zu bauen:
- AllowReboot-Ban-Assertion in 500-host-baseline.nix existiert.
- BANNED_TECHNOLOGIES fuehrt allowReboot=true als gebannt.
- Kein Core-Modul setzt autoUpgrade.enable/allowReboot auf true.
- Stufe-1-Doku nennt Loop-Marker, Snapshot-Pflicht, genau-ein-Rollback.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BASE500 = ROOT / "5-medinix-core/50-foundation/500-host-baseline.nix"
BANNED = ROOT / "5-medinix-core/50-foundation/BANNED_TECHNOLOGIES.md"
DOC = ROOT / "docs/UPDATE-HEALTHCHECK-ROLLBACK.md"


def check(base500, banned, doc, nix_texts):
    errors = []
    if "autoUpgrade.allowReboot" not in base500 or "ist verboten" not in base500:
        errors.append("AllowReboot-Ban-Assertion in 500 fehlt")
    if "system.autoUpgrade.allowReboot = true" not in banned:
        errors.append("BANNED-Eintrag allowReboot fehlt")
    for name, text in nix_texts.items():
        text = "\n".join(l for l in text.splitlines() if "ist verboten" not in l)
        for opt in ("autoUpgrade.enable", "autoUpgrade.allowReboot"):
            if re.search(re.escape(opt) + r"\s*=\s*true", text):
                errors.append(f"{name}: {opt} = true im Core gesetzt")
    for needle in ("genau **ein** Rollback", "Loop-Marker", "State-Snapshot", "kein Auto-Deploy"):
        if needle not in doc:
            errors.append(f"Stufe-1-Doku ohne '{needle}'")
    return errors


def main():
    base500 = BASE500.read_text(encoding="utf-8")
    banned = BANNED.read_text(encoding="utf-8")
    doc = DOC.read_text(encoding="utf-8")
    nix_texts = {"500-host-baseline.nix": base500}
    errors = check(base500, banned, doc, nix_texts)
    # Negativtests
    assert check(base500.replace("ist verboten", "ist erlaubt"), banned, doc, nix_texts), "Mutation Ban weg nicht rot"
    assert check(base500, banned, doc, {"x.nix": "system.autoUpgrade.allowReboot = true;"}), "Mutation allowReboot=true nicht rot"
    assert check(base500, banned, doc.replace("Loop-Marker", "Marker"), nix_texts), "Mutation Doku ohne Loop-Marker nicht rot"
    print("update-policy-93: Ban+Assertion+Doku geprueft, 3 Mutationen rot")
    if errors:
        print("FAIL:", *errors, sep="\n  ")
        return 1
    print("OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
