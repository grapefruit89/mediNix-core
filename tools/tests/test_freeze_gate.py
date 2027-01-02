#!/usr/bin/env python3
"""Negativtests Freeze-Gate (#53): Frozen-Aenderung ohne Trailer MUSS rot."""
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "checks"))
import freeze_gate as fg  # noqa: E402

failures: list[str] = []
checks = 0


def expect(name: str, cond: bool) -> None:
    global checks
    checks += 1
    if not cond:
        failures.append(name)


GESETZ = "docs/gesetz/00-gesetz.md"
FREIGABE = "feat: Gesetz Art. 11 schaerfen\n\nFreeze-Freigabe: #53 Artikelverfahren nach §6, Luigi-Entscheidung\n"

# Positiv: kein Frozen-Pfad, Frozen mit Freigabe, leeres Diff.
expect("kein-frozen-ok", fg.validate(["tools/checks/cve_policy.py", "README.md"], "") == [])
expect("frozen-mit-freigabe-ok", fg.validate([GESETZ], FREIGABE) == [])
expect("leer-ok", fg.validate([], "") == [])
expect("duplikate-dedup", fg.frozen_hits([GESETZ, GESETZ]) == [GESETZ])

# Negativ: Frozen ohne / mit kaputtem Trailer muss rot werden.
expect("frozen-ohne-trailer-rot", fg.validate([GESETZ], "feat: Gesetz aendern") != [])
expect("trailer-ohne-issue-rot", fg.validate([GESETZ], "Freeze-Freigabe: einfach so bitte durchlassen") != [])
expect("trailer-begruendung-zu-kurz-rot", fg.validate([GESETZ], "Freeze-Freigabe: #53 ok") != [])
expect("trailer-nur-im-text-rot", fg.validate([GESETZ], "siehe Freeze-Freigabe: #53 Begruendung steht hier") != [])
expect("gate-selbst-frozen", fg.validate(["tools/checks/freeze_gate.py"], "") != [])
expect("decimal-engine-frozen", fg.validate(["5-medinix-core/50-foundation/501-decimal-engine.nix"], "") != [])
expect("factory-frozen", fg.validate(["5-medinix-core/lib/framework.nix"], "") != [])

# Drift: fehlender Frozen-Pfad im Bestand ist rot, nicht still entfroren.
with tempfile.TemporaryDirectory() as tmp:
    expect("fehlender-frozen-pfad-rot", fg.validate([], "", root=Path(tmp)) != [])

# Integration: echtes Git-Repo, Basis unaufloesbar = Exit 2 (fail-closed),
# Frozen-Commit ohne Trailer = 1, mit Trailer = 0.
with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    for path in fg.FROZEN:
        target = root / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text("basis\n", encoding="utf-8")
    (root / "README.md").write_text("basis\n", encoding="utf-8")

    def git(*args: str) -> None:
        subprocess.run(["git", *args], cwd=root, check=True, capture_output=True, text=True)

    git("init", "-q", "-b", "main")
    git("config", "user.email", "test@example.invalid")
    git("config", "user.name", "Freeze Test")
    git("add", "-A")
    git("commit", "-qm", "basis")
    git("checkout", "-qb", "pr")
    (root / GESETZ).write_text("geaendert\n", encoding="utf-8")
    git("add", "-A")
    git("commit", "-qm", "gesetz ohne freigabe")
    gate = [sys.executable, "-B", str(Path(fg.__file__)), "--root", str(root)]
    r = subprocess.run([*gate, "--base", "main"], capture_output=True, text=True, check=False)
    expect("git-frozen-ohne-trailer-exit1", r.returncode == 1)
    r = subprocess.run([*gate, "--base", "gibt-es-nicht"], capture_output=True, text=True, check=False)
    expect("git-basis-fehlt-exit2", r.returncode == 2)
    git("commit", "-q", "--amend", "-m", FREIGABE)
    r = subprocess.run([*gate, "--base", "main"], capture_output=True, text=True, check=False)
    expect("git-frozen-mit-trailer-exit0", r.returncode == 0)

if failures:
    print(f"FAIL freeze-gate-tests: {failures} ({checks} Checks)")
    raise SystemExit(1)
print(f"OK freeze-gate-tests: {checks} Checks (Frozen ohne Trailer rot, mit Trailer gruen, Basis fehlt fail-closed).")
