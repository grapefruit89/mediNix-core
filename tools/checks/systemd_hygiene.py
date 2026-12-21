#!/usr/bin/env python3
# tool: systemd_hygiene
# role: gate
# entry: python3 tools/checks/systemd_hygiene.py
"""Statische Systemd-Hygiene-Checks fuer 5-medinix-core/**/*.nix.

Check 1: `@%n` in OnFailure-/Template-Zuweisungen (Kommentarzeilen ignoriert).
Check 2: Deklarative Pfad-Owner-Konflikte in systemd.tmpfiles.rules von
         Dienstmodulen gegen das Dienst-UPG (<svc>:<svc>) und StateDirectory.

CLI:
  default    Audit-Modus: Befunde ausgeben, Exit 0.
  --strict   Exit 1, sobald >= 1 Befund existiert.
  --json     Strukturierte JSON-Ausgabe.
  --selftest Selbsttest beider Checks inkl. --strict (Temp-Ordner).
"""

import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

RULE_RE = re.compile(r'''"\s*d\s+('[^']*'|"[^"]*"|\S+)\s+(\d+)\s+(\S+)\s+(\S+)''')
SERVICE_FILE_RE = re.compile(r"^(\d{3})-([a-z0-9][a-z0-9-]*)\.nix$")
STATE_DIR_RE = re.compile(r'StateDirectory\s*=\s*"([^"]+)"')


def default_root():
    return Path(__file__).resolve().parents[2]


def rel_path(path, root):
    try:
        return path.relative_to(root).as_posix()
    except ValueError:
        return path.as_posix()


def check_at_percent_n(root, scan_root):
    findings = []
    for path in sorted(scan_root.rglob("*.nix")):
        try:
            lines = path.read_text(encoding="utf-8").splitlines()
        except (OSError, UnicodeDecodeError):
            continue
        for lineno, line in enumerate(lines, 1):
            stripped = line.strip()
            if stripped.startswith("#"):
                continue
            if "@%n" in line:
                findings.append({
                    "check": "at-percent-n",
                    "file": rel_path(path, root),
                    "line": lineno,
                    "snippet": stripped,
                    "message": "`@%n` statt `@%p` in Systemd-Zuweisung (OnFailure/Template).",
                })
    return findings


def resolve_path(raw, varmap):
    p = raw.strip()
    if len(p) >= 2 and p[0] == p[-1] and p[0] in ("'", '"'):
        p = p[1:-1]
    for var, val in varmap.items():
        p = p.replace("${" + var + "}", val)
    return p


def check_path_owners(root, scan_root):
    findings = []
    for path in sorted(scan_root.rglob("*.nix")):
        m = SERVICE_FILE_RE.match(path.name)
        if not m:
            continue
        svc = m.group(2)
        try:
            text = path.read_text(encoding="utf-8")
        except (OSError, UnicodeDecodeError):
            continue
        # Nur echte Dienstmodule mit eigener Manifest-Deklaration pruefen
        # (Konsumenten wie 506-Smoke-Tests lesen manifest.<name>, besitzen aber
        # keine Dienst-Identitaet und duerfen Test-Tmpfiles als root anlegen).
        if not re.search(r"medinix\.manifest\.(?:\"[A-Za-z0-9_-]+\"|[A-Za-z0-9_-]+)\s*=", text):
            continue

        varmap = {}
        for vm in re.finditer(r'\bstateDir\s*=\s*"([^"]*)"', text):
            varmap["stateDir"] = vm.group(1)

        state_dirs = []
        for sdm in STATE_DIR_RE.finditer(text):
            for entry in sdm.group(1).split():
                state_dirs.append("/var/lib/" + entry)

        expected = "%s:%s" % (svc, svc)
        for lineno, line in enumerate(text.splitlines(), 1):
            stripped = line.strip()
            if stripped.startswith("#"):
                continue
            rm = RULE_RE.search(line)
            if not rm:
                continue
            raw_path, _mode, user, group = rm.groups()
            rule = rm.group(0).rstrip() + ' -"'
            user_s = user.strip('"')
            group_s = group.strip('"')
            # Dynamische Platzhalter (z. B. ${stateDirGroup}) sind nicht statisch.
            if "${" in user_s or "${" in group_s:
                continue
            resolved = resolve_path(raw_path, varmap)

            mismatches = []
            if user_s != svc:
                mismatches.append("USER '%s' != '%s'" % (user_s, svc))
            if group_s != svc:
                mismatches.append("GROUP '%s' != '%s'" % (group_s, svc))
            if mismatches:
                findings.append({
                    "check": "path-owner",
                    "file": rel_path(path, root),
                    "line": lineno,
                    "snippet": stripped,
                    "rule": rule,
                    "expected_upg": expected,
                    "message": "Pfad-Owner-Konflikt: %s (Ist %s:%s, Soll-UPG %s)."
                    % ("; ".join(mismatches), user_s, group_s, expected),
                })

            for sd_path in state_dirs:
                if resolved == sd_path or resolved.startswith(sd_path + "/"):
                    findings.append({
                        "check": "statedirectory-collision",
                        "file": rel_path(path, root),
                        "line": lineno,
                        "snippet": stripped,
                        "rule": rule,
                        "expected_upg": expected,
                        "message": "StateDirectory-Konflikt: tmpfiles-Pfad '%s' kollidiert mit StateDirectory '%s' (Ist %s:%s, Soll-UPG %s)."
                        % (resolved, sd_path, user_s, group_s, expected),
                    })
    return findings


def collect(root):
    scan_root = Path(root) / "5-medinix-core"
    if not scan_root.is_dir():
        scan_root = Path(root)
    return check_at_percent_n(Path(root), scan_root) + check_path_owners(Path(root), scan_root)


def render_text(findings):
    if not findings:
        print("OK: systemd_hygiene — keine Befunde.")
        return
    print("systemd_hygiene: %d Befund(e)" % len(findings))
    for f in findings:
        if f["check"] == "at-percent-n":
            print("  [@%%n] %s:%d: %s" % (f["file"], f["line"], f["snippet"]))
        else:
            label = "PATH-OWNER" if f["check"] == "path-owner" else "STATEDIR-COLLISION"
            print("  [%s] %s:%d: %s" % (label, f["file"], f["line"], f["message"]))
            print("      Regel: %s" % f["rule"])
            print("      Soll-UPG: %s" % f["expected_upg"])


def run_selftest():
    with tempfile.TemporaryDirectory(prefix="systemd-hygiene-selftest-", dir="/tmp") as td:
        root = Path(td)
        dirty = root / "dirty" / "5-medinix-core" / "55-core"
        dirty.mkdir(parents=True)
        (dirty / "554-fixture.nix").write_text(
            """{ ... }:
{
  stateDir = "/var/lib/fixture";
  medinix.manifest.fixture = { name = "fixture"; };
  systemd.services.fixture = {
    serviceConfig = {
      User = "fixture";
      StateDirectory = "fixture";
      OnFailure = [ "alert-ntfy@%n.service" ];
    };
  };
  systemd.tmpfiles.rules = [
    "d '${stateDir}' 0750 root media -"
    "d /var/lib/fixture 0750 fixture media -"
  ];
  # OnFailure = [ "alert-ntfy@%n.service" ];
}
""",
            encoding="utf-8",
        )
        findings = collect(root / "dirty")
        counts = {}
        for f in findings:
            counts[f["check"]] = counts.get(f["check"], 0) + 1
        assert counts.get("at-percent-n", 0) == 1, counts
        assert counts.get("path-owner", 0) == 2, counts
        assert counts.get("statedirectory-collision", 0) == 2, counts
        assert not any("@%n" in f["snippet"] and f["snippet"].startswith("#") for f in findings)

        clean = root / "clean" / "5-medinix-core" / "55-core"
        clean.mkdir(parents=True)
        (clean / "555-clean.nix").write_text(
            """{ ... }:
{
  medinix.manifest.clean = { name = "clean"; };
  systemd.tmpfiles.rules = [
    "d /var/lib/clean 0750 clean clean -"
  ];
  # OnFailure = [ "alert-ntfy@%n.service" ];
}
""",
            encoding="utf-8",
        )
        assert collect(root / "clean") == []

        env = dict(os.environ, PYTHONDONTWRITEBYTECODE="1")
        script = str(Path(__file__).resolve())
        for sub, expect in (("dirty", 1), ("clean", 0)):
            proc = subprocess.run(
                [sys.executable, script, "--strict", "--root", str(root / sub)],
                stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env, check=False,
            )
            assert proc.returncode == expect, (sub, proc.returncode, proc.stdout, proc.stderr)
        proc = subprocess.run(
            [sys.executable, script, "--strict", "--json", "--root", str(root / "dirty")],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env, check=False,
        )
        assert proc.returncode == 1
        data = json.loads(proc.stdout.decode("utf-8"))
        assert data["count"] == 5, data["count"]
        proc = subprocess.run(
            [sys.executable, script, "--root", str(root / "dirty")],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env, check=False,
        )
        assert proc.returncode == 0, proc.returncode
    print("SELFTEST OK: @%n, Pfad-Owner, StateDirectory, Kommentar-Ignoranz, --strict, --json, Audit-Exit-0")
    return 0


def main(argv=None):
    ap = argparse.ArgumentParser(description="Statische systemd-Hygiene-Checks")
    ap.add_argument("--strict", action="store_true", help="Exit 1 bei >= 1 Befund")
    ap.add_argument("--json", action="store_true", help="JSON-Ausgabe")
    ap.add_argument("--selftest", action="store_true", help="Selbsttest ausfuehren")
    ap.add_argument("--root", default=str(default_root()), help="Repo-Wurzel (Default: Repo dieses Skripts)")
    args = ap.parse_args(argv)

    if args.selftest:
        return run_selftest()

    findings = collect(args.root)
    if args.json:
        payload = {
            "tool": "systemd_hygiene",
            "count": len(findings),
            "findings": findings,
        }
        print(json.dumps(payload, indent=2, ensure_ascii=False))
    else:
        render_text(findings)
    if args.strict and findings:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
