#!/usr/bin/env python3
# tool: pruefer
# role: gesetz
# entry: python3 tools/gesetz/pruefer.py
"""pruefer.py — misst die neue Welt gegen das Gesetz.

Prüfgegenstand ist ausschließlich `5-medinix-core/`. Das Gesetz (00-gesetz.md) ist primär, das
Profil (05-profil.md) liefert die Werte, dieser Prüfer ist ausführend. Was er nicht
messen kann, meldet er GELB — nie GRÜN (Gesetz Art. 10 Abs. 4).

Aufruf:
    python3 tools/pruefer.py
    python3 tools/pruefer.py --bestand /pfad/zur/welt
    python3 tools/pruefer.py --json

Exit 0 = Gesamturteil GRÜN · 1 = ROT · 2 = GELB oder Prüfgegenstand fehlt
"""
import hashlib
import json
import os
import re
import subprocess
import sys
from pathlib import Path

HIER = Path(__file__).resolve().parents[2]
GESETZ = Path(os.environ.get("PRUEFER_GESETZ") or HIER / "docs" / "gesetz" / "00-gesetz.md")
PROFIL = Path(os.environ.get("PRUEFER_PROFIL") or HIER / "docs" / "gesetz" / "05-profil.md")
WELT = Path(os.environ.get("PRUEFER_WELT") or HIER / "5-medinix-core")
ANKER_JSON = Path(os.environ.get("PRUEFER_ANKER") or Path(__file__).resolve().parent / "anchors.json")

# Alle Feldmuster und -grenzen stehen im Profil (`kopfmuster`, `kopfzahlen`,
# `changelog_formen`). Hier steht keine eigene Liste — Art. 5 Abs. 2.


def _github_repo(text):
    """owner/repo aus github:o/r oder https://github.com/o/r/... — sonst None."""
    t = str(text or "").strip()
    m = re.match(r"^github:([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)$", t)
    if m:
        return m.group(1).rstrip("/")
    m = re.match(r"^https?://github\.com/([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)", t)
    if m:
        return m.group(1).rstrip("/")
    return None


def _ist_changelog(url, formen):
    rest = str(url).split("?", 1)[0].rstrip("/").rsplit("/", 1)[-1].lower()
    return rest in tuple(formen or ())


UPSTREAM_PLATZHALTER = re.compile(
    r"^https?://(www\.)?(example\.(com|org|net)|localhost)(/|$)")

GRUEN, GELB, ROT, NA = "GRUEN", "GELB", "ROT", "NICHT GEFORDERT"
ORDER = (GRUEN, GELB, ROT, NA)


# ── Bausteine ──────────────────────────────────────────────────────────────

def sub(label, ok, detail, soft=False):
    return {"label": label, "ok": bool(ok), "detail": detail, "soft": soft}


def artikel(aid, titel, subs, findings=None, notes=None):
    findings = findings or []
    notes = notes or []
    hart = any(not s["ok"] and not s["soft"] for s in subs)
    weich = any(s["soft"] for s in subs) or any(not s["ok"] for s in subs)
    status = ROT if hart else (GELB if weich else GRUEN)
    gemessen = sum(1 for s in subs if not s["soft"])
    return {
        "id": aid, "title": titel, "status": status,
        "subs": subs, "findings": findings, "notes": notes,
        "coverage": "vollstaendig" if gemessen == len(subs) else "eingeschraenkt",
        "coverage_reason": f"{gemessen}/{len(subs)} Teilbedingungen messbar",
    }


def gesamturteil(statuses):
    """Art. 10 Abs. 3: NICHT GEFORDERT, ROT, GELB, GRUEN."""
    s = [x for x in statuses if x != NA]
    if not s:
        return NA
    if ROT in s:
        return ROT
    if GELB in s:
        return GELB
    return GRUEN


# ── Profil lesen ───────────────────────────────────────────────────────────

def menge(text, name):
    m = re.search(rf"^{name}:\s*\[([0-9,\s]*)\]", text, re.M)
    return [int(x) for x in m.group(1).split(",") if x.strip()] if m else []


def _stringliste(text, name):
    """Liste von Zeichenketten aus dem Profil (z. B. migrationsbeschluesse)."""
    m = re.search(rf'^{name}:\s*\[(.*?)\]', text, re.M)
    return re.findall(r'"([^"]+)"', m.group(1)) if m else []


def _migrationszeilen(text):
    """Zeilen der Tabelle in Profil §11: {Kennung: (Frist, Stand, Zeile)}."""
    m = re.search(r"^## 11\..*?$(.*?)(?=^## |\Z)", text, re.S | re.M)
    if not m:
        return {}
    zeilen = {}
    for nr, z in enumerate(m.group(1).splitlines(), 1):
        if not z.lstrip().startswith("|"):
            continue
        zellen = [c.strip() for c in z.strip().strip("|").split("|")]
        if len(zellen) < 7:
            continue
        kennung = zellen[0].strip("`* ")
        if not kennung or kennung.upper() == "ID" or set(kennung) <= set("-: "):
            continue
        zeilen[kennung] = (zellen[5], zellen[6], nr)
    return zeilen


def wert(text, name):
    m = re.search(rf'^{name}:\s*"?([^"\n]+)"?', text, re.M)
    return m.group(1).strip() if m else None


def _kopfmuster(text):
    """Muster der Kopffelder aus dem Profilblock `kopfmuster:`."""
    m = re.search(r"^kopfmuster:\s*$", text, re.M)
    if not m:
        return {}
    aus = {}
    for zeile in text[m.end():].splitlines():
        if zeile.strip() == "```":
            break
        mm = re.match(r"""^\s{2}([a-z_]+):\s*(?:"([^"]*)"|'([^']*)')\s*$""", zeile)
        if mm:
            aus[mm.group(1)] = mm.group(2) if mm.group(2) is not None else mm.group(3)
        elif zeile.strip() and not zeile.startswith("  "):
            break
    return aus


def _kopfzahlen(text):
    """Zahlenbereiche der Kopffelder aus dem Profilblock `kopfzahlen:`."""
    m = re.search(r"^kopfzahlen:\s*$", text, re.M)
    if not m:
        return {}
    aus = {}
    for zeile in text[m.end():].splitlines():
        if zeile.strip() == "```":
            break
        mm = re.match(r"^\s{2}([a-z_]+):\s*\[\s*(\d+)\s*,\s*(\d+)\s*\]\s*$", zeile)
        if mm:
            aus[mm.group(1)] = (int(mm.group(2)), int(mm.group(3)))
        elif zeile.strip() and not zeile.startswith("  "):
            break
    return aus


def _changelog_formen(text):
    m = re.search(r"^changelog_formen:\s*\[([^\]]*)\]", text, re.M)
    if not m:
        return ()
    return tuple(x.strip().strip('"').lower()
                 for x in m.group(1).split(",") if x.strip())


def lies_profil(pfad=None):
    pfad = Path(pfad) if pfad else PROFIL
    if not pfad.exists():
        raise SystemExit(f"Profil fehlt: {pfad}")
    t = pfad.read_text(encoding="utf-8")

    rollen, ordner = {}, {}
    for d, rolle, ordn in re.findall(
            r"^\|\s*(\d)\s*\|\s*`([a-z][a-z-]*)`\s*\|\s*`([0-9a-z-]+)`\s*\|", t, re.M):
        rollen[int(d)] = rolle
        ordner[int(d)] = ordn

    # Mittelzelle darf maskierte Pipes enthalten (\| in Formspalten wie upstream).
    ZELLE = r"(?:\\.|[^|\\])*"
    kopffelder = []
    for name, pflicht in re.findall(
            r"^\|\s*`([a-z_]+)`\s*\|" + ZELLE + r"\|\s*(ja|nein)\s*\|", t, re.M):
        kopffelder.append((name, pflicht == "ja"))

    kopf_ordnung = re.findall(
        r"^\|\s*`([a-z_]+)`\s*\|" + ZELLE + r"\|\s*(?:ja|nein|bedingt)\s*\|", t, re.M)

    sektionen = {}
    for d, rolle, erlaubt in re.findall(
            r"^\|\s*`_(\d)`\s*\|\s*`?([a-z][a-z-]*)`?\s*\|([^|]*)\|", t, re.M):
        muster = [x.strip() for x in re.findall(r"`([^`]+)`", erlaubt)]
        sektionen[int(d)] = {"rolle": rolle, "muster": muster}

    grammatik = (wert(t, "ankergrammatik") or r"^\s*#\s+_([0-9])\s+([a-z][a-z-]*)\s*$")
    grammatik = grammatik.strip().strip("'\"")
    # YAML-Doppelquote-Escapes (\\s) auf Regex-Ebene normalisieren.
    grammatik = grammatik.replace("\\\\", "\\")

    freigabe = {}
    for feld in ("approved_by", "approved_at", "approved_fassung", "fingerprint"):
        m = re.search(rf"`{feld}`\s*\|\s*\*\*([^*]+)\*\*", t)
        freigabe[feld] = m.group(1) if m else None

    return {
        "pfad": pfad,
        "text": t,
        "identitaetsquelle": wert(t, "identitaetsquelle"),
        "ableitungsfunktion": wert(t, "ableitungsfunktion"),
        "ableitungseingaben": _stringliste(t, "ableitungseingaben"),
        "projektziffern": menge(t, "projektziffern"),
        "dekaden": menge(t, "dekaden"),
        "blaetter": menge(t, "blaetter"),
        "struktur_dekaden": menge(t, "struktur_dekaden"),
        "struktur_blaetter": menge(t, "struktur_blaetter"),
        "rollen": rollen,
        "ordner": ordner,
        "kopffelder": kopffelder,
        "kopf_ordnung": kopf_ordnung,
        "kopfmuster": _kopfmuster(t),
        "kopfzahlen": _kopfzahlen(t),
        "changelog_formen": _changelog_formen(t),
        "sektionen": sektionen,
        "grammatik": grammatik,
        "freigabe": freigabe,
    }


FREIGABE_FELDER = ("approved_by", "approved_at", "approved_fassung", "fingerprint")


def profil_ohne_freigabe(p):
    """Profiltext ohne die vier Freigabezeilen — sonst waere der Hash zirkulaer."""
    zeilen = []
    for z in Path(p["pfad"]).read_text(encoding="utf-8").splitlines():
        if re.match(r"^\|\s*`(approved_by|approved_at|approved_fassung|fingerprint)`", z):
            continue
        zeilen.append(z)
    return "\n".join(zeilen) + "\n"


def hashes(p):
    return {
        "gesetz": hashlib.sha256(GESETZ.read_bytes()).hexdigest(),
        "profil": hashlib.sha256(profil_ohne_freigabe(p).encode()).hexdigest(),
        "pruefer": hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
    }


def freigabe(p):
    """(vollstaendig, stimmt, abweichend) nach Art. 11 Abs. 7."""
    roh = p["freigabe"]
    vollstaendig = all(roh.get(f) and roh[f].strip().lower() != "offen" for f in FREIGABE_FELDER)
    fp = roh.get("fingerprint") or ""
    soll = hashes(p)
    abweichend = [k for k, v in soll.items() if v not in fp]
    return vollstaendig, vollstaendig and not abweichend, abweichend


def freigegeben(p):
    vollstaendig, stimmt, _ = freigabe(p)
    return vollstaendig and stimmt


# ── Welt lesen ─────────────────────────────────────────────────────────────

def kopf(text):
    m = re.match(r"# ---\n(.*?)\n# ---\n", text, re.S)
    if not m:
        return None
    d = {}
    for zeile in m.group(1).splitlines():
        mm = re.match(r"#\s*([A-Za-z_]+):\s*(.*?)\s*$", zeile)
        if not mm:
            continue
        k, v = mm.group(1), mm.group(2)
        if v.startswith("["):
            v = [x.strip().strip("\"'") for x in v.strip("[]").split(",") if x.strip()]
        else:
            v = v.strip("\"'")
        d[k] = v
    return d


def kopf_zeilen(text):
    """Rohzeilen des Kopfes: [(schluessel, wert, zeile)] — in Dateireihenfolge."""
    m = re.match(r"# ---\n(.*?)\n# ---\n", text, re.S)
    if not m:
        return None
    aus = []
    for nr, zeile in enumerate(m.group(1).splitlines(), 2):
        mm = re.match(r"#\s*([A-Za-z_]+):\s*(.*?)\s*$", zeile)
        if mm:
            aus.append((mm.group(1), mm.group(2), nr))
    return aus


def _als_int(wert):
    try:
        return int(str(wert).strip().strip('"'))
    except (TypeError, ValueError):
        return None


NICHT_MODUL_ORDNER = ("packages", "host-examples", "lib", "tools")
DEKADEN_ORDNER_MUSTER = re.compile(r"^\d{2}-")
NUMMER_PRAEFIX_MUSTER = re.compile(r"^\d{3}-")


def _ist_nicht_modul(rel):
    parts = Path(rel).parts
    if rel == "default.nix" or (len(parts) >= 2 and parts[0] in NICHT_MODUL_ORDNER):
        return True
    # §0 Abs. 2a: Unnummerierte Hilfsdateien/Libraries direkt im Dekadenordner
    # (z. B. lib/creds.nix) tragen keine Identitaet und sind keine Module.
    return (len(parts) == 2
            and bool(DEKADEN_ORDNER_MUSTER.match(parts[0]))
            and not NUMMER_PRAEFIX_MUSTER.match(parts[1]))


def lies_welt(wurzel):
    if not wurzel.exists():
        raise SystemExit(f"Pruefgegenstand fehlt: {wurzel}")
    dateien = []
    for pfad in sorted(wurzel.rglob("*.nix")):
        text = pfad.read_text(encoding="utf-8")
        rel = pfad.relative_to(wurzel).as_posix()
        if _ist_nicht_modul(rel):
            continue
        k = kopf(text)
        dateien.append({
            "pfad": pfad,
            "datei": rel,
            "ordner": pfad.parent.name,
            "num": _als_int((k or {}).get("num")),
            "kopf": k,
            "kopf_roh": kopf_zeilen(text),
            "text": text,
        })
    return dateien


def _nix_code(zeile, in_string=False, in_block=0):
    """Code einer Zeile ohne Kommentare und Stringinhalte.

    Rueckgabe: (code, in_string, in_block). `in_block` ist die Tiefe eines
    /* ... */-Kommentars. Stringinhalte werden entfernt und koennen damit kein
    Schluesselwort vortaeuschen.
    """
    aus, i, n = [], 0, len(zeile)
    while i < n:
        if in_string:
            if zeile.startswith("''", i):
                if zeile.startswith("'''", i) or zeile.startswith("''$", i):
                    i += 3
                    continue
                in_string = False
                i += 2
                continue
            i += 1
            continue
        if in_block:
            if zeile.startswith("/*", i):
                in_block += 1
                i += 2
                continue
            if zeile.startswith("*/", i):
                in_block -= 1
                i += 2
                continue
            i += 1
            continue
        if zeile.startswith("/*", i):
            in_block = 1
            i += 2
            continue
        if zeile.startswith("''", i):
            in_string = True
            i += 2
            continue
        if zeile[i] == "#":
            break
        if zeile[i] == '"':
            i += 1
            while i < n:
                if zeile[i] == "\\":
                    i += 2
                    continue
                if zeile[i] == '"':
                    i += 1
                    break
                i += 1
            continue
        aus.append(zeile[i])
        i += 1
    return "".join(aus), in_string, in_block


def let_zeilen(text):
    """1-basierte Zeilen mit einem echten `let`-Token (kein Kommentar, kein String)."""
    treffer = []
    in_string, in_block = False, 0
    for nr, zeile in enumerate(text.splitlines(), 1):
        code, in_string, in_block = _nix_code(zeile, in_string, in_block)
        if re.search(r"(?<![\w'-])let(?![\w'-])", code):
            treffer.append(nr)
    return treffer


def koerper_start(text):
    """1-basierte Zeile des Modulkoerpers: letzte '{' ohne Einrueckung, ausserhalb von
    Zeichenkette und Kommentar. Die mehrzeilige Argumentliste endet vor dem Koerper."""
    letzte = None
    in_string, in_block = False, 0
    for i, z in enumerate(text.splitlines(), 1):
        code, in_string, in_block = _nix_code(z, in_string, in_block)
        # Nixfmt kann die Koerperklammer an eine unindentierte Zeile haengen
        # (z. B. `_: {` oder `// {`). Die letzte unindentierte Zeile, die auf
        # `{` endet, ist dann die Koerperklammer; reine `{`-Zeilen bleiben der
        # bisherige Fall.
        if code == "{" or (
            code
            and not code[0].isspace()
            and not code.startswith("}")
            and code.rstrip().endswith("{")
        ):
            letzte = i
    return letzte


def anker_von(text, grammatik=None):
    """Anker nur als reiner Kommentar: nicht in Zeichenkette, nicht im Blockkommentar."""
    regex = grammatik or r"^\s*#\s+_([0-9])\s+([a-z][a-z-]*)\s*$"
    try:
        muster = re.compile(regex)
    except re.error:
        muster = re.compile(r"^\s*#\s+_([0-9])\s+([a-z][a-z-]*)\s*$")
    aus = []
    in_string, in_block = False, 0
    for i, z in enumerate(text.splitlines(), 1):
        war_string, war_block = in_string, in_block
        code, in_string, in_block = _nix_code(z, in_string, in_block)
        m = muster.match(z)
        if m and not war_string and not war_block and not code.strip():
            aus.append((i, int(m.group(1)), m.group(2)))
    return aus


def sektionen_von(text, grammatik=None):
    zeilen = text.splitlines()
    start = koerper_start(text)
    if start is None:
        return [], None
    anker = anker_von(text, grammatik)
    out = []
    for n, (zeile, ziffer, rolle) in enumerate(anker):
        ende = anker[n + 1][0] - 1 if n + 1 < len(anker) else len(zeilen)
        inhalt = zeilen[zeile:ende]
        out.append({
            "zeile": zeile, "ziffer": ziffer, "rolle": rolle,
            "inhalt": inhalt,
            "leer": not any(z.strip() and not z.strip().startswith("#") for z in inhalt),
        })
    return out, start


def lies_registry(dateien, quelle):
    if not quelle:
        return []
    for d in dateien:
        k = d["kopf"] or {}
        if k.get("id") == quelle or d["pfad"].stem == quelle:
            ids = []
            for i, z in enumerate(d["text"].splitlines(), 1):
                m = re.match(r'^\s{2,}([a-z][a-z0-9_-]*)\s*=\s*\{\s*num\s*=\s*(\d+);'
                             r'(?:\s*unit\s*=\s*"([^"]+)";)?', z)
                if m:
                    ids.append({"name": m.group(1), "num": int(m.group(2)),
                                "unit": m.group(3),
                                "file": d["datei"], "line": i})
            return ids
    return []


def quelle_datei(dateien, name):
    for d in dateien:
        k = d["kopf"] or {}
        if k.get("id") == name or d["pfad"].stem == name:
            return d
    return None


def zahl(n):
    return n // 100, (n // 10) % 10, n % 10


# ── A0 — Gesetz vollständig ────────────────────────────────────────────────

def a0(repo, dateien, reg, p):
    t = GESETZ.read_text(encoding="utf-8") if GESETZ.exists() else ""
    ziel = "## 🎯 DAS ZIEL" in t
    vokabular = "## Anhang A — Vokabular" in t
    vertrag = bool(p["identitaetsquelle"])
    subs = [
        sub("Zielblock vorhanden", ziel, "gefunden" if ziel else "fehlt"),
        sub("Anhang A vorhanden", vokabular, "gefunden" if vokabular else "fehlt"),
        sub("Profil nennt identitaetsquelle", vertrag, p["identitaetsquelle"] or "fehlt"),
    ]
    return artikel("A0", "Gesetz vollstaendig", subs)


# ── A1 — Identität eindeutig ───────────────────────────────────────────────

def a1(repo, dateien, reg, p):
    nummern, namen, fund = {}, {}, []
    for d in dateien:
        k = d["kopf"] or {}
        i, n = k.get("id"), d["num"]
        if not i or n is None:
            continue
        if n in nummern:
            fund.append({"file": d["datei"], "line": 1, "msg": f"Nummer {n} doppelt"})
        nummern[n] = d["datei"]
        if i in namen:
            fund.append({"file": d["datei"], "line": 1, "msg": f"Name {i} doppelt"})
        namen[i] = d["datei"]
    for e in reg:
        if e["name"] not in namen:
            fund.append({"file": e["file"], "line": e["line"],
                         "msg": f"Registry nennt {e['name']!r}, kein Kopf traegt sie"})
        elif nummern.get(e["num"]) != namen[e["name"]]:
            fund.append({"file": e["file"], "line": e["line"],
                         "msg": f"Registry {e['name']}={e['num']} weicht vom Kopf ab"})
    regnamen = {e["name"] for e in reg}
    for d in dateien:
        k = d["kopf"] or {}
        if k.get("provides") and k.get("id") not in regnamen:
            fund.append({"file": d["datei"], "line": 1,
                         "msg": f"Dienst {k.get('id')!r} fehlt in der Registry"})
    # Art. 1, Falsifikator: zwei Identitaeten mit gleichem Unit-Namen.
    einheiten = {}
    for e in reg:
        u = e.get("unit")
        if not u:
            continue
        if u in einheiten:
            fund.append({"file": e["file"], "line": e["line"],
                         "msg": f"Unit-Name {u!r} doppelt: {einheiten[u]} und {e['name']}"})
        einheiten[u] = e["name"]
    # Art. 1 Abs. 4: die Nummer wird nur im Kopf deklariert. Ein zweites
    # `num = <zahl>` im Koerper ist ein Literal derselben Nummer — auch wenn es
    # stimmt. Die Registry (identitaetsquelle) ist ausgenommen: sie ist die
    # deklarierte Ableitung, gegen die A1 ohnehin prueft.
    zweit = []
    for d in dateien:
        if (d["kopf"] or {}).get("id") == p["identitaetsquelle"]:
            continue
        for i, z in enumerate(d["text"].splitlines(), 1):
            code = re.split(r"\s#", z, maxsplit=1)[0]
            if re.search(r"\bnum\s*=\s*\d+", code):
                zweit.append({"file": d["datei"], "line": i,
                              "msg": "zweites Nummern-Literal (Art. 1 Abs. 4)"})
    fund += zweit
    subs = [
        sub("jede Nummer einmal", len(nummern) == len([d for d in dateien if d["num"] is not None]),
            f"{len(nummern)} Nummern"),
        sub("jeder Name einmal", len(namen) == len([d for d in dateien if (d['kopf'] or {}).get('id')]),
            f"{len(namen)} Namen"),
        sub("jeder Unit-Name einmal", len(einheiten) == len([e for e in reg if e.get("unit")]),
            f"{len(einheiten)} Unit-Namen"),
        sub("Nummer nur im Kopf deklariert", not zweit,
            f"{len(zweit)} zweite Literale"),
        sub("Registry ist Ableitung der Koepfe",
            not any("Registry" in f["msg"] for f in fund), f"{len(reg)} Eintraege"),
    ]
    return artikel("A1", "Identitaet eindeutig", subs, fund)


# ── A2 — Ableitung hat genau einen Ort ─────────────────────────────────────

def _rechnet(z):
    return re.search(r"\b(?:num|number)\b\s*[*/+-]|[*/+-]\s*\b(?:num|number)\b", z)


def _let_bindungen(src):
    """Einfache let-Bindungen der Datei (Name = Wert; in einer Zeile).

    Sie sind die zweiten erlaubten Eingaben neben den Funktionsparametern. Sie
    werden aus dem Quelltext gelesen, nicht als Namensliste im Pruefer gefuehrt
    (Art. 11 Abs. 1: keine Parameter ausserhalb des Vertrags).
    """
    m = re.search(r"^let\b", src, re.M)
    n = re.search(r"^\s*in\b", src, re.M)
    if not (m and n) or n.start() < m.end():
        return set()
    namen, tiefe = set(), 0
    for z in src[m.end():n.start()].splitlines():
        if tiefe == 0:
            mm = re.match(r"\s+([A-Za-z_][A-Za-z0-9_'-]*)\s*=\s*[^;{]*;\s*$", z)
            if mm:
                namen.add(mm.group(1))
        tiefe += z.count("{") - z.count("}")
    return namen


def _ableitungsfelder(src, fn):
    """(Zeile, Feldname, rechte Seite) im Koerper der Ableitungsfunktion.

    Rueckgabe zusaetzlich: die Parameter der Funktion und die Zahl der Felder,
    deren rechte Seite nicht in einer Zeile steht (dann nicht messbar).
    """
    zeilen = src.splitlines()
    start = None
    for i, z in enumerate(zeilen):
        if re.match(rf"\s*{re.escape(fn)}\s*=", z):
            start = i
            break
    if start is None:
        return [], set(), 0
    params = set(re.findall(r"([A-Za-z_][A-Za-z0-9_'-]*)\s*:",
                            zeilen[start].split("{")[0]))
    felder, tiefe, offen = [], None, 0
    for i in range(start, len(zeilen)):
        z = zeilen[i]
        if tiefe is None:
            if "{" in z:
                tiefe = z.count("{") - z.count("}")
            continue
        if tiefe == 1:
            m = re.match(r"\s+([A-Za-z_][A-Za-z0-9_'-]*)\s*=\s*(.+?)\s*$", z)
            if m:
                if m.group(2).endswith(";"):
                    felder.append((i + 1, m.group(1), m.group(2)[:-1]))
                else:
                    offen += 1
        tiefe += z.count("{") - z.count("}")
        if tiefe <= 0:
            break
    return felder, params, offen


def a2(repo, dateien, reg, p):
    quelle = quelle_datei(dateien, p["ableitungsfunktion"])
    src = quelle["text"] if quelle else ""
    teile = [w for w in ("port", "uid", "primarGid") if re.search(rf"\b{w}\s*=", src)]
    fremd, literal = [], []
    for d in dateien:
        if quelle and d["datei"] == quelle["datei"]:
            continue
        in_block = False
        for i, z in enumerate(d["text"].splitlines(), 1):
            if z.count("''") % 2 == 1:
                in_block = not in_block
                continue
            if in_block:
                continue
            code = re.split(r"\s#", z, maxsplit=1)[0].strip()
            if not code or code.startswith("#"):
                continue
            if _rechnet(code):
                fremd.append({"file": d["datei"], "line": i,
                              "msg": "zweite Rechenstelle"})
            # Art. 2 Abs. 2: ein abgeleiteter Wert als Literal ist ein zweiter Ort,
            # auch wenn er dasselbe Ergebnis liefert. Die Formen stehen im Profil
            # (§4.1 Loopback, §4.4 stateDir, §4.6 gemeinsame GID).
            # Die Adresse ist schluesselunabhaengig: `bind`, `listenAddress`, `address`
            # sind derselbe Verstoss. Deshalb wird der Wert erkannt, nicht der Name.
            if (re.search(r"\b(?:port|uid|gid|primarGid|primaryGid|sharedGid|mediaGid)\s*=\s*\d+", code)
                    or re.search(r'=\s*"127\.0\.0\.\d+', code)
                    or re.search(r'\bstateDirectory\s*=\s*"/var/lib/[a-z0-9-]+"', code)):
                literal.append({"file": d["datei"], "line": i,
                                "msg": "Ressourcen-Literal"})

    # Herkunft: jedes Feld im Koerper der Ableitungsfunktion muss von einer Eingabe
    # abhaengen. Ein richtig aussehender, hartkodierter Wert ist damit ein Verstoss —
    # der Wertvergleich allein kann ihn nicht von der Formel unterscheiden.
    felder, params, offen = _ableitungsfelder(src, p["ableitungsfunktion"])
    # Die erlaubten Eingaben stehen im Profil (Art. 11 Abs. 5: ableitungseingaben).
    # Der Quelltext wird nur benutzt, um zu erkennen, welche davon gebunden sind
    # und welche tatsaechlich in einem Feld vorkommen — nicht zur Definition.
    erlaubt = set(p.get("ableitungseingaben") or [])
    gebunden = params | _let_bindungen(src)
    fremd_eingaben = sorted(gebunden - erlaubt) if erlaubt else []
    wirksam = gebunden & erlaubt
    fremdfund = [{"file": quelle["datei"], "line": 1,
                  "msg": f"Eingabe {e!r} ist nicht im Profil deklariert"}
                 for e in fremd_eingaben]
    ohne = []
    for zeile, feld, rhs in felder:
        if not any(re.search(rf"\b{re.escape(e)}\b", rhs) for e in wirksam):
            ohne.append({"file": quelle["datei"], "line": zeile,
                         "msg": f"abgeleitetes Feld ohne Eingabe: {feld}"})
    # Art. 2 Abs. 4: ein Feld, das null liefert, ist der stille Null-Zweig.
    nulll = [{"file": quelle["datei"], "line": zeile,
              "msg": f"abgeleitetes Feld liefert null: {feld}"}
             for zeile, feld, rhs in felder if re.search(r"\bnull\b", rhs)]
    subs = [
        sub("drei Kernfelder der Ableitung vorhanden",
            len(teile) == 3 and bool(quelle),
            f"{len(teile)}/3 statisch · 5 Werte × 6 Identitaeten im Wertnachweis"),
        sub("Eingaben stammen aus dem Profil",
            bool(quelle) and bool(erlaubt) and not fremd_eingaben,
            (f"{len(gebunden)} gebunden, {len(erlaubt)} erlaubt"
             + (f", fremd: {', '.join(fremd_eingaben)}" if fremd_eingaben else ""))
            if quelle else "keine Ableitungsdatei",
            soft=not erlaubt),
        sub("jedes abgeleitete Feld haengt von einer Profil-Eingabe ab",
            bool(quelle) and bool(erlaubt) and not ohne,
            (f"{len(felder)} Felder, {len(wirksam)} Profil-Eingaben"
             + (f", {offen} nicht messbar" if offen else "")) if quelle else "keine Ableitungsdatei",
            soft=bool(offen) or not erlaubt),
        sub("keine zweite Rechenstelle", not fremd, f"{len(fremd)} Fremdstellen"),
        sub("kein abgeleitetes Feld liefert null", not nulll, f"{len(nulll)} Nullfelder"),
        sub("keine Ressourcen-Literale", not literal, f"{len(literal)} Literale"),
    ]
    return artikel("A2", "Identitaetsformel", subs, fremd + literal + ohne + nulll + fremdfund)


# ── A3 — Der Raum folgt dem Profil ─────────────────────────────────────────

def a3(repo, dateien, reg, p):
    erlaubt_d = set(p["dekaden"]) | set(p["struktur_dekaden"])
    erlaubt_b = set(p["blaetter"]) | set(p["struktur_blaetter"])
    raum, struktur, geprueft = [], [], 0
    for d in dateien:
        n = d["num"]
        if n is None:
            raum.append({"file": d["datei"], "line": 1, "msg": "Datei ohne Nummer"})
            continue
        geprueft += 1
        P, D, B = zahl(n)
        if P not in p["projektziffern"] or D not in erlaubt_d or B not in erlaubt_b:
            raum.append({"file": d["datei"], "line": 1,
                         "msg": f"{n}: ausserhalb des Profilraums"})
        # Art. 3 Abs. 3: Strukturdekaden tragen keine Dienst-Identitaet. Ein
        # Modul (provides) in Dekade 0 oder 9 ist ein Verstoss, nicht GELB.
        if D in p["struktur_dekaden"] and (d["kopf"] or {}).get("provides"):
            struktur.append({"file": d["datei"], "line": 1,
                             "msg": f"{n}: Identitaet in Strukturdekade _{D} "
                                    f"(Profil §3: keine Dienst-Identitaet)"})
    kap = len(p["projektziffern"]) * len(p["dekaden"]) * len(p["blaetter"])
    # Art. 3 Abs. 4 / §3 Abs. 6: eine Zahl, die aus Profil und Formel folgt, darf
    # im Normtext nicht als Literal stehen. Geprueft werden die konkreten Werte
    # dieses Profils: Kapazitaet, gemeinsame GID und die Ports der Registry.
    zahlen = {kap}
    if len(p["projektziffern"]) == 1:
        zahlen.add(p["projektziffern"][0] * 1000)
    zahlen.update(e["num"] * 10 for e in reg)
    gesetz = GESETZ.read_text(encoding="utf-8") if GESETZ.exists() else ""
    zitat = []
    for z in sorted(zahlen):
        m = re.search(rf"\b{z}\b", gesetz)
        if m:
            zeile = gesetz[:m.start()].count("\n") + 1
            zitat.append({"file": "00-gesetz.md", "line": zeile,
                          "msg": f"abgeleitete Zahl {z} steht im Normtext"})
    subs = [
        sub("jede Dateinummer im Profilraum", not raum, f"{geprueft}/{len(dateien)}"),
        sub("keine Identitaet in Strukturdekade", not struktur,
            f"{len(struktur)} Verstoesse"),
        sub("keine Datei ohne Nummer", all(d["num"] is not None for d in dateien),
            f"{sum(1 for d in dateien if d['num'] is None)} ohne"),
        sub("Kapazitaet nicht ueberschritten", len(reg) <= kap, f"{len(reg)}/{kap}"),
        sub("keine abgeleitete Zahl dieses Profils im Normtext", not zitat,
            f"{len(zahlen)} Zahlen, {len(zitat)} zitiert"),
    ]
    return artikel("A3", "Raum aus Profil", subs, raum + struktur + zitat)


# ── A4 — Kopf, Name und Ordner kommen aus der Nummer ───────────────────────

def _ist_dokument(name):
    """Generiert (`_`-Praefix) oder Namensstamm durchgehend gross geschrieben."""
    if name.startswith("_"):
        return True
    stamm = name.rsplit(".", 1)[0] if "." in name else name
    buchstaben = [c for c in stamm if c.isalpha()]
    return bool(buchstaben) and all(c.isupper() for c in buchstaben)


def a4(repo, dateien, reg, p):
    fund, wurzel, notizen, namenfund = [], [], [], []
    if Path(repo).is_dir():
        for kind in sorted(Path(repo).iterdir()):
            if not kind.is_file():
                continue
            if _ist_dokument(kind.name):
                notizen.append(f"Wurzel: {kind.name} — Dokument, gehoert keiner Dekade")
            elif kind.name == "default.nix":
                notizen.append(f"Wurzel: {kind.name} — Nicht-Modul (§0 Abs. 2a), ausgenommen")
            else:
                wurzel.append({"file": kind.name, "line": 1,
                               "msg": "Datei in der Wurzel ohne Grossbuchstaben-Namen"})
    unterordner, modul_ordner = [], []
    if Path(repo).is_dir():
        for kind in sorted(Path(repo).iterdir()):
            if kind.is_dir() and re.match(r"^\d{2}-", kind.name):
                unterordner += [s.relative_to(repo).as_posix()
                                for s in sorted(kind.rglob("*")) if s.is_dir()]
        # Art. 4 Abs. 5: Unterordner sind für Daten zulässig; ein Modul darin ist nach
        # Abs. 4 ein Verstoß. Nur die Beschriftung unterscheidet — das Urteil kommt
        # unverändert aus `tief` (hart) und `unterordner` (weich).
        for u in unterordner:
            if any(p.is_file() for p in (Path(repo) / u).rglob("*.nix")):
                modul_ordner.append(u)
        notizen += [
            f"Unterordner: {u} — "
            + ("enthält Moduldatei, Verstoß (Art. 4 Abs. 4)" if u in modul_ordner
               else "Daten, nicht entschieden (§7)")
            for u in unterordner
        ]
    for d in dateien:
        k = d["kopf"] or {}
        n = d["num"]
        if n is None:
            continue
        D = zahl(n)[1]
        soll_ordner = p["ordner"].get(D)
        if soll_ordner and d["ordner"] != soll_ordner:
            fund.append({"file": d["datei"], "line": 1,
                         "msg": f"Ordner {d['ordner']!r} != Profil {soll_ordner!r}"})
        erwartet = f"{n}-{k.get('id')}.nix" if k.get("id") else None
        if erwartet:
            if d["pfad"].name != erwartet:
                namenfund.append({"file": d["datei"], "line": 1,
                                  "msg": f"Dateiname {d['pfad'].name!r} != {erwartet!r}"})
        elif not d["pfad"].name.startswith(f"{n}-"):
            namenfund.append({"file": d["datei"], "line": 1,
                              "msg": f"Dateiname beginnt nicht mit {n}"})
    tief = [
        {"file": d["datei"], "line": 1,
         "msg": f"{len(Path(d['datei']).parts)} Pfadteile; genau eine Ordnerebene erwartet"}
        for d in dateien
        if len(Path(d["datei"]).parts) > 2
    ]
    if unterordner:
        _daten = len(unterordner) - len(modul_ordner)
        if not modul_ordner:
            unterordner_detail = f"{_daten} (Daten, nicht entschieden §7)"
        elif not _daten:
            unterordner_detail = f"{len(modul_ordner)} (Modul, Verstoß Art. 4 Abs. 4)"
        else:
            unterordner_detail = (
                f"{len(unterordner)} ({_daten} Daten, nicht entschieden §7; "
                f"{len(modul_ordner)} Modul, Verstoß Art. 4 Abs. 4)")
    else:
        unterordner_detail = "0"
    subs = [
        sub("Kopf, Ordner und Nummer stimmen ueberein", not fund,
            f"{len(dateien)-len({f['file'] for f in fund})}/{len(dateien)}"),
        sub("Dateiname = Nummer + Identitaet", not namenfund,
            f"{len(dateien)-len({f['file'] for f in namenfund})}/{len(dateien)}"),
        sub("Wurzel traegt nur Ordner", not wurzel, f"{len(wurzel)} Datei(en)"),
        sub("keine zusaetzliche Ordnerebene", not tief, f"{len(tief)} Datei(en)"),
        sub("Unterordner in Dekadenordnern", not unterordner,
            unterordner_detail,
            soft=bool(unterordner)),
    ]
    return artikel("A4", "Kopf, Name, Ordner", subs,
                   fund + namenfund + wurzel + tief, notizen)


# ── A5 — Der Kopf hat die Profilform ───────────────────────────────────────

def lies_anker_vokabular():
    """Erlaubte Anchors aus tools/anchors.json; None = Datei fehlt (-> GELB)."""
    try:
        return set(json.loads(ANKER_JSON.read_text(encoding="utf-8"))["anchors"])
    except Exception:
        return None


def a5(repo, dateien, reg, p):
    pflicht = [n for n, muss in p["kopffelder"] if muss]
    ordnung = p.get("kopf_ordnung") or [n for n, _ in p["kopffelder"]]
    vok = lies_anker_vokabular()
    muster = dict(p.get("kopfmuster") or {})
    zahlen = p.get("kopfzahlen") or {}
    formen = p.get("changelog_formen") or ()
    formfelder = ("id", "num", "title", "status", "upstream", "changelog",
                  "version_source", "links", "package")
    profilfund = []
    for feld in list(muster):
        try:
            re.compile(muster[feld])
        except re.error:
            profilfund.append(f"{feld} (Regex ungueltig)")
            muster.pop(feld)
    profilfund += [f for f in formfelder if not muster.get(f)]
    profilfund += [z for z in ("anchors", "links") if not zahlen.get(z)]
    if not formen:
        profilfund.append("changelog_formen")
    fund, wertfund, upfund, chfund, kfund, vsfund, pypi, ankfund, unbekannt = [], [], [], [], [], [], [], [], []
    setfund, ordnfund = [], []
    for d in dateien:
        k = d["kopf"]
        if k is None:
            fund.append({"file": d["datei"], "line": 1, "msg": "kein Kopf"})
            continue
        for feld in pflicht:
            if not k.get(feld):
                fund.append({"file": d["datei"], "line": 1, "msg": f"Pflichtfeld {feld} fehlt"})
        roh = d.get("kopf_roh") or []
        namen = [n for n, _, _ in roh]
        for name, wert, zeile in roh:
            if name not in ordnung:
                setfund.append({"file": d["datei"], "line": zeile,
                                "msg": f"unbekanntes Feld {name!r}"})
            elif wert == "":
                setfund.append({"file": d["datei"], "line": zeile,
                                "msg": f"Feld {name!r} ohne Wert"})
        doppelt = sorted({n for n in namen if namen.count(n) > 1})
        for n in doppelt:
            setfund.append({"file": d["datei"], "line": 1,
                            "msg": f"Feld {n!r} doppelt"})
        bekannt = [n for n in namen if n in ordnung]
        soll = [n for n in ordnung if n in bekannt]
        if bekannt != soll:
            ordnfund.append({"file": d["datei"], "line": 1,
                             "msg": "Reihenfolge weicht vom Profil ab"})
        up = str(k.get("upstream") or "").strip()
        ch = str(k.get("changelog") or "").strip()
        if up and muster.get("upstream"):
            if not re.fullmatch(muster["upstream"], up):
                upfund.append({"file": d["datei"], "line": 1,
                               "msg": "upstream-Form ungueltig "
                                      "(intern | github:owner/repo | https://...)"})
            elif UPSTREAM_PLATZHALTER.match(up):
                upfund.append({"file": d["datei"], "line": 1,
                               "msg": "upstream ist ein Platzhalter (example.com/localhost)"})
        iid = str(k.get("id") or "").strip()
        if iid and muster.get("id") and not re.fullmatch(muster["id"], iid):
            wertfund.append({"file": d["datei"], "line": 1,
                             "msg": "id-Form ungueltig (Muster aus dem Profil)"})
        pkg = str(k.get("package") or "").strip()
        if pkg and muster.get("package") and not re.fullmatch(muster["package"], pkg):
            wertfund.append({"file": d["datei"], "line": 1,
                             "msg": "package-Form ungueltig"})
        links = k.get("links")
        if links is not None:
            lo, hi = zahlen.get("links", (1, 8))
            if not isinstance(links, list):
                wertfund.append({"file": d["datei"], "line": 1, "msg": "links keine Liste"})
            else:
                if not (lo <= len(links) <= hi):
                    wertfund.append({"file": d["datei"], "line": 1,
                                     "msg": f"links: {len(links)} (erlaubt {lo}-{hi})"})
                if len(set(map(str, links))) != len(links):
                    wertfund.append({"file": d["datei"], "line": 1, "msg": "links: doppelt"})
                for u in links:
                    if muster.get("links") and not re.fullmatch(muster["links"], str(u)):
                        wertfund.append({"file": d["datei"], "line": 1,
                                         "msg": f"links: keine URL {u!r}"})
                    elif UPSTREAM_PLATZHALTER.match(str(u)):
                        wertfund.append({"file": d["datei"], "line": 1,
                                         "msg": "links: Platzhalter"})
        vs = str(k.get("version_source") or "").strip()
        if up and up != "intern":
            if not vs:
                kfund.append({"file": d["datei"], "line": 1,
                              "msg": "version_source fehlt bei externem upstream"})
            elif not (muster.get("version_source")
                      and re.fullmatch(muster["version_source"], vs)):
                kfund.append({"file": d["datei"], "line": 1,
                              "msg": "version_source ungueltig "
                                     "(nixpkgs|github-release|pypi|other)"})
            elif vs == "github-release" and not (_github_repo(up) or _github_repo(ch)):
                vsfund.append({"file": d["datei"], "line": 1,
                               "msg": "version_source github-release, aber weder upstream "
                                      "noch changelog nennt ein GitHub-Repo"})
            elif vs == "pypi":
                pypi.append(d["datei"])
            if not ch:
                chfund.append({"file": d["datei"], "line": 1,
                               "msg": "changelog fehlt bei externem upstream"})
            elif muster.get("changelog") and not re.fullmatch(muster["changelog"], ch):
                chfund.append({"file": d["datei"], "line": 1,
                               "msg": "changelog ist keine URL"})
            elif not _ist_changelog(ch, formen):
                chfund.append({"file": d["datei"], "line": 1,
                               "msg": "changelog endet nicht auf eine Changelog-Form "
                                      "(CHANGELOG.md, NEWS, releases, release-notes)"})
        if muster.get("num") and not re.fullmatch(muster["num"], str(k.get("num", ""))):
            wertfund.append({"file": d["datei"], "line": 1,
                             "msg": "num nicht im Bereich 100-999"})
        if muster.get("status") and not re.fullmatch(muster["status"],
                                                     str(k.get("status", ""))):
            wertfund.append({"file": d["datei"], "line": 1, "msg": "status unzulaessig"})
        if not isinstance(k.get("anchors"), list):
            ankfund.append({"file": d["datei"], "line": 1, "msg": "anchors keine Liste"})
        else:
            anker = k.get("anchors")
            alo, ahi = zahlen.get("anchors", (1, 4))
            if zahlen.get("anchors") and not (alo <= len(anker) <= ahi):
                ankfund.append({"file": d["datei"], "line": 1,
                                "msg": f"anchors: {len(anker)} Stueck (erlaubt {alo}-{ahi})"})
            if len(set(anker)) != len(anker):
                ankfund.append({"file": d["datei"], "line": 1,
                                "msg": "anchors: doppelt"})
            if vok is not None:
                fremd = [a for a in anker if a not in vok]
                if fremd:
                    unbekannt += fremd
                    ankfund.append({"file": d["datei"], "line": 1, "soft": True,
                                    "msg": "anchors nicht verifiziert: "
                                           + ", ".join(fremd)})
    subs = [
        sub("Profil liefert Muster fuer jedes Formfeld", not profilfund,
            (f"fehlt: {', '.join(profilfund)}" if profilfund
             else f"{len(formfelder)} Muster"),
            soft=bool(profilfund)),
        sub("alle Pflichtfelder vorhanden", not fund, f"{len(dateien)} Dateien"),
        sub("Feldwerte in Profilform (Muster aus 05-profil.md)", not wertfund, "ok"),
        sub("nur Profilfelder, nicht doppelt, mit Wert", not setfund,
            f"{len(ordnung)} erlaubt"),
        sub("Feldreihenfolge wie im Profil", not ordnfund, "ok"),
        sub("Kopf vorhanden", all(d["kopf"] for d in dateien), f"{len(dateien)}/{len(dateien)}"),
        sub("upstream-Form (Muster aus dem Profil)",
            not upfund, f"{len(dateien)} Dateien"),
        sub("changelog: URL + Changelog-Typ (Inhalt ungeprueft)", not chfund, "ok"),
        sub("version_source bei externem Upstream", not kfund, "ok"),
        sub("version_source passt zu upstream/changelog", not vsfund, "ok"),
        sub("version_source pypi auswertbar", not pypi,
            (f"{len(pypi)} Datei(en): PyPI-Mechanismus fehlt" if pypi else "kein pypi"),
            soft=bool(pypi)),
        sub("Anker aus dem Vokabular (tools/anchors.json)",
            vok is not None and not unbekannt,
            (f"nicht verifiziert: {', '.join(sorted(set(unbekannt)))}" if unbekannt
             else (f"{len(vok)} Anker" if vok is not None else "Vokabular fehlt")),
            soft=(vok is None or bool(unbekannt))),
        sub("Anker-Anzahl im Profilbereich",
            not any("Stueck" in f["msg"] for f in ankfund), "ok"),
        sub("Anker ohne Dubletten", not any("doppelt" in f["msg"] for f in ankfund), "ok"),
    ]
    return artikel("A5", "Kopf-Form", subs,
                   fund + wertfund + setfund + ordnfund + upfund + chfund + kfund + vsfund
                   + ankfund + [{"file": "05-profil.md", "line": 1, "msg": m}
                                for m in profilfund])


# ── A6 — Jeder Verweis löst eindeutig auf ──────────────────────────────────

def a6(repo, dateien, reg, p):
    namen = {e["name"] for e in reg}
    fund, formfund, dupfund, kreisfund = [], [], [], []
    graph = {}
    bietet = {}
    for d in dateien:
        k = d["kopf"] or {}
        iid = k.get("id")
        if iid:
            graph[iid] = []
        for feld in ("requires", "provides"):
            liste = k.get(feld)
            if liste is None:
                continue
            if not isinstance(liste, list):
                formfund.append({"file": d["datei"], "line": 1,
                                 "msg": f"{feld} ist keine Liste"})
                continue
            if len(set(liste)) != len(liste):
                dupfund.append({"file": d["datei"], "line": 1,
                                "msg": f"{feld}: Eintrag doppelt"})
            for ziel in liste:
                if "/" in ziel or ziel.endswith(".nix"):
                    fund.append({"file": d["datei"], "line": 1,
                                 "msg": f"{feld} zeigt auf Pfad {ziel!r}"})
                elif ziel not in namen:
                    fund.append({"file": d["datei"], "line": 1,
                                 "msg": f"{feld} zeigt auf unbekannte Identitaet {ziel!r}"})
                if feld == "requires" and iid and ziel == iid:
                    kreisfund.append({"file": d["datei"], "line": 1,
                                      "msg": "requires zeigt auf sich selbst"})
                if feld == "provides":
                    bietet.setdefault(ziel, []).append(d["datei"])
        if iid:
            graph[iid] = [z for z in (k.get("requires") or []) if isinstance(z, str)]

    for name, dateien_ in bietet.items():
        if len(dateien_) > 1:
            kreisfund.append({"file": dateien_[1], "line": 1,
                              "msg": f"{name}: von {len(dateien_)} Dateien angeboten"})

    # Zyklen in requires (nur aufgeloeste Kanten)
    stand, weg = {}, []
    def dfs(n):
        stand[n] = 1
        weg.append(n)
        for z in graph.get(n, []):
            if z not in graph:
                continue
            if stand.get(z) == 1:
                i = weg.index(z)
                kreisfund.append({"file": "—", "line": 1,
                                  "msg": "requires-Zyklus: " + " -> ".join(weg[i:] + [z])})
            elif not stand.get(z):
                dfs(z)
        weg.pop()
        stand[n] = 2
    for n in sorted(graph):
        if not stand.get(n):
            dfs(n)

    subs = [
        sub("jeder Verweis loest auf", not fund, f"{len(namen)} Identitaeten"),
        sub("kein Verweis auf einen Pfad",
            not any("Pfad" in f["msg"] for f in fund), "0 Pfade"),
        sub("requires/provides sind Listen ohne Dubletten",
            not formfund and not dupfund, "ok"),
        sub("kein Selbstbezug, kein Zyklus, ein Anbieter je Name",
            not kreisfund, "ok"),
    ]
    return artikel("A6", "Verweis eindeutig", subs, fund + formfund + dupfund + kreisfund)


# ── A7 — Jede Identität hat genau einen Träger ─────────────────────────────

def a7(repo, dateien, reg, p):
    # Art. 11 Abs. 6: die Identitaetsmenge ist die Menge der Koepfe.
    traeger = {}
    for d in dateien:
        k = d["kopf"] or {}
        if k.get("id"):
            traeger.setdefault(k["id"], []).append(d["datei"])
    fund = []
    for name, dateien_ in traeger.items():
        if len(dateien_) != 1:
            fund.append({"file": dateien_[0] if dateien_ else "—", "line": 1,
                         "msg": f"{name}: {len(dateien_)} Traeger"})
    # Art. 7 Abs. 3: unit_producer nennt den Erzeuger, wenn er nicht der
    # Traeger ist. Fehlt das Feld, erzeugt der Traeger die Unit (Default).
    erzeuger = {}
    for d in dateien:
        k = d["kopf"] or {}
        if k.get("unit_producer"):
            erzeuger[k.get("id")] = k["unit_producer"]
    unbekannt = [{"file": "05-profil.md", "line": 1,
                  "msg": f"{owner}: unit_producer {up!r} ist keine Identitaet"}
                 for owner, up in erzeuger.items() if up not in traeger]
    einheiten = {e["unit"]: e["name"] for e in reg if e.get("unit")}
    fremd, zaehler = [], {}
    for d in dateien:
        k = d["kopf"] or {}
        for i, z in enumerate(d["text"].splitlines(), 1):
            code = re.split(r"\s#", z, maxsplit=1)[0]
            for a, b in re.findall(
                    r'systemd\.(?:services|sockets|timers|units)\.'
                    r'(?:"([^"]+)"|([A-Za-z0-9@_.-]+))', code):
                name = a or b
                if name.endswith(".service"):
                    name = name[:-8]
                owner = einheiten.get(name)
                if not owner:
                    continue
                zaehler[name] = zaehler.get(name, 0) + 1
                if k.get("id") == owner:
                    continue
                if erzeuger.get(owner) == k.get("id"):
                    continue
                fremd.append({"file": d["datei"], "line": i,
                              "msg": f"Unit {name!r} gehoert zu {owner!r}, "
                                     f"steht in {k.get('id')!r}"})
    mehrfach = [{"file": "05-profil.md", "line": 1,
                 "msg": f"Unit {u!r} hat {n} Erzeuger"}
                for u, n in zaehler.items() if n > 1]
    subs = [
        sub("genau ein Traeger je Identitaet", not fund,
            f"{sum(1 for v in traeger.values() if len(v) == 1)}/{len(traeger)}"),
        sub("keine unbenannte fremde Unit (Art. 7 Abs. 4)",
            not fremd and not unbekannt,
            f"{len(einheiten)} Unit(s), {len(fremd)} fremd, {len(unbekannt)} unbekannt"),
        sub("jede Unit hat genau einen Erzeuger (Art. 7 Abs. 3)", not mehrfach,
            f"{len(einheiten)} Unit(s), {sum(zaehler.values())} literal, "
            f"Default = Traeger"),
    ]
    return artikel("A7", "Traeger", subs, fund + fremd + unbekannt + mehrfach)


# ── A8 — Sektionen haben Form ──────────────────────────────────────────────

def vor_erstem_anker_code(lines, start, erster_anker_zeile):
    """True, wenn zwischen Koerperklammer und erstem Anker unzulaessiger Inhalt steht.

    Art. 8 Abs. 9: eine einzelne fuehrende `imports = [ ... ];`-Bindung am Anfang
    des Modul-Attributsets ist Geruest, nicht Sektionsinhalt (#240).
    """
    in_string, in_block = False, 0
    chunks = []
    for z in lines[start:erster_anker_zeile - 1]:
        code, in_string, in_block = _nix_code(z, in_string, in_block)
        stripped = code.strip()
        if stripped:
            chunks.append(stripped)
    if not chunks:
        return False
    combined = " ".join(chunks)
    m = re.match(r"^imports\s*=\s*\[", combined)
    if not m:
        return True
    depth = 0
    i = m.end() - 1
    while i < len(combined):
        ch = combined[i]
        if ch == "[":
            depth += 1
        elif ch == "]":
            depth -= 1
            if depth == 0:
                rest = combined[i + 1:].strip()
                return rest != ";"
        i += 1
    return True


def _nix_code_lhs(zeile, in_string=False, in_block=0):
    """Code einer Zeile ohne Kommentare/Multiline-Strings, aber mit Platzhaltern
    fuer gequotete Attributsegmente (`"..."`) und `${...}`-Interpolationen (#239).
    """
    aus, i, n = [], 0, len(zeile)
    while i < n:
        if in_string:
            if zeile.startswith("''", i):
                if zeile.startswith("'''", i) or zeile.startswith("''$", i):
                    i += 3
                    continue
                in_string = False
                i += 2
                continue
            i += 1
            continue
        if in_block:
            if zeile.startswith("/*", i):
                in_block += 1
                i += 2
                continue
            if zeile.startswith("*/", i):
                in_block -= 1
                i += 2
                continue
            i += 1
            continue
        if zeile.startswith("/*", i):
            in_block = 1
            i += 2
            continue
        if zeile.startswith("''", i):
            in_string = True
            i += 2
            continue
        if zeile[i] == "#":
            break
        if zeile[i] == '"':
            i += 1
            depth = 0
            while i < n:
                if zeile[i] == "\\":
                    i += 2
                    continue
                if depth == 0 and zeile[i] == '"':
                    i += 1
                    break
                if zeile.startswith("${", i):
                    depth += 1
                    i += 2
                    continue
                if depth > 0 and zeile[i] == "{":
                    depth += 1
                elif depth > 0 and zeile[i] == "}":
                    depth -= 1
                i += 1
            aus.append('"_dyn_"')
            continue
        if zeile.startswith("${", i):
            i += 2
            depth = 1
            while i < n and depth > 0:
                if zeile[i] == "{":
                    depth += 1
                elif zeile[i] == "}":
                    depth -= 1
                i += 1
            aus.append("_dyn_")
            continue
        aus.append(zeile[i])
        i += 1
    return "".join(aus), in_string, in_block


def a8(repo, dateien, reg, p):
    muster = re.compile(p["grammatik"])
    fund, geruestfund, kategorie, geprueft = [], [], [], 0
    for d in dateien:
        geprueft += 1
        # Profil §7 (Art. 8 Abs. 6): jede Datei faellt in genau eine Kategorie.
        # modul = provides gesetzt; grundlage = kein provides, Strukturdekade 0/9
        # oder Blatt 0. Alles andere ist nach §7 Regel 3 ein Verstoss.
        k0 = d["kopf"] or {}
        if not k0.get("provides") and d["num"] is not None:
            _, dekade, blatt = zahl(d["num"])
            if dekade not in (0, 9) and blatt != 0:
                kategorie.append({
                    "file": d["datei"], "line": 1,
                    "msg": "keine Kategorie (Profil §7): kein provides, Blatt != 0"})
        grammatik = p.get("grammatik")
        anker = anker_von(d["text"], grammatik)
        start = koerper_start(d["text"])
        erkannt = {z for z, _, _ in anker}
        in_string, in_block = False, 0
        for nr, z in enumerate(d["text"].splitlines(), 1):
            war_string, war_block = in_string, in_block
            code, in_string, in_block = _nix_code(z, in_string, in_block)
            if war_string or war_block or code.strip():
                continue
            if re.match(r"^\s*#\s*_[0-9]\b", z) and nr not in erkannt:
                fund.append({"file": d["datei"], "line": nr,
                             "msg": "Anker verletzt Grammatik oder Rolle"})
        if start is None:
            geruestfund.append({"file": d["datei"], "line": 1,
                                "msg": "Geruest nicht erkennbar "
                                       "(Koerperklammer nicht in Spalte 0)"})
            continue
        if not anker:
            # Art. 8 Abs. 4: eine fehlende Sektion ist erlaubt. Nur ein Modul
            # braucht einen Traegeranker; fehlt er, ist das ein Verstoss (Abs. 6).
            k_ = d["kopf"] or {}
            if k_.get("provides"):
                D_ = zahl(d["num"])[1] if d["num"] else None
                fund.append({"file": d["datei"], "line": 1,
                             "msg": f"Traegeranker _{D_} fehlt"})
            continue
        if anker[0][0] < start:
            fund.append({"file": d["datei"], "line": anker[0][0], "msg": "Anker im Geruest"})
        if vor_erstem_anker_code(d["text"].splitlines(), start, anker[0][0]):
            fund.append({"file": d["datei"], "line": start + 1,
                         "msg": "Inhalt vor dem ersten Anker"})
        sektionen, _ = sektionen_von(d["text"], grammatik)
        sektionszeilen = set()
        for s in sektionen:
            sektionszeilen.update(range(s["zeile"] + 1,
                                        s["zeile"] + 1 + len(s["inhalt"])))
        for nr in let_zeilen(d["text"]):
            if nr in sektionszeilen:
                fund.append({"file": d["datei"], "line": nr,
                             "msg": "let im sektionierten Koerper"})
        ziffern = [z for _, z, _ in anker]
        if ziffern != sorted(ziffern):
            fund.append({"file": d["datei"], "line": 1, "msg": "Anker nicht aufsteigend"})
        if len(set(ziffern)) != len(ziffern):
            fund.append({"file": d["datei"], "line": 1, "msg": "Ziffer doppelt"})
        for zeile, ziffer, rolle in anker:
            soll = p["rollen"].get(ziffer)
            if soll and rolle != soll:
                fund.append({"file": d["datei"], "line": zeile,
                             "msg": f"Rolle {rolle!r} != {soll!r}"})
        sektionen, _ = sektionen_von(d["text"], grammatik)
        for s in sektionen:
            if s["leer"]:
                fund.append({"file": d["datei"], "line": s["zeile"], "msg": "leere Sektion"})
        k = d["kopf"] or {}
        if k.get("provides"):
            D = zahl(d["num"])[1] if d["num"] else None
            if D not in ziffern:
                fund.append({"file": d["datei"], "line": 1,
                             "msg": f"Traegeranker _{D} fehlt"})
    subs = [
        sub("Geruest erkennbar (Koerperklammer in Spalte 0)", not geruestfund,
            "ok" if not geruestfund else "nicht erkennbar", soft=bool(geruestfund)),
        sub("Ankergrammatik eingehalten", not any("Rolle" in f["msg"] or "Geruest" in f["msg"]
                                                  for f in fund), f"{len(dateien)} Dateien"),
        sub("Anker aufsteigend und eindeutig",
            not any("aufsteigend" in f["msg"] or "doppelt" in f["msg"] for f in fund), "ok"),
        sub("keine leere Sektion", not any("leere" in f["msg"] for f in fund), "0"),
        sub("kein Inhalt vor dem ersten Anker",
            not any("vor dem ersten Anker" in f["msg"] for f in fund), "ok"),
        sub("kein let im sektionierten Koerper",
            not any("let im sektionierten" in f["msg"] for f in fund), "ok"),
        sub("Traegeranker vorhanden", not any("Traegeranker" in f["msg"] for f in fund), "ok"),
        sub("jede Datei faellt in eine Kategorie (§7)", not kategorie,
            f"{len(kategorie)} ohne Kategorie" if kategorie else "0"),
    ]
    return artikel("A8", "Sektionsform", subs, fund + geruestfund + kategorie)


# ── A9 — Sektionen haben Inhalt ────────────────────────────────────────────

TRAEGER_SCHLUESSEL = (
    "medinix.manifest", "medinix.factoryUnits", "services",
    "systemd.services", "systemd.timers", "systemd.sockets", "systemd.paths",
    "system.activationScripts",
)
UNIT_SECURITY = frozenset({
    "User", "Group", "DynamicUser", "SupplementaryGroups",
    "LoadCredential", "LoadCredentialEncrypted",
    "SetCredential", "SetCredentialEncrypted",
    "UMask", "ProtectSystem", "ProtectHome", "ProtectClock",
    "ProtectControlGroups", "ProtectHostname", "ProtectKernelLogs",
    "ProtectKernelModules", "ProtectKernelTunables", "ProtectProc",
    "ProcSubset", "PrivateTmp", "PrivateDevices", "PrivateNetwork",
    "PrivateUsers", "PrivateMounts", "NoNewPrivileges",
    "CapabilityBoundingSet", "AmbientCapabilities",
    "SocketBindDeny", "SocketBindAllow", "RestrictFileSystems",
    "RestrictAddressFamilies", "RestrictNetworkInterfaces",
    "RestrictNamespaces", "RestrictRealtime", "RestrictSUIDSGID",
    "MemoryDenyWriteExecute", "LockPersonality", "RemoveIPC",
    "SystemCallFilter", "SystemCallArchitectures", "SystemCallErrorNumber",
    "InaccessiblePaths", "ReadOnlyPaths", "NoExecPaths", "ExecPaths",
})
UNIT_MAINTENANCE = frozenset({
    "RuntimeDirectory", "RuntimeDirectoryMode",
    "StateDirectory", "StateDirectoryMode",
    "CacheDirectory", "CacheDirectoryMode",
    "LogsDirectory", "LogsDirectoryMode",
})


def _dekade_der_zeile(code, p, traeger=None):
    """Dekade(n) eines Schluessels; laengstes passendes Praefix gewinnt."""
    if code.startswith("systemd.services."):
        if ".serviceConfig." in code:
            feld = code.rsplit(".serviceConfig.", 1)[1].split(".", 1)[0]
            if feld in UNIT_SECURITY:
                return {2}
            if feld in UNIT_MAINTENANCE:
                return {7}
        if code.endswith(".onFailure") or code.endswith(".unitConfig.OnFailure"):
            return {traeger, 8} if traeger is not None else {8}
    if traeger is not None and any(
            code == k or code.startswith(k + ".") for k in TRAEGER_SCHLUESSEL):
        return {traeger}
    nach_laenge = {}
    for ziffer, s in p["sektionen"].items():
        for muster in s["muster"]:
            kern = muster.rstrip(".*")
            if kern and (code == kern or code.startswith(kern + ".")):
                nach_laenge.setdefault(len(kern), set()).add(ziffer)
    if not nach_laenge:
        return set()
    return nach_laenge[max(nach_laenge)]


A9_WURZELN = frozenset({
    "options", "medinix", "services", "systemd", "assertions", "warnings",
    "users", "groups", "security", "networking", "boot", "environment",
    "programs", "virtualisation", "hardware", "nix", "i18n", "time",
    "console", "fileSystems", "swapDevices", "documentation", "system",
    "fonts", "sound", "powerManagement", "zramSwap", "containers",
})


def _a9_bindungen(inhalt):
    """Modul-Bindungen in einem Abschnitt, auch in mkIf/mkMerge-Wrappern.

    Flache Zeilen (2 Leerzeichen) werden wie bisher vollstaendig geprueft;
    tiefer eingerueckte Zeilen zaehlen nur mit bekannter Modul-Wurzel, damit
    verschachtelte Attribute in einem Dienst-Attrset aussen vor bleiben.
    """
    aus = []
    in_string, in_block = False, 0
    for z in inhalt:
        flach = z.startswith("  ") and not z.startswith("    ")
        code, in_string, in_block = _nix_code_lhs(z, in_string, in_block)
        code = code.strip()
        if not code or "=" not in code:
            continue
        m = re.match(r'^([A-Za-z_][A-Za-z0-9_"-]*(?:\.[A-Za-z0-9_"-]+)*)\s*=(?!=)', code)
        if not m:
            continue
        schluessel = m.group(1).replace('"_dyn_"', "<dyn>").replace("_dyn_", "<dyn>")
        if schluessel == "config":
            continue
        if schluessel.startswith("config."):
            schluessel = schluessel[len("config."):]
        if schluessel == "imports":
            continue
        if not flach:
            indent = len(z) - len(z.lstrip(" "))
            if indent > 6:
                continue
            if schluessel.split(".", 1)[0] not in A9_WURZELN:
                continue
            if "." not in schluessel and schluessel not in ("assertions", "warnings", "options"):
                continue
        aus.append((code, schluessel))
    return aus


def a9(repo, dateien, reg, p):
    fund, offen, doppelt = [], 0, []
    for d in dateien:
        grammatik = p.get("grammatik")
        sektionen, _ = sektionen_von(d["text"], grammatik)
        traeger = zahl(d["num"])[1] if d["num"] else None
        gesehen = {}
        for s in sektionen:
            for code, schluessel in _a9_bindungen(s["inhalt"]):
                # Art. 9 Abs. 2: eine Bindung darf nicht vollstaendig in zwei
                # Sektionen stehen. Verglichen wird der ganze Ausdruck, damit
                # gleichnamige Schluessel unter verschiedenen Eltern nicht als
                # Wiederholung gelten.
                norm = re.sub(r"\s+", " ", code)
                vorher = gesehen.get(norm)
                if vorher is not None and vorher != s["ziffer"]:
                    doppelt.append({"file": d["datei"], "line": s["zeile"],
                                    "msg": f"Bindung steht vollstaendig unter _{vorher} "
                                           f"und _{s['ziffer']}: {norm[:60]}"})
                gesehen[norm] = s["ziffer"]
                treffer = _dekade_der_zeile(schluessel, p, traeger)
                if not treffer:
                    offen += 1
                elif len(treffer) > 1:
                    if s["ziffer"] in treffer:
                        continue
                    fund.append({"file": d["datei"], "line": s["zeile"],
                                 "msg": f"{schluessel}: mehrdeutige Dekade {sorted(treffer)}"})
                elif s["ziffer"] not in treffer:
                    fund.append({"file": d["datei"], "line": s["zeile"],
                                 "msg": f"{schluessel}: gehoert zu _{sorted(treffer)[0]}, "
                                        f"steht unter _{s['ziffer']}"})
    # Art. 9 Abs. 6: wer `options` deklariert, schreibt jede andere Bindung
    # als `config.<schluessel>`. Nackte Bindungen daneben sind ungueltig.
    formfehler = []
    for d in dateien:
        start = koerper_start(d["text"])
        if start is None:
            continue
        schluessel = []
        for i, z in enumerate(d["text"].splitlines(), 1):
            if i > start and re.match(r"^  [a-zA-Z]", z):
                schluessel.append((i, z[2:].split("=")[0].strip()))
        hat_options = any(k == "options" or k.startswith("options.") for _, k in schluessel)
        if hat_options:
            for zeile, k in schluessel:
                if k in ("options", "config", "imports") or k.startswith(("options.", "config.")):
                    continue
                formfehler.append({"file": d["datei"], "line": zeile,
                                   "msg": f"{k!r} steht neben 'options' ohne 'config.'-Praefix"})
    subs = [
        sub("jede Bindung in ihrer Dekade", not fund, f"{len(dateien)} Dateien"),
        sub("keine Bindung in zwei Sektionen",
            not doppelt, f"{len(doppelt)} Wiederholungen"),
        sub("Dekade jeder Bindung ableitbar", offen == 0,
            f"{offen} nicht ableitbar", soft=offen > 0),
        sub("Modulform: options oder config, nie gemischt",
            not formfehler, f"{len(formfehler)} Verstoesse"),
    ]
    return artikel("A9", "Sektionsinhalt", subs, fund + doppelt + formfehler)


# ── A10 — Status wird berechnet, nicht behauptet ───────────────────────────

def _migrationsfund(p):
    """Art. 10 Abs. 6: ein Beschluss ohne Frist ist ROT — der Profiltext muss ihn
    auch so melden. Geprueft wird die Uebereinstimmung von Frist und Stand, nicht
    die Existenz von Beschluessen."""
    text = p["text"]
    tabelle = _migrationszeilen(text)
    eintraege = _stringliste(text, "migrationsbeschluesse")
    fund = []
    for e in eintraege:
        if e not in tabelle:
            fund.append({"file": "05-profil.md", "line": 1,
                         "msg": f"{e} steht in migrationsbeschluesse, aber nicht in §11"})
            continue
        frist, stand, nr = tabelle[e]
        ohne = (not frist) or frist in ("—", "-") or "offen" in frist.lower()
        s = stand.upper()
        if ohne and "ROT" not in s:
            fund.append({"file": "05-profil.md", "line": nr,
                         "msg": f"{e}: ohne Frist, aber Stand {stand!r} — muss ROT sein"})
        if (not ohne) and ("GRUEN" in s or "GRÜN" in s):
            fund.append({"file": "05-profil.md", "line": nr,
                         "msg": f"{e}: mit Frist, aber Stand {stand!r} — GRUEN ist unzulaessig"})
    for k in tabelle:
        if k not in eintraege:
            fund.append({"file": "05-profil.md", "line": tabelle[k][2],
                         "msg": f"§11 nennt {k}, migrationsbeschluesse nicht"})
    return fund, len(eintraege)


def a10(repo, dateien, reg, p, alle):
    gesetz = GESETZ.read_text(encoding="utf-8")
    artikel_n = len(re.findall(r"^### Artikel (\d+) —", gesetz, re.M))
    ids = [r["id"] for r in alle if r["id"] != "A0"] + ["A10"]
    ids.sort(key=lambda s: int(s[1:]))
    paare = ids == [f"A{i}" for i in range(1, 12)]
    kein_gruen_mit_offen = all(
        not (r["status"] == GRUEN and any(s["soft"] for s in r["subs"])) for r in alle)
    migfund, miganz = _migrationsfund(p)
    deckung_ok = all(
        r["coverage"] == ("eingeschraenkt" if any(s["soft"] for s in r["subs"])
                          else "vollstaendig") for r in alle)
    subs = [
        sub("elf Artikel, elf Pruefungen", artikel_n == 11 and len(ids) == 11,
            f"{artikel_n} Artikel, {len(ids)} Pruefungen"),
        sub("A_n prueft Artikel n", paare, "1:1"),
        sub("kein GRUEN mit ungepruefter Teilbedingung", kein_gruen_mit_offen, "ok"),
        sub("Beschluss ohne Frist meldet ROT",
            not migfund, f"{miganz} Beschluesse" if miganz else "keine"),
        sub("Deckung wird gerechnet, nicht behauptet", deckung_ok,
            f"{sum(1 for r in alle for s in r['subs'] if not s['soft'])}/"
            f"{sum(len(r['subs']) for r in alle)} messbar"),
    ]
    return artikel("A10", "Status und Deckung", subs, migfund)


# ── A11 — Das Profil ist Vertrag ───────────────────────────────────────────

def a11(repo, dateien, reg, p):
    t = p["text"]
    vertrag = {
        "identitaetsquelle": bool(p["identitaetsquelle"]),
        "projektziffern": bool(p["projektziffern"]),
        "dekaden": bool(p["dekaden"]),
        "blaetter": bool(p["blaetter"]),
        "struktur_dekaden": "struktur_dekaden" in t,
        "struktur_blaetter": "struktur_blaetter" in t,
        "dekadenrollen": len(p["rollen"]) == 10,
        "ordnernamen": len(p["ordner"]) == 10,
        "ableitungsfunktion": bool(p["ableitungsfunktion"]),
        "ableitungseingaben": bool(p.get("ableitungseingaben")),
        "ableitung": len(re.findall(r"^\|\s*(?:Port|UID|Prim)", t, re.M)) >= 3,
        "kopffelder": any(n == "id" and m for n, m in p["kopffelder"]),
        "ankergrammatik": bool(p["grammatik"]),
        "dateikategorien": t.count("| `modul` |") == 1 and "| `grundlage` |" in t,
        "sektionszuordnung": len(p["sektionen"]) == 10,
        "kopfmuster": len(p.get("kopfmuster") or {}) >= 9,
        "kopfzahlen": len(p.get("kopfzahlen") or {}) >= 2,
        "changelog_formen": bool(p.get("changelog_formen")),
        "abgeschaltete_artikel": "abgeschaltete_artikel" in t,
        "migrationsbeschluesse": "migrationsbeschluesse" in t,
        "rmesswerte": "rmesswerte" in t,
    }
    fehlt = [k for k, v in vertrag.items() if not v]
    # Art. 11 Abs. 2: Typ und Wertebereich. Geprueft werden die skalaren und
    # Listen-Parameter; die Tabellen deckt "alle Vertragsparameter vorhanden"
    # ueber ihre Laenge ab. Die Grenze steht in der Norm-Matrix.
    typfehler = []
    for name, werte in (("projektziffern", p["projektziffern"]),
                        ("dekaden", p["dekaden"]),
                        ("blaetter", p["blaetter"]),
                        ("struktur_dekaden", p["struktur_dekaden"]),
                        ("struktur_blaetter", p["struktur_blaetter"])):
        if not isinstance(werte, list) or not werte:
            typfehler.append(f"{name}: keine Liste")
        elif any(not isinstance(x, int) or not 0 <= x <= 9 for x in werte):
            typfehler.append(f"{name}: Wert ausserhalb 0..9")
    for name in ("identitaetsquelle", "ableitungsfunktion"):
        s = p.get(name)
        if not isinstance(s, str) or not re.fullmatch(r"[A-Za-z][A-Za-z0-9-]*", s or ""):
            typfehler.append(f"{name}: kein Bezeichner")
    eing = p.get("ableitungseingaben")
    if (not isinstance(eing, list) or not eing
            or any(not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_'-]*", x) for x in eing)):
        typfehler.append("ableitungseingaben: keine Bezeichnerliste")
    vollstaendig, stimmt, abweichend = freigabe(p)
    if not vollstaendig:
        fp = sub("Fingerprint stimmt", False, "nicht freigegeben (Art. 11 Abs. 3)", soft=True)
    elif stimmt:
        fp = sub("Fingerprint stimmt", True, "3/3")
    else:
        fp = sub("Fingerprint stimmt", False,
                 "abweichend: " + ", ".join(abweichend)
                 + " (nicht freigegeben, Art. 11 Abs. 3)", soft=True)
    subs = [
        sub("alle Vertragsparameter vorhanden", not fehlt,
            f"{len(vertrag)-len(fehlt)}/{len(vertrag)}" + (f" fehlt: {', '.join(fehlt)}" if fehlt else "")),
        sub("Typ und Wertebereich der skalaren Parameter", not typfehler,
            f"Zahlen 0..9, Bezeichner, {len(p.get('ableitungseingaben') or [])} Eingaben"
            + (f"; {'; '.join(typfehler)}" if typfehler else "")),
        sub("Kopfschema fuehrt id als Pflichtfeld",
            any(n == "id" and m for n, m in p["kopffelder"]), "id: ja"),
        sub("Freigabe ist ein vollstaendiger Datensatz", vollstaendig,
            "4/4" if vollstaendig else "nicht freigegeben (Art. 11 Abs. 3)",
            soft=not vollstaendig),
        fp,
    ]
    return artikel("A11", "Profil ist Vertrag", subs)


# ── Lauf ───────────────────────────────────────────────────────────────────

def implementierung(welt, dateien, p):
    """Zweite Achse: was ist ausgewertet, was nicht, und welche Wertquelle gilt.

    Reine Bestandsaufnahme, kein Artikelstatus. Die Liste der ausgewerteten
    Dateien kommt aus tools/auswerten.nix; der Grund ist an 511 gemessen (V11).
    """
    auswerten = Path(__file__).resolve().parent / "auswerten.nix"
    text = auswerten.read_text(encoding="utf-8") if auswerten.exists() else ""
    mstart = text.find("modules = [")
    mend = text.find("\n    ];", mstart) if mstart >= 0 else -1
    block = text[mstart:mend] if mstart >= 0 and mend > mstart else ""
    als_modul = sorted(set(re.findall(r'\(w \+ "/([^"]+)"\)', block)))
    als_daten = sorted(set(re.findall(r'import \(w \+ "/([^"]+)"\)', text)))
    alle = sorted(d["datei"] for d in dateien if (d["kopf"] or {}).get("id"))
    ohne = [f for f in alle if f not in als_modul and f not in als_daten]
    nicht_als_modul = [f for f in alle
                       if f not in als_modul and not f.startswith("50-foundation/")]
    p500 = Path(welt) / "50-foundation" / "500-ableitung.nix"
    src = p500.read_text(encoding="utf-8") if p500.exists() else ""
    mp = re.search(r"projektziffer\s*=\s*(\d+);", src)
    mf = re.search(r"faktor\s*=\s*(\d+);", src)
    doppelt = bool(mp and mf and p["projektziffern"]
                   and int(mp.group(1)) in p["projektziffern"])
    return {
        "als_modul": als_modul,
        "als_daten": als_daten,
        "ohne_auswertung": ohne,
        "nicht_als_modul": nicht_als_modul,
        "grund": "The option `medinix' does not exist",
        "literal": {"projektziffer": int(mp.group(1)) if mp else None,
                    "faktor": int(mf.group(1)) if mf else None},
        "profil": {"projektziffern": p["projektziffern"],
                   "faktor": "10 (Profil §4.1)"},
        "wertautoritaet": "doppelt" if doppelt else "einheitlich",
    }


def pruefe(welt=None):
    welt = Path(welt) if welt else WELT
    p = lies_profil()
    dateien = lies_welt(welt)
    reg = lies_registry(dateien, p["identitaetsquelle"])
    erste = [a0(welt, dateien, reg, p), a1(welt, dateien, reg, p),
             a2(welt, dateien, reg, p), a3(welt, dateien, reg, p),
             a4(welt, dateien, reg, p), a5(welt, dateien, reg, p),
             a6(welt, dateien, reg, p), a7(welt, dateien, reg, p),
             a8(welt, dateien, reg, p), a9(welt, dateien, reg, p)]
    letzte = a11(welt, dateien, reg, p)
    alle = erste + [a10(welt, dateien, reg, p, erste + [letzte]), letzte]
    alle.sort(key=lambda r: int(r["id"][1:]))
    return {"welt": str(welt), "dateien": len(dateien), "identitaeten": len(reg),
            "artikel": alle, "freigegeben": freigegeben(p),
            "implementierung": implementierung(welt, dateien, p)}


def main(argv):
    welt, als_json = None, "--json" in argv
    for i, a in enumerate(argv):
        if a == "--bestand" and i + 1 < len(argv):
            welt = argv[i + 1]
    r = pruefe(welt)
    alle = r["artikel"]
    counts = {s: sum(1 for x in alle if x["status"] == s) for s in ORDER}
    gesamt = gesamturteil([x["status"] for x in alle])

    if als_json:
        print(json.dumps({"welt": r["welt"], "dateien": r["dateien"],
                          "identitaeten": r["identitaeten"],
                          "artikel": alle, "gesamturteil": gesamt,
                          "freigegeben": r["freigegeben"],
                          "implementierung": r["implementierung"]},
                         indent=1, ensure_ascii=False, sort_keys=True))
        return 0 if gesamt == GRUEN else 1

    print(f"GESETZESPRUEFUNG  {r['welt']}")
    print(f"{r['dateien']} Dateien · {r['identitaeten']} Identitaeten\n")
    for x in alle:
        print(f"{x['id']:4} {x['status']:15} {x['title']}")
        print(f"       Deckung: {x['coverage']:15} {x['coverage_reason']}")
        for s in x["subs"]:
            mark = "~" if s["soft"] else ("x" if s["ok"] else " ")
            print(f"       [{mark}] {s['label']:48} {s['detail']}")
        for f in x["findings"][:8]:
            mark = "GELB" if f.get("soft") else "ROT "
            print(f"           {mark}  {f['file']}:{f['line']}  {f['msg']}")
        for n in x.get("notes", [])[:6]:
            print(f"           hinw {n}")
    _p = lies_profil()
    _voll, _stimmt, _abw = freigabe(_p)
    if not _voll:
        _status = "GELB — nicht unterschrieben (05-profil.md §10)"
    elif _stimmt:
        _status = "freigegeben"
    else:
        _status = ("GELB — Signatur veraltet, neu unterschreiben (Art. 11 Abs. 3; "
                   "geaendert: " + ", ".join(_abw) + ")")
    print(f"\nProfil:       {_status}")
    if "--mit-auswertung" in argv:
        # Derselbe Bestand wie die statische Prüfung — sonst misst ein Fixture-Lauf
        # still den Originalbestand.
        auswerten_sh = Path(__file__).resolve().parent / "auswerten.sh"
        if not auswerten_sh.exists():
            print("Vorbedingung: NICHT AUSWERTBAR (auswerten.sh fehlt)")
            gesamt = ROT
        else:
            p_ = subprocess.run(["bash", str(auswerten_sh),
                                 str(Path(r["welt"]).resolve())],
                                capture_output=True, text=True)
            zeile = (p_.stdout.strip().splitlines() or ["NICHT AUSWERTBAR"])[0]
            print(f"Vorbedingung: {zeile}")
            if p_.returncode != 0:
                gesamt = ROT
    else:
        print("Vorbedingung: AUSWERTBAR nicht geprueft (--mit-auswertung)")
    imp = r["implementierung"]
    print("\nIMPLEMENTIERUNG (zweite Achse, kein Artikelstatus)")
    print(f"  als Modul:         {', '.join(Path(x).name for x in imp['als_modul'])}")
    print(f"  nur als Daten:     {', '.join(Path(x).name for x in imp['als_daten'])}")
    print(f"  ohne Auswertung:   {', '.join(Path(x).name for x in imp['ohne_auswertung'])}")
    print(f"  nicht als Modul:   {', '.join(Path(x).name for x in imp['nicht_als_modul'])}")
    print(f"  Grund:             {imp['grund']}")
    print(f"  Wertautoritaet:    {imp['wertautoritaet'].upper()} — 500 setzt "
          f"projektziffer={imp['literal']['projektziffer']}, "
          f"faktor={imp['literal']['faktor']}; Profil fuehrt dieselben Werte")
    print("  Zulaessig:         Form, Struktur, Ableitung der ausgewerteten Dateien")
    print("  Nicht zulaessig:   NixOS-Wirkung der nicht als Modul ausgewerteten "
          "Dateien; einheitliche Wertautoritaet")
    print("Hinweis: Das Gesamturteil bewertet die Artikel, nicht die NixOS-Wirkung.")
    print(f"Gesamturteil: {gesamt}")
    print(f"ERGEBNIS: {counts[GRUEN]} gruen · {counts[GELB]} gelb · "
          f"{counts[ROT]} rot · {counts[NA]} nicht gefordert")
    if gesamt == GRUEN:
        print("PASS")
        return 0
    if gesamt == ROT:
        print("FAIL")
        return 1
    if r["freigegeben"]:
        print("GELB — mindestens eine Teilbedingung ungeprueft (Art. 10 Abs. 3), nicht konform")
    else:
        print("GELB — kein Fehler, sondern eine ausstehende Freigabe (Art. 11 Abs. 3)")
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
