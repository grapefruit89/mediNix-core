#!/usr/bin/env python3
"""Tests fuer Zeit-Bootstrap (#103): Untergrenze, Zeit-Gate, kein Klartext-NTP."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BASE = (ROOT / "5-medinix-core/50-foundation/500-host-baseline.nix").read_text(encoding="utf-8")
ACME = (ROOT / "5-medinix-core/51-access/514-acme.nix").read_text(encoding="utf-8")
CADDY = (ROOT / "5-medinix-core/51-access/511-caddy.nix").read_text(encoding="utf-8")
POCKET = (ROOT / "5-medinix-core/51-access/512-pocket-id.nix").read_text(encoding="utf-8")
GUARD = (ROOT / "5-medinix-core/59-guardrails/592-architecture-guardrails.nix").read_text(encoding="utf-8")

failures: list[str] = []
checks = 0


def expect(name: str, cond: bool) -> None:
    global checks
    checks += 1
    if not cond:
        failures.append(name)


expect("floor-datei-und-clamp", "timeFloorFile" in BASE and 'date -u -s "@$floor"' in BASE)
expect("dienst-vor-chrony", "mediNix-time-bootstrap" in BASE and '"chronyd.service"' in BASE)
expect("zeit-gate-mit-timeout-und-alarm", "mediNix-time-gate" in BASE and "gateTimeoutSec" in BASE and "systemd-time-wait-sync" in BASE and "TimeoutStartSec" in BASE and "LAN-Notbetrieb" in BASE and 'OnFailure = [ "alert-ntfy@%p.service" ]' in BASE)
expect("acme-wartet-auf-zeit-gate", 'mediNix-time-gate.service' in ACME and 'requires = lib.optional' in ACME)
expect("caddy-startet-ohne-zeit-gate", '"time-sync.target"' not in CADDY and "/var/lib/acme/" in CADDY)
expect("pocket-id-nach-zeit-gate", "mediNix-time-gate.service" in POCKET)
expect("kein-unauth-ntp", "[mediNix/nts] Unauthentifiziertes NTP" in GUARD and "enableNTS" in GUARD)

if failures:
    print(f"FAIL time-bootstrap-tests: {failures} ({checks} Checks)")
    raise SystemExit(1)
print(f"OK time-bootstrap-tests: {checks} Checks (Untergrenze, Zeit-Gate ACME/Caddy/OIDC, NTS-only).")
