#!/usr/bin/env python3
# tool: quellen
# role: gesetz
# entry: python3 tools/gesetz/quellen.py --nix
"""quellen.py — sammelt die Upstream-Quellen aus den Modulkoepfen und vergleicht.

Zwei Kopffelder, beide optional und frei (Profil §5):

    # upstream: "github:owner/repo"        Quelle für Changelog und Releases
    # changelog: "https://…"               genaue Changelog-Seite (optional)
    # package:  "nixpkgs-attr"             das Paket, dessen Version zählt

`upstream: "intern"` heißt: kein fremdes Projekt, diese Ablage ist die Quelle.

Der Vergleich: nixpkgs-Version des Pakets gegen den neuesten Release-Tag der Quelle.
Ungleich = Meldung. Nicht vergleichbar = eigene Zeile, kein Fehler.

Aufruf:
    python3 tools/gesetz/quellen.py            Uebersicht + Vergleich
    python3 tools/gesetz/quellen.py --json     Maschinenausgabe
    python3 tools/gesetz/quellen.py --nix      ohne GitHub (nur Kopf + nixpkgs)

Exit 0 = kein Unterschied · 1 = mindestens eine Abweichung · 2 = Vergleich unmöglich
"""
import json
import re
import subprocess
import sys
import urllib.error
import urllib.request
from pathlib import Path

HIER = Path(__file__).resolve().parents[2]
WELT = HIER / "5-medinix-core"

sys.path.insert(0, str(Path(__file__).resolve().parent))
import pruefer

GH = "https://api.github.com/repos/{}/releases/latest"


def quelle(text):
    """github:owner/repo oder https://github.com/owner/repo -> owner/repo."""
    if not text or text == "intern":
        return None
    t = text.strip()
    m = re.match(r"^github:([\w.-]+/[\w.-]+)$", t)
    if m:
        return m.group(1).rstrip("/")
    m = re.match(r"^https?://github\.com/([\w.-]+/[\w.-]+)", t)
    if m:
        return m.group(1).rstrip("/")
    return None


def normal(v):
    if not v:
        return None
    v = str(v).strip()
    return v[1:] if v[:1] in "vV" else v


def github_tag(repo):
    try:
        with urllib.request.urlopen(GH.format(repo), timeout=12) as r:
            d = json.load(r)
        return d.get("tag_name")
    except (urllib.error.URLError, urllib.error.HTTPError, TimeoutError, ValueError):
        return None


def nixpkgs_versionen(namen):
    if not namen:
        return {}
    attr = " ".join(
        f'"{n}" = if p ? "{n}" then p."{n}".version else null;' for n in sorted(namen)
    )
    ausdruck = "let p = import <nixpkgs> { }; in { " + attr + " }"
    try:
        r = subprocess.run(
            ["nix-instantiate", "--eval", "--strict", "--json", "-E", ausdruck],
            capture_output=True, text=True, timeout=180, check=False,
        )
        if r.returncode != 0:
            return {}
        return json.loads(r.stdout)
    except (FileNotFoundError, subprocess.TimeoutExpired, ValueError):
        return {}


def sammle(welt=None, mit_gh=True):
    dateien = pruefer.lies_welt(welt or WELT)
    zeilen = []
    for d in dateien:
        k = d["kopf"] or {}
        up = k.get("upstream")
        if not up:
            zeilen.append({"datei": d["datei"], "upstream": None,
                           "repo": None, "package": None, "changelog": None, "version_source": None,
                           "nixpkgs": None, "tag": None, "urteil": "ohne Quelle"})
            continue
        if up == "intern":
            zeilen.append({"datei": d["datei"], "upstream": "intern",
                           "repo": None, "package": None, "changelog": None, "version_source": None,
                           "nixpkgs": None, "tag": None, "urteil": "intern"})
            continue
        repo = quelle(up)
        if repo is None and k.get("version_source") == "github-release":
            repo = quelle(k.get("changelog"))
        pkg = k.get("package") or None
        zeilen.append({"datei": d["datei"], "upstream": up, "repo": repo,
                       "package": pkg, "changelog": k.get("changelog"), "version_source": k.get("version_source"),
                       "nixpkgs": None, "tag": None,
                       "urteil": "nur Quelle" if not (repo and pkg) else "offen"})

    versionen = nixpkgs_versionen({z["package"] for z in zeilen if z["package"]})
    for z in zeilen:
        z["nixpkgs"] = versionen.get(z["package"]) if z["package"] else None
        if z["repo"] and mit_gh:
            z["tag"] = github_tag(z["repo"])
        vs = z.get("version_source")
        if vs == "pypi":
            z["urteil"] = "PyPI-Mechanismus fehlt"
        elif vs == "other":
            z["urteil"] = "kein Vergleich (other)"
        elif z["package"] and z["repo"] and z["nixpkgs"] is not None:
            if not mit_gh:
                z["urteil"] = "nur nixpkgs (offline)"
            elif z["tag"] is None:
                z["urteil"] = "Release ungeprüft"
            elif normal(z["nixpkgs"]) == normal(z["tag"]):
                z["urteil"] = "gleich"
            else:
                z["urteil"] = "ABWEICHUNG"
        elif vs == "nixpkgs" and not z["package"]:
            z["urteil"] = "NixOS-Release (kein Paket)"
        elif vs == "github-release" and z["repo"]:
            if z["tag"]:
                z["urteil"] = "Release " + z["tag"]
            else:
                z["urteil"] = "nur Quelle (offline)" if not mit_gh else "Release ungeprüft"
        elif z["package"] and z["nixpkgs"] is None:
            z["urteil"] = "Paket fehlt in nixpkgs"
    return zeilen


def main(argv):
    mit_gh = "--nix" not in argv
    zeilen = sammle(mit_gh=mit_gh)

    if "--json" in argv:
        print(json.dumps(zeilen, indent=1, ensure_ascii=False))
        return 1 if any(z["urteil"] == "ABWEICHUNG" for z in zeilen) else 0

    print(f"QUELLENPRUEFUNG  {WELT}")
    print(f"{len(zeilen)} Dateien\n")
    print(f"{'Datei':44} {'nixpkgs':10} {'upstream':12} Urteil")
    print("-" * 100)
    for z in zeilen:
        datei = z["datei"].split("/")[-1]
        nixp = z["nixpkgs"] or "-"
        tag = z["tag"] or "-"
        print(f"{datei:44} {nixp:10} {tag:12} {z['urteil']}")
        if z["urteil"] == "ABWEICHUNG":
            print(f"{'':44}   Quelle: {z['upstream']}  Paket: {z['package']}")
            if z.get("changelog"):
                print(f"{'':44}   Changelog: {z['changelog']}")

    abw = [z for z in zeilen if z["urteil"] == "ABWEICHUNG"]
    ohne = [z for z in zeilen if z["urteil"] == "ohne Quelle"]
    print(f"\nERGEBNIS: {len(abw)} Abweichung(en) · {len(ohne)} Datei(en) ohne Quelle")
    if abw:
        return 1
    if any(z["urteil"] in ("Release ungeprüft", "Paket fehlt in nixpkgs") for z in zeilen):
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
