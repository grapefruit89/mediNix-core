#!/usr/bin/env python3
# tool: systemd_security
# role: ratchet
# entry: python3 tools/checks/systemd_security.py
"""Systemd-Sicherheits-Ratsche fuer die NixOS-Auswertung mediNix-stack-eval.

Evaluiert mediNix-stack-eval inklusive VictoriaLogs/VictoriaMetrics,
Node-Exporter, Journal-Upload und der bisher fehlenden Dienste (517/555/556,
Player-Kiosk, Backup-Offsite), schreibt alle .service-Units in ein
temporaeres Verzeichnis und bewertet sie einmalig mit
`systemd-analyze security --offline=yes --no-pager --no-legend`
(Overall exposure level). Die Scores leben je Programm als
`ratchet.securityScores`-Map (Unit -> Exposure, Register-Schema v2 #255a)
und fuer Nicht-Programm-Units als `ratchet.securitySystemUnits` im
Programmregister; eine separate Baseline-Datei gibt es nicht. `check` ist
strikt read-only; nur `init` schreibt das Register -- und zwar nur
Verbesserungen: eine schlechtere oder verschwundene Unit verweigert `init`
(Ratsche), statt die Baseline still zu senken; `lastMeasured` wird gesetzt
(nur fuer Programme mit gemessenen Units, sonst bleibt es ehrlich null).

Scope von `securitySystemUnits`: bewusst die vollstaendige Eval-Flaeche
ohne Programm-Zuordnung -- mediNix-eigene Helfer-Units plus NixOS-/
Upstream-Units, die mediNix aktiviert oder konfiguriert (nftables,
polkit, tmpfiles, ...), inklusive der example.com-ACME-Units aus der
stack-eval-Testkonfiguration (sie zeigen die Haertungsform der echten
ACME-Units). Filtern wuerde die Ratsche fuer Rueckfaelle genau dieser
Units blind machen und Eintraege zu loeschen ist per Monotonie-Gate
ohnehin rot; ein 9.4-Score friert den ungehaerteten Upstream-Stand als
Baseline ein, statt ihn zu verstecken. Neue Eval-Units (z. B.
medinix-audit-cve/-security.service) stehen erst nach einem `init`-Lauf
auf dem PC (stack-eval + systemd-analyze) im Register -- Scores werden
nie erfunden oder aus der Unit-Haertung geraten; `check` meldet sie bis
Score 6.0 als WARN (noch nicht geratscht), darueber rot.
"""

from __future__ import annotations

import argparse
import contextlib
import datetime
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
REGISTER_REL = "5-medinix-core/50-foundation/programm-register.json"
PROGRAM_UNIT_HINTS = {
    "caddy-media.service": "caddy",
    "victorialogs.service": "victoriametrics",
    "mediNix-backup-offsite-copy.service": "rclone",
    "medinix-player-kiosk.service": "fladder",
    "medinix-player-input.service": "moonlight",
    "medinix-player-keymap.service": "moonlight",
}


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
  pkgs = nixpkgs.legacyPackages.${system};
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
    medinix.oauth2Proxy = {
      enable = true;
      oidcIssuerUrl = "https://id.example.com";
      emailDomains = [ "example.com" ];
      clientSecretCredential = "/var/lib/credstore.encrypted/client.cred";
      cookieSecretCredential = "/var/lib/credstore.encrypted/cookie.cred";
    };
    medinix.readmeabook = {
      enable = true;
      package = self.packages.${system}.readmeabook;
      databaseUrlCredential = "/var/lib/credstore.encrypted/readmeabook-db.cred";
      setupCompleted = true;
    };
    medinix.droppedneedle = {
      enable = true;
      package = self.packages.${system}.droppedneedle;
      setupCompleted = true;
    };
    medinix.maintenance.backup.offsite = {
      enable = true;
      repository = "s3:example.invalid/bucket";
      passwordCredentialPath = "/var/lib/credstore.encrypted/restic-offsite.cred";
      provider = "example";
      objectLock = true;
      encryption = true;
      objectLockRetentionDays = 7;
      costCapEur = 10;
      maxStorageGb = 100;
      rcloneConfigFile = "/var/lib/credstore.encrypted/rclone.conf";
    };
    medinix.host.gpu.vendor = "amd";
    medinix.player = {
      enable = true;
      modes = [ "fladder" "moonlight" ];
      initialMode = "fladder";
      remoteDevice = "example-gamepad";
      toggleKeyCodes = [ 1 ];
      moonlight = {
        server = "example.invalid";
        app = "Desktop";
      };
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


def program_of_unit(unit: str, programs: dict) -> str | None:
    """Ordnet eine Unit einem Programm zu (explizite Hinweise, gleicher Name oder
    Namenspraefix `<programm>-`). Nicht zuordenbare Units bleiben System-Units."""
    hint = PROGRAM_UNIT_HINTS.get(unit)
    if hint and hint in programs:
        return hint
    stem = unit[:-8] if unit.endswith(".service") else unit
    if stem in programs:
        return stem
    matches = [name for name in programs if stem.startswith(name + "-")]
    if matches:
        return max(matches, key=len)
    return None


def load_register(root: Path) -> dict:
    path = root / REGISTER_REL
    if not path.is_file():
        raise RuntimeError(f"Programmregister fehlt: {path}")
    return json.loads(path.read_text(encoding="utf-8"))


def write_register(root: Path, data: dict) -> None:
    path = root / REGISTER_REL
    path.write_text(
        json.dumps(data, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )


def flatten_register(data: dict) -> tuple[dict[str, float], list[str]]:
    """Liest alle Unit-Scores aus den Programm-Eintraegen plus System-Units."""
    scores: dict[str, float] = {}
    problems: list[str] = []
    programs = data.get("programs") or {}
    for name, eintrag in sorted(programs.items()):
        raw = (eintrag.get("ratchet") or {}).get("securityScores") or {}
        if not isinstance(raw, dict):
            problems.append(f"{name}: securityScores ist kein Objekt")
            continue
        for unit, wert in raw.items():
            try:
                score = float(wert)
            except (TypeError, ValueError):
                problems.append(f"{name}: securityScores.{unit} ist keine Zahl")
                continue
            if not unit.endswith(".service"):
                problems.append(f"{name}: securityScores.{unit} ist keine .service-Unit")
            if unit in scores:
                problems.append(f"{unit}: doppelt in securityScores")
            scores[unit] = score
    system_units = (data.get("ratchet") or {}).get("securitySystemUnits") or {}
    if not isinstance(system_units, dict):
        problems.append("securitySystemUnits ist kein Objekt")
        system_units = {}
    for unit, wert in sorted(system_units.items()):
        try:
            score = float(wert)
        except (TypeError, ValueError):
            problems.append(f"securitySystemUnits.{unit} ist keine Zahl")
            continue
        if not unit.endswith(".service"):
            problems.append(f"securitySystemUnits.{unit} ist keine .service-Unit")
        if unit in scores:
            problems.append(f"{unit}: doppelt in securityScores/securitySystemUnits")
        scores[unit] = score
    return scores, problems


def baseline_units_from_scores(scores: dict[str, float]) -> dict:
    return {
        unit: {"exposure": score, "predicate": predicate_for(score)}
        for unit, score in sorted(scores.items())
    }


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
    """Scores schreiben = Ratsche heben; Verschlechterung wird verweigert."""
    if live is None:
        live = evaluate_live(root)
    data = load_register(root)
    programs = data.get("programs") or {}
    old_scores, problems = flatten_register(data)
    if problems:
        print("ROT: Programmregister securityScores ungueltig, init verweigert:")
        for problem in problems:
            print(f"  - {problem}")
        return 1
    new_scores = {unit: float(live[unit]["exposure"]) for unit in sorted(live)}
    regressions = [
        f"{unit}: {old_scores[unit]} -> {new_scores[unit]}"
        for unit in sorted(set(old_scores) & set(new_scores))
        if new_scores[unit] > old_scores[unit] + 1e-9
    ]
    removed = sorted(set(old_scores) - set(new_scores))
    if regressions or removed:
        print("ROT: init wuerde die Security-Ratsche senken, nichts geschrieben:")
        for line in regressions:
            print(f"  - verschlechtert {line}")
        for unit in removed:
            print(f"  - Unit verschwunden {unit} (nur mit Programm-Entfernung)")
        return 1
    today = datetime.date.today().isoformat()
    for eintrag in programs.values():
        ratchet = eintrag.setdefault("ratchet", {})
        ratchet["securityScores"] = {}
        # Pflichtfeld erhalten: ohne gemessene Unit bleibt lastMeasured
        # ehrlich null/offen statt zu verschwinden (Schema v2).
        ratchet.setdefault("lastMeasured", None)
    system_units: dict[str, float] = {}
    for unit, score in new_scores.items():
        program = program_of_unit(unit, programs)
        if program is not None:
            ratchet = programs[program].setdefault("ratchet", {})
            ratchet.setdefault("securityScores", {})[unit] = score
            ratchet["lastMeasured"] = today
        else:
            system_units[unit] = score
    data.setdefault("ratchet", {})["securitySystemUnits"] = system_units
    write_register(root, data)
    print(
        f"INIT: securityScores in {root / REGISTER_REL} geschrieben "
        f"({len(live)} Units, {len(system_units)} System-Units)."
    )
    ungemessen = sorted(
        name for name, eintrag in programs.items()
        if (eintrag.get("ratchet") or {}).get("lastMeasured") is None
    )
    if ungemessen:
        print(
            f"WARN: lastMeasured offen (null, keine Unit im Eval) bei "
            f"{len(ungemessen)} Programmen: {', '.join(ungemessen)}"
        )
    print()
    print(render_table(live))
    return 0


def cmd_check(root: Path, live: dict | None = None, show_table: bool = False) -> int:
    data = load_register(root)
    scores, problems = flatten_register(data)
    if problems:
        print("ROT: Programmregister securityScores ungueltig:")
        for problem in problems:
            print(f"  - {problem}")
        return 1
    baseline_units = baseline_units_from_scores(scores)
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
    neue_offen = [
        (name, unit) for name, unit in drift["new_units"]
        if float(unit["exposure"]) <= NEW_UNIT_LIMIT
    ]
    for name, unit in neue_offen:
        print(
            f"  WARN neue Unit nicht im Register {name}: "
            f"{float(unit['exposure']):.1f} (<= {NEW_UNIT_LIMIT:.1f}, "
            "noch nicht geratscht)"
        )
    if neue_offen:
        # Nicht still gruen: ohne init-Lauf gibt es fuer diese Units
        # keine Baseline, Verschlechterung bis 6.0 bliebe sonst unbemerkt.
        print(
            f"WARN: {len(neue_offen)} neue Unit(s) ohne Baseline im "
            "Register -- systemd_security.py init auf dem PC ausfuehren "
            "(stack-eval-Messung), Scores nicht erfinden."
        )
    for name, base_unit in drift["removed"]:
        print(
            f"  WARN Unit entfernt {name}: "
            f"{float(base_unit['exposure']):.1f} (init wuerde verweigern; "
            "Entfernung nur mit Programm-Entfernung)"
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
        reg_path = root / REGISTER_REL
        reg_path.parent.mkdir(parents=True, exist_ok=True)
        reg_data = {
            "programs": {
                "a": {
                    "declared": {},
                    "ratchet": {"securityScores": {"a.service": 5.0},
                                "lastMeasured": None},
                },
                # Programm ohne Eval-Unit: lastMeasured bleibt null,
                # securityScores bleibt als leeres Objekt erhalten.
                "c": {
                    "declared": {},
                    "ratchet": {"securityScores": {}, "lastMeasured": None},
                },
            },
            "ratchet": {"securitySystemUnits": {"b.service": 2.0}},
        }
        write_register(root, reg_data)
        before = reg_path.read_bytes()
        with contextlib.redirect_stdout(io.StringIO()) as out:
            rc = cmd_check(root, same)
        assert rc == 0, "identisch muss Exit 0 liefern"
        assert reg_path.read_bytes() == before, "check darf Register nicht schreiben"
        with contextlib.redirect_stdout(io.StringIO()) as out:
            rc = cmd_check(root, worse)
        assert rc == 1, "Verschlechterung muss Exit 1 liefern"
        assert reg_path.read_bytes() == before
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
        assert "WARN neue Unit nicht im Register c.service" in out.getvalue(), \
            "neue Unit darf nicht still gruen sein (WARN + init-Anweisung)"
        assert "systemd_security.py init" in out.getvalue()
        removed_live = {"a.service": {"exposure": 5.0, "predicate": "MEDIOCRE"}}
        with contextlib.redirect_stdout(io.StringIO()) as out:
            rc = cmd_check(root, removed_live)
        assert rc == 0 and "WARN Unit entfernt b.service" in out.getvalue(), \
            "verschwundene Unit muss sichtbar WARN sein"
        with contextlib.redirect_stdout(io.StringIO()) as out:
            rc = cmd_check(root, same, show_table=True)
        assert rc == 0 and "| Unit | Score (0–10) | Bewertung |" in out.getvalue()
        assert reg_path.read_bytes() == before
        with contextlib.redirect_stdout(io.StringIO()):
            rc = cmd_init(root, same)
        assert rc == 0
        init_data = json.loads(reg_path.read_text(encoding="utf-8"))
        assert init_data["programs"]["a"]["ratchet"]["securityScores"] == {"a.service": 5.0}
        assert init_data["ratchet"]["securitySystemUnits"] == {"b.service": 2.0}
        assert init_data["programs"]["a"]["ratchet"]["lastMeasured"]
        assert init_data["programs"]["c"]["ratchet"] == {
            "securityScores": {}, "lastMeasured": None
        }, "ungemessenes Programm: null erhalten, kein Fake-Datum"
        # init darf die Ratsche nicht senken: schlechterer Score = verweigert.
        before_init = reg_path.read_bytes()
        with contextlib.redirect_stdout(io.StringIO()):
            assert cmd_init(root, worse) == 1
        assert reg_path.read_bytes() == before_init
        assert program_of_unit("a.service", {"a": {}}) == "a"
        assert program_of_unit("a-helper.service", {"a": {}}) == "a"
        assert program_of_unit("fremd.service", {"a": {}}) is None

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
        description="Systemd-Sicherheits-Ratsche fuer mediNix-stack-eval (Scores im Programmregister)"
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
    p_check = sub.add_parser("check", help="Strikt read-only Vergleich gegen ratchet.securityScores")
    p_check.add_argument(
        "--table",
        dest="table_check",
        action="store_true",
        help="Vollstaendige Markdown-Tabelle ausgeben",
    )
    sub.add_parser("init", help="ratchet.securityScores schreiben (nur Verbesserung)")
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
