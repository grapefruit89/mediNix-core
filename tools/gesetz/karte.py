#!/usr/bin/env python3
# tool: karte
# role: gesetz
# entry: python3 tools/gesetz/karte.py
"""karte.py — erzeugt die 2-Ebenen-Karte (`_MAP.md`), `_QUELLEN.md` und `_MANIFEST.tsv`.

Die Köpfe sind die Quelle (Gesetz Art. 5); die Dateien sind Ableitungen
(§0 Abs. 10). Sie werden nie von Hand gepflegt. `--check` prüft die Parität,
ohne zu schreiben — ein Prüfer, der sein Objekt repariert, ist kein Prüfer.

Ebene 1: `5-medinix-core/_MAP.md` (Gesamtzahlen, Dekaden-Uebersicht, Wurzel/Pakete)
Ebene 2: `5-medinix-core/<dekade>/_MAP.md` (Modultabelle + Begleitdateien)

Aufruf:
    python3 tools/gesetz/karte.py            # schreibt alle Karten (Default)
    python3 tools/gesetz/karte.py --write    # schreibt alle Karten
    python3 tools/gesetz/karte.py --check    # Exit 0 = aktuell, 1 = veraltet
"""
import json
import re
import sys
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
        return ", ".join(str(x) for x in wert) if wert else "—"
    text = str(wert) if wert not in (None, "") else "—"
    return text.replace("|", "\\|")


def _id(d):
    """Liest `id` robust aus dem Dateikopf (auch bei abweichender Schreibweise)."""
    k = d.get("kopf") or {}
    for key, val in k.items():
        if str(key).lower() == "id":
            ident = str(val).strip().strip("\"'")
            if ident:
                return ident
    m = re.match(r"# ---\n(.*?)\n# ---\n", d.get("text") or "", re.S)
    if m:
        mm = re.search(r"^#\s*id\s*:\s*(.*?)\s*$", m.group(1), re.M | re.I)
        if mm:
            return mm.group(1).strip().strip("\"'")
    return ""


def _datei_link(d):
    """Relativer Markdown-Link vom Ablageort der generierten Datei zur Moduldatei."""
    return f"[{d['pfad'].name}]({d['datei']})"


def _extern(d):
    up = (d.get("kopf") or {}).get("upstream")
    return bool(up) and str(up).strip() != "intern"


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


# ---------------------------------------------------------------------------
# Kartenteil (_MAP.md): 2-Ebenen-Hierarchie (Progressive Disclosure)
# ---------------------------------------------------------------------------

def _groesse(n):
    if n >= 10240:
        return f"{n / 1024:.0f}K"
    return f"{n / 1024:.1f}K"


def _liste(wert):
    """Parst `[...]`-Listen aus einem Modulkopf zu Python-Listen."""
    if isinstance(wert, list):
        return [str(x).strip().strip("\"'") for x in wert if str(x).strip()]
    if wert in (None, ""):
        return []
    s = str(wert).strip()
    if s.startswith("[") and s.endswith("]"):
        try:
            obj = json.loads(s.replace("'", '"'))
            if isinstance(obj, list):
                return [str(x).strip() for x in obj if str(x).strip()]
        except Exception:
            pass
        s = s[1:-1]
    return [x.strip().strip("\"'") for x in s.split(",") if x.strip().strip("\"'")]


def _kopf_aus_text(text):
    """Liest Titelfelder aus dem YAML-artigen `# ---`-Kopf einer .nix-Datei."""
    k = {}
    m = re.match(r"\s*# ---\s*\n(.*?)\n# ---\s*\n", text, re.S)
    if not m:
        return k
    for zeile in m.group(1).splitlines():
        mm = re.match(r"^#\s*([A-Za-z_]+)\s*:\s*(.*?)\s*$", zeile)
        if not mm:
            continue
        key, val = mm.group(1).lower(), mm.group(2)
        if key in ("provides", "requires"):
            k[key] = _liste(val)
        else:
            k[key] = val.strip().strip("\"'")
    return k


def _lib_titel(text, dateiname):
    k = _kopf_aus_text(text)
    if k.get("title"):
        return k["title"]
    for zeile in text.splitlines():
        s = zeile.strip()
        if s.startswith("#"):
            inhalt = s.lstrip("#").strip()
            if inhalt and inhalt != "---" and not re.match(r"^(id|title|domain|folder|status|kind|"
                                                            r"complexity|last_reviewed|links|anchors|"
                                                            r"provides|requires|upstream|version_source)\s*:",
                                                            inhalt):
                return inhalt
    return dateiname


def _kanten_text(k):
    teile = []
    prov = _liste(k.get("provides"))
    req = _liste(k.get("requires"))
    if prov:
        teile.append("→ " + ", ".join(_zelle(x) for x in prov))
    if req:
        teile.append("← " + ", ".join(_zelle(x) for x in req))
    return " · ".join(teile) if teile else "—"


def _ist_nummeriert(name):
    teile = name.split("-", 1)
    return len(teile) == 2 and teile[0].isdigit()


def _modul_zeile(pfad, text, d=None):
    """Baut eine lokale Tabellenzeile für eine .nix-Datei im Dekadenordner."""
    name = pfad.name
    nummeriert = _ist_nummeriert(name)
    if d is not None:
        k = d.get("kopf") or {}
        text = d.get("text") or text
    else:
        k = _kopf_aus_text(text)
    zeilen = len(text.splitlines())
    if nummeriert:
        status = str(k.get("status", "")).strip().lower()
        art = "draft" if status == "draft" else "mod"
        titel = k.get("title") or name
    else:
        art = "lib"
        titel = _lib_titel(text, name)
    if isinstance(titel, list):
        titel = titel[0] if titel else name
    titel = _zelle(str(titel))
    kanten = _kanten_text(k)
    return nummeriert, f"| [{name}]({name}) | {art} | {zeilen} | {titel} | {kanten} |"


def _dekaden_ordner():
    ordner = []
    for p in sorted(WELT.iterdir()):
        if p.is_dir() and re.match(r"^\d\d-", p.name):
            ordner.append(p)
    return ordner


def _hat_nix(ordner):
    return any(f.is_file() and f.suffix == ".nix" for f in ordner.iterdir())


def _kurzrolle(ordner):
    """Kurzrolle aus README.md/AGENTS.md (`**Zweck:**`) oder Ordnername."""
    for dateiname in ("README.md", "AGENTS.md"):
        p = ordner / dateiname
        if not p.is_file():
            continue
        try:
            text = p.read_text(encoding="utf-8")
        except OSError:
            continue
        m = re.search(r"(?m)^>\s*\*\*Zweck:\*\*\s*(.*)$", text)
        if not m:
            m = re.search(r"(?m)^\s*(?:\*\*)?Zweck(?:\*\*)?\s*:\s*(.*)$", text)
        if m:
            teile = [m.group(1).strip()]
            for line in text[m.end():].splitlines():
                s = line.strip()
                if s.startswith(">") and "**" not in s:
                    teile.append(s.lstrip(">").strip())
                else:
                    break
            rolle = " ".join(x for x in teile if x).strip()
            rolle = re.split(r"(?<=\.)\s", rolle, maxsplit=1)[0].strip()
            rolle = rolle.replace("|", "\\|")
            if len(rolle) > 120:
                rolle = rolle[:117].rstrip() + "..."
            if rolle:
                return rolle
    return ordner.name.split("-", 1)[-1].replace("-", " ")


def _paket_refs():
    """Scannt alle .nix-Dateien in 5-medinix-core/ sowie flake.nix auf Paketbezüge."""
    quellen_dateien = []
    flake = HIER / "flake.nix"
    if flake.is_file():
        quellen_dateien.append(flake)
    if WELT.is_dir():
        for pfad in sorted(WELT.rglob("*.nix")):
            quellen_dateien.append(pfad)

    pakete = []
    basis = HIER / "packages"
    if basis.is_dir():
        pakete = sorted(d.name for d in basis.iterdir() if d.is_dir())

    referenzen = {name: set() for name in pakete}
    for pfad in quellen_dateien:
        try:
            text = pfad.read_text(encoding="utf-8")
        except OSError:
            continue
        rel = pfad.relative_to(HIER).as_posix()
        zeilen = []
        for zeile in text.splitlines():
            if zeile.lstrip().startswith("#"):
                continue
            zeilen.append(zeile.split("#", 1)[0])
        rumpf = "\n".join(zeilen)
        for name in pakete:
            n = re.escape(name)
            muster = re.compile(
                rf"(?:packages/|callPackage\s+[^\n]*?/){n}(?![A-Za-z0-9_.-])"
                rf"|(?<![A-Za-z0-9_.-]){n}(?![A-Za-z0-9_.-])")
            if muster.search(rumpf):
                referenzen[name].add(rel)
    return {name: sorted(referenzen[name]) for name in pakete}


def _karte_bauen(dateien):
    dekaden = _dekaden_ordner()
    n_mod = n_lib = n_data = n_doc = 0
    dekaden_zeilen = []
    for ordner in dekaden:
        mods = libs = 0
        for f in ordner.iterdir():
            if f.is_file():
                if f.suffix == ".nix":
                    if _ist_nummeriert(f.name):
                        mods += 1
                    else:
                        libs += 1
                elif f.suffix == ".md" and f.name != "_MAP.md":
                    n_doc += 1
        for sub in ordner.iterdir():
            if sub.is_dir():
                for f in sub.rglob("*"):
                    if f.is_file():
                        n_data += 1
        n_mod += mods
        n_lib += libs
        if mods + libs == 0:
            continue
        rolle = _kurzrolle(ordner)
        dekaden_zeilen.append(
            f"| [{ordner.name}]({ordner.name}/_MAP.md) | {mods} | {libs} | {rolle} |")

    ex_dir = WELT / "host-examples"
    beispiele = sorted(
        (p for p in ex_dir.iterdir()
         if p.is_file() and (p.suffix == ".nix" or p.name.endswith(".nix.example")))
    ) if ex_dir.is_dir() else []
    n_ex = len(beispiele)

    rep_refs = _paket_refs()
    n_pkg = len(rep_refs)

    kopf = [
        "# _MAP.md — Karte des Bestands",
        "",
        "<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->",
        "",
        f"**Zahlen:** {n_mod} Module · {n_lib} Libs · {n_data} Daten · {n_doc} Docs · "
        f"{n_ex} Beispiele · {n_pkg} Pakete",
        "",
        "Links: [_QUELLEN.md](_QUELLEN.md) · [_MANIFEST.tsv](../_MANIFEST.tsv)",
        "",
        "## Dekaden",
        "",
        "| Dekade | Mod | Lib | Kurzrolle |",
        "|---|---:|---:|---|",
    ]
    kopf += dekaden_zeilen

    kopf += ["", "## Wurzel & Beispiele", ""]
    default = WELT / "default.nix"
    if default.is_file():
        z = len(default.read_text(encoding="utf-8").splitlines())
        kopf.append(f"- [default.nix](default.nix) ({z} Z)")
    if beispiele:
        eintraege = []
        for p in beispiele:
            z = len(p.read_text(encoding="utf-8").splitlines())
            eintraege.append(f"[{p.name}](host-examples/{p.name}) ({z} Z)")
        kopf.append("- Beispiele: " + " · ".join(eintraege))
    kopf.append("")

    kopf += [
        "## Pakete (packages/)",
        "",
        "Referenzen gescannt über `5-medinix-core/` und `flake.nix`.",
        "",
        "| Paket | Referenziert von |",
        "|---|---|",
    ]
    for name, refs in rep_refs.items():
        ref_text = ", ".join(f"`{x}`" for x in refs) or "—"
        kopf.append(f"| `packages/{name}` | {ref_text} |")
    kopf.append("")
    return "\n".join(kopf).rstrip() + "\n"


def _ordner_karte(ordner, dateien):
    je_pfad = {WELT / d["datei"]: d for d in dateien}
    nummeriert = []
    libs = []
    begleit = []
    unterordner = []
    for f in sorted(ordner.iterdir()):
        if f.is_file():
            if f.suffix == ".nix":
                try:
                    text = f.read_text(encoding="utf-8")
                except OSError:
                    text = ""
                d = je_pfad.get(f)
                nr, zeile = _modul_zeile(f, text, d)
                if nr:
                    nummeriert.append((f.name, zeile))
                else:
                    libs.append((f.name, zeile))
            elif f.name != "_MAP.md":
                begleit.append(f)
        elif f.is_dir():
            unterordner.append(f)

    def _sortierschluessel(item):
        name = item[0]
        teile = name.split("-", 1)
        try:
            nr = int(teile[0])
        except ValueError:
            nr = 0
        return (nr, name)

    zeilen = [
        f"# _MAP.md — {ordner.name}",
        "",
        "[← _MAP.md](../_MAP.md)",
        "",
        "<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->",
        "",
        "| Datei | Art | Zeilen | Titel | provides / requires |",
        "|---|---|---:|---|---|",
    ]
    for _, z in sorted(nummeriert, key=_sortierschluessel) + sorted(libs):
        zeilen.append(z)

    teile = []
    for f in begleit:
        teile.append(f"`{f.name}` ({_groesse(f.stat().st_size)})")
    for sub in sorted(unterordner):
        dateien_sub = sorted(p for p in sub.rglob("*") if p.is_file())
        if not dateien_sub:
            continue
        gesamt = sum(p.stat().st_size for p in dateien_sub)
        teile.append(f"`{sub.name}/` ({len(dateien_sub)} Dateien, {_groesse(gesamt)})")
    if teile:
        zeilen += ["", "> **Begleitdateien:** " + " · ".join(teile)]
    return "\n".join(zeilen).rstrip() + "\n"


def _alle_karten(dateien):
    karten = {KARTE: _karte_bauen(dateien)}
    for ordner in _dekaden_ordner():
        if _hat_nix(ordner):
            karten[ordner / "_MAP.md"] = _ordner_karte(ordner, dateien)
    return karten


def baue_alle():
    p = pruefer.lies_profil()
    dateien = pruefer.lies_welt(WELT)
    reg = pruefer.lies_registry(dateien, p["identitaetsquelle"])
    namen = {e["name"] for e in reg}
    karten = _alle_karten(dateien)

    sortiert = sorted(dateien, key=lambda x: (x["num"] or 0, x["datei"]))
    externe = [d for d in sortiert if _extern(d)]
    interne = [d for d in sortiert if not _extern(d)]

    q = [
        "# _QUELLEN.md — Upstream-Quellen des Bestands",
        "",
        "<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->",
        "",
        "[_MAP.md](_MAP.md) · [_MANIFEST.tsv](../_MANIFEST.tsv)",
        "",
        "## Inhalt",
        "",
        f"- [Externe Upstreams ({len(externe)})](#externe-upstreams)",
        f"- [Interne Module ({len(interne)})](#interne-module)",
        "",
        "## Externe Upstreams",
        "",
        "| ID | Datei | Versionsquelle | Upstream | Changelog | Paket |",
        "|---|---|---|---|---|---|",
    ]
    for d in externe:
        k = d["kopf"] or {}
        q.append("| {} | {} | {} | {} | {} | {} |".format(
            _zelle(_id(d) or k.get("id")), _datei_link(d),
            _zelle(k.get("version_source")), _upstream(k.get("upstream")),
            _changelog(k.get("changelog")), _zelle(k.get("package"))))
    q += [
        "",
        "## Interne Module",
        "",
        "| ID | Datei | Titel |",
        "|---|---|---|",
    ]
    for d in interne:
        k = d["kopf"] or {}
        q.append(f"| {_zelle(_id(d) or k.get('id'))} | {_datei_link(d)} | "
                 f"{_zelle(k.get('title'))} |")
    quellen_md = "\n".join(q).rstrip() + "\n"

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
    return karten, quellen_md, manifest


def baue():
    karten, quellen_md, manifest = baue_alle()
    return karten[KARTE], quellen_md, manifest


def main(argv):
    karten, quellen_md, manifest = baue_alle()
    ableitungen = list(karten.items())
    ableitungen.append((QUELLEN, quellen_md))
    ableitungen.append((MANIFEST, manifest))

    if "--check" in argv:
        veraltet = []
        for p, soll in ableitungen:
            ist = p.read_bytes() if p.exists() else b""
            if ist != soll.encode("utf-8"):
                veraltet.append(str(p))
        if veraltet:
            print("KARTE VERALTET — neu erzeugen mit: python3 tools/gesetz/karte.py --write")
            for v in veraltet:
                print(f"  {v}")
            return 1
        print("KARTE AKTUELL — alle Ableitungen stimmen mit den Koepfen ueberein.")
        return 0

    for p, soll in ableitungen:
        p.write_text(soll, encoding="utf-8")
        print(f"geschrieben: {p}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
