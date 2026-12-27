#!/usr/bin/env python3
"""Negativtests Eval-Budget-Gate (#176)."""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "checks"))
from eval_budget import ROOT, validate  # noqa: E402

wf = (ROOT / ".github/workflows/flake-check.yml").read_text()
flake = (ROOT / "flake.nix").read_text()
assert validate(wf, flake) == []
assert validate(wf.replace("--eval-workers 1", "--eval-workers 4"), flake)
assert validate(wf.replace("8192", "16384"), flake)
assert validate(wf, flake + "\nchecks.mediNix-negative-banned-tech = 1;")
print("OK eval-budget-tests: 4 Checks (Budget, Worker, Sammeltest-Rueckkehr).")
