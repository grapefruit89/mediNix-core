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


def _graph_ordner():
    """Dekaden plus die Nicht-Modul-Ordner lib/ und tools/ fuer den Graph."""
    ordner = list(_dekaden_ordner())
    for name in ("lib", "tools"):
        p = WELT / name
        if p.is_dir():
            ordner.append(p)
    return ordner


def _hat_nix(ordner):
    return any(f.is_file() and f.suffix == ".nix" for f in ordner.iterdir())


DEKADEN_ROLLEN = {
    "50-foundation": "Fundament-Domäne — Host-Baseline und der **Dezimalrahmen** (ADR-0000) als gemeinsame Basis aller Dienste.",
    "51-access": "Ingress und Edge — Reverse Proxy, OIDC-Identität, DNS, Zertifikate und Schutz der Außengrenze.",
    "52-security": "Fundamentale Host-Sicherheit — sealed systemd-Credentials, Break-glass-Zugang, WireGuard/VPN-Confinement und additive Host-Härtung.",
    "53-ingestion": "Beschaffung — Indexer-Anbindung und die *arr-Suite für Suche, Überwachung und Download-Aufträge.",
    "54-processing": "Processing — reserviert, derzeit leer (SABnzbd in 53-ingestion, Mover in 57-maintenance).",
    "55-core": "Der Kern des Systems — Wiedergabe und Anfrage, paarweise.",
    "56-player": "Player-Domäne — LAN-only TV-Kiosk und Player-Apps (Fladder, Moonfin, Moonlight, YouTube).",
    "57-maintenance": "Wartung — Provisionierung, Backup, Drift- und Müll-Erkennung, Updates und Speicher-Tiering.",
    "58-observability": "Beobachtbarkeit und Selbstheilung — Benachrichtigungen, Health-Übersicht, Exporters und Wachhunde.",
    "59-guardrails": "Domänenübergreifende Invarianten — die Assertions, die kein einzelnes Modul allein verantworten kann.",
}


def _kurzrolle(ordner):
    """Vollständige Kurzrolle je Dekade (DEKADEN_ROLLEN), sonst aus README/AGENTS."""
    rolle = DEKADEN_ROLLEN.get(ordner.name)
    if rolle:
        return rolle.replace("|", "\\|")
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
            rolle = rolle.replace("|", "\\|")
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


def _adr_links_aus_text(text):
    """Extrahiert ADR-Referenzen aus '# links: / #   adr: ADR-52, ADR-0000'."""
    adrs = []
    in_links = False
    for zeile in text.splitlines()[:60]:
        if re.match(r"^#\s*links\s*:\s*$", zeile):
            in_links = True
            continue
        if in_links:
            m = re.match(r"^#\s{2,}adr\s*:\s*(.+?)\s*$", zeile, re.I)
            if m:
                for teil in re.split(r"[,;\s]+", m.group(1)):
                    t = teil.strip().strip("\"'")
                    if re.match(r"^ADR-[0-9A-Za-z-]+$", t):
                        adrs.append(t)
                continue
            if not re.match(r"^#\s{2,}\S", zeile):
                in_links = False
    return adrs


def _kopf_fuer(text, d=None):
    if d is not None and d.get("kopf"):
        k = dict(d["kopf"])
    else:
        k = _kopf_aus_text(text)
        if k:
            k = dict(k)
        else:
            k = {}
            for zeile in text.splitlines()[:60]:
                mm = re.match(r"^#\s*([A-Za-z_]+)\s*:\s*(.*?)\s*$", zeile)
                if not mm:
                    continue
                key, val = mm.group(1).lower(), mm.group(2)
                if key in ("provides", "requires", "anchors"):
                    k[key] = _liste(val)
                else:
                    k[key] = val.strip().strip("\"'")
    adrs = _adr_links_aus_text(text)
    if adrs:
        k["adr_links"] = adrs
    return k


def _nix_imports(pfad, text, dekaden_namen):
    """Findet echte Nix-import-Kanten innerhalb von 5-medinix-core (kommentarbereinigt, ohne Selbst-Imports)."""
    ohne_block = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    code_zeilen = [re.sub(r"(^|\s)#.*$", "", z) for z in ohne_block.splitlines()]
    code = "\n".join(code_zeilen)
    welt_real = WELT.resolve()
    selbst = pfad.resolve()
    ziele = set()
    for rel in re.findall(r"\bimport\s+(\.\.?/[A-Za-z0-9_./-]+\.nix)\b", code):
        try:
            ziel = (pfad.parent / rel).resolve()
        except OSError:
            continue
        if ziel == selbst or not ziel.is_file():
            continue
        try:
            rel_welt = ziel.relative_to(welt_real)
        except ValueError:
            continue
        if len(rel_welt.parts) >= 2 and rel_welt.parts[0] in dekaden_namen:
            ziele.add((rel_welt.parts[0], "/".join(rel_welt.parts[1:])))
    return sorted(ziele)


def _baue_graph(dateien):
    """Baut bidirektionale Kanten (# requires + Nix-imports) ueber Dekaden und lib/tools."""
    ordner_alle = _graph_ordner()
    dekaden_namen = {o.name for o in ordner_alle}
    je_pfad = {WELT / d["datei"]: d for d in dateien}
    eintraege = []
    for ordner in ordner_alle:
        for p in sorted(ordner.rglob("*.nix")):
            if not p.is_file():
                continue
            try:
                text = p.read_text(encoding="utf-8")
            except OSError:
                text = ""
            d = je_pfad.get(p)
            k = _kopf_fuer(text, d)
            ident = _id(d) if d is not None else ""
            if not ident:
                ident = str(k.get("id", "")).strip().strip("\"'")
            rel_in_ordner = p.relative_to(ordner).as_posix()
            eintraege.append({
                "ordner": ordner.name,
                "datei": rel_in_ordner,
                "stamm": p.stem,
                "pfad": p,
                "id": ident,
                "kopf": k,
                "text": text,
            })

    fallback_provider_candidates = {}
    strict_provider_candidates = {}
    for e in eintraege:
        ziel = (e["ordner"], e["datei"])
        strikte = []
        if e["id"]:
            strikte.append(e["id"])
        for prov in _liste(e["kopf"].get("provides")):
            strikte.append(prov)
        for key in strikte:
            if key:
                strict_provider_candidates.setdefault(key, set()).add(ziel)
        for key in (e["stamm"], f"{e['ordner']}/{e['stamm']}"):
            if key:
                fallback_provider_candidates.setdefault(key, set()).add(ziel)

    strict_provider_map = {
        key: next(iter(ziele))
        for key, ziele in strict_provider_candidates.items()
        if len(ziele) == 1
    }
    fallback_provider_map = {
        key: next(iter(ziele))
        for key, ziele in fallback_provider_candidates.items()
        if len(ziele) == 1
    }
    ambiguous_providers = {
        key: sorted(ziele)
        for key, ziele in strict_provider_candidates.items()
        if len(ziele) > 1
    }
    ambiguous_fallback = {
        key: sorted(ziele)
        for key, ziele in fallback_provider_candidates.items()
        if len(ziele) > 1
    }

    lookup = {f"{e['ordner']}/{e['datei']}": e for e in eintraege}
    out_links = {}
    in_links = {(e["ordner"], e["datei"]): set() for e in eintraege}
    dom_out = {o.name: set() for o in ordner_alle}
    dom_in = {o.name: set() for o in ordner_alle}
    unresolved_requires = []
    ambiguous_requires = []

    for e in eintraege:
        src_key = (e["ordner"], e["datei"])
        liste = []
        seen_targets = set()
        for label in _liste(e["kopf"].get("requires")):
            rein = label[:-4] if label.endswith(".nix") else label
            if label in ambiguous_providers or rein in ambiguous_providers:
                treffer = ambiguous_providers.get(label) or ambiguous_providers.get(rein)
                ambiguous_requires.append((f"{src_key[0]}/{src_key[1]}", label, treffer))
                liste.append((label, None, None))
                continue
            ziel = strict_provider_map.get(label) or strict_provider_map.get(rein)
            if not ziel:
                if label in ambiguous_fallback or rein in ambiguous_fallback:
                    treffer = ambiguous_fallback.get(label) or ambiguous_fallback.get(rein)
                    ambiguous_requires.append((f"{src_key[0]}/{src_key[1]}", label, treffer))
                    liste.append((label, None, None))
                    continue
                ziel = fallback_provider_map.get(label) or fallback_provider_map.get(rein)
            if ziel:
                ziel_o, ziel_f = ziel
                if (ziel_o, ziel_f) not in seen_targets:
                    seen_targets.add((ziel_o, ziel_f))
                    liste.append((label, ziel_o, ziel_f))
                    in_links.setdefault((ziel_o, ziel_f), set()).add(src_key)
                    if src_key[0] != ziel_o:
                        dom_out[src_key[0]].add(ziel_o)
                        dom_in[ziel_o].add(src_key[0])
            else:
                unresolved_requires.append((f"{src_key[0]}/{src_key[1]}", label))
                liste.append((label, None, None))
        for ziel_o, ziel_f in _nix_imports(e["pfad"], e["text"], dekaden_namen):
            if (ziel_o, ziel_f) in seen_targets:
                continue
            seen_targets.add((ziel_o, ziel_f))
            ziel_e = lookup.get(f"{ziel_o}/{ziel_f}")
            lbl = (ziel_e["id"] if ziel_e and ziel_e.get("id") else Path(ziel_f).stem)
            liste.append((lbl, ziel_o, ziel_f))
            in_links.setdefault((ziel_o, ziel_f), set()).add(src_key)
            if src_key[0] != ziel_o:
                dom_out[src_key[0]].add(ziel_o)
                dom_in[ziel_o].add(src_key[0])
        out_links[src_key] = liste

    provider_map = dict(fallback_provider_map)
    provider_map.update(strict_provider_map)

    return {
        "eintraege": eintraege,
        "lookup": lookup,
        "provider_map": provider_map,
        "ambiguous_providers": ambiguous_providers,
        "ambiguous_requires": ambiguous_requires,
        "unresolved_requires": unresolved_requires,
        "out_links": out_links,
        "in_links": {k: sorted(v) for k, v in in_links.items()},
        "dom_out": {k: sorted(v) for k, v in dom_out.items()},
        "dom_in": {k: sorted(v) for k, v in dom_in.items()},
    }


def _pruefe_graph(graph):
    """Prueft Provider-Eindeutigkeit, aufgeloeste requires und bidirektionale Symmetrie."""
    fehler = []
    for key, ziele in sorted(graph["ambiguous_providers"].items()):
        pfade = ", ".join(f"{o}/{f}" for o, f in ziele)
        fehler.append(f"Mehrdeutiger Provider '{key}': {pfade}")
    for src, label, ziele in graph["ambiguous_requires"]:
        pfade = ", ".join(f"{o}/{f}" for o, f in ziele)
        fehler.append(f"Mehrdeutiges requires in {src}: '{label}' -> {pfade}")
    for src, label in graph["unresolved_requires"]:
        fehler.append(f"Unaufgeloestes requires in {src}: '{label}'")

    vorwaerts = {
        (src, (zo, zf))
        for src, outs in graph["out_links"].items()
        for _, zo, zf in outs
        if zo is not None and zf is not None
    }
    rueckwaerts = {
        (src, dst)
        for dst, ins in graph["in_links"].items()
        for src in ins
    }
    if vorwaerts != rueckwaerts:
        fehler.append(
            f"Bidirektionale Graph-Asymmetrie: vorwaerts={len(vorwaerts)}, rueckwaerts={len(rueckwaerts)}"
        )
    return fehler


def _paket_link(name, praefix=".."):
    default = HIER / "packages" / name / "default.nix"
    ziel = (f"{praefix}/packages/{name}/default.nix" if default.is_file()
            else f"{praefix}/packages/{name}")
    return f"[packages/{name}]({ziel})"


def _verbraucher_link(ref):
    if ref.startswith("5-medinix-core/"):
        rel = ref[len("5-medinix-core/"):]
        return f"[{Path(rel).name}]({rel})"
    return f"[{Path(ref).name}](../{ref})"


def _datei_kanten_link(src_o, label, ziel_o, ziel_f):
    if not ziel_o:
        return f"`{_zelle(label)}`"
    pfad = ziel_f if ziel_o == src_o else f"../{ziel_o}/{ziel_f}"
    return f"[{_zelle(label)}]({pfad})"


def _rueck_link(src_o, src_f, ziel_o):
    pfad = src_f if src_o == ziel_o else f"../{src_o}/{src_f}"
    return f"[{Path(src_f).name}]({pfad})"


def _karte_bauen(dateien, graph=None):
    if graph is None:
        graph = _baue_graph(dateien)
    dekaden = _dekaden_ordner()
    n_mod = n_lib = n_data = n_doc = 0
    stats = {}
    for ordner in dekaden:
        mods = libs = docs = 0
        for f in ordner.iterdir():
            if f.is_file():
                if f.suffix == ".nix":
                    if _ist_nummeriert(f.name):
                        mods += 1
                    else:
                        libs += 1
                elif f.suffix == ".md" and f.name != "_MAP.md":
                    docs += 1
        for sub in ordner.iterdir():
            if sub.is_dir():
                for f in sub.rglob("*"):
                    if f.is_file():
                        n_data += 1
        stats[ordner.name] = (mods, libs, docs)
        n_mod += mods
        n_lib += libs
        n_doc += docs
    for sub in ("lib", "tools"):
        d = WELT / sub
        if d.is_dir():
            n_lib += sum(1 for p in d.glob("*.nix") if p.is_file())

    dekaden_zeilen = []
    for ordner in dekaden:
        mods, libs, docs = stats[ordner.name]
        rolle = _kurzrolle(ordner)
        dek_namen = {o.name for o in dekaden}
        aus = " · ".join(f"[{x}]({x}/_MAP.md)" for x in graph["dom_out"].get(ordner.name, []) if x in dek_namen) or "—"
        ein = " · ".join(f"[{x}]({x}/_MAP.md)" for x in graph["dom_in"].get(ordner.name, []) if x in dek_namen) or "—"
        dekaden_zeilen.append(
            f"| [{ordner.name}]({ordner.name}/_MAP.md) | {mods} | {libs} | {docs} | "
            f"{aus} | {ein} | {rolle} |")

    ex_dir = WELT / "host-examples"
    beispiele = sorted(
        (p for p in ex_dir.iterdir()
         if p.is_file() and (p.suffix == ".nix" or p.name.endswith(".nix.example")))
    ) if ex_dir.is_dir() else []
    n_ex = len(beispiele)

    rep_refs = _paket_refs()
    n_pkg = len(rep_refs)

    kopf = [
        "# _MAP.md — Navigationskarte (5-medinix-core)",
        "",
        "Navigationskarte der mediNix-Domänenbibliothek — Einstieg in Dekaden, Pakete, Querverbindungen und Regeln; generierte Ableitung der Modulköpfe.",
        "",
        "<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->",
        "",
        f"**Bestand:** {n_mod} Module · {n_lib} Libs · {n_data} Daten · {n_doc} Docs · "
        f"{n_ex} Beispiele · {n_pkg} Pakete",
        "",
        "Links: [_QUELLEN.md](_QUELLEN.md) · [_MANIFEST.tsv](../_MANIFEST.tsv)",
        "",
        "## Inhalt",
        "",
        f"- [Dekaden](#dekaden) ({len(dekaden_zeilen)})",
        f"- [Wurzel & Beispiele](#wurzel--beispiele) ({n_ex} Beispiele)",
        f"- [Pakete & Beziehungen](#pakete--beziehungen) ({n_pkg} Pakete)",
        "- [Agentenführung](#agentenführung)",
        "- [Regeln & Invarianten](#regeln--invarianten)",
        "- [Datenqualität](#datenqualität)",
        "",
        "Dekadenkarten: " + " · ".join(
            f"[{o.name}]({o.name}/_MAP.md)" for o in dekaden),
        "",
        "## Dekaden",
        "",
        "| Dekade | Mod | Lib | Docs | Nutzt (→) | Genutzt von (←) | Kurzrolle |",
        "|---|---:|---:|---:|---|---|---|",
    ]
    kopf += dekaden_zeilen

    kopf += ["", "## Wurzel & Beispiele", ""]
    default = WELT / "default.nix"
    if default.is_file():
        z = len(default.read_text(encoding="utf-8").splitlines())
        kopf.append(f"- [default.nix](default.nix) ({z} Z)")
    for sub in ("lib", "tools"):
        d = WELT / sub
        if d.is_dir():
            for p in sorted(d.glob("*.nix")):
                z = len(p.read_text(encoding="utf-8").splitlines())
                kopf.append(f"- [{sub}/{p.name}]({sub}/{p.name}) ({z} Z)")
    if beispiele:
        for p in beispiele:
            z = len(p.read_text(encoding="utf-8").splitlines())
            kopf.append(f"- [{p.name}](host-examples/{p.name}) ({z} Z)")
    kopf.append("")

    kopf += [
        "## Pakete & Beziehungen",
        "",
        "Referenzen gescannt über `5-medinix-core/` und `flake.nix`.",
        "",
        "| Paket | Referenziert von |",
        "|---|---|",
    ]
    for name, refs in rep_refs.items():
        ref_text = ", ".join(_verbraucher_link(x) for x in refs) or "—"
        kopf.append(f"| {_paket_link(name)} | {ref_text} |")
    kopf.append("")

    kopf += [
        "## Agentenführung",
        "",
        "| Fragestellung | Zuerst öffnen |",
        "|---|---|",
        "| Neues Modul, Dezimalrahmen, Host-Baseline | [50-foundation/_MAP.md](50-foundation/_MAP.md) · [docs/gesetz/00-gesetz.md](../docs/gesetz/00-gesetz.md) |",
        "| Ingress, Reverse Proxy, DNS, Zertifikate | [51-access/_MAP.md](51-access/_MAP.md) · [52-security/_MAP.md](52-security/_MAP.md) |",
        "| Medienbeschaffung, Download, Wiedergabe | [53-ingestion/_MAP.md](53-ingestion/_MAP.md) · [54-processing/_MAP.md](54-processing/_MAP.md) · [55-core/_MAP.md](55-core/_MAP.md) |",
        "| Wartung, Monitoring, Querschnitts-Guardrails | [57-maintenance/_MAP.md](57-maintenance/_MAP.md) · [58-observability/_MAP.md](58-observability/_MAP.md) · [59-guardrails/_MAP.md](59-guardrails/_MAP.md) |",
        "| Regeln, Verbote, Profil | [AGENTS.md](../AGENTS.md) · [docs/gesetz/05-profil.md](../docs/gesetz/05-profil.md) |",
        "",
        "## Regeln & Invarianten",
        "",
        "- [AGENTS.md](../AGENTS.md)",
        "- [docs/gesetz/00-gesetz.md](../docs/gesetz/00-gesetz.md)",
        "- [docs/gesetz/05-profil.md](../docs/gesetz/05-profil.md)",
        "- [50-foundation/BANNED_TECHNOLOGIES.md](50-foundation/BANNED_TECHNOLOGIES.md)",
        "- [50-foundation/banned-ratchet.json](50-foundation/banned-ratchet.json)",
        "",
        "## Datenqualität",
        "",
        "- Generator: [tools/gesetz/karte.py](../tools/gesetz/karte.py)",
        "- Prüfung: `python3 tools/gesetz/karte.py --check` (Parität, Provider-Eindeutigkeit, unaufgelöste `requires`, bidirektionale Symmetrie)",
        "- Zählregeln: Module = nummerierte `.nix`, Libs = unnummerierte `.nix`, Docs = `.md` ohne `_MAP.md`, Daten = Dateien in Unterordnern; Kanten aus `# requires` (via `id`/`provides`/Stamm) und Nix-`import`s.",
        f"- Graph-Integrität: {sum(len(v) for v in graph['in_links'].values())} bidirektionale Kanten · {len(graph['ambiguous_providers'])} mehrdeutige Provider · {len(graph['unresolved_requires'])} unaufgelöste `requires`",
    ]
    unref = [name for name, refs in rep_refs.items() if not refs]
    if unref:
        kopf.append("- Unreferenzierte Pakete: " + ", ".join(_paket_link(n) for n in unref))
    else:
        kopf.append("- Unreferenzierte Pakete: keine")
    kopf.append("")
    return "\n".join(kopf).rstrip() + "\n"


def _dekaden_adr(ordner_name):
    prefix = ordner_name.split("-", 1)[0]
    adrs = sorted((HIER / "docs/adr").glob(f"ADR-{prefix}-*.md"))
    return adrs[0] if adrs else None


def _anchor_links(anchors):
    out = []
    for a in _liste(anchors):
        if (HIER / "docs/anchors" / f"{a}.md").is_file():
            out.append(f"[{a}](../../docs/anchors/{a}.md)")
        else:
            out.append(f"`{a}`")
    return ", ".join(out) or "—"


def _upstream_paket_zelle(k):
    up = str(k.get("upstream", "")).strip()
    if not up or up == "intern":
        return "intern"
    teile = [_upstream(up)]
    ch = k.get("changelog")
    if ch:
        teile.append(_changelog(ch))
    pkg = k.get("package")
    if pkg:
        teile.append(f"pkg:`{pkg}`")
    return " · ".join(t for t in teile if t and t != "—") or "intern"


_DOKU_BACKLINKS = None


def _doku_backlinks():
    """#188: Doku-Dateien, die ein Modul per Repo-Pfad referenzieren."""
    global _DOKU_BACKLINKS
    if _DOKU_BACKLINKS is None:
        _DOKU_BACKLINKS = {}
        for md in sorted((HIER / "docs").rglob("*.md")):
            if "archive" in md.parts:
                continue
            for ref in set(re.findall(r"5-medinix-core/[A-Za-z0-9_./-]+\.nix",
                                      md.read_text(errors="ignore"))):
                _DOKU_BACKLINKS.setdefault(ref, []).append(md)
    return _DOKU_BACKLINKS


def _doku_links_zelle(k, ordner_name=None, datei=None):
    out = []
    if ordner_name and datei:
        for md in _doku_backlinks().get(f"5-medinix-core/{ordner_name}/{datei}", [])[:3]:
            out.append(f"[{md.stem}](../../{md.relative_to(HIER).as_posix()})")
    for code in k.get("adr_links") or []:
        hits = sorted((HIER / "docs/adr").glob(f"{code}-*.md"))
        if not hits:
            hits = sorted((HIER / "docs/adr").glob(f"{code}.md"))
        if hits:
            out.append(f"[{code}](../../docs/adr/{hits[0].name})")
        else:
            out.append(f"`{code}`")
    raw_links = k.get("links")
    if isinstance(raw_links, list):
        for u in raw_links:
            s = str(u).strip()
            if s.startswith(("http://", "https://")):
                out.append(f"[Link]({s})")
    elif isinstance(raw_links, str) and raw_links.strip().startswith(("http://", "https://")):
        out.append(f"[Link]({raw_links.strip()})")
    return ", ".join(out) or "— (kein Doku-Link/Backlink)"


def _ordner_karte(ordner, dateien, graph=None):
    if graph is None:
        graph = _baue_graph(dateien)
    rolle = _kurzrolle(ordner)
    dek_adr = _dekaden_adr(ordner.name)
    eintraege = [e for e in graph["eintraege"] if e["ordner"] == ordner.name]

    def _sortierschluessel(e):
        name = e["datei"]
        teile = name.split("-", 1)
        try:
            nr = int(teile[0])
        except ValueError:
            nr = 0
        return (0 if _ist_nummeriert(name) else 1, nr, name)

    eintraege.sort(key=_sortierschluessel)

    toc = (
        "[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · "
        "[Metadaten-Header](#metadaten-header) · [Querverbindungen](#querverbindungen) · "
        "[Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md)"
    )
    if dek_adr:
        toc += f" · [{dek_adr.stem}](../../docs/adr/{dek_adr.name})"

    zeilen = [
        f"# _MAP.md — {ordner.name}",
        "",
        toc,
        "",
        f"**Kurzrolle:** {rolle}",
        "",
        "<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->",
        "",
        "## Module & Libs",
        "",
        "| Datei | ID | Art | Z | Titel | Bietet (provides) | Nutzt (→) | Genutzt von (←) |",
        "|---|---|---|---:|---|---|---|---|",
    ]
    if not eintraege:
        zeilen.append("| — | — | — | 0 | *Dekade reserviert — derzeit keine eigenen Module.* | — | — | — |")
    meta_zeilen = [
        "",
        "## Metadaten-Header",
        "",
        "| Datei | Status | Anchors | Upstream / Paket | Doku & Links |",
        "|---|---|---|---|---|",
    ]
    for e in eintraege:
        name = e["datei"]
        k = e["kopf"]
        nummeriert = _ist_nummeriert(name)
        status_val = str(k.get("status", "")).strip() or ("active" if nummeriert else "library")
        if nummeriert:
            art = "draft" if status_val.lower() == "draft" else "mod"
            titel = k.get("title") or name
        else:
            art = "lib"
            titel = k.get("title") or _lib_titel(e["text"], name)
        if isinstance(titel, list):
            titel = titel[0] if titel else name
        titel = _zelle(str(titel))
        ident = _zelle(e["id"] or "—")
        bietet = _zelle(", ".join(_liste(k.get("provides"))) or "—")
        anz = len(e["text"].splitlines())
        out = [_datei_kanten_link(ordner.name, lbl, zo, zf)
               for lbl, zo, zf in graph["out_links"].get((ordner.name, name), [])]
        out_text = ", ".join(out) or "—"
        rueck = graph["in_links"].get((ordner.name, name), [])
        ein = [_rueck_link(so, sf, ordner.name) for so, sf in rueck]
        if len(ein) > 3:
            ein_text = ", ".join(ein[:3]) + f" [+{len(ein) - 3}](#volle-rücklinks--3-verbraucher)"
        else:
            ein_text = ", ".join(ein) or "—"
        zeilen.append(
            f"| [{name}]({name}) | {ident} | {art} | {anz} | {titel} | {bietet} | {out_text} | {ein_text} |")
        meta_zeilen.append(
            f"| [{name}]({name}) | {_zelle(status_val)} | {_anchor_links(k.get('anchors'))} | "
            f"{_upstream_paket_zelle(k)} | {_doku_links_zelle(k, ordner.name, name)} |")
    zeilen += meta_zeilen

    rep_refs = _paket_refs()
    praefix = f"5-medinix-core/{ordner.name}/"
    pakete = [n for n, refs in rep_refs.items() if any(r.startswith(praefix) for r in refs)]
    dek_namen = {o.name for o in _dekaden_ordner()}
    dom_out = [x for x in graph["dom_out"].get(ordner.name, []) if x in dek_namen]
    dom_in = [x for x in graph["dom_in"].get(ordner.name, []) if x in dek_namen]
    zeilen += ["", "## Querverbindungen", ""]
    if dek_adr:
        zeilen.append(f"- **Dekaden-ADR:** [{dek_adr.name}](../../docs/adr/{dek_adr.name})")
    zeilen += [
        "- **Ausgehende Dekaden:** " + (
            " · ".join(f"[{x}](../{x}/_MAP.md)" for x in dom_out) or "—"),
        "- **Eingehende Dekaden:** " + (
            " · ".join(f"[{x}](../{x}/_MAP.md)" for x in dom_in) or "—"),
        "- **Genutzte Pakete:** " + (
            " · ".join(_paket_link(n, "../..") for n in pakete) or "—"),
    ]

    vollrueck = []
    for e in eintraege:
        rueck = graph["in_links"].get((ordner.name, e["datei"]), [])
        if len(rueck) > 3:
            links = ", ".join(_rueck_link(so, sf, ordner.name) for so, sf in rueck)
            vollrueck.append(f"- [{e['datei']}]({e['datei']}): {links}")
    if vollrueck:
        zeilen += ["", "### Volle Rücklinks (> 3 Verbraucher)", ""] + vollrueck

    begleit = []
    unter = []
    for f in sorted(ordner.iterdir()):
        if f.is_file():
            if f.suffix != ".nix" and f.name != "_MAP.md":
                begleit.append(f)
        elif f.is_dir():
            unter.extend(sorted(p for p in f.rglob("*") if p.is_file()))
    zeilen += ["", "## Begleitdateien", ""]
    if begleit or unter:
        for f in begleit:
            rel = f.relative_to(ordner).as_posix()
            zeilen.append(f"- [{rel}]({rel}) ({_groesse(f.stat().st_size)})")
        for f in unter:
            rel = f.relative_to(ordner).as_posix()
            zeilen.append(f"- [{rel}]({rel}) ({_groesse(f.stat().st_size)})")
    else:
        zeilen.append("—")
    return "\n".join(zeilen).rstrip() + "\n"


def _alle_karten(dateien, graph=None):
    if graph is None:
        graph = _baue_graph(dateien)
    karten = {KARTE: _karte_bauen(dateien, graph)}
    for ordner in _dekaden_ordner():
        karten[ordner / "_MAP.md"] = _ordner_karte(ordner, dateien, graph)
    return karten


def baue_alle():
    p = pruefer.lies_profil()
    dateien = pruefer.lies_welt(WELT)
    reg = pruefer.lies_registry(dateien, p["identitaetsquelle"])
    namen = {e["name"] for e in reg}
    graph = _baue_graph(dateien)
    karten = _alle_karten(dateien, graph)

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
    dateien = pruefer.lies_welt(WELT)
    graph = _baue_graph(dateien)
    karten, quellen_md, manifest = baue_alle()
    ableitungen = list(karten.items())
    ableitungen.append((QUELLEN, quellen_md))
    ableitungen.append((MANIFEST, manifest))

    if "--check" in argv:
        graph_fehler = _pruefe_graph(graph)
        veraltet = []
        for path, soll in ableitungen:
            ist = path.read_bytes() if path.exists() else b""
            if ist != soll.encode("utf-8"):
                veraltet.append(str(path))
        if graph_fehler:
            print(f"GRAPH-FEHLER ({len(graph_fehler)}):")
            for gf in graph_fehler:
                print(f"  {gf}")
        if veraltet:
            print("KARTE VERALTET — neu erzeugen mit: python3 tools/gesetz/karte.py --write")
            for v in veraltet:
                print(f"  {v}")
        if graph_fehler or veraltet:
            return 1
        print(
            f"KARTE AKTUELL — Paritaet & Graph-Gate bestanden "
            f"({sum(len(v) for v in graph['in_links'].values())} bidirektionale Kanten, "
            f"0 mehrdeutige Provider, 0 unaufgeloeste requires)."
        )
        return 0

    for path, soll in ableitungen:
        path.write_text(soll, encoding="utf-8")
        print(f"geschrieben: {path}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
