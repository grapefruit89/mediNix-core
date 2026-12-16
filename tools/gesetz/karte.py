#!/usr/bin/env python3
# tool: karte
# role: gesetz
# entry: python3 tools/gesetz/karte.py --write
"""karte.py — erzeugt `_MAP.md`, `_QUELLEN.md` und `_MANIFEST.tsv` aus den Modulköpfen.

Die Köpfe sind die Quelle (Gesetz Art. 5); die Dateien sind Ableitungen
(§0 Abs. 10). Sie werden nie von Hand gepflegt. `--check` prüft die Parität,
ohne zu schreiben — ein Prüfer, der sein Objekt repariert, ist kein Prüfer.

Aufruf:
    python3 tools/gesetz/karte.py --write    # schreibt alle drei Dateien
    python3 tools/gesetz/karte.py --check    # Exit 0 = aktuell, 1 = veraltet
"""
import re
import sys
from datetime import date
from pathlib import Path

HIER = Path(__file__).resolve().parents[2]
WELT = HIER / "5-medinix-core"

sys.path.insert(0, str(Path(__file__).resolve().parent))
import pruefer
import quellen

KARTE = WELT / "_MAP.md"
QUELLEN = WELT / "_QUELLEN.md"
MANIFEST = HIER / "_MANIFEST.tsv"


def _zelle(wert):
    if isinstance(wert, list):
        return ", ".join(wert) if wert else "—"
    text = str(wert) if wert not in (None, "") else "—"
    return text.replace("|", "\\|")


def _upstream(up):
    """github:owner/repo oder https://... -> klickbarer Link."""
    if not up or up == "intern":
        return "intern"
    repo = quellen.quelle(up)
    if repo:
        return f"[{repo}](https://github.com/{repo})"
    if str(up).startswith("http"):
        host = str(up).split("//", 1)[-1].split("/")[0]
        return f"[{host}]({up})"
    return _zelle(up)


def _link_label(url):
    rest = str(url).split("//", 1)[-1].rstrip("/")
    host, _, pfad = rest.partition("/")
    return f"{host}/{pfad}" if pfad else host


def _changelog(url):
    if not url:
        return "—"
    name = str(url).rstrip("/").rsplit("/", 1)[-1] or "Changelog"
    return f"[{name}]({url})"


def _call_package_namen(text):
    """Extrahiert Paketnamen aus `callPackage`-Pfaden einer Datei."""
    namen = []
    for zeile in text.splitlines():
        if zeile.lstrip().startswith("#"):
            continue
        for m in re.finditer(r"\bcallPackage\s+([^\s{;()]+)", zeile):
            pfad = m.group(1).strip("\"'")
            mm = re.search(r"(?:^|/)packages/([A-Za-z0-9_.-]+)", pfad)
            if mm:
                namen.append(mm.group(1))
    return namen


def _paketzuordnung():
    """Leitet `packages/<name>` -> referenzierende Dateien aus callPackage ab."""
    pakete = set()
    for basis in (WELT / "packages", HIER / "packages"):
        if basis.is_dir():
            for d in basis.iterdir():
                if d.is_dir():
                    pakete.add(d.name)

    quellen_dateien = []
    flake = HIER / "flake.nix"
    if flake.is_file():
        quellen_dateien.append(flake)
    if WELT.is_dir():
        paket_ordner = {
            (WELT / "packages").resolve(),
            (HIER / "packages").resolve(),
        }
        for pfad in sorted(WELT.rglob("*.nix")):
            if any(p == pfad.resolve() or p in pfad.resolve().parents
                   for p in paket_ordner):
                continue
            quellen_dateien.append(pfad)

    referenzen = {}
    for pfad in quellen_dateien:
        try:
            text = pfad.read_text(encoding="utf-8")
        except OSError:
            continue
        rel = pfad.relative_to(HIER).as_posix()
        for name in _call_package_namen(text):
            pakete.add(name)
            referenzen.setdefault(name, set()).add(rel)

    return {name: sorted(referenzen.get(name, set())) for name in sorted(pakete)}


def baue():
    p = pruefer.lies_profil()
    dateien = pruefer.lies_welt(WELT)
    reg = pruefer.lies_registry(dateien, p["identitaetsquelle"])
    namen = {e["name"] for e in reg}

    je_ordner = {}
    for d in dateien:
        je_ordner.setdefault(d["ordner"], []).append(d)

    ordner = [p["ordner"][D] for D in sorted(p["ordner"])]
    for o in sorted(je_ordner):
        if o not in ordner:
            ordner.append(o)

    dekaden = sorted({(d["num"] // 10) % 10 for d in dateien if d["num"]})
    kopf = [
        "# _MAP.md — Karte des Bestands",
        "",
        "<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->",
        "",
        f"**Zahlen:** {len(dateien)} Dateien · {len(reg)} Identitaeten · "
        f"Dekaden {', '.join(str(x) for x in dekaden) or '—'}",
        "",
        "Quellen und Changelogs: [_QUELLEN.md](_QUELLEN.md)",
        "",
        "## Inhalt",
        "",
    ]
    for o in ordner:
        n = len(je_ordner.get(o, []))
        kopf.append(f"- [{o}](#{o}) — {n} Datei(en)" if n else f"- [{o}](#{o}) — leer")
    kopf.append("")

    for o in ordner:
        dateien_o = sorted(je_ordner.get(o, []), key=lambda d: d["num"] or 0)
        kopf += [f"## {o}", ""]
        if not dateien_o:
            kopf += ["_leer_", ""]
            continue
        kopf += ["| Nr | Identitaet | Titel | Status | Sektionen | Geaendert (mtime) | Upstream | provides | requires |",
                 "|---:|---|---|---|---|---|---|---|---|"]
        for d in dateien_o:
            k = d["kopf"] or {}
            ident = k.get("id") if k.get("id") in namen else "—"
            geaendert = date.fromtimestamp(d["pfad"].stat().st_mtime).isoformat()
            sektionen, _ = pruefer.sektionen_von(d["text"])
            toc = " · ".join(f"{s['ziffer']} {s['rolle']}" for s in sektionen) or "—"
            kopf.append("| {} | {} | {} | {} | {} | {} | {} | {} | {} |".format(
                d["num"] or "—", _zelle(ident), _zelle(k.get("title")),
                _zelle(k.get("status")), _zelle(toc), geaendert,
                _upstream(k.get("upstream")),
                _zelle(k.get("provides", [])), _zelle(k.get("requires", []))))
        kopf.append("")

    kopf += [
        "## Pakete (callPackage)",
        "",
        "Abgeleitet aus `callPackage`-Treffern in `flake.nix` und `5-medinix-core/`.",
        "",
        "| Paket | Referenziert von |",
        "|---|---|",
    ]
    for name, dateien_name in _paketzuordnung().items():
        refs = ", ".join(f"`{x}`" for x in dateien_name) or "—"
        kopf.append(f"| `packages/{name}` | {refs} |")
    kopf.append("")
    karte = "\n".join(kopf).rstrip() + "\n"

    q = [
        "# _QUELLEN.md — Upstream-Quellen des Bestands",
        "",
        "<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->",
        "",
        "| Identitaet | Versionsquelle | Upstream | Changelog | Weitere | Paket |",
        "|---|---|---|---|---|---|",
    ]
    for d in sorted(dateien, key=lambda x: (x["num"] or 0)):
        k = d["kopf"] or {}
        weitere = ", ".join(
            f"[{_link_label(u)}]({u})"
            for u in (k.get("links") or [])) or "—"
        q.append("| {} | {} | {} | {} | {} | {} |".format(
            _zelle(k.get("id")), _zelle(k.get("version_source")), _upstream(k.get("upstream")),
            _changelog(k.get("changelog")), weitere, _zelle(k.get("package"))))
    quellen_md = "\n".join(q) + "\n"

    zeilen = ["datei\tnummer\tdekade\tklasse\tversion_source\tsektionen\tregistry\ttraeger"]
    for d in sorted(dateien, key=lambda x: x["datei"]):
        n = d["num"]
        D = (n // 10) % 10 if n else ""
        k = d["kopf"] or {}
        ident = k.get("id")
        zeilen.append("\t".join([
            d["datei"], str(n or ""), str(D),
            "modul" if k.get("provides") else "grundlage",
            k.get("version_source", ""), str(len(pruefer.anker_von(d["text"]))),
            ident if ident in namen else "", "ja" if ident in namen else "",
        ]))
    manifest = "\n".join(zeilen) + "\n"
    return karte, quellen_md, manifest


def main(argv):
    karte, quellen_md, manifest = baue()

    if "--write" in argv:
        KARTE.write_text(karte, encoding="utf-8")
        QUELLEN.write_text(quellen_md, encoding="utf-8")
        MANIFEST.write_text(manifest, encoding="utf-8")
        for p in (KARTE, QUELLEN, MANIFEST):
            print(f"geschrieben: {p}")
        return 0

    veraltet = []
    for p, soll in ((KARTE, karte), (QUELLEN, quellen_md), (MANIFEST, manifest)):
        ist = p.read_text(encoding="utf-8") if p.exists() else ""
        if ist != soll:
            veraltet.append(str(p))
    if veraltet:
        print("KARTE VERALTET — neu erzeugen mit: python3 tools/gesetz/karte.py --write")
        for v in veraltet:
            print(f"  {v}")
        return 1
    print("KARTE AKTUELL — alle Ableitungen stimmen mit den Koepfen ueberein.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
