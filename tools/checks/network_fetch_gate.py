#!/usr/bin/env python3
"""Netzabruf-Gate (#169): fetch-* inventarisieren, Hash/Version erzwingen.

Prueft alle .nix-Dateien (ohne .git/docs/archive):
- fetchurl/fetchzip/fetchgit/fetchTarball/fetchFromGitHub muessen Hash und
  feste Version/Rev/Tag tragen; @latest und Branch-Namen (main/master) sind rot.
- builtins.fetchurl/fetchTarball/fetchGit/fetchTree sind im Code verboten.
- Jeder Abruf muss exakt in tools/checks/network-fetch-inventory.json stehen
  (kein ungepflegter oder veralteter Eintrag).

`--write` schreibt das Inventar aus dem aktuellen Bestand (auf main ausfuehren).
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
INVENTORY = ROOT / "tools/checks/network-fetch-inventory.json"
FETCH_CALL = re.compile(r"\b(?:(?:pkgs|builtins)\.)?(fetchurl|fetchFromGitHub|fetchzip|fetchgit|fetchTarball)\s*\{")
BUILTIN_FETCH = re.compile(r"\bbuiltins\.(?:fetchurl|fetchTarball|fetchGit|fetchTree)\b")
STRING_VALUE = r'"([^"\n]*)"'
UNPINNED_RE = re.compile(r"@latest\b|refs/heads/|\b(main|master|HEAD)\b")


def _skip_dirs(root: Path):
    for p in sorted(root.rglob("*.nix")):
        rel = p.relative_to(root).as_posix()
        if rel.startswith((".git/", "docs/archive/", "result")):
            continue
        yield p


def _block_at(text: str, open_idx: int) -> tuple[str, int]:
    depth = 0
    i = open_idx
    in_str = False
    esc = False
    while i < len(text):
        ch = text[i]
        if in_str:
            if esc:
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == '"':
                in_str = False
        else:
            if ch == '"':
                in_str = True
            elif ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
                if depth == 0:
                    return text[open_idx : i + 1], i + 1
        i += 1
    raise ValueError("unbalancierter fetch-Block")


def _str_attr(block: str, name: str) -> str | None:
    m = re.search(rf"\b{re.escape(name)}\s*=\s*{STRING_VALUE}", block)
    return m.group(1) if m else None


def parse(root: Path = ROOT) -> tuple[list[dict[str, str]], list[str]]:
    entries: list[dict[str, str]] = []
    errors: list[str] = []
    for path in _skip_dirs(root):
        rel = path.relative_to(root).as_posix()
        text = path.read_text(encoding="utf-8", errors="replace")
        for m in BUILTIN_FETCH.finditer(text):
            line = text.count("\n", 0, m.start()) + 1
            errors.append(f"{rel}:{line}: builtins.fetch* ist verboten (nur gepinnte fetch-* mit Hash)")
        for m in FETCH_CALL.finditer(text):
            helper = m.group(1)
            if helper.startswith("builtins."):
                continue
            line = text.count("\n", 0, m.start()) + 1
            try:
                block, _ = _block_at(text, m.end() - 1)
            except ValueError as exc:
                errors.append(f"{rel}:{line}: {exc}")
                continue
            has_hash = re.search(r'\b(?:hash|sha256)\s*=\s*"sha256-[A-Za-z0-9+/=_-]+"', block) or re.search(r'\bsha256\s*=\s*"[0-9a-f]{64}"', block)
            if not has_hash:
                errors.append(f"{rel}:{line}: {helper} ohne sha256-Hash")
            pinned_ok = True
            if helper == "fetchFromGitHub":
                owner = _str_attr(block, "owner")
                repo = _str_attr(block, "repo")
                rev = _str_attr(block, "rev")
                tag = _str_attr(block, "tag")
                if not owner or not repo:
                    errors.append(f"{rel}:{line}: fetchFromGitHub braucht owner und repo")
                    pinned_ok = False
                if not (rev or tag):
                    errors.append(f"{rel}:{line}: fetchFromGitHub braucht rev oder tag")
                    pinned_ok = False
                value = rev or tag or ""
                if not value or UNPINNED_RE.search(value):
                    errors.append(f"{rel}:{line}: fetchFromGitHub nicht gepinnt ({value!r})")
                    pinned_ok = False
                ident = f"github:{owner}/{repo}@{value}"
            else:
                url = _str_attr(block, "url")
                if not url:
                    errors.append(f"{rel}:{line}: {helper} braucht url")
                    pinned_ok = False
                if url and UNPINNED_RE.search(url):
                    errors.append(f"{rel}:{line}: {helper} URL nicht gepinnt (@latest/Branch): {url}")
                    pinned_ok = False
                hash_m = re.search(r'\b(?:hash|sha256)\s*=\s*"(sha256-[A-Za-z0-9+/=_-]+|[0-9a-f]{64})"', block)
                ident = f"url:{url or '?'}"
            if pinned_ok:
                hash_m = re.search(r'\b(?:hash|sha256)\s*=\s*"(sha256-[A-Za-z0-9+/=_-]+|[0-9a-f]{64})"', block)
                entries.append({"path": rel, "helper": helper, "id": ident, "hash": hash_m.group(1) if hash_m else ""})
    return entries, errors


def _key(e: dict[str, str]) -> tuple[str, str, str, str]:
    return (e.get("path", ""), e.get("helper", ""), e.get("id", ""), e.get("hash", ""))


def validate(root: Path = ROOT, inventory_path: Path | None = None) -> list[str]:
    entries, errors = parse(root)
    inv_path = inventory_path or (root / "tools/checks/network-fetch-inventory.json")
    try:
        inv = json.loads(inv_path.read_text(encoding="utf-8"))
        expected = inv["entries"]
    except Exception as exc:
        return errors + [f"Inventar nicht lesbar ({inv_path}): {exc}"]
    got = {_key(e) for e in entries}
    want = {_key(e) for e in expected}
    for missing in sorted(want - got):
        errors.append(f"{missing[0]}: Inventar-Eintrag nicht mehr im Code gefunden: {missing[1]} {missing[2]}")
    for extra in sorted(got - want):
        errors.append(f"{extra[0]}: Abruf nicht im Inventar: {extra[1]} {extra[2]}")
    return errors


def write_inventory(root: Path = ROOT, inventory_path: Path | None = None) -> int:
    entries, errors = parse(root)
    if errors:
        for error in errors:
            print(f"FAIL: {error}")
        return 1
    inv_path = inventory_path or (root / "tools/checks/network-fetch-inventory.json")
    inv_path.write_text(
        json.dumps({"schema": "medinix-network-fetches/v1", "entries": sorted(entries, key=_key)}, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"Inventar geschrieben: {len(entries)} Abrufe -> {inv_path}")
    return 0


def main() -> int:
    if "--write" in sys.argv[1:]:
        return write_inventory()
    errors = validate()
    if errors:
        for error in errors:
            print(f"FAIL: {error}")
        return 1
    entries, _ = parse()
    print(f"OK: Netzabruf-Gate: {len(entries)} gepinnte/inventarisierte fetch-Abrufe, 0 builtins.fetch, 0 @latest")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
