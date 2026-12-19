#!/usr/bin/env python3
"""Release-Tag-Pruefung gegen die einzige SSoT release-policy.json."""
from __future__ import annotations
import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
POLICY = ROOT / "release-policy.json"
REQUIRED = ("schemaVersion", "scheme", "tagFormat", "tagPattern", "example", "description", "law")

def load_policy(path: Path = POLICY) -> dict:
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, dict) or data.get("schemaVersion") != 1:
        raise ValueError("release-policy.json: schemaVersion muss 1 sein")
    missing = [k for k in REQUIRED if k not in data]
    if missing:
        raise ValueError("release-policy.json: Pflichtfelder fehlen: " + ", ".join(missing))
    if data["scheme"] != "YY.MM.DD" or data["tagFormat"] != "YY.MM.DD":
        raise ValueError("release-policy.json: scheme/tagFormat muss YY.MM.DD sein")
    pattern = re.compile(data["tagPattern"])
    if not pattern.fullmatch(data["example"]):
        raise ValueError("release-policy.json: example passt nicht zu tagPattern")
    if not (ROOT / data["law"]).is_file():
        raise ValueError("release-policy.json: law-Dokument fehlt: " + data["law"])
    return data

def check_tag(tag: str, data: dict) -> None:
    if not re.fullmatch(data["tagPattern"], tag):
        raise ValueError(f"Tag {tag!r} verletzt {data['scheme']} ({data['tagPattern']})")

def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--tag", action="append", default=[])
    args = ap.parse_args()
    try:
        data = load_policy()
        for tag in args.tag:
            check_tag(tag, data)
    except Exception as exc:  # fail-closed
        print(f"FEHLER: {exc}", file=sys.stderr)
        return 1
    print(f"OK release-policy: {data['scheme']} ({len(args.tag)} Tags geprueft)")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
