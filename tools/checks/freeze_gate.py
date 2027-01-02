#!/usr/bin/env python3
"""Freeze-Gate (#53): eingefrorene Bereiche nur mit ausdruecklicher Freigabe.

Pilot-Umfang (Issue #53): Gesetz, Profil, Factory, Decimal-Engine.
Ergaenzung zum bestehenden Fingerprint-Verfahren (Gesetz Art. 11 Abs. 7,
Pruefer A11): Der Fingerprint meldet eine Profil-Aenderung als GELB
(nicht freigegeben), sperrt aber keinen Diff. Dieses Gate sperrt den
Diff selbst: Wer einen eingefrorenen Pfad aendert, braucht einen
Commit-Trailer im Diff-Bereich, sonst rot (fail-closed):

    Freeze-Freigabe: #<Issue> <Begruendung, mind. 10 Zeichen>

Der Trailer ist der auditierbare Freigabe-Mechanismus (kein Label,
kein Env-Schalter: beides ist offline/CI nicht beweisbar und wuerde
still verfallen). Das Gate selbst ist eingefroren, damit es sich nicht
selbst entfrieren kann; die eingefrorene Liste darf nur wachsen oder
mit Trailer schrumpfen (Schrumpfen ist eine Aenderung an dieser Datei).

Aufruf:
    python3 -B tools/checks/freeze_gate.py [--base REF] [--head REF]
    python3 -B tools/checks/freeze_gate.py --files-from DATEI|- \\
        --messages-from DATEI|-

Ohne --files-from wird `git diff --name-only base...head` plus
`git log base..head` gelesen. Ist die Basis nicht aufloesbar, ist das
Gate ROT (Exit 2), nie still gruen: In CI braucht es dafuer
fetch-depth: 0 und --base $BASE_SHA (classify-Job hat beides schon).
Verdrahtung in tools/verify.sh folgt nach Merge von PR #262
(Kollision + Exec-Bit), siehe PR-Beschreibung Paket 4.
"""
from __future__ import annotations

import argparse
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

# Eingefrorene Pfade (exakt, repo-relativ). Pilot laut #53:
# Gesetz + Profil (beide Ablagen), Factory-Vertrag, Decimal-Engine.
FROZEN: tuple[str, ...] = (
    "docs/gesetz/00-gesetz.md",
    "docs/gesetz/05-profil.md",
    "5-medinix-core/50-foundation/00-gesetz.md",
    "5-medinix-core/50-foundation/05-profil.md",
    "5-medinix-core/50-foundation/501-decimal-engine.nix",
    "5-medinix-core/lib/framework.nix",
    "5-medinix-core/lib/service-contract.nix",
    "5-medinix-core/lib/service-factory.nix",
    # Selbstschutz: Gate und sein Test sind eingefroren.
    "tools/checks/freeze_gate.py",
    "tools/tests/test_freeze_gate.py",
)

TRAILER = re.compile(r"^Freeze-Freigabe:\s+#(\d+)\s+(\S.{9,})$", re.M)


def frozen_hits(changed: list[str]) -> list[str]:
    """Geaenderte Pfade, die eingefroren sind (sortiert, dedupliziert)."""
    frozen = set(FROZEN)
    return sorted({p.strip() for p in changed if p.strip() in frozen})


def has_freigabe(messages: str) -> bool:
    """True nur bei Trailer mit Issue-Referenz und echter Begruendung."""
    return TRAILER.search(messages or "") is not None


def validate(
    changed: list[str],
    messages: str,
    root: Path | None = None,
) -> list[str]:
    errors: list[str] = []
    if root is not None:
        # Umbenannter/geloeschter Frozen-Pfad darf nicht still entfrieren.
        for path in FROZEN:
            if not (root / path).exists():
                errors.append(f"Frozen-Pfad fehlt im Bestand: {path} (Drift, nicht still entfrieren)")
    hits = frozen_hits(changed)
    if hits and not has_freigabe(messages):
        errors.append(
            "Eingefrorene Pfade ohne Freeze-Freigabe-Trailer geaendert: "
            + ", ".join(hits)
            + " — Trailer 'Freeze-Freigabe: #<Issue> <Begruendung>' in einem Commit des Diffs noetig"
        )
    return errors


def _git(root: Path, *args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["git", *args], cwd=root, capture_output=True, text=True, check=False
    )


def collect_from_git(root: Path, base: str, head: str) -> tuple[list[str], str] | None:
    """(changed, messages) oder None, wenn Basis/Head nicht aufloesbar."""
    for ref in (base, head):
        if _git(root, "rev-parse", "--verify", "--quiet", f"{ref}^{{commit}}").returncode != 0:
            return None
    diff = _git(root, "diff", "--name-only", f"{base}...{head}")
    log = _git(root, "log", "--format=%B%x00", f"{base}..{head}")
    if diff.returncode != 0 or log.returncode != 0:
        return None
    return diff.stdout.splitlines(), log.stdout


def _read_source(spec: str) -> str:
    return sys.stdin.read() if spec == "-" else Path(spec).read_text(encoding="utf-8")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Freeze-Gate (#53)")
    parser.add_argument("--base", default="origin/main")
    parser.add_argument("--head", default="HEAD")
    parser.add_argument("--root", default=str(ROOT))
    parser.add_argument("--files-from", default=None, help="Datei mit geaenderten Pfaden (eine je Zeile) oder -")
    parser.add_argument("--messages-from", default=None, help="Datei mit Commit-Nachrichten oder -")
    args = parser.parse_args(argv)
    root = Path(args.root)

    if args.files_from is not None:
        changed = _read_source(args.files_from).splitlines()
        messages = _read_source(args.messages_from) if args.messages_from else ""
    else:
        collected = collect_from_git(root, args.base, args.head)
        if collected is None:
            print(f"FAIL Freeze-Gate (#53): Basis {args.base!r} oder Head {args.head!r} nicht aufloesbar — fail-closed, kein stilles Gruen.")
            return 2
        changed, messages = collected

    errors = validate(changed, messages, root=root)
    if errors:
        for error in errors:
            print(f"FAIL Freeze-Gate (#53): {error}")
        return 1
    hits = frozen_hits(changed)
    note = f"{len(hits)} eingefrorene Pfade mit Freigabe" if hits else "keine eingefrorenen Pfade im Diff"
    print(f"OK Freeze-Gate (#53): {len(FROZEN)} Frozen-Pfade, {note}.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
