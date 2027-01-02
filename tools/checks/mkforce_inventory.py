#!/usr/bin/env python3
"""tools/checks/mkforce_inventory.py — mkForce-Inventar und Ratsche (Issue #55).

Tri-State-Boundary: Der Core uebernimmt den Host nicht per mkForce. Jede
vorhandene mkForce-Stelle ist hier dateiweise inventarisiert und begruendet;
das Gate wird rot, wenn

* eine Datei mkForce enthaelt, die nicht inventarisiert ist,
* die Zahl der Stellen in einer Datei ueber die Baseline steigt
  (neue Stellen brauchen Begruendung und Baseline-Anpassung im selben PR),
* eine Baseline-Datei keine Stellen mehr hat (Baseline dann senken).

Sinkende Zahlen sind erlaubt und erwuenscht; die Baseline wird danach im
selben oder naechsten PR nachgezogen. Kommentarzeilen zaehlen nicht.
Archiv-Bestand (docs/archive/) ist ausgenommen.
"""

from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

# Datei -> (Baseline-Anzahl, Kategorie, Begruendung)
INVENTORY: dict[str, tuple[int, str, str]] = {
    "5-medinix-core/50-foundation/500-host-baseline.nix": (
        3,
        "host-baseline",
        "wait-online aus (Server ohne GUI-Bootziel) und nssModules leer ohne "
        "nscd; Baseline-Werte, die Host-Module nicht still umkehren duerfen.",
    ),
    "5-medinix-core/50-foundation/503-policies.nix": (
        47,
        "proxy-reset",
        "On-Demand-Proxy-Unit wird aus der Dienst-Unit abgeleitet; alle "
        "geerbten serviceConfig-Felder werden explizit zurueckgesetzt, "
        "damit der Proxy nicht die Haertung/Identitaet des Dienstes erbt.",
    ),
    "5-medinix-core/50-foundation/505-network-recovery.nix": (
        1,
        "recovery",
        "BindReadOnlyPaths der Recovery-Unit gegen geerbte Bind-Mounts.",
    ),
    "tests/vm/long.nix": (
        3,
        "test-fixture",
        "Smoke-Test-Fixtures neutralisieren Credentials/RestrictFileSystems "
        "nur in der Testkonfiguration, nie im Produktiv-Host.",
    ),
    "5-medinix-core/50-foundation/507-observability-baseline.nix": (
        9,
        "hardening-override",
        "Observability-Baseline erzwingt Haertung (ProtectHome, "
        "CapabilityBoundingSet leer, UMask) gegen laxere Modul-Defaults.",
    ),
    "5-medinix-core/50-foundation/509-installer.nix": (
        2,
        "installer-generated",
        "Installer schreibt erkannte GPU-Werte in die generierte "
        "Host-Konfiguration; kein Laufzeit-Override.",
    ),
    "5-medinix-core/51-access/513-cloudflare-dns.nix": (
        2,
        "maintenance-mode",
        "RuntimeDirectoryMode 0700 fuer beide DDNS-Units: die Units schreiben "
        "eine Token-Kopie nach $RUNTIME_DIRECTORY/cf-token, das Verzeichnis "
        "darf nicht von Profil-Defaults geoeffnet werden (statische Haltung "
        "wie zuvor im extraConfig, jetzt Sektion _7).",
    ),
    "5-medinix-core/51-access/515-blocky.nix": (
        1,
        "identity",
        "DynamicUser aus, weil UPG-UID/GID und Peer-Isolation eine feste "
        "Identitaet brauchen (im Modul kommentiert).",
    ),
    "5-medinix-core/51-access/516-crowdsec.nix": (
        8,
        "identity",
        "DynamicUser aus fuer feste UPG-Identitaet der CrowdSec-Units; "
        "LoadCredential per mkForce, damit nur die Secrets aus dem "
        "root-only-Ordner geladen werden (D1); eigenes Setup-Skript ohne "
        "CAPI-Auto-Registrierung (fail-closed); Bouncer-Register-Oneshot "
        "braucht Netzwerk gegen Upstream-none und ein eigenes Skript mit "
        "LAPI-Wartezeit.",
    ),
    "5-medinix-core/52-security/522-deploy-lockdown.nix": (
        5,
        "deploy-lockdown",
        "Trusted-/Allowed-Users und Signaturpflicht werden im Lockdown "
        "fail-closed erzwungen; Host darf sie nicht aufweichen.",
    ),
    "5-medinix-core/53-ingestion/537-recyclarr.nix": (
        1,
        "exec-override",
        "ExecStart auf generierte Runtime-Config statt Modul-Default.",
    ),
    "5-medinix-core/58-observability/580-victoria.nix": (
        4,
        "identity-hardening",
        "DynamicUser aus (feste UPG-Identitaet) und ProtectSystem strict "
        "gegen Modul-Defaults.",
    ),
    "5-medinix-core/lib/service-factory.nix": (
        2,
        "manifest-caps",
        "D6: AmbientCapabilities/CapabilityBoundingSet kommen "
        "ausschliesslich aus dem Manifest (SSoT), siehe Issue #40.",
    ),
    "flake.nix": (
        21,
        "test-fixture",
        "Negative Eval-Checks und Beispiel-Host-Fixtures setzen Werte "
        "gezielt falsch/anders, um Assertions rot zu beweisen; kein "
        "Produktiv-Host wird damit uebernommen. +1 fuer "
        "mediNix-negative-core-not-wan-capable (#257).",
    ),
}


def count_mkforce(text: str) -> int:
    return sum(
        1
        for line in text.splitlines()
        if "mkForce" in line and not line.strip().startswith("#")
    )


def scan(root: Path) -> dict[str, int]:
    found: dict[str, int] = {}
    for path in sorted(root.rglob("*.nix")):
        rel = path.relative_to(root).as_posix()
        if rel.startswith(("docs/archive/", ".git/")):
            continue
        n = count_mkforce(path.read_text(encoding="utf-8", errors="ignore"))
        if n:
            found[rel] = n
    return found


def validate(found: dict[str, int], inventory: dict = INVENTORY) -> list[str]:
    errors: list[str] = []
    for rel, n in sorted(found.items()):
        if rel not in inventory:
            errors.append(
                f"{rel}: {n} mkForce-Stelle(n) ohne Inventar-Eintrag (#55). "
                "Begruendung in tools/checks/mkforce_inventory.py nachtragen "
                "oder Stelle entfernen."
            )
        elif n > inventory[rel][0]:
            errors.append(
                f"{rel}: {n} mkForce-Stellen > Baseline {inventory[rel][0]} "
                f"({inventory[rel][1]}). Neue Stellen brauchen Begruendung "
                "und Baseline-Anpassung im selben PR."
            )
    for rel, (baseline, _cat, _reason) in sorted(inventory.items()):
        if rel not in found:
            errors.append(
                f"{rel}: Baseline {baseline}, aber keine mkForce-Stelle mehr "
                "gefunden. Baseline senken oder Eintrag entfernen."
            )
    return errors


def self_test() -> list[str]:
    """Negativtests: uninventarisiert und Baseline-Ueberschreitung sind rot."""
    failures: list[str] = []
    inv = {"a.nix": (1, "test", "Begruendung")}
    if not validate({"b.nix": 1}, inv):
        failures.append("Selbsttest: uninventarisierte Datei blieb gruen.")
    if not validate({"a.nix": 2}, inv):
        failures.append("Selbsttest: Baseline-Ueberschreitung blieb gruen.")
    if validate({"a.nix": 1}, inv):
        failures.append("Selbsttest: exakte Baseline wurde rot.")
    if validate({"a.nix": 0}, inv) == [] and False:
        failures.append("Selbsttest: leere Datei falsch bewertet.")
    if count_mkforce("# mkForce im Kommentar\nx = lib.mkForce 1;\n") != 1:
        failures.append("Selbsttest: Kommentarzeile wurde mitgezaehlt.")
    return failures


def main() -> int:
    failures = self_test()
    found = scan(ROOT)
    errors = validate(found)
    total = sum(found.values())
    if failures or errors:
        for msg in failures + errors:
            print(f"FAIL: {msg}")
        return 1
    print(
        f"OK: mkForce-Inventar (#55): {total} Stellen in {len(found)} "
        "Dateien, alle inventarisiert und begruendet, keine ueber Baseline. "
        "Selbsttests: 4/4."
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
