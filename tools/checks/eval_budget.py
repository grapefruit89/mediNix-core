#!/usr/bin/env python3
"""Eval-Speicherbudget-Gate (#176): Shards/Worker/Budget fail-closed."""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def validate(workflow: str, flake: str) -> list[str]:
    errors = []
    if workflow.count("--eval-workers 1") < 1:
        errors.append("eval-workers muss 1 sein")
    if re.search(r"--eval-workers\s+(?!1\b)\d+", workflow):
        errors.append("eval-workers > 1 verboten")
    budgets = [int(x) for x in re.findall(r"--eval-max-memory-size\s+(\d+)", workflow)]
    if not budgets or any(b > 8192 for b in budgets):
        errors.append(f"eval-max-memory-size muss <=8192 sein: {budgets}")
    shards = len(re.findall(r"leg: checks\s*\n\s+shard:", workflow))
    if shards < 12:
        errors.append(f"mindestens 12 Check-Shards noetig, gefunden {shards}")
    # Schwere Sammel-Negativtests duerfen nicht zurueckkehren: ein Check =
    # eine NixOS-Eval, damit Spitzen pro Shard statt kumulativ anfallen.
    for name in ("mediNix-negative-banned-tech =", "mediNix-negative-ankreuzbogen ="):
        if name in flake:
            errors.append(f"Sammel-Negativtest zurueck: {name}")
    for name in ("banned-docker", "banned-cron", "banned-tailscale", "ankreuzbogen-group", "ankreuzbogen-ram"):
        if f"mediNix-negative-{name}" not in flake:
            errors.append(f"gesplitteter Negativtest fehlt: {name}")
    return errors


def main() -> int:
    workflow = (ROOT / ".github/workflows/flake-check.yml").read_text()
    flake = (ROOT / "flake.nix").read_text()
    errors = validate(workflow, flake)
    if errors:
        print("FAIL eval-budget: " + "; ".join(errors))
        return 1
    print("OK eval-budget: 12 Shards, 1 Worker, <=8192 MiB, Negativtests gesplittet.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
