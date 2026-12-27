#!/usr/bin/env python3
"""Determinismus-Gate (#177): sleep/random nur inventarisiert mit Grund."""
import ast
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
INVENTORY = ROOT / "tools/checks/determinism-inventory.json"
SCAN = ["packages", "tools/tests", "tests"]


def findings(root: Path) -> list[dict]:
    out = []
    for base in SCAN:
        for path in sorted((root / base).rglob("*.py")):
            if "test" not in path.name and "tests" not in path.parts:
                continue
            tree = ast.parse(path.read_text())
            for node in ast.walk(tree):
                if not isinstance(node, ast.Call):
                    continue
                func = ast.unparse(node.func)
                if func in ("time.sleep", "sleep"):
                    out.append({"file": str(path.relative_to(root)), "line": node.lineno, "kind": "sleep"})
                if func.startswith("random.") and func != "random.Random":
                    out.append({"file": str(path.relative_to(root)), "line": node.lineno, "kind": "unseeded-random"})
                if func == "random.Random" and not node.args:
                    out.append({"file": str(path.relative_to(root)), "line": node.lineno, "kind": "unseeded-random"})
    smoke = root / "5-medinix-core/50-foundation/506-smoke-tests.nix"
    if smoke.exists() and re.search(r"\bsleep\s+\d", smoke.read_text()):
        out.append({"file": str(smoke.relative_to(root)), "line": 0, "kind": "sleep"})
    return out


def validate(root: Path, inventory: list[dict]) -> list[str]:
    allowed = {(x["file"], x["line"], x["kind"]) for x in inventory}
    errors = []
    for item in findings(root):
        if (item["file"], item["line"], item["kind"]) not in allowed:
            errors.append(f"nicht inventarisiert: {item['file']}:{item['line']} {item['kind']}")
    for item in inventory:
        if not item.get("reason") or not item.get("replacement"):
            errors.append(f"Inventar ohne Grund/Ersatzpfad: {item}")
    fuzz = (root / "tools/tests/network-fault-fuzz.py").read_text()
    if "default=20261216" not in fuzz or "random.Random(seed)" not in fuzz:
        errors.append("network-fault-fuzz: fester Default-Seed/Random(seed) fehlt")
    return errors


def main() -> int:
    inventory = json.loads(INVENTORY.read_text())["entries"]
    errors = validate(ROOT, inventory)
    if errors:
        print("FAIL determinism: " + "; ".join(errors))
        return 1
    print(f"OK determinism: {len(inventory)} inventarisierte Stellen, Fuzz-Seed fest.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
