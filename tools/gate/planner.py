#!/usr/bin/env -S python3 -B
# tool: gate-planner
# role: utility
# entry: python3 -B tools/gate/planner.py --list
"""Lesende Prüfplanung für den mediNix-Werkzeugkasten.

Arbeitspaket 1 löst Profile, Gruppen und einzelne Check-IDs gegen die zentrale
Registry auf und gibt den Plan als Text oder JSON aus. Es wird nichts
ausgeführt und keine Baseline verändert.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any

if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from gate.model import CheckSpec, Registry
from gate.registry import RegistryError, load_registry


def selector_kind(registry: Registry, selector: str) -> str | None:
    if selector in registry.profiles:
        return "profile"
    if selector in registry.groups:
        return "group"
    if selector in registry.check_map():
        return "check"
    return None


def select_checks(registry: Registry, selectors: list[str]) -> tuple[list[CheckSpec], list[str]]:
    errors: list[str] = []
    selected_ids: set[str] = set()
    for selector in selectors:
        kind = selector_kind(registry, selector)
        if kind is None:
            errors.append(f"Unbekannter Selektor: '{selector}' (weder Profil, Gruppe noch Check-ID).")
        elif kind == "profile":
            selected_ids |= {check.id for check in registry.profile_members(selector)}
        elif kind == "group":
            selected_ids |= {check.id for check in registry.group_members(selector)}
        else:
            selected_ids.add(selector)
    if errors:
        return [], errors
    return [check for check in registry.checks if check.id in selected_ids], []


def _check_summary(check: CheckSpec) -> dict[str, Any]:
    return {
        "id": check.id,
        "title": check.title,
        "groups": list(check.groups),
        "profiles": list(check.profiles),
        "blocking": check.blocking,
        "legacy": check.legacy,
    }


def _check_detail(check: CheckSpec) -> dict[str, Any]:
    data = _check_summary(check)
    data["description"] = check.description
    data["execution"] = check.execution.as_dict()
    data["sources"] = list(check.sources)
    if check.extra:
        data["inventory"] = check.extra
    return data


def overview_payload(registry: Registry, *, verbose: bool = False) -> dict[str, Any]:
    verify = registry.inventory.get("verify", {})
    profiles: list[dict[str, Any]] = []
    for name, spec in registry.profiles.items():
        entry: dict[str, Any] = {
            "name": name,
            "kind": spec.kind,
            "title": spec.title,
            "description": spec.description,
            "checkCount": len(registry.profile_members(name)),
        }
        if spec.source:
            entry["source"] = spec.source
        if name in ("fast", "eval", "full") and isinstance(verify.get(name), dict):
            entry["verifyJobCount"] = len(verify[name])
        if spec.members:
            entry["members"] = list(spec.members)
        profiles.append(entry)
    groups: list[dict[str, Any]] = []
    for name, spec in registry.groups.items():
        groups.append(
            {
                "name": name,
                "title": spec.title,
                "description": spec.description,
                "checkCount": len(registry.group_members(name)),
            }
        )
    payload: dict[str, Any] = {
        "schemaVersion": 1,
        "kind": "overview",
        "registry": {
            "schemaVersion": registry.schema_version,
            "checkCount": len(registry.checks),
            "profileCount": len(registry.profiles),
            "groupCount": len(registry.groups),
            "flakeCheckCount": registry.inventory.get("flake", {}).get("count"),
            "lawFixtureCount": len(registry.inventory.get("lawFixtures", [])),
        },
        "profiles": profiles,
        "groups": groups,
    }
    if verbose:
        payload["checks"] = [_check_summary(check) for check in registry.checks]
    return payload


def plan_payload(
    registry: Registry, selectors: list[str], checks: list[CheckSpec], *, verbose: bool = False
) -> dict[str, Any]:
    return {
        "schemaVersion": 1,
        "kind": "plan",
        "selectors": [
            {"value": selector, "kind": selector_kind(registry, selector)}
            for selector in selectors
        ],
        "summary": {
            "total": len(checks),
            "blocking": sum(1 for check in checks if check.blocking),
            "nonBlocking": sum(1 for check in checks if not check.blocking),
            "legacy": sum(1 for check in checks if check.legacy),
        },
        "checks": [
            _check_detail(check) if verbose else _check_summary(check) for check in checks
        ],
    }


def explain_payload(registry: Registry, check_id: str) -> dict[str, Any] | None:
    check = registry.check_map().get(check_id)
    if check is None:
        return None
    data = _check_detail(check)
    data["schemaVersion"] = 1
    data["kind"] = "explain"
    return data


def render_overview_text(registry: Registry, *, verbose: bool = False) -> str:
    lines: list[str] = []
    lines.append("mediNix Prüfwerkzeugkasten — Übersicht (Arbeitspaket 1, lesend)")
    lines.append("")
    lines.append("PROFILE")
    for name, spec in registry.profiles.items():
        count = len(registry.profile_members(name))
        suffix = f" [{spec.kind}]" if spec.kind == "union" else ""
        lines.append(f"  {name:<8} {count:>3} Checks  {spec.title}{suffix}")
        if verbose:
            lines.append(f"           {spec.description}")
            if spec.source:
                lines.append(f"           Quelle: {spec.source}")
    lines.append("")
    lines.append("GRUPPEN")
    for name, spec in registry.groups.items():
        count = len(registry.group_members(name))
        lines.append(f"  {name:<13} {count:>3} Checks  {spec.title}")
        if verbose:
            lines.append(f"                {spec.description}")
    lines.append("")
    lines.append(
        f"Gesamt: {len(registry.checks)} Checks · "
        f"{registry.inventory.get('flake', {}).get('count', 0)} Flake-Checks · "
        f"{len(registry.inventory.get('lawFixtures', []))} Gesetzes-Fixtures"
    )
    lines.append("")
    lines.append("BEISPIELE")
    lines.append("  tools/medinix check --list")
    lines.append("  tools/medinix check fast --list")
    lines.append("  tools/medinix check full --list")
    lines.append("  tools/medinix check security --list")
    lines.append("  tools/medinix check --list --verbose")
    lines.append("  tools/medinix check --list --json")
    lines.append("  tools/medinix check --explain ratchet.structure")
    lines.append("")
    lines.append(
        "HINWEIS: Arbeitspaket 1 ist ausschließlich lesend. Die Ausführung der "
        "Prüfungen über `medinix check <profil>` folgt in Arbeitspaket 2."
    )
    return "\n".join(lines)


def render_plan_text(
    registry: Registry, selectors: list[str], checks: list[CheckSpec], *, verbose: bool = False
) -> str:
    label = ", ".join(selectors)
    lines: list[str] = [f"PRÜFPLAN: {label}", ""]
    for check in checks:
        marks: list[str] = []
        if not check.blocking:
            marks.append("nicht blockierend")
        if check.legacy:
            marks.append("legacy")
        marker = f"  ({', '.join(marks)})" if marks else ""
        lines.append(f"  {check.id:<38} {check.title}{marker}")
        if verbose:
            lines.append(f"      {check.description}")
            lines.append(
                f"      Gruppen: {', '.join(check.groups)} · "
                f"Profile: {', '.join(check.profiles)}"
            )
            execution = check.execution
            if execution.kind == "command":
                lines.append(f"      Aufruf: {' '.join(execution.command)}")
            elif execution.kind == "verify-function":
                lines.append(f"      Aufruf: {execution.entry}")
            else:
                lines.append(f"      Flake-Attribut: {execution.attr}")
            if check.sources:
                lines.append(f"      Quellen: {', '.join(check.sources)}")
    lines.append("")
    lines.append(
        f"{len(checks)} Checks · "
        f"{sum(1 for check in checks if check.blocking)} blockierend · "
        f"{sum(1 for check in checks if not check.blocking)} nicht blockierend · "
        f"{sum(1 for check in checks if check.legacy)} legacy"
    )
    return "\n".join(lines)


def render_explain_text(registry: Registry, check_id: str) -> str:
    check = registry.check_map().get(check_id)
    assert check is not None
    lines = [
        f"CHECK: {check.id}",
        f"  Titel:       {check.title}",
        f"  Beschreibung:{' '}{check.description}",
        f"  Gruppen:     {', '.join(check.groups)}",
        f"  Profile:     {', '.join(check.profiles)}",
        f"  Blockierend: {'ja' if check.blocking else 'nein'}",
        f"  Legacy:      {'ja' if check.legacy else 'nein'}",
    ]
    execution = check.execution
    if execution.kind == "command":
        lines.append(f"  Ausführung:  command: {' '.join(execution.command)}")
    elif execution.kind == "verify-function":
        lines.append(f"  Ausführung:  verify-function: {execution.entry}")
    else:
        lines.append(f"  Ausführung:  nix-flake-check: {execution.attr}")
    if check.sources:
        lines.append(f"  Quellen:     {', '.join(check.sources)}")
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Lesende Prüfplanung (Arbeitspaket 1)")
    parser.add_argument("selectors", nargs="*", help="Profil, Gruppe oder Check-ID")
    parser.add_argument("--list", action="store_true", dest="list_only", help="Plan anzeigen")
    parser.add_argument("--json", action="store_true", help="JSON ausgeben")
    parser.add_argument("--verbose", action="store_true", help="Details anzeigen")
    parser.add_argument("--explain", metavar="CHECK_ID", help="Einzelnen Check erklären")
    args = parser.parse_args(argv)
    try:
        registry = load_registry()
    except RegistryError as exc:
        for error in exc.errors:
            print(f"FEHLER: {error}", file=sys.stderr)
        return 2
    if args.explain:
        payload = explain_payload(registry, args.explain)
        if payload is None:
            print(f"Unbekannte Check-ID: {args.explain}", file=sys.stderr)
            return 2
        if args.json:
            print(json.dumps(payload, indent=2, ensure_ascii=False))
        else:
            print(render_explain_text(registry, args.explain))
        return 0
    if not args.list_only:
        print(
            "Arbeitspaket 1 ist lesend: bitte `medinix check --list` verwenden; "
            "die Ausführung folgt in Arbeitspaket 2.",
            file=sys.stderr,
        )
        return 2
    if not args.selectors:
        if args.json:
            print(json.dumps(overview_payload(registry, verbose=args.verbose),
                             indent=2, ensure_ascii=False))
        else:
            print(render_overview_text(registry, verbose=args.verbose))
        return 0
    checks, errors = select_checks(registry, args.selectors)
    if errors:
        for error in errors:
            print(f"FEHLER: {error}", file=sys.stderr)
        return 2
    if args.json:
        print(json.dumps(plan_payload(registry, args.selectors, checks, verbose=args.verbose),
                         indent=2, ensure_ascii=False))
    else:
        print(render_plan_text(registry, args.selectors, checks, verbose=args.verbose))
    return 0


if __name__ == "__main__":
    sys.exit(main())
