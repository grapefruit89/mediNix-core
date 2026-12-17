#!/usr/bin/env python3
"""Tests fuer banned-ratchet.json / banned_ratchet.py und optional Nix-Paritaet.

Aufruf:
  python3 -B tools/tests/test_banned_ratchet.py
  python3 -B tools/tests/test_banned_ratchet.py --nix-results /path/results.json
"""

from __future__ import annotations

import argparse
import json
import shutil
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "checks"))
import banned_ratchet as br  # noqa: E402


def find_case(name: str) -> dict[str, object]:
    cases = json.loads((ROOT / "tools/tests/banned-ratchet-cases.json").read_text())
    for case in cases["cases"]:
        if case["name"] == name:
            return case
    raise AssertionError(f"Testfall fehlt: {name}")


def test_policy_validation() -> None:
    policy = br.load_policy(ROOT)
    assert len(policy.rules) > 0, "Policy enthaelt keine Regeln"
    ids = [r.id for r in policy.rules]
    assert len(ids) == len(set(ids)), "Regel-IDs nicht eindeutig"
    assert all(r.scope in br.ALLOWED_SCOPES for r in policy.rules)
    print(f"OK: Policy geladen/validiert ({len(policy.rules)} Regeln)")


def test_cases(policy: br.Policy) -> None:
    cases = json.loads((ROOT / "tools/tests/banned-ratchet-cases.json").read_text())
    failed = 0
    for case in cases["cases"]:
        hits = policy.evaluate_text(case["path"], case["text"])
        got = sorted({h.rule.id for h in hits})
        expected = sorted(case["expect"])
        if got != expected:
            failed += 1
            print(f"FAIL Python {case['name']}: erwartet {expected}, erhalten {got}")
    if failed:
        raise AssertionError(f"{failed} Python-Testfaelle fehlgeschlagen")
    print(f"OK: {len(cases['cases'])} Python-Testfaelle")


def test_nix_results(policy: br.Policy, path: Path) -> None:
    nix_results = json.loads(path.read_text())
    by_name = {item["name"]: sorted(set(item["ids"])) for item in nix_results}
    cases = json.loads((ROOT / "tools/tests/banned-ratchet-cases.json").read_text())
    failed = 0
    for case in cases["cases"]:
        name = case["name"]
        if name not in by_name:
            failed += 1
            print(f"FAIL Nix {name}: kein Ergebnis")
            continue
        expected = sorted(case["expect"])
        py_got = sorted(
            {h.rule.id for h in policy.evaluate_text(case["path"], case["text"])}
        )
        nix_got = by_name[name]
        if nix_got != expected or nix_got != py_got:
            failed += 1
            print(
                f"FAIL Nix {name}: erwartet {expected}, Python {py_got}, Nix {nix_got}"
            )
    if failed:
        raise AssertionError(f"{failed} Nix-Testfaelle fehlgeschlagen")
    print(f"OK: {len(cases['cases'])} Nix-Testfaelle deckungsgleich mit Python/Erwartung")


def test_append_only_guard() -> None:
    with tempfile.TemporaryDirectory(prefix="banned-ratchet-test-") as tmp:
        tmp_root = Path(tmp)
        for rel in (br.POLICY_REL, br.DOC_REL, br.LOCK_REL, br.GATE_POLICY_REL):
            dst = tmp_root / rel
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(ROOT / rel, dst)
        # Original muss laden.
        br.load_policy(tmp_root)
        data = json.loads((tmp_root / br.POLICY_REL).read_text())
        data["entries"][0]["reason"] = data["entries"][0]["reason"] + " MUTIERT"
        (tmp_root / br.POLICY_REL).write_text(json.dumps(data, indent=2))
        try:
            br.load_policy(tmp_root)
        except br.BannedPolicyError as exc:
            assert any("Append-only" in e for e in exc.errors), exc.errors
        else:
            raise AssertionError("Append-only-Verletzung wurde nicht erkannt")
    print("OK: Append-only-Guard erkennt mutierte Bestandsregel")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--nix-results", type=Path)
    args = parser.parse_args()
    test_policy_validation()
    policy = br.load_policy(ROOT)
    test_cases(policy)
    if args.nix_results:
        test_nix_results(policy, args.nix_results)
    test_append_only_guard()
    print("PASS: banned-ratchet-Tests")
    return 0


if __name__ == "__main__":
    sys.exit(main())
