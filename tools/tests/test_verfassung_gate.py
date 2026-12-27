#!/usr/bin/env python3
"""Mutationstests fuer das Verfassungs-Gate (#131)."""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/checks"))
import verfassung_gate as vg  # noqa: E402

gesetz = vg.GESETZ.read_text(encoding="utf-8")
profil = vg.PROFIL.read_text(encoding="utf-8")

failures: list[str] = []
checks = 0


def expect(name: str, cond: bool) -> None:
    global checks
    checks += 1
    if not cond:
        failures.append(name)


expect("bestand-gruen", vg.validate(gesetz, profil, ROOT) == [])
expect("toter-backtick-pfad-rot", vg.validate(gesetz.replace("`tools/`", "`gibts-nicht/`", 1), profil, ROOT) != [])
expect("toter-link-rot", vg.validate(gesetz, profil, ROOT) == [] and vg.validate(gesetz + "\n[x](gibt-es-nicht.md)\n", profil, ROOT) != [])
expect("gesetz-unveraendert", "| **Profil** | `05-profil.md` |" in gesetz)
swapped = gesetz.replace("| **Gesetz** |", "| **TMP** |").replace("| **Profil** |", "| **Gesetz** |").replace("| **TMP** |", "| **Profil** |")
expect("vorrang-vertauscht-rot", vg.validate(swapped, profil, ROOT) != [])
expect("rang-satz-fehlt-rot", vg.validate(gesetz.replace("> **Rang.**", "> **Rang**"), profil, ROOT) != [])
missing_layer = gesetz.replace("| **Befund** |", "| **Bericht** |")
expect("schicht-fehlt-rot", vg.validate(missing_layer, profil, ROOT) != [])

if failures:
    print(f"FAIL verfassung-gate-tests: {failures} ({checks} Checks)")
    raise SystemExit(1)
print(f"OK verfassung-gate-tests: {checks} Checks (Bestand gruen, tote Backtick-Pfade und Links rot).")
