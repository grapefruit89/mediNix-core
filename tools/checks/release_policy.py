#!/usr/bin/env python3
"""Release-Policy-Pruefer: KalVer-Tags und Kanalregel (kein Downgrade, #92)."""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
POLICY = ROOT / "release-policy.json"
REQUIRED = (
    "schemaVersion",
    "scheme",
    "tagFormat",
    "tagPattern",
    "example",
    "description",
    "nixosChannel",
    "channelPolicy",
    "law",
)
FLAKE = ROOT / "flake.nix"


def check_channel(data: dict, flake_text: str | None = None) -> None:
    channel = data.get("nixosChannel")
    policy = data.get("channelPolicy")
    if not isinstance(channel, str) or not channel.strip():
        raise ValueError("nixosChannel fehlt")
    if not isinstance(policy, str) or not policy.strip():
        raise ValueError("channelPolicy fehlt")
    if "no-downgrade" not in policy:
        raise ValueError("channelPolicy muss die no-downgrade-Regel tragen (#92)")
    text = FLAKE.read_text(encoding="utf-8") if flake_text is None else flake_text
    pin = f'github:NixOS/nixpkgs/{channel}'
    if pin not in text:
        raise ValueError(f"flake.nix nixpkgs.url muss {pin} entsprechen (#92)")


def load_policy(path: Path = POLICY) -> dict:
    data = json.loads(path.read_text(encoding="utf-8"))
    return data


def check_tag(tag: str, data: dict) -> None:
    if not re.fullmatch(data["tagPattern"], tag):
        raise ValueError(f"Tag {tag!r} verletzt Muster {data['tagPattern']!r} ({data['scheme']})")
    if not data.get("law"):
        raise ValueError("law fehlt")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--tag", action="append", default=[])
    args = ap.parse_args()
    try:
        data = load_policy()
        check_channel(data)
        for tag in args.tag:
            check_tag(tag, data)
    except Exception as exc:  # fail-closed
        print(f"FAIL: {exc}", file=sys.stderr)
        return 1
    print("OK: Release-Policy gueltig (Channel: %s, no-downgrade)." % data["nixosChannel"])
    return 0


if __name__ == "__main__":
    sys.exit(main())
