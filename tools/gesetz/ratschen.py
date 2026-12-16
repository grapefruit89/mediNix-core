#!/usr/bin/env python3
# tool: ratschen
# role: ratchet
# entry: python3 tools/gesetz/ratschen.py
"""ratschen.py — feste Prüffälle gegen den Bestand.

Die Fälle liegen als vollständige `.nix`-Dateien in `tools/ratschen/` und tragen
ihre Erwartung in `ERWARTUNG.tsv`. Dieses Skript baut sie nicht: es kopiert den
Bestand, ersetzt genau eine Datei und liest das Urteil des genannten Artikels.

Aufruf:
    python3 tools/ratschen.py
"""
import shutil
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import pruefer

pruefer.WELT = Path(__file__).resolve().parent / "fixture" / "welt"
pruefer.PROFIL = Path(__file__).resolve().parent / "fixture" / "05-profil.md"

HIER = Path(__file__).resolve().parent
FAELLE = HIER / "ratschen"
ZIEL = "51-ingress/511-tor.nix"


def erwartungen():
    aus = []
    for zeile in (FAELLE / "ERWARTUNG.tsv").read_text(encoding="utf-8").splitlines():
        if not zeile.strip() or zeile.startswith("#"):
            continue
        name, artikel, soll = zeile.split("\t")
        aus.append((name, artikel, soll))
    return aus


def main():
    fehler = 0
    faelle = erwartungen()
    for name, artikel, soll in faelle:
        w = Path(tempfile.mkdtemp(prefix="ratsche-")) / "welt"
        shutil.copytree(pruefer.WELT, w)
        try:
            shutil.copyfile(FAELLE / name, w / ZIEL)
            r = pruefer.pruefe(w)
            got = next(a for a in r["artikel"] if a["id"] == artikel)["status"]
        finally:
            shutil.rmtree(w.parent, ignore_errors=True)
        ok = got == soll
        print(f"{'PASS' if ok else 'FAIL'}  {name:28} {artikel} -> {got:5} "
              f"(erwartet {soll})")
        fehler += 0 if ok else 1
    print(f"\n{'OK' if fehler == 0 else 'FEHLER'}  ({fehler} Fehler, "
          f"{len(faelle)} Faelle)")
    return 0 if fehler == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
