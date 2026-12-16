#!/usr/bin/env python3
# tool: freigeben
# role: gesetz
# entry: python3 tools/gesetz/freigeben.py
"""freigeben.py — bereitet die Freigabe des Profils vor (Gesetz Art. 11 Abs. 7).

Die Freigabe ist ein Datensatz aus vier Feldern. Drei davon sind mechanisch
(Zeitpunkt, Fassung, Prüfsumme), eines ist menschlich: `approved_by`.

Ohne `--ja` wird nichts geschrieben — der Lauf zeigt nur, was geschrieben würde.

Aufruf:
    python3 tools/freigeben.py                         # Vorschau
    python3 tools/freigeben.py --von "Moritz" --ja     # schreiben
    python3 tools/freigeben.py --zurueck --ja          # Freigabe zurücknehmen

Exit 0 = Datensatz stimmt · 1 = geschrieben, aber Prüfung fehlgeschlagen · 2 = Aufruffehler
"""
import datetime
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import pruefer


def fassung():
    t = pruefer.GESETZ.read_text(encoding="utf-8")
    m = re.search(r"Fassung:\s*([0-9]+\.[0-9]+)", t)
    return m.group(1) if m else "?"


def setze(p, zeilen):
    t = Path(p["pfad"]).read_text(encoding="utf-8")
    for feld, wert in zeilen.items():
        neu = f"| `{feld}` | {wert} |"
        t, n = re.subn(rf"^\|\s*`{feld}`\s*\|.*$", neu, t, count=1, flags=re.M)
        if n != 1:
            print(f"FEHLT: Zeile `{feld}` in {p['pfad']}")
            return False
    Path(p["pfad"]).write_text(t, encoding="utf-8")
    return True


def main(argv):
    p = pruefer.lies_profil()
    soll = pruefer.hashes(p)
    fp = "**" + ",".join(f"{k}={v}" for k, v in soll.items()) + "**"

    if "--zurueck" in argv:
        zeilen = {"approved_by": "**offen**", "approved_at": "**offen**",
                  "approved_fassung": "**offen**", "fingerprint": "**offen**"}
    else:
        von = None
        for i, a in enumerate(argv):
            if a == "--von" and i + 1 < len(argv):
                von = argv[i + 1]
        if not von:
            print("Vorschau — es wird nichts geschrieben.\n")
            print(f"  approved_by      = <dein Name>            (nur ein Mensch)")
            print(f"  approved_at      = {datetime.date.today().isoformat()}")
            print(f"  approved_fassung = {fassung()}")
            print("  fingerprint      =")
            for k, v in soll.items():
                print(f"      {k:8} {v}")
            print("\nSchreiben:  python3 tools/freigeben.py --von \"<Name>\" --ja")
            return 0
        zeilen = {"approved_by": f"**{von}**",
                  "approved_at": f"**{datetime.date.today().isoformat()}**",
                  "approved_fassung": f"**{fassung()}**",
                  "fingerprint": fp}

    if "--ja" not in argv:
        print("Trockenlauf: nichts geschrieben. Fuer echt: --ja")
        return 0

    if not setze(p, zeilen):
        return 2

    p2 = pruefer.lies_profil()
    vollstaendig, stimmt, abw = pruefer.freigabe(p2)
    if vollstaendig and stimmt:
        print("FREIGEGEBEN")
        print(f"  Urheber  {p2['freigabe']['approved_by']}")
        print(f"  Datum    {p2['freigabe']['approved_at']}")
        print(f"  Fassung  {p2['freigabe']['approved_fassung']}")
        print("  Pruefsummen 3/3")
        return 0
    print("GESCHRIEBEN, ABER UNGUELTIG: " + (", ".join(abw) if abw else "Felder unvollstaendig"))
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
