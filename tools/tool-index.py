#!/usr/bin/env python3
# tool: tool-index
# role: utility
# entry: python3 tools/tool-index.py --markdown
"""tool-index.py — Index aller Werkzeuge und Pakete mit Rolle und Einstieg.

Scannt die 3-Zeilen-Header unter ``tools/`` (ohne ratschen/, fixture/ und
__pycache__/) sowie die Paket-Verzeichnisse unter ``packages/`` oder
``5-medinix-core/packages/`` und gibt den Index maschinell sortiert aus.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

HIER = Path(__file__).resolve().parent
REPO = HIER.parent
SKIP_DIRS = {"ratschen", "fixture", "__pycache__"}
HOSTCTL_NAMES = {"medinix-hostctl", "hostctl"}


def kopf_lesen(pfad: Path) -> dict[str, str] | None:
    try:
        zeilen = pfad.read_text(encoding="utf-8", errors="replace").splitlines()
    except OSError:
        return None
    daten: dict[str, str] = {}
    for zeile in zeilen[:16]:
        for key in ("tool", "role", "entry"):
            praefix = f"# {key}:"
            if zeile.startswith(praefix):
                daten[key] = zeile[len(praefix):].strip()
    if not all(k in daten and daten[k] for k in ("tool", "role", "entry")):
        return None
    return daten


def scan_tools() -> list[dict[str, object]]:
    eintraege: list[dict[str, object]] = []
    for pfad in sorted(HIER.rglob("*")):
        if not pfad.is_file():
            continue
        if any(teil in SKIP_DIRS for teil in pfad.relative_to(HIER).parts):
            continue
        if pfad.suffix not in (".py", ".sh"):
            continue
        kopf = kopf_lesen(pfad)
        if kopf is None:
            continue
        eintraege.append({
            "tool": kopf["tool"],
            "role": kopf["role"],
            "entry": kopf["entry"],
            "files": [pfad.relative_to(REPO).as_posix()],
        })
    return eintraege


def scan_pakete() -> list[dict[str, object]]:
    basis = REPO / "packages"
    if not basis.is_dir():
        basis = REPO / "5-medinix-core" / "packages"
    if not basis.is_dir():
        return []
    eintraege: list[dict[str, object]] = []
    for ordner in sorted(p for p in basis.iterdir() if p.is_dir()):
        if ordner.name == "__pycache__":
            continue
        name = ordner.name
        if name in HOSTCTL_NAMES:
            entry = "nix run .#<deploy|secrets|diag|control|usb>"
        else:
            entry = f"nix build .#{name}"
        eintraege.append({
            "tool": name,
            "role": "package",
            "entry": entry,
            "files": [ordner.relative_to(REPO).as_posix()],
        })
    return eintraege


def sammeln() -> list[dict[str, object]]:
    daten = scan_tools() + scan_pakete()
    return sorted(daten, key=lambda e: (str(e["role"]), str(e["tool"]), str(e["entry"])))


def markdown_zeile(e: dict[str, object]) -> str:
    def esc(text: object) -> str:
        return str(text).replace("|", "\\|")

    dateien = ", ".join(f"`{esc(f)}`" for f in e["files"])
    return (f"| {esc(e['tool'])} | {esc(e['role'])} | {esc(e['entry'])} "
            f"| {dateien} |")


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Index aller Tools und Pakete")
    gruppe = ap.add_mutually_exclusive_group()
    gruppe.add_argument("--markdown", action="store_true", help="Markdown-Tabelle (Standard)")
    gruppe.add_argument("--json", action="store_true", help="JSON-Array")
    args = ap.parse_args(argv)
    daten = sammeln()
    if args.json:
        print(json.dumps(daten, ensure_ascii=False, indent=2))
        return 0
    print("| Tool | Rolle | Einstieg | Dateien |")
    print("| :--- | :--- | :--- | :--- |")
    for e in daten:
        print(markdown_zeile(e))
    return 0


if __name__ == "__main__":
    sys.exit(main())
