#!/usr/bin/env python3
"""Tests fuer CrowdSec Signal-Sharing JA + Community-Blockliste (#87/#88)."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MOD = (ROOT / "5-medinix-core/51-access/516-crowdsec.nix").read_text(encoding="utf-8")

failures: list[str] = []
checks = 0


def expect(name: str, cond: bool) -> None:
    global checks
    checks += 1
    if not cond:
        failures.append(name)


expect("sharing-gate-entfernt", "signalSharing" not in MOD and "centralApi" in MOD)
expect("capi-und-enroll-plain", "LoadCredential = lib.mkForce" in MOD and "enrollKeyFile:" in MOD and "capiCredentials:" in MOD and "LoadCredentialEncrypted" not in MOD)
expect("nur-signale-kein-kontext", "share_context = false" in MOD and "share_custom = false" in MOD and "share_manual_decisions = false" in MOD and "share_tainted = false" in MOD)
expect("nur-caddy-journal-acquisition", 'source = "journalctl"' in MOD and "_SYSTEMD_UNIT=${caddyUnit}" in MOD and "source = \"file\"" not in MOD)
expect("blocklist-frische-alarm", "mediNix-crowdsec-blocklist-guard" in MOD and "Community-Blockliste veraltet" in MOD and 'OnFailure = [ "alert-ntfy@%p.service" ]' in MOD)
expect("capi-sharing-und-pull-aktiv", "sharing = true" in MOD and "pull.community = true" in MOD and "pull.blocklists = false" in MOD)
expect("blocklist-sync-ueber-cscli", "mediNix-crowdsec-blocklist-sync" in MOD and "--origin CAPI" in MOD)
expect("kein-fail-open-ohne-capi", "Enroll-Key" in MOD and "fail-closed" in MOD and "maxListAgeHours > 0" in MOD)
expect("console-enroll-optional", "nullOr lib.types.str" in MOD and "optionalAttrs (cfg.crowdsec.centralApi.enrollKeyCredential != null)" in MOD)
expect("setup-eigenes-skript", "crowdsec-setup.serviceConfig.ExecStart = lib.mkForce" in MOD and "machines add" in MOD)
expect("bouncer-register-netz", "RestrictAddressFamilies = lib.mkForce [" in MOD and '"AF_INET6"' in MOD)

expect("hub-pins-212", "autoUpdateService = true;" in MOD)
expect("setup-onfailure-212", "crowdsec-setup.unitConfig.OnFailure" in MOD and "crowdsec-update-hub.unitConfig.OnFailure" in MOD)

if failures:
    print(f"FAIL crowdsec-sharing-tests: {failures} ({checks} Checks)")
    raise SystemExit(1)
print(f"OK crowdsec-sharing-tests: {checks} Checks (Signal-Sharing aktiv, nur Signale, Community-Liste + Frische-Alarm).")
