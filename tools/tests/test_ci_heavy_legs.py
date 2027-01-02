#!/usr/bin/env python3
"""Tests fuer gezielte droppedneedle-PR-Leg (#170) und Full-Lane-Split (#173)."""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WF = (ROOT / ".github/workflows/flake-check.yml").read_text(encoding="utf-8")

failures = []
checks = 0


def expect(name, cond):
    global checks
    checks += 1
    if not cond:
        failures.append(name)


expect("classify-output-droppedneedle", "droppedneedle: ${{ steps.detect.outputs.droppedneedle }}" in WF)
expect("classify-pfad", "^packages/droppedneedle/" in WF and "droppedneedle=true" in WF)
expect("eigene-job-leg", "  droppedneedle:\n" in WF and "if: github.event_name == 'pull_request' && needs.classify.outputs.droppedneedle == 'true'" in WF)
expect("selektiert-nur-paket", "--select 'packages: { droppedneedle = packages.droppedneedle; }'" in WF)
expect("standard-bleibt-ohne-droppedneedle", 'HEAVY_PACKAGES: "installer-img droppedneedle"' in WF)
expect("gate-fail-closed", "needs: [classify, standard, installer, droppedneedle, full-checks, full-packages, full-installer]" in WF and "DROPPEDNEEDLE_RESULT" in WF and "FAIL: droppedneedle-Leg nicht success" in WF)
expect("full-split-drei-legs", "  full-checks:\n" in WF and "  full-packages:\n" in WF and "  full-installer:\n" in WF)
expect("full-gate-alle-drei", "FULL_CHECKS_RESULT" in WF and "FULL_PACKAGES_RESULT" in WF and "FULL_INSTALLER_RESULT" in WF and "FAIL: full-checks nicht success" in WF and "FAIL: full-packages nicht success" in WF and "FAIL: full-installer nicht success" in WF)
expect("full-packages-ohne-installer", 'removeAttrs packages [ "installer-img" ]' in WF)
expect("sha-pins", "@v" not in "\n".join(line for line in WF.splitlines() if "uses:" in line))
expect("kein-cache", "cache-nix-action" not in WF and "magic-nix-cache" not in WF)

# #173: Full-Lane bleibt drei getrennte Legs mit Timeout-Ratsche (keine
# Timeout-Anhebung als Ersatz fuer Split/Entlastung) und Eval-Cap in der
# schwersten Leg. Standard bleibt hart <=10 min (Ziel 5).
def _job_block(name):
    m = re.search(rf"(?ms)^  {re.escape(name)}:\n(.*?)(?=^  [A-Za-z0-9_-]+:\s*$|\Z)", WF.split("\njobs:\n", 1)[1])
    return m.group(1) if m else ""


def _timeout(name):
    m = re.search(r"timeout-minutes:\s*(\d+)", _job_block(name))
    return int(m.group(1)) if m else None


expect("standard-timeout-ratsche-10", _timeout("standard") == 10)
expect("full-checks-timeout-ratsche-60", _timeout("full-checks") is not None and _timeout("full-checks") <= 60)
expect("full-packages-timeout-ratsche-45", _timeout("full-packages") is not None and _timeout("full-packages") <= 45)
expect("full-installer-timeout-ratsche-30", _timeout("full-installer") is not None and _timeout("full-installer") <= 30)
expect("full-kein-monolith-job", _job_block("full") == "")
# PC-Rest #173: Eval-Cap in full-checks (Workflow-Datei per Connector 403)
# zusammen mit Assertion hierher; bis dahin kein Fake-Gruen fuer den Cap.
expect("full-checks-alle-checks", "-f '.#checks.x86_64-linux'" in _job_block("full-checks") and "--select" not in _job_block("full-checks"))
expect("full-kein-no-build-gate", "--no-build" not in WF)
expect("full-legs-nur-nicht-pr", all("if: github.event_name != 'pull_request'" in _job_block(j) for j in ("full-checks", "full-packages", "full-installer")))
expect("dispatch-und-nightly-full", "workflow_dispatch:" in WF and "cron: '17 3 * * *'" in WF)

if failures:
    print(f"FAIL ci-heavy-legs-tests: {failures} ({checks} Checks)")
    raise SystemExit(1)
print(f"OK ci-heavy-legs-tests: {checks} Checks (droppedneedle-PR-Leg, Gate fail-closed, Standard bleibt leicht).")
