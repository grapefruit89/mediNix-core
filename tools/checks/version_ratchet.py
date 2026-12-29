#!/usr/bin/env python3
"""Register-Ratsche-Gate: Monotonie der Baseline (#119, #201, #255a).

Eine Quelle: 5-medinix-core/50-foundation/programm-register.json (Schema v2,
Zwei Zonen je Programm: ``declared`` = kuratierte Vorgabe, ``ratchet`` =
gemessene Baseline). Regeln, fail-closed, keine Ausnahme:

  * Baseline steigt nur: gegen origin/main darf kein Ratchet-Wert sinken
    oder verschwinden -- minMajor/minVersion/pinnedVersion nicht runter,
    securityScores (je Unit, inkl. Top-Level securitySystemUnits) nicht
    rauf (kleiner = besser), keine Score-Unit und kein Programm geloescht,
    cve_policy nicht geaendert/entfernt, lastMeasured nicht rueckwaerts,
    WAN-CVSS-Schwelle nicht rauf. Hand-Edit nach unten wird damit rot.
    Verbesserung ist erlaubt und hebt die Ratsche: sie landet im PR, nach
    dem Merge ist sie der neue origin/main-Stand, gegen den verglichen
    wird. Scores hebt der Generator (systemd_security.py init, der
    Verschlechterungen selbst verweigert und lastMeasured setzt).
  * Der Altstand darf noch Schema v1 sein (Migration v1 -> v2 in einem
    Schnitt): check_diff normalisiert v1-Eintraege auf die Zonen, damit
    auch die Migration selbst keine Senkung verstecken kann.
  * Schema v2 strikt: nur declared/ratchet-Zonen, keine unbekannten
    Felder (Zonen-Drift wird rot statt still geduldet), minMajor passt zu
    minVersion (0.x: Minor ist Major-Aequivalent), pinned >= min.
  * Veraltet nie still gruen: lastMeasured ist Pflichtfeld; explizit
    ``null`` = noch ungemessen und wird als offene Messung ausgewiesen
    (WARN-Zeile mit Zahl, Einmal-Toleranz bis zur ersten echten Messung),
    ein fehlendes Feld ist Schema-Verletzung und rot. Datum aelter als
    MAX_MEASURED_AGE_DAYS oder in der Zukunft wird rot; ein Datum setzt
    nur systemd_security.py init bei echter Messung, nie erfunden.
  * securitySystemUnits ist die vollstaendige stack-eval-Flaeche ohne
    Programm-Zuordnung (mediNix-Helfer plus NixOS-/Upstream-Units inkl.
    example.com-ACME-Testunits), bewusst ungefiltert: Filtern wuerde die
    Ratsche fuer Haertungs-Rueckfaelle der Units blind machen, die
    mediNix aktiviert/konfiguriert, und Eintraege loeschen ist ohnehin
    rot (Monotonie). Neue Eval-Units kann dieses Gate ohne Nix-Eval
    nicht sehen; systemd_security.py check vergleicht live (neue Unit
    bis Score 6.0 WARN, darueber rot), init misst sie ins Register.
  * cve_id: github owner/repo und/oder OSV-Identitaet (ecosystem+package
    oder purl ``pkg:...``), nur diese Schluessel, Typen strikt.
    github-only ist nicht OSV-matchbar und wird als WARN ausgewiesen;
    ecosystem/purl werden nur recherchiert eingetragen, nie geraten.
  * Verdrahtung wie bisher: jedes Programm-Modul deklariert packageVersion
    oder nutzt assertionFor, jedes `# package:`-Header-Programm steht im
    Register, keine verstreuten versionAtLeast-Literale.

Versionsvergleich: numerische Kern-Komponenten beliebiger Laenge
(``5.0.0.2997``), optionales ``v``-Praefix, Semver-Prerelease
(``1.0-rc.1`` < ``1.0``), Build-Metadaten (``+...``) zaehlen nicht.
Alles andere ist ungueltig und wird rot statt als 0 gelesen.
"""
from __future__ import annotations

import datetime
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BASELINE = ROOT / "5-medinix-core/50-foundation/programm-register.json"
BASELINE_REL = "5-medinix-core/50-foundation/programm-register.json"
SCHEMA = "medinix-programm-register/v2"
MAX_MEASURED_AGE_DAYS = 90

DECLARED_FIELDS = {
    "num", "rolle", "kategorie", "wan", "package", "module", "module_num",
    "license", "upstream", "changelog", "docs", "api", "security",
    "version_source", "nixpkgs", "cve_id", "context7", "maschinenlesbar",
    "nixos_referenz", "notiz", "github_aliases",
}
DECLARED_REQUIRED = {
    "num", "rolle", "kategorie", "wan", "package", "module", "license",
    "upstream", "changelog", "docs", "security", "nixpkgs", "cve_id",
}
RATCHET_FIELDS = {
    "minMajor", "minVersion", "pinnedVersion", "securityScores",
    "cve_policy", "lastMeasured",
}
# lastMeasured ist Pflichtfeld: null = ehrlich ungemessen (WARN), ein
# fehlendes Feld ist Schema-Verletzung (rot) statt stiller Luecke.
RATCHET_REQUIRED = RATCHET_FIELDS
CVE_ID_FIELDS = {"github", "ecosystem", "package", "purl", "commit"}
TOP_FIELDS = {"schema", "stand", "policy", "ratchet", "programs"}
TOP_RATCHET_FIELDS = {"nixpkgsRev", "cve_politik", "securitySystemUnits"}

_VERSION_RE = re.compile(
    r"^v?(\d+(?:\.\d+)*)(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?$"
)


def parse_version(v: str) -> tuple[tuple[int, ...], tuple]:
    """Version -> (Kern-Tupel, Prerelease-Schluessel); ungueltig = ValueError."""
    m = _VERSION_RE.match(v.strip()) if isinstance(v, str) else None
    if not m:
        raise ValueError(f"ungueltige Version: {v!r}")
    core = tuple(int(p) for p in m.group(1).split("."))
    if m.group(2) is None:
        pre: tuple = (1,)  # Release > jedes Prerelease (Semver)
    else:
        pre = (0,) + tuple(
            (0, int(p), "") if p.isdigit() else (1, 0, p)
            for p in m.group(2).split(".")
        )
    return core, pre


def _cmp_key(v: str, width: int) -> tuple:
    core, pre = parse_version(v)
    return core + (0,) * (width - len(core)), pre


def version_at_least(v: str, floor: str) -> bool:
    width = max(len(parse_version(v)[0]), len(parse_version(floor)[0]))
    return _cmp_key(v, width) >= _cmp_key(floor, width)


def major_of(v: str) -> str:
    core, _ = parse_version(v)
    if core[0] != 0:
        return str(core[0])
    return "0." + str(core[1] if len(core) > 1 else 0)


def load_baseline(path: Path = BASELINE) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def normalize(data: dict) -> dict:
    """v1- oder v2-Register auf eine Zonen-Sicht bringen (nur fuer Diff).

    v1: flache Programm-Eintraege, nixpkgsRev/cve_politik/securitySystemUnits
    auf Top-Level. v2: declared/ratchet je Programm, Top-Level-ratchet.
    """
    programs = {}
    for name, e in (data.get("programs") or {}).items():
        if isinstance(e, dict) and ("declared" in e or "ratchet" in e):
            programs[name] = {
                "declared": e.get("declared") or {},
                "ratchet": e.get("ratchet") or {},
            }
        else:  # v1 flach
            e = e or {}
            programs[name] = {
                "declared": {k: v for k, v in e.items() if k in DECLARED_FIELDS},
                "ratchet": {k: v for k, v in e.items() if k in RATCHET_FIELDS},
            }
    top = data.get("ratchet") if isinstance(data.get("ratchet"), dict) else {}
    return {
        "programs": programs,
        "securitySystemUnits": top.get("securitySystemUnits")
        or data.get("securitySystemUnits") or {},
        "cve_politik": top.get("cve_politik") or data.get("cve_politik") or {},
    }


def _check_scores(label: str, scores: object, errors: list[str]) -> None:
    if not isinstance(scores, dict):
        errors.append(f"{label}: securityScores ist kein Objekt")
        return
    for unit, wert in sorted(scores.items()):
        if not unit.endswith(".service"):
            errors.append(f"{label}: securityScores.{unit} ist keine .service-Unit")
        if isinstance(wert, bool) or not isinstance(wert, (int, float)):
            errors.append(f"{label}: securityScores.{unit} ist keine Zahl")
        elif not 0.0 <= float(wert) <= 10.0:
            errors.append(f"{label}: securityScores.{unit} ausserhalb 0..10")


def check_cve_id(name: str, cve_id: object) -> list[str]:
    """cve_id-Vertrag: github und/oder OSV-Identitaet, keine Fremdschluessel.

    Generisch gehalten (Paket A/Go darf ecosystem/purl liefern): erlaubt
    sind nur github (owner/repo), ecosystem+package (nur als Paar) und
    purl (``pkg:...``), alle nicht-leere Strings. Mindestens eine
    Identitaet ist Pflicht; github-only ist gueltig, aber nicht
    OSV-matchbar (siehe cve_osv_offen/WARN in main).
    """
    if not isinstance(cve_id, dict) or not cve_id:
        return [f"{name}.declared: cve_id fehlt oder kein Objekt"]
    errors = [
        f"{name}.declared: cve_id unbekannter Schluessel '{key}'"
        for key in sorted(set(cve_id) - CVE_ID_FIELDS)
    ]
    for key in sorted(set(cve_id) & CVE_ID_FIELDS):
        if not isinstance(cve_id[key], str) or not cve_id[key].strip():
            errors.append(f"{name}.declared: cve_id.{key} muss nicht-leerer String sein")
    github = cve_id.get("github")
    if isinstance(github, str) and github and not re.fullmatch(r"[^/\s]+/[^/\s]+", github):
        errors.append(f"{name}.declared: cve_id.github kein owner/repo: {github!r}")
    purl = cve_id.get("purl")
    if isinstance(purl, str) and purl and not purl.startswith("pkg:"):
        errors.append(f"{name}.declared: cve_id.purl muss mit 'pkg:' beginnen: {purl!r}")
    commit = cve_id.get("commit")
    if isinstance(commit, str) and commit and not re.fullmatch(r"[0-9a-f]{40}", commit):
        errors.append(f"{name}.declared: cve_id.commit kein 40-Hex-Hash: {commit!r}")
    if bool(cve_id.get("ecosystem")) != bool(cve_id.get("package")):
        errors.append(f"{name}.declared: cve_id ecosystem/package nur als Paar")
    if not (github or purl or (cve_id.get("ecosystem") and cve_id.get("package"))):
        errors.append(f"{name}.declared: cve_id braucht github owner/repo, "
                      "purl oder {ecosystem, package}")
    return errors


def cve_osv_offen(data: dict) -> list[str]:
    """Programme ohne OSV-Identitaet (github-only): nicht OSV-matchbar."""
    offen = []
    for name, e in sorted(normalize(data)["programs"].items()):
        cve_id = e["declared"].get("cve_id") or {}
        if not (cve_id.get("purl")
                or (cve_id.get("ecosystem") and cve_id.get("package"))):
            offen.append(name)
    return offen


def check_schema(data: dict, today: datetime.date | None = None) -> list[str]:
    errors: list[str] = []
    today = today or datetime.date.today()
    if data.get("schema") != SCHEMA:
        errors.append(f"Register: schema != {SCHEMA}")
    for key in sorted(set(data) - TOP_FIELDS):
        errors.append(f"Register: unbekanntes Top-Level-Feld '{key}'")
    for key in ("stand", "policy", "ratchet", "programs"):
        if not data.get(key):
            errors.append(f"Register: Top-Level-Feld '{key}' fehlt")
    top = data.get("ratchet") or {}
    if isinstance(top, dict):
        for key in sorted(set(top) - TOP_RATCHET_FIELDS):
            errors.append(f"Register.ratchet: unbekanntes Feld '{key}'")
        for key in sorted(TOP_RATCHET_FIELDS - set(top)):
            errors.append(f"Register.ratchet: Feld '{key}' fehlt")
        _check_scores("Register.ratchet", top.get("securitySystemUnits"), errors)
    programs = data.get("programs")
    if not isinstance(programs, dict) or not programs:
        return errors + ["Register: 'programs' fehlt oder leer"]
    seen_units: dict[str, str] = {}
    for name, e in sorted(programs.items()):
        if not isinstance(e, dict) or set(e) != {"declared", "ratchet"}:
            errors.append(f"{name}: Eintrag braucht genau declared+ratchet (v2)")
            continue
        declared, ratchet = e["declared"], e["ratchet"]
        if not isinstance(declared, dict) or not isinstance(ratchet, dict):
            errors.append(f"{name}: declared/ratchet muessen Objekte sein")
            continue
        for key in sorted(set(declared) - DECLARED_FIELDS):
            errors.append(f"{name}.declared: unbekanntes Feld '{key}'")
        for key in sorted(DECLARED_REQUIRED - set(declared)):
            errors.append(f"{name}.declared: Pflichtfeld '{key}' fehlt")
        for key in sorted(set(ratchet) - RATCHET_FIELDS):
            errors.append(f"{name}.ratchet: unbekanntes Feld '{key}'")
        for key in sorted(RATCHET_REQUIRED - set(ratchet)):
            errors.append(f"{name}.ratchet: Pflichtfeld '{key}' fehlt")
        if declared.get("kategorie") not in ("main", "support"):
            errors.append(f"{name}.declared: kategorie ungueltig")
        if not isinstance(declared.get("wan"), bool):
            errors.append(f"{name}.declared: wan muss bool sein")
        errors += check_cve_id(name, declared.get("cve_id"))
        for field in ("minMajor", "minVersion", "pinnedVersion"):
            try:
                parse_version(ratchet.get(field))
            except ValueError:
                errors.append(f"{name}.ratchet: {field} ungueltig: {ratchet.get(field)!r}")
        if ratchet.get("minVersion") and ratchet.get("minMajor"):
            try:
                if major_of(ratchet["minVersion"]) != ratchet["minMajor"]:
                    errors.append(
                        f"{name}: minMajor {ratchet['minMajor']} passt nicht zu "
                        f"minVersion {ratchet['minVersion']}"
                    )
            except ValueError:
                pass  # schon oben gemeldet
        if ratchet.get("pinnedVersion") and ratchet.get("minVersion"):
            try:
                if not version_at_least(ratchet["pinnedVersion"], ratchet["minVersion"]):
                    errors.append(
                        f"{name}: gepinnte Version {ratchet['pinnedVersion']} "
                        f"unter Baseline {ratchet['minVersion']}"
                    )
            except ValueError:
                pass
        if not ratchet.get("cve_policy"):
            errors.append(f"{name}.ratchet: cve_policy fehlt")
        _check_scores(name, ratchet.get("securityScores"), errors)
        if isinstance(ratchet.get("securityScores"), dict):
            for unit in ratchet["securityScores"]:
                if unit in seen_units:
                    errors.append(f"{unit}: doppelt in securityScores "
                                  f"({seen_units[unit]}, {name})")
                seen_units[unit] = name
        measured = ratchet.get("lastMeasured")
        if measured is not None:
            try:
                day = datetime.date.fromisoformat(measured)
                if day > today:
                    errors.append(f"{name}.ratchet: lastMeasured in der Zukunft")
            except (TypeError, ValueError):
                errors.append(f"{name}.ratchet: lastMeasured kein ISO-Datum")
    return errors


def check_staleness(
    data: dict,
    today: datetime.date | None = None,
    max_age_days: int = MAX_MEASURED_AGE_DAYS,
) -> tuple[list[str], list[str]]:
    """(Fehler, offene Messungen): veraltet/fehlend rot, null ausgewiesen.

    Explizit ``null`` = noch ungemessen (offen, WARN in main, Toleranz
    bis zur ersten echten Messung); ein fehlendes Feld ist dagegen
    Schema-Verletzung und rot, damit die Luecke nicht still verschwindet.
    """
    today = today or datetime.date.today()
    errors: list[str] = []
    offen: list[str] = []
    for name, e in sorted(normalize(data)["programs"].items()):
        if "lastMeasured" not in e["ratchet"]:
            errors.append(
                f"{name}.ratchet: lastMeasured fehlt (Pflichtfeld; "
                "null = offene Messung, fehlend = Schema-Verletzung)"
            )
            continue
        measured = e["ratchet"]["lastMeasured"]
        if measured is None:
            offen.append(name)
            continue
        try:
            age = (today - datetime.date.fromisoformat(measured)).days
        except (TypeError, ValueError):
            continue  # Schema-Gate meldet das Format
        if age > max_age_days:
            errors.append(
                f"{name}: lastMeasured {measured} ist {age} Tage alt "
                f"(> {max_age_days}) -- neu messen statt still gruen"
            )
    return errors, offen


def check_wiring(data: dict, root: Path = ROOT) -> list[str]:
    errors = []
    programs = normalize(data)["programs"]
    for name, e in sorted(programs.items()):
        declared = e["declared"]
        module = root / (declared.get("module") or "")
        if not declared.get("module") or not module.exists():
            errors.append(f"{name}: Modul {declared.get('module')} existiert nicht")
            continue
        text = module.read_text(encoding="utf-8")
        uses_factory = "arr-factory.nix" in text and f'name = "{name}"' in text
        wired = "packageVersion" in text or f'assertionFor "{name}"' in text or uses_factory
        if not wired:
            errors.append(
                f"{name}: {declared['module']} deklariert weder packageVersion "
                f'noch assertionFor "{name}"'
            )
    known_packages = {e["declared"].get("package") for e in programs.values()}
    for nix in sorted((root / "5-medinix-core").rglob("*.nix")):
        for m in re.finditer(r'^# package: "([^"]+)"', nix.read_text(encoding="utf-8"), re.M):
            if m.group(1) not in known_packages:
                errors.append(
                    f"{nix.relative_to(root)}: package \"{m.group(1)}\" fehlt im Register"
                )
    for nix in sorted((root / "5-medinix-core").rglob("*.nix")):
        rel = str(nix.relative_to(root))
        if rel.endswith(("lib/version-ratchet.nix", "lib/service-contract.nix")):
            continue
        for i, line in enumerate(nix.read_text(encoding="utf-8").splitlines(), 1):
            if "versionAtLeast" in line and "ssoPluginTargetAbi" not in line \
                    and not line.strip().startswith("#"):
                errors.append(f"{rel}:{i}: verstreutes versionAtLeast — Ratsche nutzen")
    return errors


def _check_score_diff(label: str, new: dict, old: dict, errors: list[str]) -> None:
    for unit, wert in sorted(old.items()):
        if unit not in new:
            errors.append(f"{label}: securityScores.{unit} geloescht (Ratsche)")
        elif float(new[unit]) > float(wert) + 1e-9:
            errors.append(
                f"{label}: securityScores.{unit} verschlechtert "
                f"{wert} -> {new[unit]} (Ratsche: nur besser)"
            )


def check_diff(data: dict, old: dict | None) -> list[str]:
    """Ratchet darf gegen den Altstand (v1 oder v2) nur steigen/besser werden."""
    if old is None:
        return []  # Erst-Einfuehrung: kein Altstand, nichts zu senken.
    errors: list[str] = []
    new_all, old_all = normalize(data), normalize(old)
    for name, e in sorted(old_all["programs"].items()):
        new = new_all["programs"].get(name)
        if new is None:
            errors.append(f"{name}: Register-Eintrag geloescht (nur mit "
                          "Programm-Entfernung, Alarm)")
            continue
        r_new, r_old = new["ratchet"], e["ratchet"]
        for field in ("minVersion", "pinnedVersion"):
            if r_old.get(field) and not r_new.get(field):
                errors.append(f"{name}: {field} geloescht (Ratsche)")
            elif r_old.get(field) and r_new.get(field):
                try:
                    if not version_at_least(r_new[field], r_old[field]):
                        errors.append(
                            f"{name}: {field} gesenkt {r_old[field]} -> "
                            f"{r_new[field]} (Ratsche: nur nach oben)"
                        )
                except ValueError:
                    errors.append(f"{name}: {field} ungueltig: {r_new[field]!r}")
        if r_old.get("minMajor") and r_new.get("minMajor"):
            try:
                if not version_at_least(r_new["minMajor"] + ".0", r_old["minMajor"] + ".0"):
                    errors.append(
                        f"{name}: minMajor gesenkt {r_old['minMajor']} -> {r_new['minMajor']}"
                    )
            except ValueError:
                errors.append(f"{name}: minMajor ungueltig: {r_new['minMajor']!r}")
        _check_score_diff(name, r_new.get("securityScores") or {},
                          r_old.get("securityScores") or {}, errors)
        if r_old.get("cve_policy") and r_new.get("cve_policy") != r_old["cve_policy"]:
            errors.append(
                f"{name}: cve_policy geaendert/entfernt "
                f"({r_old['cve_policy']} -> {r_new.get('cve_policy')})"
            )
        if r_old.get("lastMeasured") and (
            not r_new.get("lastMeasured")
            or r_new["lastMeasured"] < r_old["lastMeasured"]
        ):
            errors.append(f"{name}: lastMeasured rueckwaerts/geloescht (Ratsche)")
    _check_score_diff("Register.ratchet", new_all["securitySystemUnits"],
                      old_all["securitySystemUnits"], errors)
    old_cvss = old_all["cve_politik"].get("wan_cvss_min_fail_closed")
    new_cvss = new_all["cve_politik"].get("wan_cvss_min_fail_closed")
    try:
        cvss_schwaecher = old_cvss is not None and (
            new_cvss is None or float(new_cvss) > float(old_cvss)
        )
    except (TypeError, ValueError):
        cvss_schwaecher = True
    if cvss_schwaecher:
        # Hoehere Schwelle = weniger CVEs fallen fail-closed = schwaecher;
        # staerken heisst Schwelle senken. "Gesunken" waere hier falsch.
        errors.append(
            f"cve_politik: wan_cvss_min_fail_closed {old_cvss} -> {new_cvss} "
            "(Schwelle angehoben/entfernt/ungueltig = schwaecher; "
            "Ratsche erlaubt nur Senken = staerken)"
        )
    return errors


def old_baseline_from_git(root: Path = ROOT) -> dict | None:
    for ref in ("origin/main", "main"):
        for rel in (BASELINE_REL, "5-medinix-core/50-foundation/version-ratchet.json"):
            r = subprocess.run(
                ["git", "show", f"{ref}:{rel}"],
                cwd=root, capture_output=True, text=True, check=False,
            )
            if r.returncode == 0:
                try:
                    return json.loads(r.stdout)
                except json.JSONDecodeError:
                    return None
    return None


def main(argv: list[str] | None = None) -> int:
    data = load_baseline()
    stale_errors, offen = check_staleness(data)
    errors = (
        check_schema(data)
        + check_wiring(data)
        + check_diff(data, old_baseline_from_git())
        + stale_errors
    )
    if errors:
        print("FAIL Register-Ratsche:")
        for e in errors:
            print(f"  - {e}")
        return 1
    norm = normalize(data)
    units = sum(len(e["ratchet"].get("securityScores") or {})
                for e in norm["programs"].values())
    print(
        f"OK Register-Ratsche: {len(norm['programs'])} Programme, "
        f"{units} Programm-Scores + {len(norm['securitySystemUnits'])} "
        "System-Scores, Baseline steigt nur."
    )
    if offen:
        print(
            f"WARN Register-Ratsche: lastMeasured offen (null) bei {len(offen)}/"
            f"{len(norm['programs'])} Programmen (nicht erfunden; "
            "systemd_security.py init setzt es bei der naechsten Messung)."
        )
    osv_offen = cve_osv_offen(data)
    if osv_offen:
        print(
            f"WARN Register-Ratsche: cve_id nur github (nicht OSV-matchbar) "
            f"bei {len(osv_offen)}/{len(norm['programs'])} Programmen; "
            "ecosystem+package bzw. purl nur recherchiert eintragen, "
            "nicht geraten."
        )
    return 0


if __name__ == "__main__":
    sys.exit(main())
