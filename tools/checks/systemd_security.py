#!/usr/bin/env python3
# tool: systemd_security
# role: ratchet
# entry: python3 tools/checks/systemd_security.py
"""Systemd-Sicherheits-Ratsche fuer die NixOS-Auswertung mediNix-stack-eval.

Evaluiert mediNix-stack-eval inklusive VictoriaLogs/VictoriaMetrics,
Node-Exporter und Journal-Upload, schreibt alle .service-Units in ein
temporaeres Verzeichnis und bewertet sie einmalig mit
`systemd-analyze security --offline=yes --no-pager --no-legend`
(Overall exposure level).
`check` ist strikt read-only; nur `init` schreibt die Baseline.
"""

from __future__ import annotations

import argparse
import contextlib
import io
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

TARGET = "mediNix-stack-eval"
FORMAT = 1
TOLERANCE = 0.1001
NEW_UNIT_LIMIT = 6.0
BASELINE_NAME = "systemd-security-baseline.json"


def extract_binding(source: str, name: str) -> str:
    """Extrahiert den RHS-Ausdruck einer Top-Level-Zuweisung aus flake.nix."""
    m = re.search(r"(?m)^\s*" + re.escape(name) + r"\s*=\s*", source)
    if not m:
        raise RuntimeError(f"Binding {name!r} nicht in flake.nix gefunden")
    start = m.end()
    i = start
    n = len(source)
    stack: list[str] = []
    pairs = {")": "(", "]": "[", "}": "{"}
    while i < n:
        c = source[i]
        if c == "#":
            j = source.find("\n", i)
            i = n if j == -1 else j + 1
            continue
        if c == "/" and i + 1 < n and source[i + 1] == "*":
            j = source.find("*/", i + 2)
            i = n if j == -1 else j + 2
            continue
        if c == '"':
            i += 1
            while i < n:
                if source[i] == "\\":
                    i += 2
                elif source[i] == '"':
                    i += 1
                    break
                else:
                    i += 1
            continue
        if c in "[{(":
            stack.append(c)
        elif c in "]})":
            if not stack or stack[-1] != pairs[c]:
                raise RuntimeError(f"Unbalancierte Klammer beim Extrahieren von {name!r}")
            stack.pop()
            if not stack:
                return source[start : i + 1]
        elif c == ";" and not stack:
            return source[start:i].strip()
        i += 1
    raise RuntimeError(f"Ende des Bindings {name!r} nicht gefunden")


NIX_EXPR_TEMPLATE = r'''let
  flake = builtins.getFlake ("path:" + @@ROOT@@);
  nixpkgs = flake.inputs.nixpkgs;
  lib = nixpkgs.lib or nixpkgs.outputs.lib;
  self = flake;
  system = builtins.currentSystem;
  testHostAccess = @@TESTHOST@@;
  baseModules = @@BASE@@;
  stackConfig = @@STACK@@;
  extra = {
    medinix.victoria.enable = true;
    medinix.observability.nodeExporter.enable = true;
    medinix.observability.journalUpload = {
      enable = true;
      url = "http://127.0.0.1:9428/insert/journald";
    };
  };
  evaluated = lib.nixosSystem {
    inherit system;
    modules = (baseModules stackConfig) ++ [ extra ];
  };
  cfg = evaluated.config;
  units = cfg.systemd.units;
  names = builtins.filter (n:
    let
      u = units.${n};
      text = u.text or null;
    in
      (builtins.match ".*@\\..*" n == null)
      && builtins.isString text
      && builtins.stringLength text > 0
  ) (builtins.attrNames units);
in
builtins.listToAttrs (map (n: { name = n; value = units.${n}.text; }) names)
'''


def predicate_for(exposure: float) -> str:
    if exposure < 1.0:
        return "SAFE"
    if exposure < 3.0:
        return "OK"
    if exposure < 5.0:
        return "MEDIOCRE"
    if exposure < 7.0:
        return "EXPOSED"
    return "UNSAFE"


def _resolve_unit_name(key: str, known_names: set[str], name_basename: dict[str, str]) -> str:
    candidate = Path(str(key)).name if key else ""
    if candidate in known_names:
        return candidate
    if candidate in name_basename:
        return name_basename[candidate]
    return candidate or str(key)


def parse_security_json(raw: str, known_names: set[str], name_basename: dict[str, str]) -> dict:
    """Parst Summary-JSON; systemd 259 --offline=yes --json=short liefert nur
    verkettete Detail-Arrays ohne Gesamt-Score (fuer Einzel-Checks ungeeignet)."""
    decoder = json.JSONDecoder()
    docs: list = []
    i = 0
    n = len(raw)
    while i < n:
        while i < n and raw[i].isspace():
            i += 1
        if i >= n:
            break
        obj, i = decoder.raw_decode(raw, i)
        docs.append(obj)
    entries: dict[str, dict] = {}

    def is_detail(node) -> bool:
        return isinstance(node, dict) and "set" in node and "json_field" in node

    def add(key: str, val: dict) -> None:
        if is_detail(val) or "exposure" not in val:
            return
        try:
            exposure = float(val["exposure"])
        except (TypeError, ValueError):
            return
        predicate = val.get("predicate")
        if not isinstance(predicate, str) or not predicate:
            predicate = predicate_for(exposure)
        entries[_resolve_unit_name(key, known_names, name_basename)] = {
            "exposure": exposure,
            "predicate": predicate,
        }

    def walk(node) -> None:
        if isinstance(node, dict):
            if "exposure" in node and not is_detail(node):
                key = (
                    node.get("unit")
                    or node.get("name")
                    or node.get("path")
                    or node.get("id")
                    or ""
                )
                add(str(key), node)
                return
            for k, v in node.items():
                if isinstance(v, dict) and "exposure" in v and not is_detail(v):
                    add(str(k), v)
                else:
                    walk(v)
        elif isinstance(node, list):
            if node and all(is_detail(item) for item in node):
                return
            for item in node:
                if isinstance(item, dict) and "exposure" in item and not is_detail(item):
                    key = (
                        item.get("unit")
                        or item.get("name")
                        or item.get("path")
                        or item.get("id")
                        or ""
                    )
                    add(str(key), item)
                else:
                    walk(item)

    for doc in docs:
        walk(doc)
    return entries


OVERALL_EXPOSURE_RE = re.compile(
    r"Overall exposure level for\s+(.+?):\s+([0-9]+(?:\.[0-9]+)?)\s+([A-Za-z_-]+)"
)


def parse_security_text(raw: str, known_names: set[str], name_basename: dict[str, str]) -> dict:
    """Extrahiert die exakten systemd-Summary-Zeilen:
    `Overall exposure level for <unit>: <score> <PREDICATE>`."""
    entries: dict[str, dict] = {}
    for m in OVERALL_EXPOSURE_RE.finditer(raw):
        name = _resolve_unit_name(m.group(1).strip(), known_names, name_basename)
        entries[name] = {
            "exposure": float(m.group(2)),
            "predicate": m.group(3),
        }
    return entries


def eval_units(repo_root: Path) -> dict:
    flake_src = (repo_root / "flake.nix").read_text(encoding="utf-8")
    testhost = extract_binding(flake_src, "testHostAccess")
    base = extract_binding(flake_src, "baseModules")
    stack = extract_binding(flake_src, "stackConfig")
    expr = (
        NIX_EXPR_TEMPLATE.replace("@@ROOT@@", json.dumps(str(repo_root)))
        .replace("@@TESTHOST@@", testhost)
        .replace("@@BASE@@", base)
        .replace("@@STACK@@", stack)
    )
    proc = subprocess.run(
        [
            "nix",
            "eval",
            "--impure",
            "--json",
            "--extra-experimental-features",
            "nix-command flakes",
            "--expr",
            expr,
        ],
        cwd=str(repo_root),
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        sys.stderr.write(proc.stderr)
        raise RuntimeError(f"nix eval fehlgeschlagen (Exit {proc.returncode})")

    units = json.loads(proc.stdout)
    if not isinstance(units, dict):
        raise RuntimeError("nix eval lieferte kein Unit-Objekt")
    return units


def extract_service_paths(units: dict, td: str) -> tuple[list[str], dict[str, str]]:
    paths: list[str] = []
    name_basename: dict[str, str] = {}
    for name in sorted(units):
        text = units[name]
        if "@." in name:
            continue
        if not isinstance(text, str) or not text:
            continue
        base_name = Path(name).name
        if not base_name.endswith(".service"):
            continue
        if not re.search(
            r"(?m)^\s*(ExecStart|ExecStop|SuccessAction)\s*=", text
        ):
            continue
        p = Path(td) / base_name
        p.write_text(text, encoding="utf-8")
        paths.append(str(p))
        name_basename[base_name] = name
    if not paths:
        raise RuntimeError("Keine .service-Units aus mediNix-stack-eval extrahiert")
    return paths, name_basename


def evaluate_live(repo_root: Path) -> dict:
    units = eval_units(repo_root)

    with tempfile.TemporaryDirectory(prefix="medinix-systemd-security-") as td:
        paths, name_basename = extract_service_paths(units, td)

        env = dict(os.environ)
        env["LC_ALL"] = "C"
        sproc = subprocess.run(
            [
                "systemd-analyze",
                "security",
                "--offline=yes",
                "--no-pager",
                "--no-legend",
                *paths,
            ],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            check=False,
            env=env,
        )
        if sproc.returncode != 0:
            sys.stderr.write(sproc.stderr)
            raise RuntimeError(
                f"systemd-analyze security fehlgeschlagen (Exit {sproc.returncode})"
            )
        entries = parse_security_text(sproc.stdout, set(units.keys()), name_basename)
        if not entries:
            raise RuntimeError("systemd-analyze security lieferte keine auswertbaren Scores")
    return entries


def make_baseline(entries: dict) -> dict:
    return {
        "format": FORMAT,
        "target": TARGET,
        "units": {name: entries[name] for name in sorted(entries)},
    }


def load_baseline(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def write_baseline(path: Path, baseline: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        json.dumps(baseline, indent=2, ensure_ascii=False, sort_keys=False) + "\n",
        encoding="utf-8",
    )


def render_table(entries: dict) -> str:
    lines = ["| Unit | Score (0–10) | Bewertung |", "| :--- | ---: | :--- |"]
    for name in sorted(entries, key=lambda n: (-float(entries[n]["exposure"]), n)):
        unit = entries[name]
        lines.append(f"| {name} | {float(unit['exposure']):.1f} | {unit['predicate']} |")
    return "\n".join(lines)


def compute_drift(baseline_units: dict, live_units: dict) -> dict:
    regressions: list[tuple] = []
    improvements: list[tuple] = []
    new_units: list[tuple] = []
    removed: list[tuple] = []
    for name in sorted(live_units):
        live = live_units[name]
        if name not in baseline_units:
            new_units.append((name, live))
            continue
        base_unit = baseline_units[name]
        delta = float(live["exposure"]) - float(base_unit["exposure"])
        if delta > TOLERANCE:
            regressions.append((name, base_unit, live, delta))
        elif -delta > TOLERANCE:
            improvements.append((name, base_unit, live, -delta))
    for name in sorted(set(baseline_units) - set(live_units)):
        removed.append((name, baseline_units[name]))
    over_limit = [
        (name, unit) for name, unit in new_units if float(unit["exposure"]) > NEW_UNIT_LIMIT
    ]
    return {
        "regressions": regressions,
        "improvements": improvements,
        "new_units": new_units,
        "over_limit": over_limit,
        "removed": removed,
    }


def cmd_init(root: Path, live: dict | None = None) -> int:
    if live is None:
        live = evaluate_live(root)
    baseline_path = root / "tools" / "checks" / BASELINE_NAME
    write_baseline(baseline_path, make_baseline(live))
    print(f"INIT: Baseline geschrieben: {baseline_path} ({len(live)} Units).")
    print()
    print(render_table(live))
    return 0


def cmd_check(root: Path, live: dict | None = None, show_table: bool = False) -> int:
    baseline_path = root / "tools" / "checks" / BASELINE_NAME
    if not baseline_path.exists():
        print(f"FEHLER: Baseline fehlt: {baseline_path}")
        return 1
    baseline = load_baseline(baseline_path)
    baseline_units = baseline.get("units", {})
    if live is None:
        live = evaluate_live(root)
    drift = compute_drift(baseline_units, live)

    if drift["regressions"] or drift["over_limit"]:
        print("ROT: systemd-analyze security hat sich verschlechtert.")
        for name, base_unit, live_unit, delta in drift["regressions"]:
            print(
                f"  - {name}: {float(base_unit['exposure']):.1f} -> "
                f"{float(live_unit['exposure']):.1f} (+{delta:.2f})"
            )
        for name, unit in drift["over_limit"]:
            print(
                f"  - NEU {name}: {float(unit['exposure']):.1f} "
                f"(> {NEW_UNIT_LIMIT:.1f}, {unit['predicate']})"
            )
        if show_table:
            print()
            print(render_table(live))
        return 1

    print(
        f"GRUEN: systemd-analyze security ohne Verschlechterung "
        f"({len(live)} Units, Toleranz {TOLERANCE})."
    )
    for name, base_unit, live_unit, gain in drift["improvements"]:
        print(
            f"  HINWEIS Verbesserung {name}: {float(base_unit['exposure']):.1f} -> "
            f"{float(live_unit['exposure']):.1f} (-{gain:.2f})"
        )
    for name, unit in drift["new_units"]:
        if float(unit["exposure"]) <= NEW_UNIT_LIMIT:
            print(
                f"  HINWEIS neue Unit {name}: {float(unit['exposure']):.1f} "
                f"(<= {NEW_UNIT_LIMIT:.1f})"
            )
    for name, base_unit in drift["removed"]:
        print(
            f"  HINWEIS Unit entfernt {name}: "
            f"{float(base_unit['exposure']):.1f}"
        )
    if show_table:
        print()
        print(render_table(live))
    return 0


def selftest() -> int:
    base = {
        "a.service": {"exposure": 5.0, "predicate": "MEDIOCRE"},
        "b.service": {"exposure": 2.0, "predicate": "OK"},
    }
    same = {
        "a.service": {"exposure": 5.0, "predicate": "MEDIOCRE"},
        "b.service": {"exposure": 2.0, "predicate": "OK"},
    }
    d = compute_drift(base, same)
    assert not d["regressions"] and not d["improvements"] and not d["over_limit"]

    within = {
        "a.service": {"exposure": 5.05, "predicate": "MEDIOCRE"},
        "b.service": {"exposure": 1.95, "predicate": "OK"},
    }
    d = compute_drift(base, within)
    assert not d["regressions"] and not d["improvements"], "Toleranz 0.1001 muss greifen"

    worse = {
        "a.service": {"exposure": 5.2, "predicate": "MEDIOCRE"},
        "b.service": {"exposure": 2.0, "predicate": "OK"},
    }
    d = compute_drift(base, worse)
    assert len(d["regressions"]) == 1 and d["regressions"][0][0] == "a.service"

    better = {
        "a.service": {"exposure": 4.5, "predicate": "MEDIOCRE"},
        "b.service": {"exposure": 2.0, "predicate": "OK"},
    }
    d = compute_drift(base, better)
    assert not d["regressions"] and len(d["improvements"]) == 1
    assert d["improvements"][0][0] == "a.service"

    new_ok = {
        "a.service": {"exposure": 5.0, "predicate": "MEDIOCRE"},
        "b.service": {"exposure": 2.0, "predicate": "OK"},
        "c.service": {"exposure": 6.0, "predicate": "EXPOSED"},
    }
    d = compute_drift(base, new_ok)
    assert len(d["new_units"]) == 1 and not d["over_limit"], "6.0 ist noch nicht > 6.0"

    new_bad = {
        "a.service": {"exposure": 5.0, "predicate": "MEDIOCRE"},
        "b.service": {"exposure": 2.0, "predicate": "OK"},
        "c.service": {"exposure": 6.3, "predicate": "EXPOSED"},
    }
    d = compute_drift(base, new_bad)
    assert len(d["over_limit"]) == 1 and d["over_limit"][0][0] == "c.service"

    raw = json.dumps({
        "a.service": {"exposure": 4.2, "predicate": "MEDIOCRE"},
        "units": {"b.service": {"exposure": 1.1, "predicate": "OK"}},
    })
    parsed = parse_security_json(
        raw,
        {"a.service", "b.service"},
        {"a.service": "a.service", "b.service": "b.service"},
    )
    assert abs(parsed["a.service"]["exposure"] - 4.2) < 1e-9
    assert abs(parsed["b.service"]["exposure"] - 1.1) < 1e-9

    parsed_list = parse_security_json(
        json.dumps([{"unit": "/tmp/x/a.service", "exposure": 7.5, "predicate": "UNSAFE"}]),
        {"a.service"},
        {"a.service": "a.service"},
    )
    assert parsed_list["a.service"]["predicate"] == "UNSAFE"

    raw_multi = (
        json.dumps([
            {"set": False, "name": "NoNewPrivileges=", "json_field": "NoNewPrivileges", "exposure": "0.2"},
            {"set": True, "name": "AmbientCapabilities=", "json_field": "AmbientCapabilities", "exposure": None},
        ])
        + "\n"
        + json.dumps([
            {"set": False, "name": "User=/DynamicUser=", "json_field": "UserOrDynamicUser", "exposure": "0.4"},
        ])
        + "\n"
    )
    assert parse_security_json(raw_multi, {"a.service"}, {}) == {}

    raw_text = (
        "\u2192 Overall exposure level for a.service: 9.4 UNSAFE \U0001f628\n"
        "\u2192 Overall exposure level for /tmp/x/b.service: 2.0 OK\n"
    )
    parsed_text = parse_security_text(
        raw_text,
        {"a.service", "b.service"},
        {"a.service": "a.service", "b.service": "b.service"},
    )
    assert parsed_text["a.service"] == {"exposure": 9.4, "predicate": "UNSAFE"}
    assert parsed_text["b.service"] == {"exposure": 2.0, "predicate": "OK"}

    verify_parsed = parse_verify_output(
        "Unknown key 'StartLimitIntervalSec' in section [Service], ignoring.\n"
    )
    verify_total = sum(sum(per_unit.values()) for per_unit in verify_parsed.values())
    assert verify_total >= 1, "verify-Parser muss Unknown key erfassen"

    table = render_table(base)
    assert table.splitlines()[0] == "| Unit | Score (0–10) | Bewertung |"
    assert table.splitlines()[2].startswith("| a.service | 5.0 |")
    assert table.splitlines()[3].startswith("| b.service | 2.0 |")

    with tempfile.TemporaryDirectory(prefix="systemd-security-selftest-") as td:
        root = Path(td)
        path = root / "tools" / "checks" / BASELINE_NAME
        path.parent.mkdir(parents=True, exist_ok=True)
        write_baseline(path, make_baseline(base))
        before = path.read_bytes()
        with contextlib.redirect_stdout(io.StringIO()) as out:
            rc = cmd_check(root, same)
        assert rc == 0, "identisch muss Exit 0 liefern"
        assert path.read_bytes() == before, "check darf Baseline nicht schreiben"
        with contextlib.redirect_stdout(io.StringIO()) as out:
            rc = cmd_check(root, worse)
        assert rc == 1, "Verschlechterung muss Exit 1 liefern"
        assert path.read_bytes() == before
        with contextlib.redirect_stdout(io.StringIO()):
            rc = cmd_check(root, new_bad)
        assert rc == 1, "neue Unit > 6.0 muss Exit 1 liefern"
        with contextlib.redirect_stdout(io.StringIO()) as out:
            rc = cmd_check(root, better)
        assert rc == 0, "Verbesserung muss Exit 0 liefern"
        assert "HINWEIS Verbesserung" in out.getvalue()
        with contextlib.redirect_stdout(io.StringIO()) as out:
            rc = cmd_check(root, new_ok)
        assert rc == 0, "neue Unit <= 6.0 muss Exit 0 liefern"
        with contextlib.redirect_stdout(io.StringIO()) as out:
            rc = cmd_check(root, same, show_table=True)
        assert rc == 0 and "| Unit | Score (0–10) | Bewertung |" in out.getvalue()
        assert path.read_bytes() == before

    print("SELFTEST OK: Drift-Logik, JSON-Parser, Tabelle und Read-only-Verhalten geprueft.")
    return 0



OFFLINE_NOISE_RES = (
    re.compile(r"is not executable: No such file or directory"),
    re.compile(r"Command .* is not executable"),
    re.compile(r"Failed to load"),
    re.compile(r"Unit .* not found"),
    re.compile(r"Command 'man .*' failed"),
)

VERIFY_ERROR_TYPES = (
    "Ordering cycle",
    "Assignment outside of section",
    "Unknown section",
    "Unknown key",
    "Failed to parse",
    "has a bad unit file setting",
    "Invalid",
)

UNIT_NAME_RE = re.compile(r"([A-Za-z0-9_.@-]+\.service)\b")

CLI_ERROR_RES = (
    re.compile(r"Option .+ is only supported"),
    re.compile(r"Unknown option"),
    re.compile(r"unrecognized option", re.IGNORECASE),
    re.compile(r"invalid option", re.IGNORECASE),
    re.compile(r"Failed to parse command line"),
    re.compile(r"Too few arguments"),
)


def _detect_cli_error(raw: str) -> str | None:
    for line in raw.splitlines():
        if any(rx.search(line) for rx in CLI_ERROR_RES):
            return line.strip()
    return None


def _is_offline_noise(line: str) -> bool:
    return any(rx.search(line) for rx in OFFLINE_NOISE_RES)


def _classify_verify_line(line: str) -> str | None:
    for label in VERIFY_ERROR_TYPES:
        if label in line:
            return label
    return None


def parse_verify_output(raw: str) -> dict[str, dict[str, int]]:
    grouped: dict[str, dict[str, int]] = {}
    for line in raw.splitlines():
        if not line.strip() or _is_offline_noise(line):
            continue
        label = _classify_verify_line(line)
        if label is None:
            continue
        m = UNIT_NAME_RE.search(line)
        unit = m.group(1) if m else "unbekannt"
        per_unit = grouped.setdefault(label, {})
        per_unit[unit] = per_unit.get(unit, 0) + 1
    return grouped


def render_verify_groups(grouped: dict[str, dict[str, int]]) -> list[str]:
    lines: list[str] = []
    total = sum(sum(units.values()) for units in grouped.values())
    all_units = {u for units in grouped.values() for u in units}
    lines.append(
        f"systemd-analyze verify: {total} Fund(e) in {len(all_units)} Unit(s), "
        f"{len(grouped)} Fehlertyp(en)."
    )
    for label in sorted(grouped, key=lambda k: (-sum(grouped[k].values()), k)):
        per_unit = grouped[label]
        count = sum(per_unit.values())
        unit_names = sorted(per_unit, key=lambda u: (-per_unit[u], u))
        lines.append(f"  {label}: {count} ({', '.join(unit_names)})")
    return lines


def cmd_verify(root: Path, strict: bool = False) -> int:
    units = eval_units(root)
    with tempfile.TemporaryDirectory(prefix="medinix-systemd-verify-") as td:
        paths, _name_basename = extract_service_paths(units, td)
        env = dict(os.environ)
        env["LC_ALL"] = "C"
        proc = subprocess.run(
            [
                "systemd-analyze",
                "verify",
                "--recursive-errors=no",
                *sorted(paths),
            ],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            check=False,
            env=env,
        )
        raw = proc.stdout + "\n" + proc.stderr
        cli_error = _detect_cli_error(proc.stdout) or _detect_cli_error(proc.stderr)
        if cli_error:
            sys.stderr.write(proc.stderr or proc.stdout)
            raise RuntimeError(f"systemd-analyze verify CLI-Fehler: {cli_error}")
    grouped = parse_verify_output(raw)
    total = sum(sum(per_unit.values()) for per_unit in grouped.values())
    if total == 0 and proc.returncode != 0:
        suspicious = [
            line.strip()
            for line in proc.stderr.splitlines()
            if line.strip() and not _is_offline_noise(line)
        ]
        if suspicious:
            sys.stderr.write(proc.stderr)
            raise RuntimeError(
                f"systemd-analyze verify Exit {proc.returncode} ohne auswertbare Befunde: "
                f"{suspicious[0]}"
            )
    if total == 0:
        print("OK: systemd-analyze verify 0 Funde.")
        return 0
    for line in render_verify_groups(grouped):
        print(line)
    if strict:
        print(f"FAIL: systemd-analyze verify meldet {total} Fund(e) (--strict).")
        return 1
    print(
        f"AUDIT-WARNUNG: systemd-analyze verify meldet {total} Alt-Fund(e) "
        "(Audit-Warnmodus, noch kein harter Fail)."
    )
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Systemd-Sicherheits-Ratsche fuer mediNix-stack-eval"
    )
    parser.add_argument(
        "--selftest",
        action="store_true",
        help="Selbsttest der Drift-Logik ohne Nix-Aufrufe",
    )
    parser.add_argument(
        "--table",
        dest="table_root",
        action="store_true",
        help="Vollstaendige Markdown-Tabelle ausgeben (schlechtester Score zuerst)",
    )
    sub = parser.add_subparsers(dest="command")
    p_check = sub.add_parser("check", help="Strikt read-only Vergleich gegen Baseline")
    p_check.add_argument(
        "--table",
        dest="table_check",
        action="store_true",
        help="Vollstaendige Markdown-Tabelle ausgeben",
    )
    sub.add_parser("init", help="Baseline initial schreiben")
    p_verify = sub.add_parser(
        "verify", help="systemd-analyze verify (Offline-Syntax/Direktiven)"
    )
    p_verify.add_argument(
        "--strict",
        action="store_true",
        help="Exit 1 bei mindestens einem Fund",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    if args.selftest:
        return selftest()
    root = Path(__file__).resolve().parents[2]
    try:
        if args.command == "init":
            return cmd_init(root)
        if args.command == "verify":
            return cmd_verify(root, strict=bool(getattr(args, "strict", False)))
        show_table = bool(
            getattr(args, "table_root", False) or getattr(args, "table_check", False)
        )
        return cmd_check(root, show_table=show_table)
    except RuntimeError as exc:
        print(f"FEHLER: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
