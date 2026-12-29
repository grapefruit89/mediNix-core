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
expect("capi-plain-enroll-aus", "LoadCredential = lib.mkForce" in MOD and "capiCredentials:" in MOD and "enrollKeyFile:" not in MOD and "LoadCredentialEncrypted" not in MOD)
expect("nur-signale-kein-kontext", "share_context = false" in MOD and "share_custom = false" in MOD and "share_manual_decisions = false" in MOD and "share_tainted = false" in MOD)
expect("nur-caddy-journal-acquisition", 'source = "journalctl"' in MOD and "_SYSTEMD_UNIT=${caddyUnit}" in MOD and "source = \"file\"" not in MOD)
expect("blocklist-frische-alarm", "mediNix-crowdsec-blocklist-guard" in MOD and "community blocklist stale" in MOD and 'OnFailure = [ "alert-ntfy@%p.service" ]' in MOD)
expect("capi-sharing-und-pull-aktiv", "sharing = true" in MOD and "pull.community = true" in MOD and "pull.blocklists = false" in MOD)
expect("blocklist-sync-ueber-cscli", "mediNix-crowdsec-blocklist-sync" in MOD and "--origin CAPI" in MOD)
expect("kein-fail-open-ohne-capi", "enroll" in MOD and "fail-closed" in MOD and "maxListAgeHours > 0" in MOD)
expect("console-enroll-deaktiviert-236", "nullOr lib.types.str" in MOD and "enrollKeyCredential == null" in MOD and "console enroll" in MOD)
expect("setup-eigenes-skript", "crowdsec-setup.serviceConfig.ExecStart = lib.mkForce" in MOD and "machines add" in MOD)
expect("bouncer-register-netz", "RestrictAddressFamilies =" in MOD and "lib.mkForce [" in MOD and '"AF_INET6"' in MOD)

expect("hub-pins-212", "autoUpdateService = true;" in MOD)
expect("setup-onfailure-212", "crowdsec-setup.unitConfig.OnFailure" in MOD and "crowdsec-update-hub.unitConfig.OnFailure" in MOD)

# #236 secret-leak regression pins: no secret in argv/env/log.
expect("kein-enroll-argv-236", "console enroll" not in MOD.split("crowdsecSetup =")[1].split("cscliLocalConfig")[0] and "$(<" not in MOD)
expect("bouncer-key-0400-236", 'chmod 0400 "$key_tmp"' in MOD and 'chmod 0400 "$key_file"' in MOD and "chmod 0440" not in MOD)
expect("bouncer-stderr-getrennt-236", '>"$key_tmp" 2>"$err_file"' in MOD and "2>&1" not in MOD)
expect("fehlerlog-0600-ohne-key-236", 'chmod 0600 "$log"' in MOD and "chmod 0644" not in MOD and 'cat "$key_file"' not in MOD)
expect("secrets-audit-236", "mediNix-crowdsec-secrets-audit" in MOD and 'requires = [ "mediNix-crowdsec-secrets-audit.service" ]' in MOD and 'before = [ "crowdsec-setup.service" ]' in MOD and "allowPlainCredentialFilesUntil" in MOD and 'ExecStartPre = [ "+${secretsAudit}" ]' not in MOD)
expect("audit-exakte-modi-236", 'check_exact /var/lib/crowdsec-firewall-bouncer-register/api-key.cred "bouncer API key" "400"' in MOD and '"bouncer register log" "600"' in MOD and '"LAPI credentials" "400|600"' in MOD and "440|640" not in MOD and "check_no_other" not in MOD)
expect("audit-symlink-236", 'if [ -L "$1" ]' in MOD)
expect("audit-owner-236", 'stat -c %U "$1"' in MOD and "not root:root" in MOD)
expect("register-failclosed-236", 'chmod 0400 "$key_file" || true' not in MOD and 'chmod 0600 "$log" || true' not in MOD and '[ ! -s "$key_tmp" ]' in MOD)
expect("frist-format-236", "is not a valid YYYY-MM-DD date (#236)" in MOD and "date -u -d" in MOD)
expect("sektionen-516", "# _0 foundation" in MOD and "# _1 access" in MOD and "# _2 security" in MOD and "# _7 maintenance" in MOD and "# _9 guardrails" in MOD)

if failures:
    print(f"FAIL crowdsec-sharing-tests: {failures} ({checks} Checks)")
    raise SystemExit(1)
print(f"OK crowdsec-sharing-tests: {checks} Checks (Signal-Sharing aktiv, nur Signale, Community-Liste + Frische-Alarm).")

