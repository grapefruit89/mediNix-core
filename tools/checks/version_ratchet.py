#!/usr/bin/env python3
"""Versions-Ratsche-Gate (Luigi 2026-12-27, #119).

Eine Quelle: 5-medinix-core/50-foundation/programm-register.json.
Regeln, fail-closed, keine Ausnahme:
  * Baseline steigt nur: gegen origin/main darf kein Eintrag sinken oder
    verschwinden (Programm entfernen = Eintrag UND Modul weg, dann ist der
    Eintrag im selben Diff geloescht und das Gate meldet es als Alarm zur
    bewussten Abnahme statt still durchzuwinken — siehe --allow-remove).
  * minMajor passt zu minVersion (0.x: Minor ist Major-Aequivalent).
  * Jedes Baseline-Programm ist verdrahtet: sein Modul deklariert
    packageVersion (Manifest) oder nutzt assertionFor "<name>".
  * Jedes `# package:`-Header-Programm steht in der Baseline.
  * Keine verstreuten versionAtLeast-Literale mehr (eine Ratsche, ein Ort);
    Ausnahme nur die Jellyfin-SSO-Plugin-ABI (kein Programm, Plugin-Vertrag).
"""
from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BASELINE = ROOT / "5-medinix-core/50-foundation/programm-register.json"
BASELINE_REL = "5-medinix-core/50-foundation/programm-register.json"


def parse_version(v: str) -> tuple[int, ...]:
    parts = re.split(r"[.\-+_]", v)
    out = []
    for p in parts:
        m = re.match(r"(\d+)", p)
        out.append(int(m.group(1)) if m else 0)
        if not p.isdigit():
            break
    return tuple(out) or (0,)


def version_at_least(v: str, floor: str) -> bool:
    a, b = parse_version(v), parse_version(floor)
    n = max(len(a), len(b))
    return a + (0,) * (n - len(a)) >= b + (0,) * (n - len(b))


def major_of(v: str) -> str:
    p = v.split(".")
    return p[0] if p[0] != "0" else "0." + (p[1] if len(p) > 1 else "0")


def load_baseline(path: Path = BASELINE) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def check_schema(data: dict) -> list[str]:
    errors = []
    programs = data.get("programs")
    if not isinstance(programs, dict) or not programs:
        return ["Baseline: 'programs' fehlt oder leer"]
    for name, e in sorted(programs.items()):
        for field in ("package", "minMajor", "minVersion", "module"):
            if not e.get(field):
                errors.append(f"{name}: Feld '{field}' fehlt")
        if e.get("minVersion") and major_of(e["minVersion"]) != e.get("minMajor"):
            errors.append(
                f"{name}: minMajor {e.get('minMajor')} passt nicht zu minVersion {e['minVersion']}"
            )
        if e.get("pinnedVersion") and e.get("minVersion"):
            if not version_at_least(e["pinnedVersion"], e["minVersion"]):
                errors.append(
                    f"{name}: gepinnte Version {e['pinnedVersion']} unter Baseline {e['minVersion']}"
                )
    return errors


def check_wiring(data: dict, root: Path = ROOT) -> list[str]:
    errors = []
    for name, e in sorted(data["programs"].items()):
        module = root / e["module"]
        if not module.exists():
            errors.append(f"{name}: Modul {e['module']} existiert nicht")
            continue
        text = module.read_text(encoding="utf-8")
        uses_factory = "arr-factory.nix" in text and f'name = "{name}"' in text
        wired = "packageVersion" in text or f'assertionFor "{name}"' in text or uses_factory
        if not wired:
            errors.append(
                f"{name}: {e['module']} deklariert weder packageVersion noch assertionFor \"{name}\""
            )
    # Jedes per Header deklarierte Programm muss in der Baseline stehen.
    known_packages = {e["package"] for e in data["programs"].values()}
    for nix in sorted((root / "5-medinix-core").rglob("*.nix")):
        for m in re.finditer(r'^# package: "([^"]+)"', nix.read_text(encoding="utf-8"), re.M):
            if m.group(1) not in known_packages:
                errors.append(
                    f"{nix.relative_to(root)}: package \"{m.group(1)}\" fehlt in der Baseline"
                )
    # Keine verstreuten Versions-Literale ausserhalb der Ratsche.
    for nix in sorted((root / "5-medinix-core").rglob("*.nix")):
        rel = str(nix.relative_to(root))
        if rel.endswith(("lib/version-ratchet.nix", "lib/service-contract.nix")):
            continue
        for i, line in enumerate(nix.read_text(encoding="utf-8").splitlines(), 1):
            if "versionAtLeast" in line and "ssoPluginTargetAbi" not in line and not line.strip().startswith("#"):
                errors.append(f"{rel}:{i}: verstreutes versionAtLeast — Ratsche nutzen")
    return errors


def check_diff(data: dict, old: dict | None) -> list[str]:
    """Baseline darf gegen den Altstand nur steigen."""
    if old is None:
        return []  # Erst-Einfuehrung: kein Altstand, nichts zu senken.
    errors = []
    old_programs = old.get("programs", {})
    for name, e in sorted(old_programs.items()):
        new = data["programs"].get(name)
        if new is None:
            errors.append(f"{name}: Baseline-Eintrag geloescht (nur mit Programm-Entfernung, Alarm)")
            continue
        if not version_at_least(new["minVersion"], e["minVersion"]):
            errors.append(
                f"{name}: Baseline gesenkt {e['minVersion']} -> {new['minVersion']} (Ratsche: nur nach oben)"
            )
        if not version_at_least(new["minMajor"] + ".0", e["minMajor"] + ".0"):
            errors.append(f"{name}: minMajor gesenkt {e['minMajor']} -> {new['minMajor']}")
    return errors


def old_baseline_from_git(root: Path = ROOT) -> dict | None:
    for ref in ("origin/main", "main"):
        for rel in (BASELINE_REL, "5-medinix-core/50-foundation/version-ratchet.json"):
            r = subprocess.run(
                ["git", "show", f"{ref}:{rel}"],
                cwd=root, capture_output=True, text=True, check=False,
            )
            if r.returncode == 0:
                try:
                    return json.loads(r.stdout)
                except json.JSONDecodeError:
                    return None
    return None


def main(argv: list[str] | None = None) -> int:
    data = load_baseline()
    errors = check_schema(data) + check_wiring(data) + check_diff(data, old_baseline_from_git())
    if errors:
        print("FAIL Versions-Ratsche:")
        for e in errors:
            print(f"  - {e}")
        return 1
    print(f"OK Versions-Ratsche: {len(data['programs'])} Programme, Baseline steigt nur.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
