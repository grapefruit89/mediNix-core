#!/usr/bin/env python3
"""mediNix Orchestrator: ein Einstieg, Dekaden-Plugins, Eval, Laufzeitmessung.

Kein Daemon, keine neue Schicht: Der Kern entdeckt die Dekaden aus dem
Dateisystem (eine Wahrheit), plant deterministisch Schritte und fuehrt sie
sequenziell mit Zeitmessung aus. Vorhandene Mechanismen bleiben Eigentuemer:
``tools/verify.sh`` prueft, ``nix eval`` evaluiert, der Orchestrator
orchestriert nur und meldet maschinenlesbar.

Aufruf:
    python3 tools/orchestrator.py --dry-run --json
    python3 tools/orchestrator.py --decade 51 --json
    python3 tools/orchestrator.py --mode eval --json

Exit: 0 ok, 2 Schritt rot oder unbekannte Dekade (fail-closed).
"""
from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
import time
from dataclasses import asdict, dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DECADE_RE = re.compile(r"^(5\d)-([a-z0-9-]+)$")
SCHEMA = 1


@dataclass(frozen=True)
class Plugin:
    """Dekaden-Plugin: nur Deklaration, keine eigene Logik-Schicht."""

    decade: int
    name: str
    path: str
    modules: int


@dataclass(frozen=True)
class Step:
    id: str
    plugin: str
    argv: tuple[str, ...]
    timeout_s: int = 600


@dataclass
class Result:
    id: str
    plugin: str
    argv: list[str]
    exit: int
    duration_ms: int
    tail: str = ""


def discover_plugins(root: Path = ROOT) -> list[Plugin]:
    """Dekaden aus dem Dateisystem ableiten, nie handpflegen."""
    base = root / "5-medinix-core"
    plugins: list[Plugin] = []
    if not base.is_dir():
        return plugins
    for child in sorted(base.iterdir()):
        match = DECADE_RE.match(child.name)
        if not child.is_dir() or not match:
            continue
        modules = len(list(child.glob("[0-9][0-9][0-9]-*.nix")))
        plugins.append(
            Plugin(
                decade=int(match.group(1)),
                name=match.group(2),
                path=str(child.relative_to(root)),
                modules=modules,
            )
        )
    return plugins


def plan(plugins: list[Plugin], mode: str) -> list[Step]:
    """Deterministischer Plan: Inventar je Dekade, dann Eval, dann Verify."""
    steps: list[Step] = []
    for plugin in plugins:
        steps.append(
            Step(
                id=f"inventory-{plugin.decade}",
                plugin=f"{plugin.decade}-{plugin.name}",
                argv=(
                    sys.executable,
                    "-c",
                    "import pathlib,sys;"
                    "p=pathlib.Path(sys.argv[1]);"
                    "print(len(list(p.glob('[0-9][0-9][0-9]-*.nix'))))",
                    plugin.path,
                ),
                timeout_s=30,
            )
        )
    if mode in ("eval", "full"):
        steps.append(
            Step(
                id="eval-stack",
                plugin="core",
                argv=(
                    "nix",
                    "eval",
                    "--raw",
                    ".#checks.x86_64-linux.mediNix-stack-eval.drvPath",
                ),
                timeout_s=600,
            )
        )
    if mode in ("verify", "full"):
        steps.append(
            Step(
                id="verify-fast",
                plugin="core",
                argv=("bash", "tools/verify.sh", "--fast"),
                timeout_s=600,
            )
        )
    return steps


def run_step(step: Step, root: Path = ROOT, runner=subprocess.run) -> Result:
    """Einen Schritt mit Laufzeitmessung ausfuehren, fail-closed."""
    start = time.monotonic()
    try:
        proc = runner(
            list(step.argv),
            cwd=root,
            capture_output=True,
            text=True,
            timeout=step.timeout_s,
            check=False,
        )
        exit_code = proc.returncode
        tail = "\n".join((proc.stdout + proc.stderr).splitlines()[-5:])
    except (OSError, subprocess.TimeoutExpired) as exc:
        exit_code = 2
        tail = f"{type(exc).__name__}: {exc}"
    duration_ms = int((time.monotonic() - start) * 1000)
    return Result(
        id=step.id,
        plugin=step.plugin,
        argv=list(step.argv),
        exit=exit_code,
        duration_ms=duration_ms,
        tail=tail,
    )


def execute(steps: list[Step], root: Path = ROOT, runner=subprocess.run) -> list[Result]:
    """Sequenziell und deterministisch; erster roter Schritt stoppt."""
    results: list[Result] = []
    for step in steps:
        result = run_step(step, root=root, runner=runner)
        results.append(result)
        if result.exit != 0:
            break
    return results


def report(plugins: list[Plugin], steps: list[Step], results: list[Result]) -> dict:
    return {
        "schema": SCHEMA,
        "plugins": [asdict(p) for p in plugins],
        "planned": [s.id for s in steps],
        "results": [asdict(r) for r in results],
        "total_ms": sum(r.duration_ms for r in results),
        "ok": bool(results) and all(r.exit == 0 for r in results)
        and len(results) == len(steps),
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--decade", type=int, action="append", default=[])
    parser.add_argument("--mode", choices=("inventory", "eval", "verify", "full"),
                        default="full")
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args(argv)

    plugins = discover_plugins()
    if args.decade:
        known = {p.decade for p in plugins}
        unknown = sorted(set(args.decade) - known)
        if unknown:
            print(f"Unbekannte Dekade: {unknown}", file=sys.stderr)
            return 2
        plugins = [p for p in plugins if p.decade in set(args.decade)]
    if not plugins:
        print("Keine Dekaden gefunden", file=sys.stderr)
        return 2

    steps = plan(plugins, args.mode)
    results = [] if args.dry_run else execute(steps)
    data = report(plugins, steps, results)
    if args.dry_run:
        data["ok"] = True
        data["dry_run"] = True
    if args.json:
        print(json.dumps(data, ensure_ascii=False, sort_keys=True))
    else:
        for plugin in plugins:
            print(f"{plugin.decade}-{plugin.name}: {plugin.modules} Module")
        for result in results:
            state = "OK" if result.exit == 0 else "ROT"
            print(f"{state} {result.id} {result.duration_ms} ms")
        print(f"Gesamt: {data['total_ms']} ms, ok={data['ok']}")
    return 0 if data["ok"] else 2


if __name__ == "__main__":
    raise SystemExit(main())
