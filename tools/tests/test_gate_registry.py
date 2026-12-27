#!/usr/bin/env python3
# tool: test-gate-registry
# role: test
# entry: python3 -B tools/tests/test_gate_registry.py
"""Selbsttests fuer die Check-Registry und den lesenden Pruefplan (Arbeitspaket 1)."""

from __future__ import annotations

import ast
import copy
import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TOOLS = ROOT / "tools"
sys.path.insert(0, str(TOOLS))
sys.path.insert(0, str(TOOLS / "checks"))

from gate.planner import overview_payload, plan_payload, select_checks  # noqa: E402
from gate.registry import RegistryError, load_registry, validate_registry_data  # noqa: E402

REGISTRY_FILE = TOOLS / "gate" / "registry.json"
CLI = TOOLS / "medinix-cli.py"


def run_cli(*args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, "-B", str(CLI), *args],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )


def test_load_and_inventory() -> None:
    registry = load_registry(ROOT)
    data = json.loads(REGISTRY_FILE.read_text(encoding="utf-8"))
    inventory = registry.inventory
    assert registry.checks
    assert len(registry.profiles) == len(data["profiles"])
    assert len(registry.groups) == len(data["groups"])
    assert inventory["verify"]["fast"]
    assert inventory["verify"]["full"]
    assert inventory["verify"]["eval"]
    flake_checks = [c for c in registry.checks if c.execution.kind == "nix-flake-check"]
    assert len(flake_checks) == inventory["flake"]["count"]
    assert inventory["flake"]["negativeCount"] > 0
    assert inventory["flake"]["negativeCount"] <= inventory["flake"]["count"]
    assert len(registry.profile_members("all")) == len(registry.checks)
    assert {c.id for c in registry.profile_members("fast")} <= {c.id for c in registry.profile_members("all")}
    print(
        "OK: Registry und Inventar geladen/validiert "
        f"({len(registry.checks)} Checks, {len(flake_checks)} Flake, {len(inventory['lawFixtures'])} Fixtures)"
    )

def test_inventory_matches_sources() -> None:
    data = json.loads(REGISTRY_FILE.read_text(encoding="utf-8"))
    verify_text = (ROOT / "tools/verify.sh").read_text(encoding="utf-8")
    fast_block = verify_text.split("run_fast_stage() {", 1)[1].split("collect_jobs", 1)[0]
    fast_jobs = set(re.findall(r'^\s*run "([^"]+)"', fast_block, re.M))
    full_block = verify_text.split('echo "== Stufe 1: Alle Repo-Gates', 1)[1]
    full_jobs = set(re.findall(r'^\s*run "([^"]+)"', full_block, re.M))
    assert fast_jobs == set(data["inventory"]["verify"]["fast"])
    assert full_jobs == set(data["inventory"]["verify"]["full"])

    tree = ast.parse((TOOLS / "medinix-cli.py").read_text(encoding="utf-8"))
    cli_names: set[str] = set()
    for node in ast.walk(tree):
        value = None
        if isinstance(node, ast.AnnAssign) and isinstance(node.target, ast.Name):
            if node.target.id == "CHECKS":
                value = node.value
        elif isinstance(node, ast.Assign) and any(
            isinstance(target, ast.Name) and target.id == "CHECKS" for target in node.targets
        ):
            value = node.value
        if isinstance(value, ast.Dict):
            cli_names = {
                key.value
                for key in value.keys
                if isinstance(key, ast.Constant) and isinstance(key.value, str)
            }
    assert cli_names == set(data["inventory"]["cliGate"])
    print("OK: Registry-Inventar deckt sich mit verify.sh und medinix-cli.py gate")


def test_profiles_groups_and_substitution_inventory() -> None:
    registry = load_registry(ROOT)
    fast_ids = {c.id for c in registry.profile_members("fast")}
    full_ids = {c.id for c in registry.profile_members("full")}
    eval_ids = {c.id for c in registry.profile_members("eval")}
    assert "quality.nixfmt.changed" in fast_ids
    assert "quality.nixfmt.repository" not in fast_ids
    assert "quality.nixfmt.repository" in full_ids
    assert "quality.nixfmt.changed" not in full_ids
    assert eval_ids == fast_ids | {"nix.stack-eval"}
    assert "architecture.nixmeta" in fast_ids and "architecture.nixmeta" not in full_ids
    assert "nix.flake-eval" in full_ids
    security_ids = {c.id for c in registry.group_members("security")}
    assert {"security.banned", "ratchet.systemd-security"} <= security_ids
    assert any(cid.startswith("nix.flake.") for cid in security_ids)
    selected, errors = select_checks(registry, ["ratchet"])
    assert not errors
    assert {c.id for c in selected} == {
        "ratchet.loss-guard",
        "ratchet.banned-tests",
        "ratchet.structure",
        "ratchet.systemd-security",
    }
    selected_single, errors = select_checks(registry, ["quality.ruff"])
    assert not errors and [c.id for c in selected_single] == ["quality.ruff"]
    _, unknown_errors = select_checks(registry, ["does-not-exist"])
    assert unknown_errors
    overview = overview_payload(registry)
    assert overview["registry"]["checkCount"] == len(registry.checks)
    plan = plan_payload(registry, ["fast"], list(registry.profile_members("fast")))
    assert plan["summary"]["total"] == len(registry.profile_members("fast"))
    print("OK: Profile, Gruppen und Fast/Full-Unterschiede stimmen")


def test_validation_rejects_broken_registry() -> None:
    base = json.loads(REGISTRY_FILE.read_text(encoding="utf-8"))

    broken = copy.deepcopy(base)
    broken["checks"].append(copy.deepcopy(broken["checks"][0]))
    assert any("doppelte Check-ID" in e for e in validate_registry_data(broken, ROOT))

    broken = copy.deepcopy(base)
    broken["checks"][0]["groups"] = ["doesnotexist"]
    assert any("unbekannte Gruppe" in e for e in validate_registry_data(broken, ROOT))

    broken = copy.deepcopy(base)
    broken["checks"][0]["profiles"] = ["doesnotexist"]
    assert any("unbekanntes Profil" in e for e in validate_registry_data(broken, ROOT))

    broken = copy.deepcopy(base)
    broken["checks"][0]["profiles"] = ["all"]
    assert any("Vereinigungssprofil" in e for e in validate_registry_data(broken, ROOT))

    broken = copy.deepcopy(base)
    broken["inventory"]["verify"]["fast"]["fake"] = ["docs.karte"]
    assert any("fehlt im Profil 'fast'" in e for e in validate_registry_data(broken, ROOT))

    broken = copy.deepcopy(base)
    broken["checks"][0]["sources"] = ["does/not/exist"]
    assert any("existiert nicht" in e for e in validate_registry_data(broken, ROOT))

    broken = copy.deepcopy(base)
    broken["inventory"]["flake"]["count"] = base["inventory"]["flake"]["count"] - 1
    assert any("inventory.flake.count" in e for e in validate_registry_data(broken, ROOT))

    broken = copy.deepcopy(base)
    broken["inventory"]["lawFixtures"][0]["expected"] = "ROT"
    assert any("ERWARTUNG.tsv" in e for e in validate_registry_data(broken, ROOT))

    broken = copy.deepcopy(base)
    del broken["checks"]
    assert any("'checks'" in e for e in validate_registry_data(broken, ROOT))

    try:
        load_registry(ROOT)
    except RegistryError:
        raise AssertionError("echte Registry darf nicht fehlschlagen") from None
    print("OK: Negativfaelle der Registry-Validierung greifen")


def test_cli_read_only() -> None:
    registry = load_registry(ROOT)
    proc = run_cli("check", "--list", "--json")
    assert proc.returncode == 0, proc.stderr
    data = json.loads(proc.stdout)
    assert data["kind"] == "overview"
    assert data["registry"]["checkCount"] == len(registry.checks)

    proc = run_cli("check", "fast", "--list", "--json")
    assert proc.returncode == 0, proc.stderr
    assert json.loads(proc.stdout)["summary"]["total"] == len(registry.profile_members("fast"))

    proc = run_cli("check", "full", "--list", "--json")
    assert proc.returncode == 0, proc.stderr
    assert json.loads(proc.stdout)["summary"]["total"] == len(registry.profile_members("full"))

    proc = run_cli("check", "flake", "--list", "--json")
    assert proc.returncode == 0, proc.stderr
    assert json.loads(proc.stdout)["summary"]["total"] == len(registry.profile_members("flake"))

    proc = run_cli("check", "security", "--list", "--json")
    assert proc.returncode == 0, proc.stderr
    assert json.loads(proc.stdout)["summary"]["total"] > 0

    proc = run_cli("check", "fast")
    assert proc.returncode == 2
    assert "Arbeitspaket 1 ist lesend" in proc.stderr

    proc = run_cli("check", "does-not-exist", "--list")
    assert proc.returncode == 2

    proc = run_cli("check", "--explain", "ratchet.structure")
    assert proc.returncode == 0
    assert "Struktur-Ratsche" in proc.stdout

    wrapper = TOOLS / "medinix"
    assert wrapper.is_file()
    assert os.access(wrapper, os.X_OK)
    assert (TOOLS / "gate" / "registry.json").is_file()
    print("OK: CLI ist ausschliesslich lesend und liefert Text/JSON")



def test_map_counts_derived_from_registry() -> None:
    import map_counts  # noqa: E402

    errors = map_counts.check(ROOT)
    assert errors == [], errors
    print("OK: map.md Verify-Zaehler sind aus der Registry abgeleitet")


def main() -> int:
    test_load_and_inventory()
    test_inventory_matches_sources()
    test_profiles_groups_and_substitution_inventory()
    test_validation_rejects_broken_registry()
    test_cli_read_only()
    test_map_counts_derived_from_registry()
    print("SELFTEST: OK (Gate-Core Arbeitspaket 1)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
