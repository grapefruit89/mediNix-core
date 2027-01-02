#!/usr/bin/env python3
"""Tests fuer Kanalregel (#92), Lock-Takt/Rollback (#157) und Changelog (#70)."""
import copy
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/checks"))
import release_policy as rp  # noqa: E402

base = rp.load_policy()
flake = rp.FLAKE.read_text(encoding="utf-8")
failures: list[str] = []
checks = 0


def expect(name: str, cond: bool) -> None:
    global checks
    checks += 1
    if not cond:
        failures.append(name)


def rejected(data: dict, text: str) -> bool:
    try:
        rp.check_channel(data, text)
        return False
    except ValueError:
        return True


expect("bestand-no-downgrade-gruen", not rejected(base, flake))
allow_down = copy.deepcopy(base)
allow_down["channelPolicy"] = "allow-downgrade"
expect("downgrade-erlaubt-rot", rejected(allow_down, flake))
stable = copy.deepcopy(base)
stable["nixosChannel"] = "nixos-26.11"
expect("flake-pin-mismatch-rot", rejected(stable, flake))
flat_policy = copy.deepcopy(base)
flat_policy["channelPolicy"] = ""
expect("policy-leer-rot", rejected(flat_policy, flake))
expect("kein-26.11-verbot", "26.11" in base["channelPolicy"] and "verboten" not in base["channelPolicy"])

# --- #157 Lock-Takt / Closure-Diff / Rollback ---
doc = rp.LAW_DOC.read_text(encoding="utf-8")


def lock_rejected(data: dict, text: str) -> bool:
    try:
        rp.check_lock_policy(data, text)
        return False
    except ValueError:
        return True


expect("lock-bestand-gruen", not lock_rejected(base, doc))
for name, mutate in [
    ("lock-fehlt-rot", lambda d: d.pop("lockUpdate")),
    ("lock-takt-nicht-woechentlich-rot", lambda d: d["lockUpdate"].update(cadence="monthly")),
    ("lock-direktcommit-rot", lambda d: d["lockUpdate"].update(onlyInPullRequest=False)),
    ("lock-ohne-diff-rot", lambda d: d["lockUpdate"].update(diff="")),
    ("lock-rollback-unvollstaendig-rot",
     lambda d: d["lockUpdate"].update(rollback=["git revert"])),
    ("lock-tag-vor-deploy-rot", lambda d: d["lockUpdate"].update(tagOnlyAfterDeploy=False)),
]:
    variant = copy.deepcopy(base)
    mutate(variant)
    expect(name, lock_rejected(variant, doc))
expect("lock-doku-anker-fehlt-rot", lock_rejected(base, doc.replace("diff-closures", "weg")))

# --- #70 Changelog-Mechanik ---
changelog = rp.CHANGELOG.read_text(encoding="utf-8")
template = rp.NOTES_TEMPLATE.read_text(encoding="utf-8")


def changelog_rejected(data: dict, text: str, tpl: str) -> bool:
    try:
        rp.check_changelog(data, text, tpl)
        return False
    except ValueError:
        return True


expect("changelog-bestand-gruen", not changelog_rejected(base, changelog, template))
no_field = copy.deepcopy(base)
no_field.pop("changelog", None)
expect("changelog-feld-fehlt-rot", changelog_rejected(no_field, changelog, template))
expect("changelog-ohne-unreleased-rot",
       changelog_rejected(base, changelog.replace("## [Unreleased]", "## Offen"), template))
expect("changelog-semver-rot",
       changelog_rejected(base, changelog + "\n## [v1.2.3]\n", template))
expect("changelog-template-drift-rot",
       changelog_rejected(base, changelog, "ein lokales CHANGELOG.md wird nicht gepflegt"))

if failures:
    print(f"FAIL channel-policy-tests: {failures} ({checks} Checks)")
    raise SystemExit(1)
print(f"OK channel-policy-tests: {checks} Checks (no-downgrade, Lock-Takt/Rollback #157, Changelog #70).")
