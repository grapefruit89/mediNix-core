#!/usr/bin/env python3
"""Gate zu Issue #124: Logging-Invarianten gegen 500/503/507 + Inventar.

- journald einzige lokale Senke, Upload nur HTTPS/Loopback-HTTP (507).
- Retention gesetzt: SystemMaxUse + MaxRetentionSec + SystemKeepFree (500).
- Shipper/logrotate gebannt (BANNED), Inventar nennt min(Zeit, Cap).
"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
F = ROOT / "5-medinix-core/50-foundation"
DOC = ROOT / "docs/LOGGING-INVENTORY.md"


def check(t500, t503, t507, banned, doc):
    errors = []
    for needle in ("SystemMaxUse=500M", "MaxRetentionSec=2week", "SystemKeepFree"):
        if needle not in t500:
            errors.append(f"500 ohne {needle}")
    if "einzige lokale Log-Senke" not in t503:
        errors.append("503 ohne journald-als-einzige-Senke")
    if "http:// nur fuer explizites 127.0.0.1" not in t507:
        errors.append("507 ohne Loopback-HTTP-Schranke (fail-closed)")
    if "systemd-journal-upload" not in t507:
        errors.append("507 ohne nativen journal-upload")
    for shipper in ("vector", "promtail", "fluent-bit", "logrotate"):
        if shipper not in banned:
            errors.append(f"BANNED ohne {shipper}")
    for needle in ("min(2week", "keine Garantie", "ohne Eintrag verboten", "ganze Journal"):
        if needle not in doc:
            errors.append(f"Inventar ohne '{needle}'")
    return errors


def main():
    t500 = (F / "500-host-baseline.nix").read_text(encoding="utf-8")
    t503 = (F / "503-policies.nix").read_text(encoding="utf-8")
    t507 = (F / "507-observability-baseline.nix").read_text(encoding="utf-8")
    banned = (F / "BANNED_TECHNOLOGIES.md").read_text(encoding="utf-8")
    doc = DOC.read_text(encoding="utf-8")
    errors = check(t500, t503, t507, banned, doc)
    assert check(t500.replace("MaxRetentionSec=2week", ""), t503, t507, banned, doc), "Mutation Retention weg nicht rot"
    assert check(t500, t503, t507.replace("127.0.0.1", "collector"), banned, doc), "Mutation HTTP-LAN nicht rot"
    assert check(t500, t503, t507, banned.replace("logrotate", "x"), doc), "Mutation logrotate-Ban weg nicht rot"
    assert check(t500, t503, t507, banned, doc.replace("keine Garantie", "Garantie")), "Mutation Retention-Schoenfaerbung nicht rot"
    print("logging-coverage-124: 500/503/507/BANNED/Inventar geprueft, 4 Mutationen rot")
    if errors:
        print("FAIL:", *errors, sep="\n  ")
        return 1
    print("OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
