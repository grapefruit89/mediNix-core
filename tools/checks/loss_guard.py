#!/usr/bin/env python3
# tool: loss_guard
# role: gate
# entry: python3 -B tools/checks/loss_guard.py
"""Detect unsafe line deletions in clinically modified tracked files.

Compares modified files (HEAD vs. worktree) and reports files where
  * deleted lines > 15 % of the original HEAD line count, or
  * net loss (deleted - added) > 40 lines.
Set ALLOW_DELETION=1 to allow intentional refactorings (warning + exit 0).
"""

import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

MAX_PCT = 15.0
MAX_NET_LOSS = 40


def find_repo_root():
    cur = Path.cwd().resolve()
    for candidate in (cur, *cur.parents):
        if (candidate / ".git").exists():
            return candidate
    return None


def git_output(args, cwd):
    proc = subprocess.run(
        ["git", *args],
        cwd=str(cwd),
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    if proc.returncode != 0:
        raise RuntimeError(
            "git %s failed (%d): %s"
            % (" ".join(args), proc.returncode, proc.stderr.decode("utf-8", "replace").strip())
        )
    return proc.stdout


def parse_numstat(data):
    entries = []
    for raw_line in data.splitlines():
        line = raw_line.decode("utf-8", "surrogateescape")
        if not line:
            continue
        parts = line.split("\t", 2)
        if len(parts) != 3:
            continue
        added_s, deleted_s, path = parts
        if added_s == "-" or deleted_s == "-":
            # Binary file: skip cleanly.
            continue
        entries.append((path, int(added_s), int(deleted_s)))
    return entries


def head_line_counts(paths, cwd):
    if not paths:
        return {}
    request = "".join("HEAD:%s\n" % p for p in paths).encode("utf-8", "surrogateescape")
    proc = subprocess.run(
        ["git", "cat-file", "--batch"],
        cwd=str(cwd),
        input=request,
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    if proc.returncode != 0:
        return {p: 0 for p in paths}
    data = proc.stdout
    counts = {}
    pos = 0
    for path in paths:
        nl = data.find(b"\n", pos)
        if nl == -1:
            counts[path] = 0
            continue
        header = data[pos:nl].decode("utf-8", "replace")
        fields = header.split()
        if len(fields) >= 3 and fields[-2] == "blob":
            size = int(fields[-1])
            content = data[nl + 1 : nl + 1 + size]
            counts[path] = len(content.splitlines())
            pos = nl + 1 + size + 1  # skip payload and trailing newline
        else:
            counts[path] = 0
            pos = nl + 1
    return counts


def format_violation(item):
    return (
        "  VERLETZUNG: %s\n"
        "    orig=%d deleted=%d pct=%.1f%% added=%d net=%d\n"
        "    Hinweis: Bei bewusstem Refactoring ALLOW_DELETION=1 setzen."
        % (
            item["path"],
            item["orig"],
            item["deleted"],
            item["pct"],
            item["added"],
            item["net"],
        )
    )


def evaluate(cwd):
    root = find_repo_root()
    if root is None:
        raise RuntimeError("Kein Git-Repository gefunden (ab %s)" % cwd)
    numstat = git_output(["diff", "--diff-filter=M", "--numstat", "HEAD"], root)
    entries = parse_numstat(numstat)
    counts = head_line_counts([p for p, _, _ in entries], root)
    violations = []
    for path, added, deleted in entries:
        orig = counts.get(path, 0)
        pct = (deleted / orig * 100.0) if orig > 0 else 0.0
        net = deleted - added
        too_much_pct = orig > 0 and (deleted / orig) > (MAX_PCT / 100.0)
        too_much_net = net > MAX_NET_LOSS
        if too_much_pct or too_much_net:
            violations.append(
                {
                    "path": path,
                    "orig": orig,
                    "deleted": deleted,
                    "pct": pct,
                    "added": added,
                    "net": net,
                }
            )
    return len(entries), violations


def run_guard():
    try:
        checked, violations = evaluate(Path.cwd())
    except Exception as exc:  # fail closed on tooling errors
        print("FEHLER: %s" % exc, file=sys.stderr)
        return 2

    if not violations:
        print("OK: 0 Zeilenverlust-Verletzungen (%d modifizierte Datei(en) geprueft)." % checked)
        return 0

    allow = os.environ.get("ALLOW_DELETION") == "1"
    if allow:
        print(
            "WARNUNG: ALLOW_DELETION=1 aktiv - Zeilenverlust in %d Datei(en) erlaubt:"
            % len(violations)
        )
        for item in violations:
            print(format_violation(item))
        return 0

    print(
        "FEHLER: Zeilenverlust-Grenze in %d Datei(en) ueberschritten:"
        % len(violations)
    )
    for item in violations:
        print(format_violation(item))
    print("Abbruch. Fuer bewusste Refactorings ALLOW_DELETION=1 setzen.")
    return 1


def _run_tool(script, cwd, extra_env=None):
    env = os.environ.copy()
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    env.pop("ALLOW_DELETION", None)
    if extra_env:
        env.update(extra_env)
    proc = subprocess.run(
        [sys.executable, str(script)],
        cwd=str(cwd),
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        check=False,
    )
    return proc.returncode, proc.stdout.decode("utf-8", "replace")


def _git(args, cwd):
    subprocess.run(
        ["git", *args],
        cwd=str(cwd),
        stdout=subprocess.DEVNULL,
        stderr=subprocess.PIPE,
        check=True,
    )


def selftest():
    script = Path(__file__).resolve()
    base_a = "".join("a-%04d\n" % i for i in range(100))
    base_b = "".join("b-%04d\n" % i for i in range(400))
    tmpdir = tempfile.mkdtemp(prefix="loss_guard_selftest_", dir="/tmp")
    failures = []
    try:
        repo = Path(tmpdir)
        _git(["init", "-q"], repo)
        _git(["config", "user.email", "selftest@example.invalid"], repo)
        _git(["config", "user.name", "loss_guard selftest"], repo)
        (repo / "a.txt").write_text(base_a, encoding="utf-8")
        (repo / "b.txt").write_text(base_b, encoding="utf-8")
        _git(["add", "a.txt", "b.txt"], repo)
        _git(["commit", "-q", "-m", "init"], repo)

        # Case 1: small change -> exit 0.
        (repo / "a.txt").write_text(base_a + "extra\n", encoding="utf-8")
        rc, out = _run_tool(script, repo)
        if rc != 0 or "OK:" not in out:
            failures.append("kleine Aenderung: erwartet Exit 0 + OK, erhalten %d: %s" % (rc, out.strip()))
        (repo / "a.txt").write_text(base_a, encoding="utf-8")

        # Case 2: >15% deleted (20/100) -> exit 1.
        (repo / "a.txt").write_text("".join("a-%04d\n" % i for i in range(80)), encoding="utf-8")
        rc, out = _run_tool(script, repo)
        if rc != 1 or "a.txt" not in out or "20.0%" not in out or "ALLOW_DELETION=1" not in out:
            failures.append(">15%% geloescht: erwartet Exit 1 + Meldung, erhalten %d: %s" % (rc, out.strip()))
        (repo / "a.txt").write_text(base_a, encoding="utf-8")

        # Case 3: net loss >40 despite pct <=15% (45/400 = 11.25%) -> exit 1.
        (repo / "b.txt").write_text("".join("b-%04d\n" % i for i in range(355)), encoding="utf-8")
        rc, out = _run_tool(script, repo)
        if rc != 1 or "b.txt" not in out or "net=45" not in out or "deleted=45" not in out:
            failures.append("netto >40 geloescht: erwartet Exit 1 + net=45, erhalten %d: %s" % (rc, out.strip()))

        # Case 4: same case with ALLOW_DELETION=1 -> exit 0 + warning.
        rc, out = _run_tool(script, repo, {"ALLOW_DELETION": "1"})
        if rc != 0 or "WARNUNG" not in out or "b.txt" not in out:
            failures.append("ALLOW_DELETION=1: erwartet Exit 0 + Warnung, erhalten %d: %s" % (rc, out.strip()))
        (repo / "b.txt").write_text(base_b, encoding="utf-8")

        # Case 5: runtime on the real repository.
        real_root = script.parents[2]
        if not (real_root / ".git").exists():
            real_root = Path.cwd()
        started = time.perf_counter()
        rc, out = _run_tool(script, real_root)
        elapsed_ms = (time.perf_counter() - started) * 1000.0
        if elapsed_ms >= 50.0:
            failures.append("Laufzeit echtes Repo: %.2f ms (>= 50 ms), Exit %d" % (elapsed_ms, rc))
        print("Selftest Laufzeit echtes Repo: %.2f ms (Exit %d)" % (elapsed_ms, rc))
    finally:
        shutil.rmtree(tmpdir, ignore_errors=True)

    if failures:
        for failure in failures:
            print("SELFTEST FEHLER: %s" % failure)
        return 1
    print("Selftest OK: alle Faelle bestanden.")
    return 0


def main(argv):
    if "--selftest" in argv[1:]:
        return selftest()
    return run_guard()


if __name__ == "__main__":
    sys.exit(main(sys.argv))
