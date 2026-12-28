#!/usr/bin/env python3
"""Programm-Index: generierte Sicht aller installierten Programme (#201).

Eine Wahrheit, eine Ableitungsstufe: Diese Datei erzeugt
``docs/_PROGRAMME.json`` direkt aus den Eigentuemern, sie ist selbst
keine Wahrheit und wird nie von Hand editiert (``_``-Praefix).

Eingaben (Eigentuemer je Feld):
- ``5-medinix-core/50-foundation/version-ratchet.json``: Programmliste,
  nixpkgs-Attribut, Mindestversion/Major (Ratsche), Modulpfad,
  Ist-Schnappschuss (``pinnedVersion``/``nixpkgsRev``, handgepflegt).
- Manifest ``sources.*`` im Dienstmodul: Upstream-Repo, Doku, API,
  NixOS-Referenz.
- ``tools/upstream-sources.json``: reiche Zusatzfelder (Changelog,
  Security, Context7, nixpkgs-URL), heute nur fuer wenige Programme.
- ``tools/checks/cve-policy.json``: CVE-Policy-Status, WAN-Klasse,
  globale Audit-Quellen.

Fehlende Fakten bleiben ehrlich ``null`` mit Grund in
``fehlende_felder``; keine Links werden geraten oder abgeleitet
(z. B. kein erfundenes ``/releases`` aus der Repo-URL).
Die Security-Baseline ist Platzhalter ``nicht-gemessen``, bis ein
NixOS-Security-Check sie einmal misst und einfriert (#201).

Deterministisch: sortierte Schluessel, kein Zeitstempel, ``inputHash``
ueber alle Eingabedateien. ``--check`` ist das Drift-Gate: Hand-Edit
an der generierten Datei oder geaenderte Eingabe ohne Regenerierung
wird rot.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

RATCHET = "5-medinix-core/50-foundation/version-ratchet.json"
UPSTREAM = "tools/upstream-sources.json"
VERSIONS = "tools/upstream-versions.json"
CVE_POLICY = "tools/checks/cve-policy.json"
OUTPUT = "docs/_PROGRAMME.json"
SCHEMA = "medinix-programme/v2"

SOURCES_BLOCK = re.compile(r"sources\s*=\s*\{(.*?)\n\s*\};", re.S)
SOURCES_FIELD = re.compile(r'(\w+)\s*=\s*"(https://[^"]+)"')


class Fehler(Exception):
    pass


def lade_json(root: Path, rel: str) -> dict:
    pfad = root / rel
    if not pfad.is_file():
        raise Fehler(f"Eingabe fehlt: {rel}")
    return json.loads(pfad.read_text(encoding="utf-8"))


def manifest_sources(root: Path, modul: str) -> dict[str, str]:
    pfad = root / modul
    if not pfad.is_file():
        raise Fehler(f"Modul aus Ratsche fehlt: {modul}")
    treffer = SOURCES_BLOCK.search(pfad.read_text(encoding="utf-8", errors="ignore"))
    if not treffer:
        return {}
    return dict(SOURCES_FIELD.findall(treffer.group(1)))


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


def baue(root: Path) -> dict:
    ratchet = lade_json(root, RATCHET)
    upstream = lade_json(root, UPSTREAM).get("projects", {})
    cve = lade_json(root, CVE_POLICY)
    versions_doc = lade_json(root, VERSIONS)
    versionen = versions_doc.get("projects", {})
    versions_checked_at = versions_doc.get("checked_at")
    cve_dienste = {d["name"]: d for d in cve.get("dienste", [])}
    programme_ratchet = ratchet.get("programs", {})
    if not programme_ratchet:
        raise Fehler("Ratsche enthaelt keine Programme")

    eingaben = [RATCHET, UPSTREAM, VERSIONS, CVE_POLICY]
    programme: dict[str, dict] = {}
    konflikte: list[dict] = []

    for name in sorted(programme_ratchet):
        eintrag = programme_ratchet[name]
        modul = eintrag.get("module")
        if not modul or not eintrag.get("package"):
            raise Fehler(f"{name}: package/module in Ratsche fehlt")
        if not eintrag.get("minMajor") or not eintrag.get("minVersion"):
            raise Fehler(f"{name}: Mindestversion in Ratsche fehlt")
        eingaben.append(modul)
        quellen = manifest_sources(root, modul)
        reich = upstream.get(name, {})
        fehlend: dict[str, str] = {}

        def feld(
            schluessel: str,
            wert: object,
            grund: str,
            _name: str = name,
            _fehlend: dict[str, str] = fehlend,
        ) -> object:
            if isinstance(wert, dict):
                pruefe_url(_name, schluessel, wert.get("url"))
            else:
                pruefe_url(_name, schluessel, wert)
            if wert is None:
                _fehlend[schluessel] = grund
            return wert

        def feld_text(
            schluessel: str,
            wert: object,
            grund: str,
            _fehlend: dict[str, str] = fehlend,
        ) -> object:
            if wert is None:
                _fehlend[schluessel] = grund
            return wert

        for _k, _v in (reich.get("maschinenlesbar") or {}).items():
            pruefe_url(name, f"maschinenlesbar.{_k}", _v)
        repo = quellen.get("repo") or reich.get("upstream")
        doku = quellen.get("upstream") or reich.get("docs")
        if quellen.get("upstream") and reich.get("docs") and quellen["upstream"] != reich["docs"]:
            konflikte.append({
                "programm": name,
                "feld": "dokumentation",
                "manifest": quellen["upstream"],
                "upstream_sources": reich["docs"],
                "hinweis": "Manifest gewinnt; Quelle an der SSO bereinigen, nicht hier.",
            })
        cve_dienst = cve_dienste.get(name)
        eintrag_out = {
            "programm": name,
            "modul": modul,
            "nixpkgs": {
                "attribut": eintrag["package"],
                "url": feld("nixpkgs.url", (reich.get("nixpkgs") or {}).get("url"),
                            "nur in tools/upstream-sources.json gepflegt, dort fehlt das Programm"),
            },
            "context7": feld("context7", reich.get("context7"),
                             "nur in tools/upstream-sources.json gepflegt, dort fehlt das Programm"),
            "upstream_repo": feld("upstream_repo", repo,
                                  "kein sources.repo im Manifest und kein Eintrag in upstream-sources.json"),
            "dokumentation": feld("dokumentation", doku,
                                  "kein sources.upstream im Manifest und kein Eintrag in upstream-sources.json"),
            "api": feld("api", quellen.get("api") or reich.get("api"),
                        "keine API-Quelle im Manifest oder in upstream-sources.json"),
            "nixos_referenz": feld("nixos_referenz", quellen.get("nixos"),
                                   "kein sources.nixos im Manifest"),
            "changelog": feld("changelog", reich.get("changelog"),
                              "nur in tools/upstream-sources.json gepflegt; /releases wird nicht geraten"),
            "cve": {
                "policy_status": (cve_dienst or {}).get("status"),
                "wan": (cve_dienst or {}).get("wan"),
                "quellen_global": cve.get("quellen", []),
                "wan_cvss_min_fail_closed": cve.get("wan_cvss_min_fail_closed"),
                "security_url": feld("cve.security_url", reich.get("security"),
                                     "keine Security-Quelle in upstream-sources.json"),
            },
            "mindestversion": {
                "min_major": eintrag["minMajor"],
                "min_version": eintrag["minVersion"],
                "quelle": RATCHET,
            },
            "ist_version_schnappschuss": {
                "pinned_version": eintrag.get("pinnedVersion"),
                "nixpkgs_rev": ratchet.get("nixpkgsRev"),
                "hinweis": "handgepflegter Schnappschuss in der Ratsche, kein Eval-Ergebnis",
            },
            "aktuellste_version": version_info(
                eintrag, versionen.get(name), versions_checked_at, fehlend
            ),
            "security_baseline": {
                "status": "nicht-gemessen",
                "checked_at": None,
                "grund": "NixOS-Security-Check noch nicht gemessen/eingefroren (#201)",
            },
            "lizenz": feld_text("lizenz", reich.get("license"),
                           "keine Lizenz in upstream-sources.json recherchiert"),
            "maschinenlesbar": {
                "llms_txt": (reich.get("maschinenlesbar") or {}).get("llms_txt"),
                "openapi": (reich.get("maschinenlesbar") or {}).get("openapi"),
                "rss_atom": (reich.get("maschinenlesbar") or {}).get("rss_atom"),
            },
            "notiz": reich.get("notiz"),
            "fehlende_felder": fehlend,
        }
        if cve_dienst is None:
            fehlend["cve.policy_status"] = "Programm nicht in tools/checks/cve-policy.json"
        programme[name] = eintrag_out

    hash_eingabe = hashlib.sha256()
    for rel in sorted(set(eingaben)):
        hash_eingabe.update(rel.encode())
        hash_eingabe.update(b"\0")
        hash_eingabe.update((root / rel).read_bytes())
        hash_eingabe.update(b"\0")

    return {
        "schema": SCHEMA,
        "generiert_von": "tools/checks/programm_index.py",
        "hinweis": "Generierte Sicht, nie von Hand editieren. Steuern an der Quelle (#201).",
        "input_hash": hash_eingabe.hexdigest(),
        "eingaben": sorted(set(eingaben)),
        "anzahl_programme": len(programme),
        "konflikte": konflikte,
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
