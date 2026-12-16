#!/usr/bin/env python3
# tool: structure_ratchet
# role: ratchet
# entry: python3 tools/checks/structure_ratchet.py
"""Struktur-Ratsche fuer die NixOS-Auswertung mediNix-stack-eval.

Vergleicht das aktuelle Inventar (Optionen, Services, Assertions) mit der
Baseline. check ist strikt read-only; nur init/accept schreiben Baseline und
das append-only JSONL-Protokoll.
"""

from __future__ import annotations

import argparse
import contextlib
import hashlib
import io
import json
import re
import shutil
import subprocess
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path

TARGET = "mediNix-stack-eval"
FORMAT = 1


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")


def state_paths(root: Path) -> tuple[Path, Path]:
    checks = root / "tools" / "checks"
    return checks / "structure-ratchet.json", checks / "structure-ratchet.log.jsonl"


def script_sha256() -> str:
    return hashlib.sha256(Path(__file__).resolve().read_bytes()).hexdigest()


def normalize_inventory(inv: dict) -> dict:
    return {
        "options": sorted(set(str(x) for x in inv.get("options", []))),
        "services": sorted(set(str(x) for x in inv.get("services", []))),
        "assertions_count": int(inv.get("assertions_count", 0)),
    }


def fingerprint(inv: dict) -> str:
    payload = {
        "assertions_count": inv["assertions_count"],
        "options": inv["options"],
        "services": inv["services"],
    }
    canonical = json.dumps(payload, sort_keys=True, separators=(",", ":"), ensure_ascii=False)
    return hashlib.sha256(canonical.encode("utf-8")).hexdigest()


def confirmation_code(target: str, new_fingerprint: str, losses: list[str]) -> str:
    payload = f"{target}\n{new_fingerprint}\n" + "\n".join(sorted(losses))
    return hashlib.sha256(payload.encode("utf-8")).hexdigest()[:8]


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
  evaluated = lib.nixosSystem {
    inherit system;
    modules = baseModules stackConfig;
  };
  cfg = evaluated.config;
  collect = prefix: set: depth:
    if depth > 32 then []
    else builtins.concatLists (map (name:
      let
        v = set.${name};
        p = prefix ++ [ name ];
      in
      if builtins.substring 0 1 name == "_" then []
      else if builtins.isAttrs v then
        if (v._type or null) == "option" then [ (builtins.concatStringsSep "." p) ]
        else collect p v (depth + 1)
      else []
    ) (builtins.attrNames set));
in
{
  options = builtins.sort builtins.lessThan (collect [] evaluated.options.medinix 0);
  services = builtins.sort builtins.lessThan (builtins.attrNames cfg.systemd.services);
  assertions_count = builtins.length cfg.assertions;
}
'''


def get_inventory(repo_root: Path) -> dict:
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
    inv = json.loads(proc.stdout)
    return normalize_inventory(inv)


def load_baseline(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def write_baseline(path: Path, baseline: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        json.dumps(baseline, indent=2, ensure_ascii=False, sort_keys=False) + "\n",
        encoding="utf-8",
    )


def append_log(path: Path, entry: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("a", encoding="utf-8") as fh:
        fh.write(json.dumps(entry, ensure_ascii=False, sort_keys=False) + "\n")


def make_baseline(current: dict, tool_sha: str) -> dict:
    return {
        "format": FORMAT,
        "target": TARGET,
        "options": current["options"],
        "services": current["services"],
        "assertions_count": current["assertions_count"],
        "fingerprint": fingerprint(current),
        "tool_sha256": tool_sha,
    }


def compute_diff(baseline: dict, current: dict) -> tuple[list[str], dict]:
    old_opts = set(baseline.get("options", []))
    new_opts = set(current["options"])
    old_svcs = set(baseline.get("services", []))
    new_svcs = set(current["services"])
    old_assert = int(baseline.get("assertions_count", 0))
    new_assert = int(current["assertions_count"])

    losses: list[str] = []
    for opt in sorted(old_opts - new_opts):
        losses.append(f"option:{opt}")
    for svc in sorted(old_svcs - new_svcs):
        losses.append(f"service:{svc}")
    if new_assert < old_assert:
        losses.append(f"assertions:{old_assert}->{new_assert}")
    losses = sorted(losses)

    additions = {
        "options": sorted(new_opts - old_opts),
        "services": sorted(new_svcs - old_svcs),
        "assertions_delta": new_assert - old_assert,
    }
    return losses, additions


def cmd_check(root: Path, current: dict) -> int:
    baseline_path, _ = state_paths(root)
    if not baseline_path.exists():
        print(f"FEHLER: Baseline fehlt: {baseline_path}")
        return 1
    baseline = load_baseline(baseline_path)
    current = normalize_inventory(current)
    new_fp = fingerprint(current)
    old_fp = baseline.get("fingerprint", "")
    losses, additions = compute_diff(baseline, current)
    tool_sha = script_sha256()

    if tool_sha != baseline.get("tool_sha256"):
        print(
            "HINWEIS: tool_sha256 der Baseline weicht vom aktuellen Skript ab "
            f"({baseline.get('tool_sha256')} -> {tool_sha})."
        )

    if losses:
        print(f"ROT: Verlust gegen Baseline erkannt (Fingerprint {old_fp} -> {new_fp}).")
        print("Verluste:")
        for item in losses:
            print(f"  - {item}")
        if additions["options"] or additions["services"] or additions["assertions_delta"]:
            print(
                "Zusaetzlich Zuwachs: "
                f"+{len(additions['options'])} Optionen, "
                f"+{len(additions['services'])} Services, "
                f"{additions['assertions_delta']:+d} Assertions."
            )
        print("Freigabe bei bewusstem Verlust: accept mit --by, --confirm und --allow-loss.")
        return 1

    if new_fp == old_fp:
        print(f"GRUEN: Inventar identisch (Fingerprint {new_fp}).")
        return 0

    print(f"GELB: Reiner Zuwachs ohne Verlust (Fingerprint {old_fp} -> {new_fp}).")
    print(
        f"  +{len(additions['options'])} Optionen, "
        f"+{len(additions['services'])} Services, "
        f"{additions['assertions_delta']:+d} Assertions."
    )
    for opt in additions["options"]:
        print(f"  + option:{opt}")
    for svc in additions["services"]:
        print(f"  + service:{svc}")
    return 0


def cmd_init(root: Path, current: dict) -> int:
    baseline_path, log_path = state_paths(root)
    if baseline_path.exists():
        print(f"FEHLER: Baseline existiert bereits: {baseline_path} (init verweigert).")
        return 1
    current = normalize_inventory(current)
    tool_sha = script_sha256()
    baseline = make_baseline(current, tool_sha)
    write_baseline(baseline_path, baseline)
    append_log(
        log_path,
        {
            "timestamp": utc_now(),
            "action": "init",
            "target": TARGET,
            "fingerprint": baseline["fingerprint"],
            "tool_sha256": tool_sha,
            "options_count": len(current["options"]),
            "services_count": len(current["services"]),
            "assertions_count": current["assertions_count"],
        },
    )
    print(
        f"INIT: Baseline angelegt: {baseline_path} "
        f"(Options={len(current['options'])}, Services={len(current['services'])}, "
        f"Assertions={current['assertions_count']}, Fingerprint={baseline['fingerprint']})."
    )
    return 0


def cmd_accept(root: Path, current: dict, by: str | None, confirm: str | None, allow_loss: bool) -> int:
    if by is None or not str(by).strip():
        print("FEHLER: accept erfordert zwingend --by <name> (nicht leer).", file=sys.stderr)
        return 2

    baseline_path, log_path = state_paths(root)
    if not baseline_path.exists():
        print(f"FEHLER: Baseline fehlt: {baseline_path}", file=sys.stderr)
        return 1

    baseline = load_baseline(baseline_path)
    current = normalize_inventory(current)
    new_fp = fingerprint(current)
    old_fp = baseline.get("fingerprint", "")
    losses, _additions = compute_diff(baseline, current)
    target = baseline.get("target", TARGET)
    expected = confirmation_code(target, new_fp, losses)

    if confirm != expected:
        print(
            "FEHLER: Bestaetigungscode fehlt oder falsch. "
            f"Erwartet: {expected}"
        )
        print("Aufrufbeispiel:")
        example = (
            f"python3 tools/checks/structure_ratchet.py accept --by {by!r} "
            f"--confirm {expected}"
        )
        if losses:
            example += " --allow-loss"
        print(f"  {example}")
        return 1

    if losses and not allow_loss:
        print("FEHLER: Verluste vorhanden; zusaetzlich --allow-loss erforderlich.")
        print("Verluste:")
        for item in losses:
            print(f"  - {item}")
        return 1

    tool_sha = script_sha256()
    new_baseline = make_baseline(current, tool_sha)
    write_baseline(baseline_path, new_baseline)
    append_log(
        log_path,
        {
            "timestamp": utc_now(),
            "action": "accept",
            "by": str(by).strip(),
            "code": expected,
            "old_fingerprint": old_fp,
            "new_fingerprint": new_fp,
            "losses": losses,
            "tool_sha256": tool_sha,
        },
    )
    print(
        f"ACCEPT: Baseline aktualisiert ({old_fp} -> {new_fp}), "
        f"Verluste={len(losses)}, by={str(by).strip()}."
    )
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Struktur-Ratsche fuer mediNix-stack-eval")
    parser.add_argument("--selftest", action="store_true", help="Selbsttest mit synthetischem Inventar")
    sub = parser.add_subparsers(dest="command")
    sub.add_parser("check", help="Strikt read-only Vergleich gegen Baseline")
    sub.add_parser("init", help="Initiale Baseline einmalig anlegen")
    acc = sub.add_parser("accept", help="Baseline nach Freigabe aktualisieren")
    acc.add_argument("--by", default=None)
    acc.add_argument("--confirm", default=None)
    acc.add_argument("--allow-loss", action="store_true")
    return parser


def dispatch(args: argparse.Namespace, root: Path, current: dict) -> int:
    if args.command in (None, "check"):
        return cmd_check(root, current)
    if args.command == "init":
        return cmd_init(root, current)
    if args.command == "accept":
        return cmd_accept(root, current, args.by, args.confirm, args.allow_loss)
    raise RuntimeError(f"Unbekannter Befehl: {args.command}")


def selftest() -> int:
    tmp = Path(tempfile.mkdtemp(prefix="structure-ratchet-selftest-"))
    try:
        (tmp / "tools" / "checks").mkdir(parents=True, exist_ok=True)
        base = {
            "options": ["medinix.alpha", "medinix.beta"],
            "services": ["svc-a", "svc-b"],
            "assertions_count": 3,
        }
        grow = {
            "options": ["medinix.alpha", "medinix.beta", "medinix.gamma"],
            "services": ["svc-a", "svc-b", "svc-c"],
            "assertions_count": 4,
        }
        lose = {
            "options": ["medinix.alpha"],
            "services": ["svc-a"],
            "assertions_count": 2,
        }

        def run(argv, inv):
            args = build_parser().parse_args(argv)
            return dispatch(args, tmp, inv)

        baseline_path, log_path = state_paths(tmp)

        assert run(["init"], base) == 0, "init muss Exit 0 liefern"
        assert baseline_path.exists() and log_path.exists(), "init muss Baseline und Log anlegen"
        baseline_before = baseline_path.read_bytes()
        log_before = log_path.read_bytes()

        with contextlib.redirect_stdout(io.StringIO()) as out:
            rc = run(["check"], base)
        assert rc == 0, "identisch muss Exit 0 liefern"
        assert "GRUEN" in out.getvalue(), "identisch muss GRUEN melden"
        assert baseline_path.read_bytes() == baseline_before, "check darf Baseline nicht schreiben"
        assert log_path.read_bytes() == log_before, "check darf Log nicht schreiben"

        with contextlib.redirect_stdout(io.StringIO()) as out:
            rc = run(["check"], grow)
        assert rc == 0, "Zuwachs muss Exit 0 liefern"
        assert "GELB" in out.getvalue(), "Zuwachs muss GELB melden"
        assert baseline_path.read_bytes() == baseline_before, "check darf Baseline nicht schreiben"
        assert log_path.read_bytes() == log_before, "check darf Log nicht schreiben"

        with contextlib.redirect_stdout(io.StringIO()) as out:
            rc = run(["check"], lose)
        red_out = out.getvalue()
        assert rc == 1, "Verlust muss Exit 1 liefern"
        assert "ROT" in red_out, "Verlust muss ROT melden"
        assert "option:medinix.beta" in red_out, "Verlustliste muss fehlende Option nennen"
        assert "service:svc-b" in red_out, "Verlustliste muss fehlenden Service nennen"
        assert "assertions:3->2" in red_out, "Verlustliste muss Assertionsverlust nennen"
        assert baseline_path.read_bytes() == baseline_before, "check darf Baseline nicht schreiben"
        assert log_path.read_bytes() == log_before, "check darf Log nicht schreiben"

        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            rc = run(["accept"], lose)
        assert rc == 2, "accept ohne --by muss Exit 2 liefern"

        with contextlib.redirect_stdout(io.StringIO()):
            rc = run(["accept", "--by", "tester"], lose)
        assert rc == 1, "accept ohne --confirm muss Exit 1 liefern"

        with contextlib.redirect_stdout(io.StringIO()):
            rc = run(["accept", "--by", "tester", "--confirm", "deadbeef"], lose)
        assert rc == 1, "accept mit falschem --confirm muss Exit 1 liefern"

        base_data = json.loads(baseline_before.decode("utf-8"))
        new_fp = fingerprint(normalize_inventory(lose))
        losses, _ = compute_diff(base_data, normalize_inventory(lose))
        code = confirmation_code(base_data["target"], new_fp, losses)

        with contextlib.redirect_stdout(io.StringIO()):
            rc = run(["accept", "--by", "tester", "--confirm", code], lose)
        assert rc == 1, "accept bei Verlust ohne --allow-loss muss Exit 1 liefern"
        assert baseline_path.read_bytes() == baseline_before, "abgelehnter accept darf Baseline nicht schreiben"
        assert log_path.read_bytes() == log_before, "abgelehnter accept darf Log nicht schreiben"

        with contextlib.redirect_stdout(io.StringIO()):
            rc = run(
                ["accept", "--by", "tester", "--confirm", code, "--allow-loss"],
                lose,
            )
        assert rc == 0, "accept mit --by/--confirm/--allow-loss muss Exit 0 liefern"

        new_base_data = json.loads(baseline_path.read_text(encoding="utf-8"))
        assert new_base_data["fingerprint"] == new_fp, "accept muss neue Baseline schreiben"
        lines = log_path.read_text(encoding="utf-8").splitlines()
        assert len(lines) == 2, "Log muss genau init + accept enthalten"
        assert lines[0].encode("utf-8") == log_before.splitlines()[0], "Append-only: init-Zeile unveraendert"
        first = json.loads(lines[0])
        second = json.loads(lines[1])
        assert first["action"] == "init", "erste Logzeile muss init sein"
        assert second["action"] == "accept", "zweite Logzeile muss accept sein"
        assert second["by"] == "tester", "accept-Log muss by enthalten"
        assert second["code"] == code, "accept-Log muss code enthalten"
        assert second["old_fingerprint"] == base_data["fingerprint"], "accept-Log old_fingerprint"
        assert second["new_fingerprint"] == new_fp, "accept-Log new_fingerprint"
        assert second["losses"] == losses, "accept-Log muss Verlustliste enthalten"
        assert second["tool_sha256"] == script_sha256(), "accept-Log muss tool_sha256 enthalten"
        assert isinstance(second["timestamp"], str) and second["timestamp"].endswith("Z"), "ISO-8601 UTC"

        print("SELFTEST: OK (GRUEN, GELB, ROT, accept-Sperren, Append-Only-Log)")
        return 0
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    if args.selftest:
        return selftest()
    repo_root = Path(__file__).resolve().parents[2]
    try:
        current = get_inventory(repo_root)
    except Exception as exc:
        print(f"FEHLER: Inventar konnte nicht ermittelt werden: {exc}", file=sys.stderr)
        return 1
    return dispatch(args, repo_root, current)


if __name__ == "__main__":
    raise SystemExit(main())
