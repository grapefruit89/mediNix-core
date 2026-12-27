#!/usr/bin/env python3
"""Verfassungs-Gate (#131): Vorrangregel, Links und Backtick-Pfade der Gesetz-Dokumente.

Keine Prosa, keine Fristen: Das Gate prueft mechanisch, dass die vier
Schichten in der richtigen Rangfolge stehen (Gesetz > Profil > Pruefer >
Befund), dass alle relativen Markdown-Links aufloesen und dass die im Gesetz
in Backticks genannten Dateipfade im Bestand existieren.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GESETZ = ROOT / "docs/gesetz/00-gesetz.md"
PROFIL = ROOT / "docs/gesetz/05-profil.md"
LAYERS = ("Gesetz", "Profil", "Prüfer", "Befund")
LINK = re.compile(r"\[[^\]]+\]\(([^)]+)\)")
BACKTICK = re.compile(r"`([^`\n]+)`")
FENCE = re.compile(r"```.*?```", re.S)
# Schichtnamen ohne Datei im Bestand (dokumentierte Konzeptpfade, keine toten Links).
CONCEPTUAL_PATHS = frozenset({"01-pruefung.md", "befunde/"})
PATH_HINT = (".md", ".nix", ".json", ".py", ".tsv", "/")


def _path_like(token: str) -> bool:
    if not any(hint in token for hint in PATH_HINT):
        return False
    # Platzhalter, Muster, Formeln und reine Endungen sind keine Pfade.
    if token.startswith(".") or any(ch in token for ch in "<>*=({}[] "):
        return False
    if token.endswith(":"):
        return False
    return "/" in token or token.endswith((".md", ".nix", ".json", ".py", ".tsv"))


def _resolves(token: str, bases: tuple[Path, ...]) -> bool:
    return any((base / token.rstrip("/")).exists() for base in bases)


def validate(
    gesetz_text: str,
    profil_text: str,
    root: Path,
    *,
    bases: tuple[Path, ...] | None = None,
) -> list[str]:
    errors: list[str] = []
    positions = [gesetz_text.find(f"| **{layer}** |") for layer in LAYERS]
    if any(p < 0 for p in positions):
        errors.append("Vorrang-Tabelle: mindestens eine Schicht fehlt.")
    elif positions != sorted(positions):
        errors.append("Vorrang-Tabelle: Reihenfolge Gesetz > Profil > Pruefer > Befund verletzt.")
    if "> **Rang.**" not in gesetz_text:
        errors.append("Rang-Satz fehlt in 00-gesetz.md.")
    law_base = GESETZ.parent if bases is None else bases[0]
    lookup = bases or (law_base, root, root / "5-medinix-core")
    for name, text, base in (("00-gesetz.md", gesetz_text, law_base), ("05-profil.md", profil_text, PROFIL.parent)):
        for match in LINK.finditer(text):
            target = match.group(1).strip()
            if target.startswith(("http://", "https://", "#", "mailto:")):
                continue
            path_part = target.split("#", 1)[0]
            if not path_part:
                continue
            if not (base / path_part).resolve().exists():
                errors.append(f"{name}: toter relativer Link {target!r}")
    law_plain = FENCE.sub("", gesetz_text)
    for match in BACKTICK.finditer(law_plain):
        token = match.group(1).strip()
        if not _path_like(token) or token in CONCEPTUAL_PATHS:
            continue
        if not _resolves(token, lookup):
            errors.append(f"00-gesetz.md: toter Backtick-Pfad {token!r}")
    return errors


def check_files(
    gesetz_path: Path = GESETZ,
    profil_path: Path = PROFIL,
    root: Path | None = None,
) -> list[str]:
    root = root or ROOT
    return validate(
        gesetz_path.read_text(encoding="utf-8"),
        profil_path.read_text(encoding="utf-8"),
        root,
        bases=(gesetz_path.parent, root, root / "5-medinix-core"),
    )


def main() -> int:
    errors = check_files()
    if errors:
        for error in errors:
            print(f"FAIL: {error}")
        return 1
    print("OK: Verfassungs-Gate (#131): Vorrang Gesetz > Profil > Pruefer > Befund, Links und Backtick-Pfade gueltig.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
