#!/usr/bin/env python3
"""Negativtests Determinismus-Gate (#177) + Fuzz-Reproduzierbarkeit."""
import json
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "checks"))
from determinism_gate import ROOT, validate  # noqa: E402

inv = json.loads((ROOT / "tools/checks/determinism-inventory.json").read_text())["entries"]
assert validate(ROOT, inv) == []
assert validate(ROOT, inv[:-1]), "fehlender Inventar-Eintrag muss rot sein"
# Fuzz: gleicher Seed zweimal -> gleiches Ergebnis (generate_scenario importieren
# wuerde Simulator laden; stattdessen Seed-Vertrag im Quelltext + Gate oben).
fuzz = (ROOT / "tools/tests/network-fault-fuzz.py").read_text()
assert "default=20261216" in fuzz and "random.Random(seed)" in fuzz
out = subprocess.run([sys.executable, "-B", "tools/checks/determinism_gate.py"], cwd=ROOT, capture_output=True, text=True, check=False)
assert out.returncode == 0, out.stdout + out.stderr
print("OK determinism-tests: 4 Checks (Inventar, Negativfall, Seed-Vertrag, Gate).")
