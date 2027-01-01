#!/usr/bin/env python3
"""CI-Messgate: Standard-Lane gegen 5-Min-Ziel / 10-Min-Obergrenze.

Liest eine Baseline-JSON (docs/meta/ci-baseline.json), vergleicht nur
Laeufe mit identischer Check-Abdeckung und meldet ehrlich, was die
Check-Runs-API nicht hergibt (Schrittdauern, Cache-Groesse,
Upload-/Eviction-Zeit stehen als null in der Baseline, nie geschaetzt).

Exit: 0 = Obergrenze eingehalten, 1 = Obergrenze gerissen,
2 = Baseline unbrauchbar / Abdeckung nicht identisch (fail-closed).
"""
import json
import statistics
import sys
from pathlib import Path

TARGET = 300
HARD = 600


def evaluate(baseline):
    runs = baseline.get("runs") or []
    if len(runs) < 2:
        return 2, "weniger als 2 Laeufe: kein Vergleich moeglich"
    coverages = {tuple(sorted(r["coverage"])) for r in runs}
    if len(coverages) != 1:
        return 2, "Check-Abdeckung nicht identisch: Vergleich verweigert"
    if any(j["conclusion"] != "success" for r in runs for j in r["jobs"]):
        return 2, "nicht alle Jobs gruen: kein gueltiger Messlauf"
    walls = [r["wall_seconds"] for r in runs]
    median = statistics.median(walls)
    longest = max(j["seconds"] for r in runs for j in r["jobs"])
    missing = baseline.get("missing", "nicht benannt")
    lines = [
        f"Laeufe: {len(runs)} (PRs {', '.join(str(r['pr']) for r in runs)}), "
        f"Abdeckung identisch ({len(runs[0]['coverage'])} Jobs)",
        f"Wandzeit je Lauf: {walls} s, Median {median:.0f} s",
        f"Laengster Einzeljob: {longest} s (Wandzeit enthaelt Runner-Warteschlange)",
        f"Ziel {TARGET} s: {'eingehalten' if median <= TARGET else 'verfehlt'}; "
        f"Obergrenze {HARD} s: {'eingehalten' if median <= HARD else 'GERISSEN'}",
        f"Nicht messbar aus Check-Runs: {missing}",
        "Stufe 2 (Store-Cache, D8-Ausnahme, Regel 4) erst wenn Median aus "
        ">=3 gruenen Laeufen identischer Abdeckung > 600 s liegt.",
    ]
    return (0 if median <= HARD else 1), "\n".join(lines)


def main(argv):
    path = Path(argv[1]) if len(argv) > 1 else Path("docs/meta/ci-baseline.json")
    try:
        baseline = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"Baseline unlesbar: {exc}", file=sys.stderr)
        return 2
    code, report = evaluate(baseline)
    print(report)
    return code


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
