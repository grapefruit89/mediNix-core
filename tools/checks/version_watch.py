#!/usr/bin/env python3
"""Upstream-Versionswächter: tagesaktuellste Version je Programm.

Quellen (eine Wahrheit, eine Ableitungsstufe):
- ``5-medinix-core/50-foundation/programm-register.json`` (v2, #255a):
  declared.upstream (GitHub-Repo-URL) + ratchet.pinnedVersion.
- ``tools/upstream-versions.json``: generierter Tages-Schnappschuss (nie Handpflege).

Befehle:
  ``--update``  GitHub-Releases (Fallback: Tags) abfragen und Schnappschuss schreiben.
  ``--check``   Schema, Vollständigkeit und GitHub-URLs offline prüfen (Gate).
  ``--report``  Tabelle: gepinnte Version vs. aktuellste Upstream-Version.
  ``--fail-on-drift``  Exit 1, sobald ein Programm minor/major hinterherhinkt.

Vergleichsregel (Major zuerst):
  ``major_hinterher``   gepinnte Major < aktuelle Upstream-Major (z. B. 8.x -> 9.x)
  ``version_hinterher`` gepinnte Version < aktuelle Upstream-Version
Fail-closed: fehlende Quelle oder kaputter Tag => Exit 1, kein stilles Null.
"""
from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import re
import sys
import urllib.error
import urllib.request
from pathlib import Path

SCHEMA = "medinix-upstream-versions/v1"
ROOT = Path(__file__).resolve().parents[2]
RATCHET_REL = "5-medinix-core/50-foundation/programm-register.json"
OUT_REL = "tools/upstream-versions.json"
GITHUB_RE = re.compile(r"^https://github\.com/([^/]+)/([^/#]+?)(?:\.git)?/?$")
VERSION_RE = re.compile(r"(\d+(?:\.\d+)+)")
VALID_SOURCES = ("github-release", "github-tag")


class Fehler(Exception):
    pass


def parse_version(v: str) -> tuple[int, ...]:
    """Version zu vergleichbarem Tupel; Präfixe wie ``v`` werden ignoriert."""
    m = VERSION_RE.search(v or "")
    if not m:
        raise Fehler(f"keine Version in {v!r}")
    return tuple(int(p) for p in m.group(1).split("."))


def normalize_tag(tag: str) -> str:
    """Tag in reine Versionsnummer: ``v3.5.0`` -> ``3.5.0``."""
    m = VERSION_RE.search(tag or "")
    return m.group(1) if m else (tag or "").strip()


def version_gt(a: str, b: str) -> bool:
    ta, tb = parse_version(a), parse_version(b)
    n = max(len(ta), len(tb))
    return ta + (0,) * (n - len(ta)) > tb + (0,) * (n - len(tb))


def major_of(v: str) -> int:
    t = parse_version(v)
    return t[0] if t[0] != 0 else 0


def github_repo(url: str) -> str:
    m = GITHUB_RE.match(url or "")
    if not m:
        raise Fehler(f"keine GitHub-Repo-URL: {url!r}")
    return f"{m.group(1)}/{m.group(2)}"


def register_programme(root: Path) -> dict:
    """Programm-Eintraege als flache Sicht aus declared+ratchet (v2)."""
    roh = lade_json(root, RATCHET_REL).get("programs", {})
    return {
        name: {**(e.get("declared") or {}), **(e.get("ratchet") or {})}
        for name, e in roh.items()
    }


def lade_json(root: Path, rel: str) -> dict:
    pfad = root / rel
    if not pfad.is_file():
        raise Fehler(f"Eingabe fehlt: {rel}")
    return json.loads(pfad.read_text(encoding="utf-8"))


def drift(ratchet_eintrag: dict, versions_eintrag: dict | None) -> dict:
    pinned = ratchet_eintrag.get("pinnedVersion")
    if not versions_eintrag or not versions_eintrag.get("latest_version"):
        return {"pinned_version": pinned, "latest_version": None, "status": "unbekannt"}
    latest = versions_eintrag["latest_version"]
    if not pinned:
        return {"pinned_version": None, "latest_version": latest, "status": "unbekannt"}
    if major_of(latest) > major_of(pinned):
        status = "major"
    elif version_gt(latest, pinned):
        status = "minor"
    elif version_gt(pinned, latest):
        status = "voraus"
    else:
        status = "aktuell"
    return {
        "pinned_version": pinned,
        "latest_version": latest,
        "major_hinterher": status == "major",
        "version_hinterher": status in ("major", "minor"),
        "status": status,
    }


def check_schema(data: dict, root: Path = ROOT) -> list[str]:
    errors: list[str] = []
    if data.get("schema") != SCHEMA:
        errors.append(f"schema != {SCHEMA}")
    checked = data.get("checked_at")
    if not isinstance(checked, str) or not re.fullmatch(r"\d{4}-\d{2}-\d{2}", checked):
        errors.append("checked_at fehlt oder nicht ISO-Datum (YYYY-MM-DD)")
    projects = data.get("projects")
    if not isinstance(projects, dict) or not projects:
        errors.append("projects fehlt oder leer")
        return errors
    ratchet = register_programme(root)
    quellen = ratchet
    for name in sorted(set(quellen) | set(ratchet)):
        if name not in projects:
            errors.append(f"{name}: fehlt in upstream-versions.json")
    for name, eintrag in sorted(projects.items()):
        if name not in quellen:
            errors.append(f"{name}: kein Eintrag im Programmregister")
        if not isinstance(eintrag, dict):
            errors.append(f"{name}: Eintrag kein Objekt")
            continue
        for feld in ("latest_version", "tag", "url", "source"):
            if not eintrag.get(feld):
                errors.append(f"{name}: Feld '{feld}' fehlt")
        if eintrag.get("source") not in VALID_SOURCES:
            errors.append(f"{name}: source ungueltig: {eintrag.get('source')!r}")
        try:
            parse_version(eintrag.get("latest_version", ""))
        except Fehler as exc:
            errors.append(f"{name}: {exc}")
        url = eintrag.get("url", "")
        if not isinstance(url, str) or not url.startswith("https://github.com/"):
            errors.append(f"{name}: url keine GitHub-https-URL: {url!r}")
    return errors


def baue_report(root: Path) -> tuple[list[dict], int]:
    ratchet = register_programme(root)
    versionen = lade_json(root, OUT_REL).get("projects", {})
    zeilen = []
    drift_count = 0
    for name in sorted(ratchet):
        d = drift(ratchet[name], versionen.get(name))
        d["programm"] = name
        if d.get("version_hinterher") or d.get("major_hinterher"):
            drift_count += 1
        zeilen.append(d)
    return zeilen, drift_count


def _github_json(url: str, token: str | None) -> tuple[int, object]:
    headers = {
        "Accept": "application/vnd.github+json",
        "User-Agent": "medinix-version-watch/1",
        "X-GitHub-Api-Version": "2022-11-28",
    }
    if token:
        headers["Authorization"] = f"Bearer {token}"
    req = urllib.request.Request(url, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=20) as resp:
            return resp.status, json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        body = exc.read().decode("utf-8", "replace")[:200]
        return exc.code, {"message": body}


def fetch_latest(repo: str, token: str | None = None) -> dict:
    code, data = _github_json(f"https://api.github.com/repos/{repo}/releases/latest", token)
    if code == 200 and isinstance(data, dict) and data.get("tag_name"):
        tag = data["tag_name"]
        return {
            "tag": tag,
            "latest_version": normalize_tag(tag),
            "published_at": data.get("published_at"),
            "url": data.get("html_url") or f"https://github.com/{repo}/releases/tag/{tag}",
            "source": "github-release",
        }
    if code not in (404, 403, 429):
        raise Fehler(f"{repo}: releases/latest HTTP {code} {data}")
    code, data = _github_json(f"https://api.github.com/repos/{repo}/tags?per_page=1", token)
    if code == 200 and isinstance(data, list) and data:
        tag = data[0].get("name")
        if tag:
            return {
                "tag": tag,
                "latest_version": normalize_tag(tag),
                "published_at": None,
                "url": f"https://github.com/{repo}/releases/tag/{tag}",
                "source": "github-tag",
            }
    raise Fehler(f"{repo}: keine Release- oder Tag-Quelle (HTTP {code})")


def update(root: Path = ROOT, token: str | None = None) -> dict:
    ratchet = register_programme(root)
    quellen = ratchet
    projects: dict[str, dict] = {}
    for name in sorted(quellen):
        repo = github_repo(quellen[name].get("upstream", ""))
        projects[name] = fetch_latest(repo, token)
    for name in sorted(set(ratchet) - set(projects)):
        raise Fehler(f"{name}: in Ratsche, aber nicht in programm-register.json")
    data = {
        "schema": SCHEMA,
        "checked_at": dt.datetime.now(dt.timezone.utc).date().isoformat(),
        "source": "GitHub Releases API (releases/latest, Fallback tags)",
        "projects": projects,
    }
    return data


def serialisiere(data: dict) -> bytes:
    return (json.dumps(data, ensure_ascii=False, indent=2, sort_keys=True) + "\n").encode()


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", default=str(ROOT))
    gruppe = parser.add_mutually_exclusive_group(required=True)
    gruppe.add_argument("--update", action="store_true", help="live abfragen und schreiben")
    gruppe.add_argument("--check", action="store_true", help="offline Schema/Vollstaendigkeit")
    gruppe.add_argument("--report", action="store_true", help="Drift-Tabelle ausgeben")
    parser.add_argument("--fail-on-drift", action="store_true",
                        help="mit --report: Exit 1 bei minor/major-Rueckstand")
    args = parser.parse_args(argv)
    root = Path(args.root)
    try:
        if args.update:
            token = os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
            data = update(root, token)
            (root / OUT_REL).write_bytes(serialisiere(data))
            print(f"OK version-watch: {len(data['projects'])} Projekte, Stand {data['checked_at']}")
            return 0
        if args.check:
            data = lade_json(root, OUT_REL)
            fehler = check_schema(data, root)
            if fehler:
                print("ROT version-watch:")
                for f in fehler:
                    print(f"  - {f}")
                return 1
            print(f"OK version-watch: {len(data['projects'])} Projekte, Schema {SCHEMA}, Stand {data['checked_at']}")
            return 0
        if args.report:
            zeilen, drift_count = baue_report(root)
            for z in zeilen:
                if z["status"] in ("major", "minor", "voraus"):
                    print(f"{z['programm']:16} {str(z['pinned_version']):14} -> {str(z['latest_version']):14} {z['status'].upper()}")
            print(f"OK version-watch report: {len(zeilen)} Programme, {drift_count} hinter Upstream")
            if args.fail_on_drift and drift_count:
                return 1
            return 0
    except Fehler as exc:
        print(f"ROT version-watch: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
