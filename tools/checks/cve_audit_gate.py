#!/usr/bin/env python3
"""CVE-Audit-Gate (#60): deterministischer Auswerter fuer Scanner-Berichte.

Abgrenzung (kein Doppelbau):
  * PR #259 medinix-ops audit-cve fragt OSV je Programm (cve_id) auf
    dem Host ab (Timer, Exit 0/11/2). Das ist Programm-Ebene.
  * #60 verlangt die Closure-Ebene: vulnix/vulnxscan (sbomnix) oder
    gleichwertig ueber die gebaute Runtime-Closure, erst Bericht,
    dann Schwelle. Der Scanner selbst braucht Nix-Build + Netz und
    gehoert in einen Scheduled-CI-Lauf, nicht in verify --fast
    (CVE-Daten sind zeitabhaengig, Deepdive-Kommentar #60).
  * Dieses Gate ist der offline, deterministische Teil davon: Es
    wertet einen normalisierten Scanner-Bericht gegen Baseline und
    die Register-Ausnahmen aus (#160, cve_politik.ausnahmen). Kein
    eigener CVE-Matcher, keine erfundenen IDs/Scores: Funde kommen
    vom Scanner, Ausnahmen aus dem Register.

Entscheidung (Deepdive #60, Schwelle wie #160 WAN-Politik):
  * ROT (2): Bericht kaputt/veraltet, Scanner-Status != ok
    (degraded ist nie ein Pass), abgelaufene Ausnahme, oder ein
    NEUER Fund (nicht in der Baseline), der in nixpkgs fixbar ist
    und CVSS >= 7.0 oder CISA-KEV traegt und nicht eng
    (Programm + ID) ausgenommen ist.
  * ORANGE (11): Funde ohne Rot-Grund (bekannt, nicht fixbar,
    unter Schwelle, unbewertet) — Bericht + Triage, kein Blocker,
    aber auch kein stilles Gruen.
  * GRUEN (0): keine Funde oder alle eng ausgenommen (gelistet).

Bericht-Schema (vom Scanner-Lauf normalisiert, z. B. aus
vulnxscan/Grype-JSON; der Normalisierer ist Teil des Scanner-Laufs,
nicht dieses Gates):
  {"scanner": str, "status": "ok", "generated_at": "YYYY-MM-DD",
   "findings": [{"package": str, "version": str, "id": "CVE-…|GHSA-…",
                 "cvss": 0.0-10.0|null, "kev": bool,
                 "fix_available": bool, "fixed_version": str|null}]}
Baseline: {"ids": ["CVE-…", …]} oder ein Bericht gleicher Form.
575-update-notifier bleibt getrennt: Update verfuegbar ist nicht
dasselbe wie verwundbar.
"""
from __future__ import annotations

import argparse
import datetime
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import cve_abgleich as ca  # noqa: E402

CVSS_MIN_ROT = 7.0
MAX_BERICHT_ALTER_TAGE = 8  # woechentlicher Pilot-Lauf (#60) + 1 Tag Luft
EXIT_GRUEN, EXIT_ORANGE, EXIT_ROT = 0, 11, 2


def _finding_errors(f: object, index: int) -> list[str]:
    if not isinstance(f, dict):
        return [f"Fund #{index}: kein Objekt"]
    errors = []
    for feld in ("package", "version", "id", "cvss", "kev", "fix_available"):
        if feld not in f:
            errors.append(f"Fund #{index}: Feld {feld!r} fehlt (Schema strikt, kein Raten)")
    if errors:
        return errors
    if not ca.ID_MUSTER.match(str(f["id"])):
        errors.append(f"Fund #{index}: id {f['id']!r} ist keine CVE-/GHSA-ID")
    cvss = f["cvss"]
    if cvss is not None and (not isinstance(cvss, (int, float)) or isinstance(cvss, bool) or not 0.0 <= cvss <= 10.0):
        errors.append(f"Fund {f['id']}: cvss {cvss!r} ausserhalb 0.0-10.0")
    for feld in ("kev", "fix_available"):
        if not isinstance(f[feld], bool):
            errors.append(f"Fund {f['id']}: {feld} muss bool sein, nicht {f[feld]!r}")
    if not str(f["package"]).strip() or not str(f["version"]).strip():
        errors.append(f"Fund {f['id']}: package/version leer")
    return errors


def _ausgenommen(finding: dict, ausnahmen: list[dict], today: datetime.date) -> tuple[bool, list[str]]:
    """Enge Ausnahme: Programm UND ID muessen passen, Ablauf gueltig."""
    errors = []
    for a in ausnahmen:
        if a.get("name") != finding["package"] or a.get("id") != finding["id"]:
            continue
        ablauf = ca._parse_date(a.get("ablauf"))
        if ablauf is None or ablauf < today:
            errors.append(f"Ausnahme {a.get('name')}/{a.get('id')} abgelaufen oder ohne Ablauf ({a.get('ablauf')!r})")
            return False, errors
        return True, errors
    return False, errors


def evaluate(
    report: dict,
    ausnahmen: list[dict],
    baseline_ids: set[str],
    today: datetime.date,
) -> tuple[int, list[str]]:
    lines: list[str] = []
    if not isinstance(report, dict):
        return EXIT_ROT, ["Bericht ist kein JSON-Objekt"]
    if report.get("status") != "ok":
        return EXIT_ROT, [f"Scanner-Status {report.get('status')!r} != 'ok': degraded ist nie ein Pass"]
    if not str(report.get("scanner") or "").strip():
        return EXIT_ROT, ["Bericht ohne Scanner-Angabe (Herkunft Pflicht)"]
    erzeugt = ca._parse_date(str(report.get("generated_at") or "")[:10])
    if erzeugt is None:
        return EXIT_ROT, [f"generated_at fehlt/kaputt: {report.get('generated_at')!r}"]
    if erzeugt > today or (today - erzeugt).days > MAX_BERICHT_ALTER_TAGE:
        return EXIT_ROT, [f"Bericht vom {erzeugt} ist veraltet/zukuenftig (max. {MAX_BERICHT_ALTER_TAGE} Tage)"]
    findings = report.get("findings")
    if not isinstance(findings, list):
        return EXIT_ROT, ["findings fehlt oder ist keine Liste"]

    schema_errors: list[str] = []
    for i, f in enumerate(findings):
        schema_errors.extend(_finding_errors(f, i))
    if schema_errors:
        return EXIT_ROT, schema_errors

    rot = orange = ausgenommen = 0
    for f in sorted(findings, key=lambda x: (x["package"], x["id"])):
        frei, fehler = _ausgenommen(f, ausnahmen, today)
        lines.extend(f"ROT: {e}" for e in fehler)
        rot += len(fehler)
        if frei:
            ausgenommen += 1
            lines.append(f"AUSGENOMMEN: {f['package']} {f['version']} {f['id']} (enge Ausnahme, befristet)")
            continue
        neu = f["id"] not in baseline_ids
        schwer = f["kev"] is True or (f["cvss"] is not None and f["cvss"] >= CVSS_MIN_ROT)
        if neu and f["fix_available"] and schwer:
            rot += 1
            grund = "KEV" if f["kev"] else f"CVSS {f['cvss']}"
            lines.append(f"ROT: neuer fixbarer Fund {f['package']} {f['version']} {f['id']} ({grund} >= Schwelle)")
        else:
            orange += 1
            zustand = "bekannt" if not neu else "neu"
            fix = "fixbar" if f["fix_available"] else "nicht fixbar"
            score = "unbewertet" if f["cvss"] is None and not f["kev"] else (f"CVSS {f['cvss']}" if f["cvss"] is not None else "KEV")
            lines.append(f"ORANGE: {zustand}er Fund {f['package']} {f['version']} {f['id']} ({score}, {fix}) — Triage/Ausnahme mit Ablauf")
    lines.append(
        f"Bilanz: {len(findings)} Funde, {rot} rot, {orange} orange, {ausgenommen} ausgenommen "
        f"(Scanner {report['scanner']}, Stand {erzeugt}, Baseline {len(baseline_ids)} IDs)"
    )
    if rot:
        return EXIT_ROT, lines
    return (EXIT_ORANGE if orange else EXIT_GRUEN), lines


def _baseline_ids(data: object) -> set[str] | None:
    if isinstance(data, dict) and isinstance(data.get("ids"), list):
        return {str(x) for x in data["ids"]}
    if isinstance(data, dict) and isinstance(data.get("findings"), list):
        return {str(f["id"]) for f in data["findings"] if isinstance(f, dict) and f.get("id")}
    return None


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="CVE-Audit-Gate (#60)")
    parser.add_argument("--report", required=True, help="Normalisierter Scanner-Bericht (JSON)")
    parser.add_argument("--baseline", default=None, help="Baseline-IDs oder alter Bericht (JSON)")
    parser.add_argument("--register", default=str(ca.REGISTER))
    parser.add_argument("--today", default=None, help="ISO-Datum, nur fuer Tests/Reproduktion")
    args = parser.parse_args(argv)
    today = ca._parse_date(args.today) if args.today else datetime.date.today()
    if today is None:
        print(f"FAIL CVE-Audit (#60): --today {args.today!r} ist kein ISO-Datum.")
        return EXIT_ROT
    try:
        report = json.loads(Path(args.report).read_text(encoding="utf-8"))
        register = json.loads(Path(args.register).read_text(encoding="utf-8"))
        baseline = _baseline_ids(json.loads(Path(args.baseline).read_text(encoding="utf-8"))) if args.baseline else set()
    except (OSError, json.JSONDecodeError) as exc:
        print(f"FAIL CVE-Audit (#60): Eingabe nicht lesbar: {exc}")
        return EXIT_ROT
    if baseline is None:
        print("FAIL CVE-Audit (#60): Baseline hat weder 'ids' noch 'findings'.")
        return EXIT_ROT
    ausnahmen = ca.normalize_register(register)["ausnahmen"]
    code, lines = evaluate(report, ausnahmen, baseline, today)
    label = {EXIT_GRUEN: "OK", EXIT_ORANGE: "ORANGE", EXIT_ROT: "FAIL"}[code]
    for line in lines:
        print(f"{label} CVE-Audit (#60): {line}")
    return code


if __name__ == "__main__":
    sys.exit(main())
