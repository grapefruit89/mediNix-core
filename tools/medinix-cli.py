#!/usr/bin/env -S python3 -B
# tool: medinix-cli
# role: gate
# entry: python3 -B tools/medinix-cli.py
"""tools/medinix-cli.py — ein Einstieg fuer Gate, Meta, Audit und Bundle.

Die Pruef-Logik liegt in ``tools/checks/`` (fuenf fachliche Module). Dieses CLI
startet jeden Check als eigenen Prozess (``python3 -B``), damit Exit-Codes und
``sys.exit``-Pfade exakt erhalten bleiben und ein haengender Check nicht den
gesamten Lauf blockiert.

Beispiele:
    python3 -B tools/medinix-cli.py gate
    python3 -B tools/medinix-cli.py gate nixmeta dendritic --json
    python3 -B tools/medinix-cli.py meta check-docs
    python3 -B tools/medinix-cli.py audit --json
    python3 -B tools/medinix-cli.py bundle > /tmp/bundle.txt
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

TOOLS = Path(__file__).resolve().parent
REPO = TOOLS.parent
PYTHON = [sys.executable or "python3", "-B"]

# name -> (Modul unter tools/checks, Argumente)
CHECKS: dict[str, tuple[str, list[str]]] = {
    "nixmeta": ("nixmeta", ["nixmeta"]),
    "dendritic": ("nixmeta", ["dendritic"]),
    "docs": ("graph", ["docs", "check-docs"]),
    "manifest": ("graph", ["manifest"]),
    "adrs": ("graph", ["adrs"]),
    "links": ("graph", ["links"]),
    "banned": ("security", ["banned"]),
    "polling": ("security", ["polling"]),
    "systemd": ("security", ["systemd"]),
    "idioms": ("security", ["idioms", "--p0-only"]),
    "skills": ("governance", ["skills"]),
    "tasks": ("governance", ["tasks"]),
    "sources": ("governance", ["sources"]),
    "corridor": ("security", ["corridor"]),
    "nixmap": ("governance", ["nixmap"]),
    "anchors": ("governance", ["anchors"]),
    "cockpit": ("governance", ["cockpit"]),
}

# Reihenfolge der Gate-Leiter (identisch zu tools/verify.sh, Stufe 3)
ORDER = [
    "nixmeta",
    "dendritic",
    "skills",
    "tasks",
    "adrs",
    "docs",
    "nixmap",
    "manifest",
    "sources",
    "corridor",
    "anchors",
    "banned",
    "polling",
    "systemd",
    "idioms",
    "cockpit",
    "links",
]


def run_check(name: str) -> tuple[int, str]:
    module, args = CHECKS[name]
    path = TOOLS / "checks" / f"{module}.py"
    proc = subprocess.run(
        [*PYTHON, str(path), *args],
        cwd=REPO,
        capture_output=True,
        text=True,
        check=False,
    )
    output = (proc.stdout or "") + (proc.stderr or "")
    return proc.returncode, output.strip()


def run_checks(names: list[str]) -> dict[str, tuple[int, str]]:
    """Fuehrt unabhaengige Checks parallel aus (jeder in einem eigenen Prozess).

    Die Checks lesen nur; Reihenfolge und Ausgabe bleiben deterministisch,
    weil die Ergebnisse anschliessend in `names`-Ordnung ausgegeben werden.
    """
    if not names:
        return {}
    with ThreadPoolExecutor(max_workers=min(8, len(names))) as pool:
        return dict(zip(names, pool.map(run_check, names), strict=True))


def cmd_gate(args: argparse.Namespace) -> int:
    names = args.checks or ORDER
    unknown = [n for n in names if n not in CHECKS]
    if unknown:
        print(f"Unbekannte Checks: {', '.join(unknown)}", file=sys.stderr)
        print(f"Erlaubt: {', '.join(ORDER)}", file=sys.stderr)
        return 2

    results = []
    failed = []
    outcomes = run_checks(names)
    for name in names:
        code, output = outcomes[name]
        ok = code == 0
        results.append({"name": name, "ok": ok, "code": code, "output": output})
        if not ok:
            failed.append(name)
        if not args.json:
            print(f"  {'OK  ' if ok else 'ROT '}  {name}")
            if not ok:
                for line in output.splitlines()[-15:]:
                    print(f"        {line}")

    if args.json:
        print(json.dumps({"ok": not failed, "failed": failed, "checks": results}, indent=2))
    elif failed:
        print(f"Gate ROT: {len(failed)} von {len(results)} Checks: {', '.join(failed)}")
    else:
        print(f"Gate gruen: {len(results)} Checks.")
    return 0 if not failed else 1


def cmd_meta(args: argparse.Namespace) -> int:
    module = TOOLS / "checks" / "graph.py"
    proc = subprocess.run(
        [*PYTHON, str(module), "docs", *args.meta_args], cwd=REPO, check=False
    )
    return proc.returncode


def cmd_audit(args: argparse.Namespace) -> int:
    """Kurzbericht: Gate-Status plus Inventar (Dateien, Caches, Groesse)."""
    results = []
    outcomes = run_checks(ORDER)
    for name in ORDER:
        code, output = outcomes[name]
        results.append({"name": name, "ok": code == 0, "code": code, "output": output})

    py_files = sorted(REPO.glob("tools/**/*.py"))
    nix_files = sorted(REPO.glob("5-medinix-core/**/*.nix"))
    caches = sorted(p for p in REPO.rglob("__pycache__") if ".git" not in p.parts)
    failed = [r["name"] for r in results if not r["ok"]]

    report = {
        "ok": not failed,
        "failed": failed,
        "tools_python": len(py_files),
        "modules": len(nix_files),
        "pycache_dirs": [str(p.relative_to(REPO)) for p in caches],
        "checks": [{"name": r["name"], "ok": r["ok"]} for r in results],
    }
    if args.json:
        print(json.dumps(report, indent=2))
    else:
        print(f"Gate:    {'gruen' if not failed else 'ROT (' + ', '.join(failed) + ')'}")
        print(f"Module:  {len(nix_files)} .nix")
        print(f"Tools:   {len(py_files)} .py")
        print(f"Caches:  {len(caches)} __pycache__")
    return 0 if not failed else 1


def cmd_bundle(args: argparse.Namespace) -> int:
    module = TOOLS / "checks" / "context.py"
    proc = subprocess.run([*PYTHON, str(module), "bundle"], cwd=REPO, check=False)
    return proc.returncode


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="medinix-cli",
        description="mediNix-Werkzeuge: Gate, Meta, Audit, Bundle.",
    )
    sub = parser.add_subparsers(dest="command", required=True)

    p_gate = sub.add_parser("gate", help="Pruef-Leiter (alle oder einzelne Checks)")
    p_gate.add_argument("checks", nargs="*", help="Check-Namen (Default: alle)")
    p_gate.add_argument("--json", action="store_true", help="JSON ausgeben")
    p_gate.set_defaults(func=cmd_gate)

    p_meta = sub.add_parser("meta", help="Metadaten (generate-docs, check-docs, graph, ...)")
    p_meta.add_argument("meta_args", nargs=argparse.REMAINDER)
    p_meta.set_defaults(func=cmd_meta)

    p_audit = sub.add_parser("audit", help="Kurzbericht: Gate plus Inventar")
    p_audit.add_argument("--json", action="store_true", help="JSON ausgeben")
    p_audit.set_defaults(func=cmd_audit)

    p_bundle = sub.add_parser("bundle", help="LLM-Kontextbundle auf stdout")
    p_bundle.set_defaults(func=cmd_bundle)

    return parser


def main(argv=None) -> int:
    args = build_parser().parse_args(argv)
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
