#!/usr/bin/env python3
"""tools/checks/bearer_token_gate.py — no bearer tokens in store scripts (#252).

A ``writeShellApplication`` text (and every other generated script/config)
lands in the world-readable Nix store, and a token passed as a curl
argument is visible in ``/proc/<pid>/cmdline``. Bearer tokens therefore
must never be interpolated into a ``.nix`` string nor handed to curl via
``-H``/``--header``/``--oauth2-bearer`` argv. The sanctioned path is a
sealed systemd credential (``LoadCredentialEncrypted``, ADR-521) read at
runtime from ``$CREDENTIALS_DIRECTORY`` and fed to curl through
``--config -`` on stdin (see 582-gatus.nix).

This gate scans the core modules, packages and tools scripts for the
forbidden shapes. It is a grep gate, not a proof: it catches the known
interpolation/argv patterns so the #252 bug class cannot silently
return. Known coverage limits (review #258): literal tokens shorter
than 8 characters, tokens assembled at runtime from fragments, and
non-Authorization header names are not caught; the gate and its test
fixtures are excluded from the tools scan because they contain the
forbidden shapes as negative examples.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
# (directory, suffixes) pairs; tools scripts are included because a
# bearer token in a checked-in shell/python script leaks the same way.
SCAN_DIRS = (
    ("5-medinix-core", (".nix",)),
    ("packages", (".nix",)),
    ("tools", (".nix", ".sh", ".py")),
)
SCAN_EXCLUDE = {
    "tools/checks/bearer_token_gate.py",
    "tools/tests/test_bearer_token_gate.py",
}

# Each pattern is (name, regex). The printf/curl-config shape
#   printf 'header = "Authorization: Bearer %s"\n' "$token" | curl --config -
# deliberately matches none of them: the token is a runtime value on
# stdin, never a literal, an interpolation, or an argv element.
PATTERNS = (
    (
        "bearer-nix-interpolation",
        re.compile(r"Authorization:\s*Bearer\s*\$\{"),
    ),
    (
        "bearer-literal-token",
        re.compile(r"Authorization:\s*Bearer\s+[A-Za-z0-9][A-Za-z0-9._~+/=-]{7,}"),
    ),
    (
        "bearer-shell-variable",
        re.compile(r"Authorization:\s*Bearer\s+\$[A-Za-z_][A-Za-z0-9_]*"),
    ),
    (
        "bearer-curl-argv-header",
        re.compile(r"(?:^|\s)(?:-H|--header)(?:\s+|=)[^\n]*Authorization"),
    ),
    (
        "bearer-curl-argv-oauth2",
        re.compile(r"--oauth2-bearer(?:\s+|=)\S"),
    ),
)


def scan_text(text: str) -> list[tuple[int, str, str]]:
    """Return (line_number, pattern_name, line) hits in one file's text.

    Backslash-continued lines are joined first so a multi-line curl
    invocation cannot hide the header on the next physical line; the
    reported line number is the first physical line.
    """
    hits = []
    logical: list[tuple[int, str]] = []
    for lineno, line in enumerate(text.splitlines(), start=1):
        if logical and logical[-1][1].rstrip().endswith("\\"):
            start, prev = logical[-1]
            logical[-1] = (start, prev.rstrip()[:-1] + " " + line.strip())
        else:
            logical.append((lineno, line))
    for lineno, line in logical:
        for name, pattern in PATTERNS:
            if pattern.search(line):
                hits.append((lineno, name, line.strip()))
    return hits


def scan_root(root: Path) -> list[tuple[Path, int, str, str]]:
    hits = []
    for dirname, suffixes in SCAN_DIRS:
        base = root / dirname
        if not base.is_dir():
            continue
        for path in sorted(base.rglob("*")):
            if path.suffix not in suffixes or not path.is_file():
                continue
            if path.relative_to(root).as_posix() in SCAN_EXCLUDE:
                continue
            for lineno, name, line in scan_text(path.read_text(encoding="utf-8")):
                hits.append((path, lineno, name, line))
    return hits


def main(argv: list[str]) -> int:
    root = Path(argv[1]) if len(argv) > 1 else ROOT
    hits = scan_root(root)
    for path, lineno, name, line in hits:
        try:
            shown = path.relative_to(root)
        except ValueError:
            shown = path
        print(f"{shown}:{lineno}: [{name}] {line}")
    if hits:
        print(
            f"bearer_token_gate: {len(hits)} hit(s) — bearer tokens must come "
            "from a sealed credential ($CREDENTIALS_DIRECTORY) and reach curl "
            "via --config - on stdin, never via store text or argv (#252)."
        )
        return 1
    print("bearer_token_gate: ok (no bearer token in store scripts / curl argv)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
