#!/usr/bin/env python3
"""dendritic_check — das Architektur-Gesetz (ADR-0000 §16), mechanisch geprueft.

Leitsatz: **Dendritisch > Konsolidierung > Splitterdateien.**
(Fachliche Selbststaendigkeit schlaegt Dateigroessen-Optimierung; Atomaritaet
schlaegt Fragmentierung.)

Artikel I   Ein Programm = eine Datei. Eine Moduldatei `5X-*/NNN-*.nix`
            registriert hoechstens EINEN Dienst — gezaehlt werden sowohl
            literale `medinix.manifest.<name> = {`-Eintraege als auch die
            `name = "..."`-Aufrufe der Arr-Factory.
Artikel II  Keine Splitterdateien (`*-options.nix`, `*-systemd.nix`,
            `*-firewall.nix`, ...) und keine Modul-Importe: alles, was exklusiv
            zu einem Programm gehoert, bleibt in seiner Datei; geteilte Mechanik
            ist eine explizite `kind: library`-Datei.
Artikel III Einzige Ausnahme ist das untrennbare Arr-Kern-Trio
            `53-acquisition/531-core-arrs.nix` (Sonarr/Radarr/Prowlarr).

Exit 1 = Verstoss. Die Ausnahme steht als Konstante im Code, nicht in einer
Konfigurationsdatei: ein zweites Buendel ist damit automatisch rot.
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DECADES = ROOT / "5-medinix-core"

MODULE_DIR = re.compile(r"^\d{2}-")
MODULE_FILE = re.compile(r"^\d{3}-.*\.nix$")

# Artikel I: Dienst-Registrierungen einer Datei
MANIFEST = re.compile(r'medinix\.manifest\.(?:([A-Za-z0-9_-]+)|"([A-Za-z0-9_-]+)")\s*=\s*\{')
ARR_FACTORY_CALL = re.compile(r"\./arr-factory\.nix\b")
ARR_NAME = re.compile(r'(?m)^\s*name = "([a-z0-9][a-z0-9-]*)";')

# Artikel III: die eine erlaubte Ausnahme
TRIO_FILE = Path("53-acquisition/531-core-arrs.nix")
TRIO = {"sonarr", "radarr", "prowlarr"}

# Artikel II: verbotene Splitter-Endungen fuer Moduldateien
SPLITTER = re.compile(
    r"-(?:options|systemd|units|firewall|network|config|settings|hardening)\.nix$"
)

# Artikel II: geteilte Mechanik, die ein Modul importieren darf
LIBRARY_MODULES = {"500-framework", "503-policies", "506-smoke-tests"}

MODULE_IMPORT = re.compile(r"\./(\d{3}-[a-z0-9-]+)\.nix")


def module_files():
    out = []
    for path in sorted(DECADES.glob("[0-9][0-9]-*/*.nix")):
        if MODULE_DIR.match(path.parent.name) and MODULE_FILE.match(path.name):
            out.append(path)
    return out


def services_of(text):
    """Dienste, die diese Datei registriert (literal + Arr-Factory)."""
    found = {a or b for a, b in MANIFEST.findall(text)}
    if ARR_FACTORY_CALL.search(text):
        found |= set(ARR_NAME.findall(text))
    return found


def main():
    violations = []
    checked = 0

    for path in module_files():
        rel = path.relative_to(DECADES)
        text = path.read_text(encoding="utf-8")
        checked += 1

        # ── Artikel II: Splitterdateien ────────────────────────────────────
        if SPLITTER.search(path.name):
            violations.append(
                f"{rel}: Splitterdatei (Artikel II) — ein Programm bleibt in EINER Datei, "
                "geteilte Mechanik gehoert in eine `kind: library`-Datei"
            )

        # ── Artikel I: hoechstens ein Dienst pro Datei ─────────────────────
        services = services_of(text)
        if len(services) > 1:
            if rel == TRIO_FILE:
                if services != TRIO:
                    violations.append(
                        f"{rel}: Ausnahme (Artikel III) gilt nur fuer {sorted(TRIO)}, "
                        f"gefunden: {sorted(services)}"
                    )
            else:
                violations.append(
                    f"{rel}: {len(services)} Dienste in einer Datei "
                    f"({', '.join(sorted(services))}) — Artikel I verbietet Sammeldateien"
                )

        # ── Artikel II: kein Modul-Import eines anderen Moduls ─────────────
        for target in MODULE_IMPORT.findall(text):
            if target not in LIBRARY_MODULES:
                violations.append(
                    f"{rel}: importiert das Modul `{target}.nix` — Buendelung durch "
                    "Import ist Artikel II; geteilte Mechanik als `kind: library` anlegen"
                )

    if violations:
        print(f"dendritic: {len(violations)} Verstoss/Verstoesse (ADR-0000 §16)")
        for v in violations:
            print(f"  ROT  {v}")
        return 1

    print(
        f"dendritic: {checked} Moduldateien, 1 Programm = 1 Datei "
        f"(Ausnahme: {TRIO_FILE}) — Artikel I-III eingehalten"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
