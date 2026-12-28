#!/usr/bin/env python3
"""Workflow-Policy (#172): fetch-depth 1 ausser classify, Historie begruendet."""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WF = ROOT / ".github/workflows"
FLAKE = WF / "flake-check.yml"

failures = []
checks = 0


def expect(name, cond):
    global checks
    checks += 1
    if not cond:
        failures.append(name)


def top_jobs(text: str) -> dict[str, str]:
    jobs_start = text.index("\njobs:\n")
    body = text[jobs_start + len("\njobs:\n") :]
    blocks = re.split(r"(?m)^(?=  [A-Za-z0-9_-]+:\s*$)", body)
    out = {}
    for block in blocks:
        m = re.match(r"^  ([A-Za-z0-9_-]+):", block)
        if m:
            out[m.group(1)] = block
    return out


flake_text = FLAKE.read_text()
# Standard-CI-Luecke: pull_request darf keinen paths-Filter haben, sonst
# laufen tools-/docs-only PRs ohne Standard-Gate durch.
_pr = flake_text.split("  pull_request:\n", 1)[1].split("  schedule:\n", 1)[0]
expect("pr-standard-ohne-pfadfilter", "paths:" not in _pr)
jobs = top_jobs(flake_text)
expect("classify-hat-volle-historie", "fetch-depth: 0" in jobs.get("classify", ""))
for job in ("standard", "installer", "droppedneedle", "full-checks", "full-packages", "full-installer"):
    block = jobs.get(job, "")
    expect(f"{job}-depth-1", "fetch-depth: 1" in block and "fetch-depth: 0" not in block)
expect("nur-ein-depth-0", flake_text.count("fetch-depth: 0") == 1)
expect("classify-begruendet", "classify diffed" in jobs.get("classify", ""))

for wf in sorted(WF.glob("*.yml")):
    text = wf.read_text()
    checkouts = len(re.findall(r"uses:\s+actions/checkout@", text))
    expect(f"{wf.name}-checkouts-depth-1", text.count("fetch-depth: 1") == checkouts - (1 if wf == FLAKE else 0))
    if wf != FLAKE:
        expect(f"{wf.name}-kein-depth-0", "fetch-depth: 0" not in text)

if failures:
    print(f"FAIL workflow-policy-tests: {failures} ({checks} Checks)")
    raise SystemExit(1)
print(f"OK workflow-policy-tests: {checks} Checks (depth 1 ausser classify, Historie begruendet).")
