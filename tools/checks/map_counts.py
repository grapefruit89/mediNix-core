#!/usr/bin/env python3
"""Leitet die Verify-Zaehler in map.md aus der Registry ab (Issue #175).

Die einzige Quelle ist `tools/gate/registry.json` (inventory.verify):
  fast = Anzahl fast-Jobs
  eval = fast + Anzahl eval-Jobs
  full = Anzahl full-Jobs

`--write` schreibt die abgeleiteten Zahlen in map.md (auf main ausfuehren),
ohne Flag prueft das Gate alle Zaehlerstellen und wird bei Drift rot.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
REGISTRY = ROOT / "tools/gate/registry.json"
MAP = ROOT / "map.md"

PATTERNS = (
    re.compile(r"(--fast`\s+)(\d+)(\s*/\s*`--eval`\s+)(\d+)(\s*/\s*`--full`\s+)(\d+)"),
    re.compile(r"(--fast`\s*\()(\d+)(\)\s*/\s*`--eval`\s*\()(\d+)(\)\s*/\s*`--full`\s*\()(\d+)(\))"),
)


def expected_counts(registry_path: Path = REGISTRY) -> tuple[int, int, int]:
    data = json.loads(registry_path.read_text(encoding="utf-8"))
    inv = data["inventory"]["verify"]
    fast = len(inv["fast"])
    eval_count = fast + len(inv["eval"])
    full = len(inv["full"])
    return fast, eval_count, full


def rewrite(text: str, counts: tuple[int, int, int]) -> tuple[str, int]:
    fast, eval_count, full = (str(x) for x in counts)
    found = 0
    for pattern in PATTERNS:
        def repl(m: re.Match[str]) -> str:
            nonlocal found
            found += 1
            return f"{m.group(1)}{fast}{m.group(3)}{eval_count}{m.group(5)}{full}" + (m.group(7) if m.lastindex and m.lastindex >= 7 else "")
        text = pattern.sub(repl, text)
    return text, found


def check(root: Path = ROOT) -> list[str]:
    counts = expected_counts(root / "tools/gate/registry.json")
    text = (root / "map.md").read_text(encoding="utf-8")
    rewritten, found = rewrite(text, counts)
    errors: list[str] = []
    if found == 0:
        errors.append("map.md: keine Verify-Zaehlerstelle gefunden")
    if rewritten != text:
        errors.append(
            f"map.md Zaehler driften gegen Registry: erwartet fast={counts[0]} eval={counts[1]} full={counts[2]}; "
            "auf main mit `python3 -B tools/checks/map_counts.py --write` regenerieren"
        )
    return errors


def write(root: Path = ROOT) -> tuple[int, int, int, int]:
    counts = expected_counts(root / "tools/gate/registry.json")
    path = root / "map.md"
    text = path.read_text(encoding="utf-8")
    rewritten, found = rewrite(text, counts)
    if found == 0:
        raise SystemExit("FEHLER: keine Verify-Zaehlerstelle in map.md gefunden")
    path.write_text(rewritten, encoding="utf-8")
    return (*counts, found)


def main() -> int:
    if "--write" in sys.argv[1:]:
        fast, eval_count, full, found = write()
        print(f"map.md aktualisiert: fast={fast} eval={eval_count} full={full} ({found} Stellen)")
        return 0
    errors = check()
    if errors:
        for err in errors:
            print(f"FAIL: {err}")
        return 1
    fast, eval_count, full = expected_counts()
    print(f"OK: map.md Zaehler == Registry (fast={fast} eval={eval_count} full={full})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
