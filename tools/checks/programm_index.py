#!/usr/bin/env python3
"""Programm-Index: generierte Sicht aus dem Programmregister (#16/#201).

Eine Wahrheit, eine Ableitungsstufe: Diese Datei erzeugt
``docs/_PROGRAMME.json`` direkt aus der einzigen kuratierten Quelle
``5-medinix-core/50-foundation/programm-register.json`` und dem taeglichen
GitHub-Schnappschuss ``tools/upstream-versions.json``. Sie ist selbst keine
Wahrheit und wird nie von Hand editiert (``_``-Praefix).

Eingaben (Eigentuemer je Feld):
- ``programm-register.json`` (v2, #255a): Programmliste, declared-Identitaet
  (num/rolle/WAN/Quellen/Lizenz) und ratchet-Versionen
  (minMajor/minVersion/pinnedVersion/securityScores).
- ``tools/upstream-versions.json``: generierter GitHub-Schnappschuss der
  aktuellsten Upstream-Version (Waechter ``version_watch.py``).

Fehlende Fakten bleiben ehrlich ``null`` mit Grund in ``fehlende_felder``;
keine Links werden geraten oder abgeleitet. Deterministisch: sortierte
Schluessel, kein Zeitstempel, ``input_hash`` ueber alle Eingabedateien.
``--check`` ist das Drift-Gate: Hand-Edit an der generierten Datei oder
geaenderte Eingabe ohne Regenerierung wird rot.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

REGISTER = "5-medinix-core/50-foundation/programm-register.json"
VERSIONS = "tools/upstream-versions.json"
OUTPUT = "docs/_PROGRAMME.json"
SCHEMA = "medinix-programme/v3"


class Fehler(Exception):
    pass


def lade_json(root: Path, rel: str) -> dict:
    pfad = root / rel
    if not pfad.is_file():
        raise Fehler(f"Eingabe fehlt: {rel}")
    return json.loads(pfad.read_text(encoding="utf-8"))


def pruefe_url(name: str, feld: str, wert: object) -> None:
    if wert is not None and not (isinstance(wert, str) and wert.startswith("https://")):
        raise Fehler(f"{name}.{feld}: keine https-URL: {wert!r}")


def version_info(ratchet_eintrag: dict, versions_eintrag: dict | None,
                 checked_at: str | None, fehlend: dict[str, str]) -> dict:
    """Aktuellste Upstream-Version inkl. Major-Rueckstand (eine Ableitungsstufe)."""
    pinned = ratchet_eintrag.get("pinnedVersion")
    if not versions_eintrag or not versions_eintrag.get("latest_version"):
        fehlend["aktuellste_version"] = "kein Eintrag in tools/upstream-versions.json"
        return {
            "latest_version": None,
            "tag": None,
            "published_at": None,
            "checked_at": checked_at,
            "source": None,
            "source_url": None,
            "pinned_version": pinned,
            "major_hinterher": None,
            "version_hinterher": None,
            "status": "unbekannt",
        }
    latest = versions_eintrag["latest_version"]

    def _tup(v: str) -> tuple[int, ...]:
        m = re.search(r"(\d+(?:\.\d+)+)", v or "")
        return tuple(int(x) for x in m.group(1).split(".")) if m else (0,)

    pin_t, lat_t = _tup(pinned or ""), _tup(latest)
    n = max(len(pin_t), len(lat_t))
    pin_t += (0,) * (n - len(pin_t))
    lat_t += (0,) * (n - len(lat_t))
    if lat_t[0] > pin_t[0]:
        status = "major"
    elif lat_t > pin_t:
        status = "minor"
    elif lat_t < pin_t:
        status = "voraus"
    else:
        status = "aktuell"
    return {
        "latest_version": latest,
        "tag": versions_eintrag.get("tag"),
        "published_at": versions_eintrag.get("published_at"),
        "checked_at": checked_at,
        "source": versions_eintrag.get("source"),
        "source_url": versions_eintrag.get("url"),
        "pinned_version": pinned,
        "major_hinterher": status == "major",
        "version_hinterher": status in ("major", "minor"),
        "status": status,
    }


def lizenz_wert(fehlend: dict[str, str], wert: object) -> object:
    if wert is None:
        fehlend["lizenz"] = "Feld im Programmregister null"
    return wert


def feld(name: str, fehlend: dict[str, str], schluessel: str, wert: object) -> object:
    pruefe_url(name, schluessel, wert)
    if wert is None:
        fehlend[schluessel] = "Feld im Programmregister null (nicht recherchiert oder nicht vorhanden)"
    return wert


def predicate_for(exposure: float) -> str:
    if exposure < 1.0:
        return "SAFE"
    if exposure < 3.0:
        return "OK"
    if exposure < 5.0:
        return "MEDIOCRE"
    if exposure < 7.0:
        return "EXPOSED"
    return "UNSAFE"


def security_info(eintrag: dict) -> dict:
    scores = eintrag.get("securityScores") or {}
    if not isinstance(scores, dict):
        raise Fehler("securityScores: Objekt (Unit -> Score) erwartet")
    if not scores:
        return {
            "status": "nicht-im-eval-stack",
            "quelle": REGISTER,
            "units": {},
            "max_score": None,
            "predicate": None,
        }
    clean = {}
    for unit, wert in sorted(scores.items()):
        try:
            score = float(wert)
        except (TypeError, ValueError) as exc:
            raise Fehler(f"securityScores.{unit}: keine Zahl ({wert!r})") from exc
        clean[unit] = score
    max_score = max(clean.values())
    return {
        "status": "gemessen",
        "quelle": REGISTER,
        "units": clean,
        "max_score": max_score,
        "predicate": predicate_for(max_score),
    }


def baue(root: Path) -> dict:
    register = lade_json(root, REGISTER)
    versions_doc = lade_json(root, VERSIONS)
    versionen = versions_doc.get("projects", {})
    versions_checked_at = versions_doc.get("checked_at")
    programme_register = register.get("programs", {})
    if not programme_register:
        raise Fehler("Programmregister enthaelt keine Programme")
    top_ratchet = register.get("ratchet") or {}
    cve_politik = top_ratchet.get("cve_politik") or {}

    eingaben = [REGISTER, VERSIONS]
    programme: dict[str, dict] = {}

    for name in sorted(programme_register):
        zonen = programme_register[name]
        # Flache Lesesicht aus beiden Zonen; Ausgabe-Schema bleibt v3.
        eintrag = {**(zonen.get("declared") or {}), **(zonen.get("ratchet") or {})}
        modul = eintrag.get("module")
        if not modul or not eintrag.get("package"):
            raise Fehler(f"{name}: package/module im Register fehlt")
        if not eintrag.get("minMajor") or not eintrag.get("minVersion"):
            raise Fehler(f"{name}: Mindestversion im Register fehlt")
        if eintrag.get("num") is None and eintrag.get("rolle") != "komponente":
            raise Fehler(f"{name}: num fehlt (nur rolle=komponente darf num=null haben)")
        eingaben.append(modul)
        fehlend: dict[str, str] = {}

        for _k, _v in (eintrag.get("maschinenlesbar") or {}).items():
            pruefe_url(name, f"maschinenlesbar.{_k}", _v)
        cve = {
            "policy_status": eintrag.get("cve_policy"),
            "wan": eintrag.get("wan"),
            "quellen_global": cve_politik.get("quellen", []),
            "wan_cvss_min_fail_closed": cve_politik.get("wan_cvss_min_fail_closed"),
            "security_url": feld(name, fehlend, "cve.security_url", eintrag.get("security")),
        }
        if cve["policy_status"] is None:
            fehlend["cve.policy_status"] = "cve_policy im Programmregister null"
        ctx_raw = eintrag.get("context7")
        if ctx_raw is not None:
            if not isinstance(ctx_raw, dict):
                raise Fehler(f"{name}.context7: Objekt mit library_id+url erwartet")
            pruefe_url(name, "context7.url", ctx_raw.get("url"))
            if not ctx_raw.get("library_id"):
                raise Fehler(f"{name}.context7.library_id fehlt")
            ctx_wert = {"library_id": ctx_raw["library_id"], "url": ctx_raw["url"]}
        else:
            ctx_wert = None
            fehlend["context7"] = "Feld im Programmregister null (nicht recherchiert oder nicht vorhanden)"
        eintrag_out = {
            "programm": name,
            "num": eintrag.get("num"),
            "rolle": eintrag.get("rolle"),
            "kategorie": eintrag.get("kategorie"),
            "module_num": eintrag.get("module_num"),
            "modul": modul,
            "wan": eintrag.get("wan"),
            "nixpkgs": {
                "attribut": eintrag.get("package"),
                "url": feld(name, fehlend, "nixpkgs.url", (eintrag.get("nixpkgs") or {}).get("url")),
            },
            "context7": ctx_wert,
            "upstream_repo": feld(name, fehlend, "upstream_repo", eintrag.get("upstream")),
            "dokumentation": feld(name, fehlend, "dokumentation", eintrag.get("docs")),
            "api": feld(name, fehlend, "api", eintrag.get("api")),
            "nixos_referenz": feld(name, fehlend, "nixos_referenz", eintrag.get("nixos_referenz")),
            "changelog": feld(name, fehlend, "changelog", eintrag.get("changelog")),
            "cve": cve,
            "mindestversion": {
                "min_major": eintrag["minMajor"],
                "min_version": eintrag["minVersion"],
                "quelle": REGISTER,
            },
            "ist_version_schnappschuss": {
                "pinned_version": eintrag.get("pinnedVersion"),
                "nixpkgs_rev": top_ratchet.get("nixpkgsRev"),
                "hinweis": "kuratierter Schnappschuss im Programmregister, kein Eval-Ergebnis",
            },
            "aktuellste_version": version_info(
                eintrag, versionen.get(name), versions_checked_at, fehlend
            ),
            "security_baseline": security_info(eintrag),
            "lizenz": lizenz_wert(
                fehlend,
                eintrag.get("license"),
            ),
            "maschinenlesbar": {
                "llms_txt": (eintrag.get("maschinenlesbar") or {}).get("llms_txt"),
                "openapi": (eintrag.get("maschinenlesbar") or {}).get("openapi"),
                "rss_atom": (eintrag.get("maschinenlesbar") or {}).get("rss_atom"),
            },
            "notiz": eintrag.get("notiz"),
            "fehlende_felder": fehlend,
        }
        programme[name] = eintrag_out

    hash_eingabe = hashlib.sha256()
    for rel in sorted(set(eingaben)):
        hash_eingabe.update(rel.encode())
        hash_eingabe.update(b"\0")
        pfad = root / rel
        if not pfad.is_file():
            raise Fehler(f"Modul fehlt: {rel}")
        hash_eingabe.update(pfad.read_bytes())
        hash_eingabe.update(b"\0")

    return {
        "schema": SCHEMA,
        "generiert_von": "tools/checks/programm_index.py",
        "hinweis": "Generierte Sicht aus 5-medinix-core/50-foundation/programm-register.json, nie von Hand editieren (#201).",
        "input_hash": hash_eingabe.hexdigest(),
        "eingaben": sorted(set(eingaben)),
        "anzahl_programme": len(programme),
        "konflikte": [],
        "security_system_units": top_ratchet.get("securitySystemUnits") or {},
        "programme": programme,
    }


def serialisiere(daten: dict) -> bytes:
    return (json.dumps(daten, ensure_ascii=False, indent=2, sort_keys=True) + "\n").encode()


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", default=str(Path(__file__).resolve().parents[2]))
    parser.add_argument("--out", default=None, help="Zielpfad, Default <root>/docs/_PROGRAMME.json")
    gruppe = parser.add_mutually_exclusive_group(required=True)
    gruppe.add_argument("--write", action="store_true", help="Sicht generieren")
    gruppe.add_argument("--check", action="store_true", help="Drift-Gate: Sicht gegen Eingaben pruefen")
    args = parser.parse_args(argv)

    root = Path(args.root)
    ziel = Path(args.out) if args.out else root / OUTPUT
    try:
        erwartet = serialisiere(baue(root))
    except Fehler as exc:
        print(f"ROT programm-index: {exc}", file=sys.stderr)
        return 1
    if args.write:
        ziel.parent.mkdir(parents=True, exist_ok=True)
        ziel.write_bytes(erwartet)
        print(f"OK programm-index: {ziel} geschrieben ({len(erwartet)} Bytes)")
        return 0
    if not ziel.is_file():
        print(f"ROT programm-index: {ziel} fehlt, --write ausfuehren", file=sys.stderr)
        return 1
    if ziel.read_bytes() != erwartet:
        print("ROT programm-index: Drift oder Hand-Edit, --write ausfuehren", file=sys.stderr)
        return 1
    print("OK programm-index: Sicht deckungsgleich mit Eingaben")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
