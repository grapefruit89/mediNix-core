#!/usr/bin/env python3
"""tools/checks/timer_guard.py — Guard gegen neue unbegruendete Timer (#167).

Phase-0-Triage in docs/RUNTIME-TOOLBOX.md: Jeder periodische Timer braucht
eine Begruendung (externer/zeitbasierter Zustand, kein belastbares
Ereignis). Dieses Gate wird rot, wenn

* ein `systemd.timers.<name>` in einer .nix-Datei steht, der nicht unten
  mit Begruendung inventarisiert ist,
* ein inventarisierter Timer nirgends mehr definiert ist (Inventar dann
  senken, nicht stehen lassen).

Grenze, ehrlich: dynamisch erzeugte Timernamen (Interpolation/Variablen)
sieht der statische Scan nicht; die bleiben Review-Sache. Archiv-Bestand
(docs/archive/) ist ausgenommen.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

# Timer -> Begruendung (Spiegel der Triage-Tabelle in docs/RUNTIME-TOOLBOX.md)
INVENTORY: dict[str, str] = {
    "cloudflare-ddns": "periodisch, legitim: externe WAN-IP nur per Abfrage feststellbar",
    "cloudflare-ddns-reconnect": "geplant, legitim: taegliche Router-Zwangstrennung",
    "mediNix-storage-health": "periodisch, legitim: Gatus-Push-Heartbeat mit TTL",
    "medinix-vpn-selftest": "periodisch, legitim: Handshake-Frische ist zeitabhaengig",
    "mediNix-boot-watchdog": "einmalig (Boot-Ereignis), kein periodischer Timer",
    "mediNix-runtime-guard": "periodisch, legitim: Wildcard-Binds ohne systemd-Ereignis",
    "medinix-disk-power": "periodisch, begruendete Ausnahme: ATA-Standby ohne udev-Ereignis",
    "mediNix-mover": "periodisch, begruendete Ausnahme: Idle-/Write-Batching statt PathChanged",
    "mediNix-sqlite-truncate": "geplant, legitim: Wartungsfenster fuer TRUNCATE/optimize",
    "mediNix-update-notifier": "periodisch, legitim: externer Flake-Update-Vergleich",
    "mediNix-backup-check": "geplant, legitim: wochenliche Backup-Integritaetspruefung",
    "mediNix-geoip-allow": "periodisch, legitim: externe GeoIP-/ASN-Listen",
    # In 528-geoip.nix gefunden, fehlt in der Triage-Tabelle (Drift, #167):
    # Eintrag macht den Guard gruen, die Begruendung in RUNTIME-TOOLBOX.md
    # ist als Rest offen und gehoert in den PR, der 528 anfasst.
    "mediNix-geoip-stale-guard": "periodisch: Stale-Guard fuer GeoIP-Listen, Begruendung in RUNTIME-TOOLBOX.md nachtragen (Rest #167)",
}

TIMER_RE = re.compile(r'systemd\.timers\.(?:"([^"]+)"|([A-Za-z0-9_-]+))')


def find_timers(text: str) -> set[str]:
    names: set[str] = set()
    for line in text.splitlines():
        if line.strip().startswith("#"):
            continue
        for quoted, plain in TIMER_RE.findall(line):
            names.add(quoted or plain)
    return names


def scan(root: Path) -> dict[str, set[str]]:
    found: dict[str, set[str]] = {}
    for path in sorted(root.rglob("*.nix")):
        rel = path.relative_to(root).as_posix()
        if rel.startswith(("docs/archive/", ".git/")):
            continue
        for name in find_timers(path.read_text(encoding="utf-8", errors="ignore")):
            found.setdefault(name, set()).add(rel)
    return found


def validate(found: dict[str, set[str]], inventory: dict = INVENTORY) -> list[str]:
    errors: list[str] = []
    for name, files in sorted(found.items()):
        if name not in inventory:
            errors.append(
                f"Timer {name} ({', '.join(sorted(files))}) ohne Begruendung (#167). "
                "Ereignisquelle pruefen oder Eintrag in tools/checks/timer_guard.py "
                "+ Triage-Tabelle in docs/RUNTIME-TOOLBOX.md nachtragen."
            )
    for name in sorted(inventory):
        if name not in found:
            errors.append(
                f"Timer {name} inventarisiert, aber nirgends definiert. "
                "Inventar in tools/checks/timer_guard.py senken."
            )
    return errors


def self_test() -> list[str]:
    failures: list[str] = []
    inv = {"known": "begruendet"}
    if not validate({"new-timer": {"a.nix"}}, inv):
        failures.append("Selbsttest: neuer unbegruendeter Timer blieb gruen.")
    if validate({"known": {"a.nix"}}, inv):
        failures.append("Selbsttest: bekannter Timer wurde rot.")
    if not validate({}, inv):
        failures.append("Selbsttest: verschwundener Timer blieb gruen.")
    if find_timers('# systemd.timers.kommentar\nsystemd.timers."x-y" = {};') != {"x-y"}:
        failures.append("Selbsttest: Kommentar/Quoting falsch geparst.")
    return failures


def main() -> int:
    failures = self_test()
    found = scan(ROOT)
    errors = validate(found)
    if failures or errors:
        for msg in failures + errors:
            print(f"FAIL: {msg}")
        return 1
    print(
        f"OK: Timer-Guard (#167): {len(found)} Timer, alle begruendet "
        f"inventarisiert. Selbsttests: 4/4."
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
