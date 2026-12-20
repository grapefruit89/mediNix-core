#!/usr/bin/env -S python3 -B
# tool: gate-registry
# role: gate
# entry: python3 -B tools/gate/registry.py --check
"""Check-Registry des mediNix-Werkzeugkastens laden und validieren.

Die Registry liegt in ``tools/gate/registry.json`` und ist bewusst etwas
anderes als die Service-Registry unter ``5-medinix-core/50-foundation``: Sie
beschreibt, welches Werkzeug wann welche Eigenschaft prüft, nicht wie ein
Dienst aussieht.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path
from typing import Any

if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from gate.model import CheckSpec, Execution, GroupSpec, ProfileSpec, Registry

REGISTRY_REL = "tools/gate/registry.json"
ID_RE = re.compile(r"^[a-z0-9][a-z0-9.-]*$")
ALLOWED_EXECUTION_KINDS = {"command", "verify-function", "nix-flake-check"}
ALLOWED_LAW_STATUS = {"GRUEN", "GELB", "ROT"}
REQUIRED_TOP_LEVEL = ("schemaVersion", "groups", "profiles", "checks", "inventory")


class RegistryError(ValueError):
    """Sammelt alle Validierungsfehler eines Registry-Laufs."""

    def __init__(self, errors: list[str]) -> None:
        super().__init__("\n".join(errors))
        self.errors = errors


def _is_nonempty_str(value: Any) -> bool:
    return isinstance(value, str) and bool(value.strip())


def _require_str(data: dict[str, Any], key: str, where: str, errors: list[str]) -> str:
    value = data.get(key)
    if not _is_nonempty_str(value):
        errors.append(f"{where}: Feld '{key}' muss ein nichtleerer String sein.")
        return ""
    return value


def _require_bool(data: dict[str, Any], key: str, where: str, errors: list[str]) -> bool:
    value = data.get(key)
    if not isinstance(value, bool):
        errors.append(f"{where}: Feld '{key}' muss bool sein.")
        return False
    return value


def _require_str_list(
    data: dict[str, Any],
    key: str,
    where: str,
    errors: list[str],
    *,
    allow_empty: bool = False,
) -> list[str]:
    value = data.get(key)
    if not isinstance(value, list) or any(not _is_nonempty_str(item) for item in value):
        errors.append(f"{where}: Feld '{key}' muss eine Liste nichtleerer Strings sein.")
        return []
    if not value and not allow_empty:
        errors.append(f"{where}: Feld '{key}' darf nicht leer sein.")
        return []
    if len(value) != len(set(value)):
        errors.append(f"{where}: Feld '{key}' enthält Duplikate.")
    return value


def _parse_execution(raw: Any, where: str, errors: list[str]) -> Execution | None:
    if not isinstance(raw, dict):
        errors.append(f"{where}: 'execution' muss ein Objekt sein.")
        return None
    kind = _require_str(raw, "kind", f"{where}.execution", errors)
    if kind not in ALLOWED_EXECUTION_KINDS:
        errors.append(
            f"{where}.execution: unbekannte Art '{kind}' "
            f"(erlaubt: {', '.join(sorted(ALLOWED_EXECUTION_KINDS))})."
        )
        return None
    if kind == "command":
        command = raw.get("command")
        if (
            not isinstance(command, list)
            or not command
            or any(not _is_nonempty_str(part) for part in command)
        ):
            errors.append(f"{where}.execution: 'command' muss eine nichtleere String-Liste sein.")
            return None
        return Execution(kind=kind, command=tuple(command))
    if kind == "verify-function":
        entry = raw.get("entry")
        if not _is_nonempty_str(entry) or ":" not in entry:
            errors.append(f"{where}.execution: 'entry' muss 'datei:funktion' sein.")
            return None
        return Execution(kind=kind, entry=entry)
    attr = raw.get("attr")
    if not _is_nonempty_str(attr) or not attr.startswith("checks.x86_64-linux."):
        errors.append(f"{where}.execution: 'attr' muss mit 'checks.x86_64-linux.' beginnen.")
        return None
    return Execution(kind=kind, attr=attr)


def _resolve_profile_members(
    profiles: dict[str, ProfileSpec], name: str, stack: tuple[str, ...] = ()
) -> list[str]:
    if name in stack:
        raise ValueError("Zyklus: " + " -> ".join((*stack, name)))
    spec = profiles[name]
    if spec.kind == "explicit":
        return []
    members: list[str] = []
    for member in spec.members:
        members.append(member)
        members.extend(_resolve_profile_members(profiles, member, (*stack, name)))
    return members


def validate_registry_data(data: Any, repo_root: Path) -> list[str]:
    """Validiert eine Registry-Struktur gegen das Schema und den Repo-Bestand."""
    errors: list[str] = []
    if not isinstance(data, dict):
        return ["Registry: Wurzel muss ein JSON-Objekt sein."]
    for key in REQUIRED_TOP_LEVEL:
        if key not in data:
            errors.append(f"Registry: Pflichtfeld '{key}' fehlt.")
    if data.get("schemaVersion") != 1:
        errors.append("Registry: 'schemaVersion' muss 1 sein.")
    if errors:
        return errors

    # Gruppen
    groups_raw = data.get("groups")
    groups: dict[str, GroupSpec] = {}
    if not isinstance(groups_raw, dict) or not groups_raw:
        errors.append("Registry: 'groups' muss ein nichtleeres Objekt sein.")
    else:
        for name, raw in groups_raw.items():
            where = f"groups.{name}"
            if not isinstance(raw, dict):
                errors.append(f"{where}: muss ein Objekt sein.")
                continue
            if not ID_RE.match(name):
                errors.append(f"{where}: ungültiger Gruppenname.")
            groups[name] = GroupSpec(
                name=name,
                title=_require_str(raw, "title", where, errors),
                description=_require_str(raw, "description", where, errors),
            )

    # Profile
    profiles_raw = data.get("profiles")
    profiles: dict[str, ProfileSpec] = {}
    direct_profiles: set[str] = set()
    if not isinstance(profiles_raw, dict) or not profiles_raw:
        errors.append("Registry: 'profiles' muss ein nichtleeres Objekt sein.")
    else:
        for name, raw in profiles_raw.items():
            where = f"profiles.{name}"
            if not isinstance(raw, dict):
                errors.append(f"{where}: muss ein Objekt sein.")
                continue
            if not ID_RE.match(name):
                errors.append(f"{where}: ungültiger Profilname.")
            kind = _require_str(raw, "kind", where, errors)
            if kind not in {"explicit", "union"}:
                errors.append(f"{where}: 'kind' muss 'explicit' oder 'union' sein.")
            members_raw = raw.get("members", [])
            if kind == "union":
                members = _require_str_list(raw, "members", where, errors)
            else:
                members = []
                if members_raw not in ([], None):
                    errors.append(f"{where}: explizites Profil darf keine 'members' haben.")
                direct_profiles.add(name)
            profiles[name] = ProfileSpec(
                name=name,
                title=_require_str(raw, "title", where, errors),
                description=_require_str(raw, "description", where, errors),
                kind=kind if kind in {"explicit", "union"} else "explicit",
                members=tuple(members),
                source=raw.get("source") if isinstance(raw.get("source"), str) else None,
            )
        for name, spec in profiles.items():
            for member in spec.members:
                if member not in profiles:
                    errors.append(f"profiles.{name}: unbekanntes Mitglied '{member}'.")
        for name in profiles:
            try:
                _resolve_profile_members(profiles, name)
            except ValueError as exc:
                errors.append(f"profiles.{name}: {exc}")

    # Checks
    checks_raw = data.get("checks")
    checks: list[CheckSpec] = []
    seen_ids: set[str] = set()
    if not isinstance(checks_raw, list) or not checks_raw:
        errors.append("Registry: 'checks' muss eine nichtleere Liste sein.")
        checks_raw = []
    for index, raw in enumerate(checks_raw):
        where = f"checks[{index}]"
        if not isinstance(raw, dict):
            errors.append(f"{where}: muss ein Objekt sein.")
            continue
        check_id = _require_str(raw, "id", where, errors)
        if check_id and not ID_RE.match(check_id):
            errors.append(f"{where}: ungültige Check-ID '{check_id}'.")
        if check_id:
            where = f"check '{check_id}'"
            if check_id in seen_ids:
                errors.append(f"{where}: doppelte Check-ID.")
            seen_ids.add(check_id)

        groups_value = _require_str_list(raw, "groups", where, errors)
        for group in groups_value:
            if group not in groups:
                errors.append(f"{where}: unbekannte Gruppe '{group}'.")
        profiles_value = _require_str_list(raw, "profiles", where, errors)
        for profile in profiles_value:
            if profile not in profiles:
                errors.append(f"{where}: unbekanntes Profil '{profile}'.")
            elif profile not in direct_profiles:
                errors.append(
                    f"{where}: Profil '{profile}' ist ein Vereinigungssprofil und "
                    "darf nicht direkt an einem Check stehen."
                )
        execution = _parse_execution(raw.get("execution"), where, errors)
        if execution is None:
            continue
        sources_value = raw.get("sources", [])
        sources: list[str] = []
        if sources_value:
            if not isinstance(sources_value, list) or any(
                not _is_nonempty_str(item) for item in sources_value
            ):
                errors.append(f"{where}: 'sources' muss eine String-Liste sein.")
            else:
                for source in sources_value:
                    candidate = (repo_root / source).resolve()
                    try:
                        candidate.relative_to(repo_root.resolve())
                    except ValueError:
                        errors.append(f"{where}: Quelle '{source}' verlässt das Repository.")
                        continue
                    if not candidate.exists():
                        errors.append(f"{where}: Quelle '{source}' existiert nicht.")
                    sources.append(source)
        checks.append(
            CheckSpec(
                id=check_id,
                title=_require_str(raw, "title", where, errors),
                description=_require_str(raw, "description", where, errors),
                groups=tuple(groups_value),
                profiles=tuple(profiles_value),
                blocking=_require_bool(raw, "blocking", where, errors),
                legacy=_require_bool(raw, "legacy", where, errors),
                execution=execution,
                sources=tuple(sources),
                extra={k: v for k, v in raw.items() if k not in {
                    "id", "title", "description", "groups", "profiles",
                    "blocking", "legacy", "execution", "sources",
                }},
            )
        )

    # Jede definierte Gruppe sollte mindestens einen Check tragen.
    if checks:
        used_groups = {group for check in checks for group in check.groups}
        for group in sorted(groups):
            if group not in used_groups:
                errors.append(f"groups.{group}: wird von keinem Check verwendet.")

    # Inventar
    inventory = data.get("inventory")
    if not isinstance(inventory, dict):
        errors.append("Registry: 'inventory' muss ein Objekt sein.")
        inventory = {}
    by_id = {check.id: check for check in checks}
    verify = inventory.get("verify")
    if not isinstance(verify, dict):
        errors.append("inventory.verify: muss ein Objekt sein.")
    else:
        for profile_name in ("fast", "eval", "full"):
            jobs = verify.get(profile_name)
            if not isinstance(jobs, dict) or not jobs:
                errors.append(f"inventory.verify.{profile_name}: nichtleeres Objekt erwartet.")
                continue
            for job, ids in jobs.items():
                if not isinstance(ids, list) or not ids or any(
                    not _is_nonempty_str(item) for item in ids
                ):
                    errors.append(
                        f"inventory.verify.{profile_name}.{job}: nichtleere ID-Liste erwartet."
                    )
                    continue
                for check_id in ids:
                    if check_id not in by_id:
                        errors.append(
                            f"inventory.verify.{profile_name}.{job}: unbekannte Check-ID '{check_id}'."
                        )
                    elif profile_name not in by_id[check_id].profiles:
                        errors.append(
                            f"inventory.verify.{profile_name}.{job}: Check '{check_id}' "
                            f"fehlt im Profil '{profile_name}'."
                        )
        secrets_only = verify.get("secretsOnly")
        if not isinstance(secrets_only, list) or not secrets_only:
            errors.append("inventory.verify.secretsOnly: nichtleere ID-Liste erwartet.")
        else:
            for check_id in secrets_only:
                if check_id not in by_id:
                    errors.append(
                        f"inventory.verify.secretsOnly: unbekannte Check-ID '{check_id}'."
                    )

    cli_gate = inventory.get("cliGate")
    if not isinstance(cli_gate, dict) or not cli_gate:
        errors.append("inventory.cliGate: nichtleeres Objekt erwartet.")
    else:
        for name, value in cli_gate.items():
            ids = value if isinstance(value, list) else [value]
            for check_id in ids:
                if not isinstance(check_id, str) or check_id not in by_id:
                    errors.append(
                        f"inventory.cliGate.{name}: unbekannte Check-ID '{check_id}'."
                    )

    flake = inventory.get("flake")
    flake_checks = [check for check in checks if check.execution.kind == "nix-flake-check"]
    if not isinstance(flake, dict):
        errors.append("inventory.flake: muss ein Objekt sein.")
    else:
        discovered = _require_str(flake, "discoveredFrom", "inventory.flake", errors)
        if discovered and not (repo_root / discovered).is_file():
            errors.append(f"inventory.flake.discoveredFrom: '{discovered}' existiert nicht.")
        if flake.get("count") != len(flake_checks):
            errors.append(
                f"inventory.flake.count: erwartet {len(flake_checks)} Flake-Check-Einträge, "
                f"Registry nennt {flake.get('count')}."
            )
        negative_count = 0
        for check in flake_checks:
            flake_name = check.extra.get("flakeName")
            if not _is_nonempty_str(flake_name):
                errors.append(f"check '{check.id}': 'flakeName' fehlt.")
            elif check.execution.attr != f"checks.x86_64-linux.{flake_name}":
                errors.append(
                    f"check '{check.id}': attr passt nicht zu flakeName '{flake_name}'."
                )
            elif flake_name.startswith("mediNix-negative-"):
                negative_count += 1
        if "negativeCount" in flake and flake.get("negativeCount") != negative_count:
            errors.append(
                f"inventory.flake.negativeCount: erwartet {negative_count}, "
                f"Registry nennt {flake.get('negativeCount')}."
            )

    law_fixtures = inventory.get("lawFixtures")
    if not isinstance(law_fixtures, list) or not law_fixtures:
        errors.append("inventory.lawFixtures: nichtleere Liste erwartet.")
    else:
        tsv_path = repo_root / "tools/gesetz/ratschen/ERWARTUNG.tsv"
        expected_rows: list[tuple[str, str, str]] = []
        if not tsv_path.is_file():
            errors.append("inventory.lawFixtures: tools/gesetz/ratschen/ERWARTUNG.tsv fehlt.")
        else:
            for line in tsv_path.read_text(encoding="utf-8").splitlines():
                if not line.strip() or line.startswith("#"):
                    continue
                parts = line.split("\t")
                if len(parts) == 3:
                    expected_rows.append((parts[0], parts[1], parts[2]))
        actual_rows: list[tuple[str, str, str]] = []
        for index, raw in enumerate(law_fixtures):
            where = f"inventory.lawFixtures[{index}]"
            if not isinstance(raw, dict):
                errors.append(f"{where}: Objekt erwartet.")
                continue
            fixture = _require_str(raw, "fixture", where, errors)
            article = _require_str(raw, "article", where, errors)
            expected = _require_str(raw, "expected", where, errors)
            if expected and expected not in ALLOWED_LAW_STATUS:
                errors.append(f"{where}: ungültiger Erwartungswert '{expected}'.")
            fixture_path = repo_root / "tools/gesetz/ratschen" / fixture
            if fixture and not fixture_path.is_file():
                errors.append(f"{where}: Fixture-Datei '{fixture}' existiert nicht.")
            actual_rows.append((fixture, article, expected))
        if expected_rows and actual_rows != expected_rows:
            errors.append(
                "inventory.lawFixtures: Einträge stimmen nicht mit "
                "tools/gesetz/ratschen/ERWARTUNG.tsv überein."
            )

    workflows = inventory.get("workflows", [])
    if not isinstance(workflows, list):
        errors.append("inventory.workflows: Liste erwartet.")
    else:
        for index, raw in enumerate(workflows):
            where = f"inventory.workflows[{index}]"
            if not isinstance(raw, dict):
                errors.append(f"{where}: Objekt erwartet.")
                continue
            file_name = _require_str(raw, "file", where, errors)
            if file_name and not (repo_root / file_name).is_file():
                errors.append(f"{where}: Workflow-Datei '{file_name}' existiert nicht.")
            ids = raw.get("checks", [])
            if not isinstance(ids, list):
                errors.append(f"{where}: 'checks' muss eine Liste sein.")
            else:
                for check_id in ids:
                    if check_id not in by_id:
                        errors.append(f"{where}: unbekannte Check-ID '{check_id}'.")

    return errors


def load_registry(repo_root: Path | None = None) -> Registry:
    root = (repo_root or Path(__file__).resolve().parents[2]).resolve()
    path = root / REGISTRY_REL
    if not path.is_file():
        raise RegistryError([f"Registry fehlt: {REGISTRY_REL}"])
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        raise RegistryError([f"Registry-JSON ungültig: {exc}"]) from exc
    errors = validate_registry_data(data, root)
    if errors:
        raise RegistryError(errors)

    groups = {
        name: GroupSpec(name=name, title=raw["title"], description=raw["description"])
        for name, raw in data["groups"].items()
    }
    profiles = {
        name: ProfileSpec(
            name=name,
            title=raw["title"],
            description=raw["description"],
            kind=raw["kind"],
            members=tuple(raw.get("members", [])),
            source=raw.get("source"),
        )
        for name, raw in data["profiles"].items()
    }
    checks: list[CheckSpec] = []
    for raw in data["checks"]:
        check_id = raw["id"]
        execution = _parse_execution(raw["execution"], f"check '{check_id}'", [])
        assert execution is not None
        checks.append(
            CheckSpec(
                id=check_id,
                title=raw["title"],
                description=raw["description"],
                groups=tuple(raw["groups"]),
                profiles=tuple(raw["profiles"]),
                blocking=raw["blocking"],
                legacy=raw["legacy"],
                execution=execution,
                sources=tuple(raw.get("sources", [])),
                extra={
                    key: value
                    for key, value in raw.items()
                    if key not in {
                        "id", "title", "description", "groups", "profiles",
                        "blocking", "legacy", "execution", "sources",
                    }
                },
            )
        )
    return Registry(
        schema_version=data["schemaVersion"],
        groups=groups,
        profiles=profiles,
        checks=tuple(checks),
        inventory=data["inventory"],
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Check-Registry validieren")
    parser.add_argument("--check", action="store_true", help="Registry prüfen (Standard)")
    parser.add_argument("--json", action="store_true", help="Kurzbericht als JSON")
    args = parser.parse_args(argv)
    try:
        registry = load_registry()
    except RegistryError as exc:
        for error in exc.errors:
            print(f"FEHLER: {error}", file=sys.stderr)
        return 1
    if args.json:
        print(
            json.dumps(
                {
                    "ok": True,
                    "checks": len(registry.checks),
                    "groups": len(registry.groups),
                    "profiles": sorted(registry.profiles),
                },
                indent=2,
                ensure_ascii=False,
            )
        )
    else:
        print(
            f"OK: Registry validiert ({len(registry.checks)} Checks, "
            f"{len(registry.groups)} Gruppen, {len(registry.profiles)} Profile)."
        )
    return 0


if __name__ == "__main__":
    sys.exit(main())
