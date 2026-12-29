#!/usr/bin/env python3
"""Programmregister-Gate: Schema, Identitaet, Abgleich mit Nix, Bloat-Trennung.

Eine Quelle: 5-medinix-core/50-foundation/programm-register.json (Schema v2,
#255a: declared = Vorgabe, ratchet = monotone Baseline; Zonen-/Monotonie-
Gate ist tools/checks/version_ratchet.py, hier Identitaet/Nix-Abgleich).
Geprueft wird fail-closed:
  * Schema/Pflichtfelder, nur https-URLs, einzigartige Slugs/Nummern/Pakete
  * Min-Version/Major konsistent, pinned >= min
  * Modul existiert und deklariert packageVersion oder assertionFor "<name>"
  * Jede Programm-Nummer stimmt mit dem Nix-Manifest/Factory-Aufruf ueberein
  * Jeder externe `# upstream: github:...`-Header im Nix-Baum ist im Register
  * Jedes `# package:`-Header-Programm ist im Register
  * bloat.json: getrennte West-Liste ohne num/version/konfig, eindeutige Slugs
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
REGISTER_REL = "5-medinix-core/50-foundation/programm-register.json"
BLOAT_REL = "5-medinix-core/50-foundation/bloat.json"
GH_RE = re.compile(r"^https://github\.com/([^/]+)/([^/#]+?)/?$")
VERSION_RE = re.compile(r"(\d+(?:\.\d+)+)")
VALID_ROLES = ("dienst", "helfer", "komponente")
VALID_KATEGORIEN = ("main", "support")
VALID_ENTSCHEIDUNG = ("abgelehnt", "kandidat", "beobachtung")


class Fehler(Exception):
    pass


def lade(root: Path, rel: str) -> dict:
    p = root / rel
    if not p.is_file():
        raise Fehler(f"Datei fehlt: {rel}")
    return json.loads(p.read_text(encoding="utf-8"))


def parse_version(v: str) -> tuple[int, ...]:
    m = VERSION_RE.search(v or "")
    if not m:
        raise Fehler(f"keine Version in {v!r}")
    return tuple(int(x) for x in m.group(1).split("."))


def major_of(v: str) -> str:
    parts = v.split(".")
    return parts[0] if parts[0] != "0" else "0." + (parts[1] if len(parts) > 1 else "0")


def version_ge(a: str, b: str) -> bool:
    ta, tb = parse_version(a), parse_version(b)
    n = max(len(ta), len(tb))
    return ta + (0,) * (n - len(ta)) >= tb + (0,) * (n - len(tb))


def check_url(name: str, feld: str, wert: object, required: bool = False) -> list[str]:
    if wert is None:
        return [f"{name}.{feld}: Pflichtfeld fehlt"] if required else []
    if not isinstance(wert, str) or not wert.startswith("https://"):
        return [f"{name}.{feld}: keine https-URL: {wert!r}"]
    return []


def github_repo(url: str) -> str | None:
    m = GH_RE.match(url or "")
    return f"{m.group(1)}/{m.group(2)}".lower() if m else None


CVE_ID_FIELDS = {"github", "ecosystem", "package", "purl", "commit"}


def check_cve_id(name: str, cve_id: object, repo: str | None) -> list[str]:
    """cve_id-Vertrag wie version_ratchet.py: github und/oder OSV-Identitaet.

    Nur github/ecosystem/package/purl, nicht-leere Strings, ecosystem
    und package nur als Paar, purl mit ``pkg:``-Praefix, mindestens eine
    Identitaet. github-only ist gueltig, aber nicht OSV-matchbar
    (WARN in version_ratchet.py); ecosystem/purl nur recherchiert.
    """
    if not isinstance(cve_id, dict) or not cve_id:
        return [f"{name}: cve_id fehlt oder kein Objekt"]
    errors = [
        f"{name}: cve_id unbekannter Schluessel '{key}'"
        for key in sorted(set(cve_id) - CVE_ID_FIELDS)
    ]
    for key in sorted(set(cve_id) & CVE_ID_FIELDS):
        if not isinstance(cve_id[key], str) or not cve_id[key].strip():
            errors.append(f"{name}: cve_id.{key} muss nicht-leerer String sein")
    github = cve_id.get("github")
    if isinstance(github, str) and github:
        if not re.fullmatch(r"[^/\s]+/[^/\s]+", github):
            errors.append(f"{name}: cve_id.github kein owner/repo: {github!r}")
        elif repo and github.lower() != repo:
            errors.append(f"{name}: cve_id.github {github} != upstream {repo}")
    purl = cve_id.get("purl")
    if isinstance(purl, str) and purl and not purl.startswith("pkg:"):
        errors.append(f"{name}: cve_id.purl muss mit 'pkg:' beginnen: {purl!r}")
    commit = cve_id.get("commit")
    if isinstance(commit, str) and commit and not re.fullmatch(r"[0-9a-f]{40}", commit):
        errors.append(f"{name}: cve_id.commit kein 40-Hex-Hash: {commit!r}")
    if bool(cve_id.get("ecosystem")) != bool(cve_id.get("package")):
        errors.append(f"{name}: cve_id ecosystem/package nur als Paar")
    if not (github or purl or (cve_id.get("ecosystem") and cve_id.get("package"))):
        errors.append(f"{name}: cve_id braucht github owner/repo, "
                      "purl oder {ecosystem, package}")
    return errors


def header_fields(text: str) -> dict:
    m = re.search(r"^# ---\n(.*?)^# ---", text, re.M | re.S)
    out = {}
    if not m:
        return out
    for line in m.group(1).splitlines():
        line = line.removeprefix("# ").strip()
        if ":" in line:
            k, v = line.split(":", 1)
            out[k.strip()] = v.strip().strip('"')
    return out


def nix_sources(root: Path) -> dict:
    """Scannt Nix-Module: Header + Manifest-/Factory-Nummern + package-Header."""
    external: list[dict] = []
    service_nums: dict[str, set[int]] = {}
    num_refs: set[str] = set()
    package_headers: set[str] = set()
    module_headers: dict[str, dict] = {}
    for p in sorted((root / "5-medinix-core").rglob("*.nix")):
        rel = str(p.relative_to(root))
        text = p.read_text(encoding="utf-8", errors="replace")
        h = header_fields(text)
        module_headers[rel] = h
        up = h.get("upstream", "")
        if up.startswith("github:"):
            external.append({"file": rel, "repo": up.split(":", 1)[1].lower()})
        pm = re.search(r'^# package:\s*"([^"]+)"', text, re.M)
        if pm:
            package_headers.add(pm.group(1))
        num_refs.update(re.findall(r'numOf\s+"([A-Za-z0-9_-]+)"', text))
        for name in re.findall(r"medinix\.manifest\.([A-Za-z0-9_-]+)\s*=\s*\{", text):
            m = re.search(
                rf"medinix\.manifest\.{re.escape(name)}\s*=\s*\{{(.{{0,2500}}?)\bnum\s*=\s*(\d+)",
                text, re.S,
            )
            if m:
                service_nums.setdefault(name, set()).add(int(m.group(2)))
        for m in re.finditer(r'name\s*=\s*"([A-Za-z0-9_-]+)"', text):
            name = m.group(1)
            chunk = text[m.start():m.start() + 500]
            nm = re.search(r"\bnum\s*=\s*(\d+)", chunk)
            if nm:
                service_nums.setdefault(name, set()).add(int(nm.group(1)))
    return {
        "external": external,
        "service_nums": service_nums,
        "num_refs": num_refs,
        "package_headers": package_headers,
        "module_headers": module_headers,
    }


def check_register(root: Path) -> tuple[list[str], dict]:
    errors: list[str] = []
    reg = lade(root, REGISTER_REL)
    if reg.get("schema") != "medinix-programm-register/v2":
        errors.append("Register: schema != medinix-programm-register/v2")
    for key in ("stand", "policy", "ratchet", "programs"):
        if not reg.get(key):
            errors.append(f"Register: Top-Level-Feld '{key}' fehlt")
    top_ratchet = reg.get("ratchet") or {}
    if not top_ratchet.get("nixpkgsRev"):
        errors.append("Register: ratchet.nixpkgsRev fehlt")
    politik = top_ratchet.get("cve_politik") or {}
    for key in ("stand", "quellen", "regel", "wan_cvss_min_fail_closed"):
        if politik.get(key) in (None, "", []):
            errors.append(f"Register: cve_politik.{key} fehlt")
    programs = reg.get("programs") or {}
    if not programs:
        errors.append("Register: keine Programme")
        return errors, {}

    nix = nix_sources(root)
    seen_nums: dict[int, str] = {}
    seen_packages: dict[str, str] = {}
    for name, eintrag in sorted(programs.items()):
        if not isinstance(eintrag, dict) or set(eintrag) != {"declared", "ratchet"}:
            errors.append(f"{name}: Eintrag braucht genau declared+ratchet (v2)")
            continue
        # Flache Sicht nur fuer den Identitaets-/Nix-Abgleich; die
        # Zonen-Trennung selbst erzwingt version_ratchet.py.
        e = {**(eintrag.get("declared") or {}), **(eintrag.get("ratchet") or {})}
        if not re.fullmatch(r"[a-z0-9][a-z0-9-]*", name):
            errors.append(f"{name}: ungueltiger Slug")
        rolle = e.get("rolle")
        if rolle not in VALID_ROLES:
            errors.append(f"{name}: rolle ungueltig: {rolle!r}")
        if e.get("kategorie") not in VALID_KATEGORIEN:
            errors.append(f"{name}: kategorie ungueltig: {e.get('kategorie')!r}")
        num = e.get("num")
        if rolle == "dienst":
            if not isinstance(num, int) or not (100 <= num <= 999):
                errors.append(f"{name}: Dienst braucht num 100..999")
            elif num in seen_nums:
                errors.append(f"{name}: num {num} doppelt (auch {seen_nums[num]})")
            else:
                seen_nums[num] = name
        elif rolle == "helfer":
            if not isinstance(num, int) or not (100 <= num <= 999):
                errors.append(f"{name}: Helfer braucht num 100..999")
            elif num in seen_nums:
                errors.append(f"{name}: num {num} doppelt (auch {seen_nums[num]})")
            else:
                seen_nums[num] = name
        else:
            if num is not None:
                errors.append(f"{name}: Komponente darf keine eigene num haben")
            if not isinstance(e.get("module_num"), int):
                errors.append(f"{name}: Komponente braucht module_num")
        pkg = e.get("package")
        if not pkg:
            errors.append(f"{name}: package fehlt")
        elif pkg in seen_packages:
            errors.append(f"{name}: package {pkg} doppelt (auch {seen_packages[pkg]})")
        else:
            seen_packages[pkg] = name
        for f in ("minMajor", "minVersion", "pinnedVersion"):
            if not e.get(f):
                errors.append(f"{name}: {f} fehlt")
        if e.get("minMajor") and e.get("minVersion"):
            if major_of(e["minVersion"]) != e["minMajor"]:
                errors.append(f"{name}: minMajor {e['minMajor']} passt nicht zu minVersion {e['minVersion']}")
        if e.get("minVersion") and e.get("pinnedVersion"):
            try:
                if not version_ge(e["pinnedVersion"], e["minVersion"]):
                    errors.append(f"{name}: pinnedVersion {e['pinnedVersion']} unter minVersion {e['minVersion']}")
            except Fehler as exc:
                errors.append(f"{name}: {exc}")
        if not isinstance(e.get("wan"), bool):
            errors.append(f"{name}: wan muss bool sein")
        if not e.get("cve_policy"):
            errors.append(f"{name}: cve_policy fehlt")
        for f in ("upstream", "changelog", "docs", "security"):
            errors += check_url(name, f, e.get(f), required=True)
        lic = e.get("license")
        if not isinstance(lic, str) or not lic.strip() or lic.startswith("http"):
            errors.append(f"{name}.license: SPDX-Kennung fehlt/ungueltig: {lic!r}")
        for f in ("api",):
            errors += check_url(name, f, e.get(f))
        if e.get("context7") is not None:
            ctx = e["context7"]
            if not isinstance(ctx, dict) or not ctx.get("url") or not ctx.get("library_id"):
                errors.append(f"{name}: context7 braucht library_id+url")
            else:
                errors += check_url(name, "context7.url", ctx.get("url"))
        for k, v in (e.get("maschinenlesbar") or {}).items():
            errors += check_url(name, f"maschinenlesbar.{k}", v)
        mod = root / (e.get("module") or "")
        if not e.get("module") or not mod.is_file():
            errors.append(f"{name}: Modul fehlt: {e.get('module')!r}")
            continue
        text = mod.read_text(encoding="utf-8", errors="replace")
        uses_factory = "arr-factory.nix" in text and f'name = "{name}"' in text
        if "packageVersion" not in text and f'assertionFor "{name}"' not in text and not uses_factory:
            errors.append(f"{name}: {e['module']} deklariert weder packageVersion noch assertionFor \"{name}\"")
        if rolle == "dienst":
            if name in nix["num_refs"]:
                pass  # Nummer kommt zur Laufzeit aus dem Register (numOf)
            else:
                found = nix["service_nums"].get(name, set())
                if not found:
                    errors.append(f"{name}: keine Dienst-Nummer im Nix-Manifest/Factory gefunden")
                elif num not in found:
                    errors.append(f"{name}: Register-num {num} != Nix {sorted(found)}")
            if e.get("wan") is True and name not in nix["num_refs"]:
                errors.append(f"{name}: WAN=true erwartet Register-Nutzung im Modul")
        elif rolle == "helfer":
            h = header_fields(text)
            ok_header = h.get("num") == str(num) and Path(e.get("module", "")).name.startswith(f"{num}-")
            ok_identity = name in nix["num_refs"] or bool(
                re.search(rf'deriveIdentity\s+"{re.escape(name)}"\s+{num}\b', text)
            )
            if not (ok_header or ok_identity):
                errors.append(f"{name}: Helfer-num {num} weder Header/Dateiname noch deriveIdentity im Nix")
        else:
            h = header_fields(text)
            if str(e.get("module_num")) != h.get("num"):
                errors.append(
                    f"{name}: module_num {e.get('module_num')} != Header num {h.get('num')!r} in {e['module']}"
                )
        repo = github_repo(e.get("upstream", ""))
        if not repo:
            errors.append(f"{name}: upstream keine GitHub-URL: {e.get('upstream')!r}")
        errors += check_cve_id(name, e.get("cve_id"), repo)
        # lastMeasured Pflichtfeld: null = ehrlich ungemessen (WARN in
        # version_ratchet.py), fehlend = Schema-Verletzung, Datum nur
        # aus echter Messung (systemd_security.py init).
        ratchet = eintrag.get("ratchet") or {}
        if "lastMeasured" not in ratchet:
            errors.append(f"{name}: ratchet.lastMeasured fehlt "
                          "(Pflichtfeld; null = offene Messung)")
        elif ratchet["lastMeasured"] is not None and not re.fullmatch(
            r"\d{4}-\d{2}-\d{2}", str(ratchet["lastMeasured"])
        ):
            errors.append(f"{name}: ratchet.lastMeasured kein ISO-Datum/null: "
                          f"{ratchet['lastMeasured']!r}")

    # Externe Nix-Header muessen im Register stehen (inkl. deklarierter Aliase).
    registered_repos: dict[str, str] = {}
    for name, eintrag in programs.items():
        e = eintrag.get("declared") or {}
        repos = [github_repo(e.get("upstream", ""))]
        repos += [a.lower() for a in (e.get("github_aliases") or [])]
        for r in repos:
            if r:
                registered_repos[r] = name
    for ext in nix["external"]:
        if ext["repo"] not in registered_repos:
            errors.append(
                f"{ext['file']}: externer Header github:{ext['repo']} fehlt im Programmregister"
            )
    for pkg in sorted(nix["package_headers"]):
        if pkg not in seen_packages:
            errors.append(f"# package: \"{pkg}\" fehlt im Programmregister")
    stats = {
        "programme": len(programs),
        "dienste": sum(1 for x in programs.values()
                       if (x.get("declared") or {}).get("rolle") == "dienst"),
        "helfer": sum(1 for x in programs.values()
                      if (x.get("declared") or {}).get("rolle") == "helfer"),
        "main": sum(1 for x in programs.values()
                    if (x.get("declared") or {}).get("kategorie") == "main"),
        "komponenten": sum(1 for x in programs.values()
                           if (x.get("declared") or {}).get("rolle") == "komponente"),
        "externe_header": len(nix["external"]),
    }
    return errors, stats


def check_bloat(root: Path, register: dict) -> tuple[list[str], int]:
    errors: list[str] = []
    bloat = lade(root, BLOAT_REL)
    if bloat.get("schema") != "medinix-bloat/v1":
        errors.append("bloat.json: schema != medinix-bloat/v1")
    if not bloat.get("policy"):
        errors.append("bloat.json: policy fehlt")
    entries = bloat.get("eintraege")
    if not isinstance(entries, list):
        errors.append("bloat.json: eintraege muss Liste sein")
        return errors, 0
    program_slugs = set((register.get("programs") or {}).keys())
    seen: set[str] = set()
    forbidden = {"num", "minMajor", "minVersion", "pinnedVersion", "module", "ports", "uid"}
    for i, e in enumerate(entries):
        label = e.get("slug") or f"eintrag[{i}]"
        if not isinstance(e, dict):
            errors.append(f"bloat.json {label}: kein Objekt")
            continue
        slug = e.get("slug")
        if not isinstance(slug, str) or not re.fullmatch(r"[a-z0-9][a-z0-9-]*", slug):
            errors.append(f"bloat.json {label}: ungueltiger slug")
        elif slug in seen:
            errors.append(f"bloat.json {slug}: doppelter slug")
        else:
            seen.add(slug)
        if slug in program_slugs and not e.get("aufgenommen_in"):
            errors.append(f"bloat.json {slug}: Slug kollidiert mit aktivem Programmregister")
        for f in ("name", "upstream", "entscheidung", "bewertet_at", "grund"):
            if not e.get(f):
                errors.append(f"bloat.json {label}: Pflichtfeld '{f}' fehlt")
        if e.get("entscheidung") not in VALID_ENTSCHEIDUNG:
            errors.append(f"bloat.json {label}: entscheidung ungueltig: {e.get('entscheidung')!r}")
        if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", str(e.get("bewertet_at", ""))):
            errors.append(f"bloat.json {label}: bewertet_at kein ISO-Datum")
        if not isinstance(e.get("belege"), list) or not e.get("belege"):
            errors.append(f"bloat.json {label}: belege muessen nicht-leere Liste sein")
        errors += check_url(f"bloat/{label}", "upstream", e.get("upstream"), required=True)
        for f in forbidden & set(e):
            errors.append(f"bloat.json {label}: verbotenes Feld '{f}' (Bloat traegt keine Nummer/Version/Konfig)")
    return errors, len(entries)


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--root", default=str(ROOT))
    ap.add_argument("--check", action="store_true", help="Standard; Schema + Nix-Abgleich")
    args = ap.parse_args(argv)
    root = Path(args.root)
    try:
        reg = lade(root, REGISTER_REL)
        errors, stats = check_register(root)
        bloat_errors, bloat_n = check_bloat(root, reg)
        errors += bloat_errors
    except (Fehler, json.JSONDecodeError) as exc:
        print(f"ROT programm-register: {exc}", file=sys.stderr)
        return 1
    if errors:
        print("ROT programm-register:")
        for e in errors:
            print(f"  - {e}")
        return 1
    print(
        f"OK programm-register: {stats['programme']} Programme "
        f"({stats['dienste']} Dienste, {stats['helfer']} Helfer, {stats['komponenten']} Komponenten, {stats['main']} main), "
        f"{stats['externe_header']} externe Nix-Header zugeordnet, {bloat_n} Bloat-Eintraege."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
