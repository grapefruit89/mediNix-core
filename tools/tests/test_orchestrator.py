#!/usr/bin/env python3
"""Tests fuer tools/orchestrator.py: Entdeckung, Plan, Messung, Fail-closed."""
from __future__ import annotations

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import orchestrator as orch


def make_root(tmp: str) -> Path:
    root = Path(tmp)
    for decade, name, modules in ((51, "access", 2), (52, "security", 1)):
        folder = root / "5-medinix-core" / f"{decade}-{name}"
        folder.mkdir(parents=True)
        for i in range(modules):
            (folder / f"{decade}{i}-modul.nix").write_text("{ }\n")
    (root / "5-medinix-core" / "lib").mkdir()
    return root


class FakeProc:
    def __init__(self, returncode: int, stdout: str = "") -> None:
        self.returncode = returncode
        self.stdout = stdout
        self.stderr = ""


class OrchestratorTest(unittest.TestCase):
    def test_discovery_derives_decades(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            plugins = orch.discover_plugins(make_root(tmp))
            self.assertEqual([p.decade for p in plugins], [51, 52])
            self.assertEqual([p.modules for p in plugins], [2, 1])

    def test_plan_order_deterministic(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            plugins = orch.discover_plugins(make_root(tmp))
            steps = orch.plan(plugins, "full")
            self.assertEqual(
                [s.id for s in steps],
                ["inventory-51", "inventory-52", "eval-stack", "verify-fast"],
            )
            self.assertEqual(steps, orch.plan(plugins, "full"))

    def test_execute_measures_and_stops_on_red(self) -> None:
        calls: list[list[str]] = []

        def runner(argv, **kwargs):
            calls.append(argv)
            return FakeProc(0 if len(calls) == 1 else 1, "x\n")

        steps = [
            orch.Step("a", "core", ("true",)),
            orch.Step("b", "core", ("false",)),
            orch.Step("c", "core", ("true",)),
        ]
        results = orch.execute(steps, runner=runner)
        self.assertEqual([r.id for r in results], ["a", "b"])
        self.assertTrue(all(r.duration_ms >= 0 for r in results))
        data = orch.report([], steps, results)
        self.assertFalse(data["ok"])

    def test_timeout_fail_closed(self) -> None:
        def runner(argv, **kwargs):
            raise subprocess.TimeoutExpired(argv, 1)

        result = orch.run_step(orch.Step("x", "core", ("sleep", "9")), runner=runner)
        self.assertEqual(result.exit, 2)

    def test_report_ok_only_complete(self) -> None:
        steps = [orch.Step("a", "core", ("true",))]
        results = [orch.Result("a", "core", ["true"], 0, 3)]
        self.assertTrue(orch.report([], steps, results)["ok"])
        self.assertFalse(orch.report([], steps, [])["ok"])


if __name__ == "__main__":
    unittest.main()
