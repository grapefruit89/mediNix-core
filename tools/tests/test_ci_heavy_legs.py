#!/usr/bin/env python3
"""Tests fuer gezielte droppedneedle-PR-Leg (#170)."""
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
# #173: Full-Nachweis soweit Code — Eval-Cap im Full-Checks-Leg,
# Laufzeit je Leg in der Summary, Dispatch-Trigger vorhanden,
# kein Timeout-Anheben ueber die bestehenden Leg-Grenzen.
full_checks = WF.split("  full-checks:\n", 1)[1].split("  full-packages:\n", 1)[0]
expect("full-checks-eval-cap", "--eval-workers 1 --eval-max-memory-size 8192" in full_checks)
expect("full-leg-laufzeiten", WF.count("GITHUB_STEP_SUMMARY") >= 3 and "full (checks):" in WF and "full (packages):" in WF and "full (installer-img):" in WF)
expect("full-dispatch-trigger", "workflow_dispatch:" in WF)
expect("full-timeouts-unveraendert", "timeout-minutes: 60" in WF and "timeout-minutes: 45" in WF and "timeout-minutes: 30" in WF)

if failures:
    print(f"FAIL ci-heavy-legs-tests: {failures} ({checks} Checks)")
    raise SystemExit(1)
print(f"OK ci-heavy-legs-tests: {checks} Checks (droppedneedle-PR-Leg, Gate fail-closed, Standard bleibt leicht).")
