#!/usr/bin/env python3
"""Release-Policy-Pruefer: CalVer-Tags, Kanalregel (#92), Lock-Takt/Rollback (#157), Changelog (#70)."""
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
LAW_DOC = ROOT / "docs/RELEASE-POLICY.md"
ROLLBACK_WEGE = ("boot-menu-generation", "nixos-rebuild switch --rollback", "git revert")
DOC_ANKER = ("Lock-Update-Takt", "nur im PR", "diff-closures", "nvd",
             "Boot-Menü", "--rollback", "git revert", "erst nach Deploy")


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


def check_lock_policy(data: dict, doc_text: str | None = None) -> None:
    """#157: Lock-Takt, Closure-Diff und Rollback sind Policy, nicht Folklore.

    Fail-closed: fehlt ein Feld oder ein Doku-Anker, wird es rot statt still
    zu veralten. Werte stehen nur in release-policy.json (SSoT).
    """
    lock = data.get("lockUpdate")
    if not isinstance(lock, dict):
        raise ValueError("lockUpdate fehlt in release-policy.json (#157)")
    if lock.get("cadence") != "weekly":
        raise ValueError("lockUpdate.cadence muss weekly sein (#157)")
    if lock.get("lockFile") != "flake.lock":
        raise ValueError("lockUpdate.lockFile muss flake.lock sein (#157)")
    if lock.get("onlyInPullRequest") is not True:
        raise ValueError("flake.lock darf nur im PR geaendert werden (#157)")
    if "diff-closures" not in str(lock.get("diff", "")):
        raise ValueError("lockUpdate.diff muss den Closure-Diff nennen (#157)")
    if tuple(lock.get("rollback") or ()) != ROLLBACK_WEGE:
        raise ValueError("lockUpdate.rollback muss alle drei Wege tragen (#157)")
    if lock.get("tagOnlyAfterDeploy") is not True:
        raise ValueError("Tag erst nach Deploy (#157/#70)")
    text = LAW_DOC.read_text(encoding="utf-8") if doc_text is None else doc_text
    for anker in DOC_ANKER:
        if anker not in text:
            raise ValueError(f"RELEASE-POLICY.md ohne Anker {anker!r} (#157)")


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
        check_lock_policy(data)
        for tag in args.tag:
            check_tag(tag, data)
    except Exception as exc:  # fail-closed
        print(f"FAIL: {exc}", file=sys.stderr)
        return 1
    print("OK: Release-Policy gueltig (Channel: %s, no-downgrade, Lock-Takt weekly, Rollback 3 Wege)." % data["nixosChannel"])
    return 0


if __name__ == "__main__":
    sys.exit(main())
