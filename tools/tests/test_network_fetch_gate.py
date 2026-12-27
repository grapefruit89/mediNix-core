#!/usr/bin/env python3
"""Tests fuer Netzabruf-Gate (#169)."""
import json
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/checks"))
import network_fetch_gate as g  # noqa: E402

failures = []
checks = 0


def expect(name, cond):
    global checks
    checks += 1
    if not cond:
        failures.append(name)


def make_root(tmp: Path, text: str, entries: list | None = None):
    (tmp / "a.nix").write_text(text, encoding="utf-8")
    inv = tmp / "tools/checks/network-fetch-inventory.json"
    inv.parent.mkdir(parents=True, exist_ok=True)
    inv.write_text(json.dumps({"schema": "medinix-network-fetches/v1", "entries": entries or []}), encoding="utf-8")
    return tmp


expect("bestand-gruen", g.validate(ROOT) == [])
entries, parse_errors = g.parse(ROOT)
expect("bestand-ohne-builtins-fetch", not any("builtins.fetch" in e for e in parse_errors))
expect("bestand-alle-hashes", all(e["hash"] for e in entries))
with tempfile.TemporaryDirectory() as d:
    tmp = Path(d)
    good = 'let x = pkgs.fetchurl { url = "https://example.invalid/v1.0.0.tar.gz"; hash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="; };\n'
    good_entries = [{"path": "a.nix", "helper": "fetchurl", "id": "url:https://example.invalid/v1.0.0.tar.gz", "hash": "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="}]
    make_root(tmp, good, good_entries)
    expect("pinned-gruen", g.validate(tmp) == [])
    make_root(tmp, good.replace("v1.0.0", "@latest"), good_entries)
    e = g.validate(tmp)
    expect("latest-rot", any("@latest" in x or "nicht gepinnt" in x or "nicht im Inventar" in x for x in e))
    make_root(tmp, good.replace('hash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";', ''), good_entries)
    expect("ohne-hash-rot", any("ohne sha256-Hash" in x for x in g.validate(tmp)))
    make_root(tmp, good + 'let y = builtins.fetchurl "https://example.invalid/x";\n', good_entries)
    expect("builtins-fetch-rot", any("builtins.fetch*" in x for x in g.validate(tmp)))
    make_root(tmp, good, [])
    expect("ungepinnt-inventar-rot", any("nicht im Inventar" in x for x in g.validate(tmp)))
    make_root(tmp, good, good_entries + [{"path": "a.nix", "helper": "fetchurl", "id": "url:https://example.invalid/weg", "hash": "sha256-BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB="}])
    expect("veraltetes-inventar-rot", any("nicht mehr im Code" in x for x in g.validate(tmp)))

if failures:
    print(f"FAIL network-fetch-gate-tests: {failures} ({checks} Checks)")
    raise SystemExit(1)
print(f"OK network-fetch-gate-tests: {checks} Checks (Bestand gruen, @latest/builtins/ungepinnt/Inventar rot).")
