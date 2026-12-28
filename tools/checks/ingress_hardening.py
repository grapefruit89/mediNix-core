#!/usr/bin/env python3
"""Ingress-Haertung (#21/#30/#100/#31/#225): deklarierte Invarianten statt Prosa.

Prueft gegen 511/512: Baseline-Header ohne HSTS auf .lan/Catch-All,
handle_errors fail-closed, persist_config off (Nix bleibt SSoT),
Log-Redaktion (Referer/API-Key/Access-Token), Pocket-ID-Admin-API
(/api/admin/*) auf dem WAN-IdP-vhost nur aus private_ranges (K-02),
Pocket-ID-Defaults explizit (Signups/E-Mail-Codes aus, Rate-Limit an,
keine Query-Args im Log, keine Icon-Library, keine unsicheren
Callback-URLs, K-04). Host-Beweise (Routen-Matrix live,
Callback-Drift) bleiben Rest-Issues.
"""
from __future__ import annotations
import sys
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
CADDY = ROOT / "5-medinix-core/51-access/511-caddy.nix"
POCKET = ROOT / "5-medinix-core/51-access/512-pocket-id.nix"
CADDY_NEED = ["baselineHeaders", "errorHandler", "handle_errors",
 "persist_config off", "request>headers>Referer delete",
 "request>headers>X-Api-Key delete",
 "request>headers>X-Auth-Request-Access-Token delete",
 "${lib.optionalString isLocal baselineHeaders}",
 "path /api/admin/*", "not remote_ip private_ranges",
 "respond @admin-outside 403"]
POCKET_NEED = ['healthPath = "/healthz"', "ANALYTICS_DISABLED = true",
 "VERSION_CHECK_DISABLED = true", "LOG_JSON = true",
 "LOG_QUERY_ARGS = false", 'ALLOW_USER_SIGNUPS = "disabled"',
 'EMAIL_LOGIN_CODES = "disabled"', "DISABLE_RATE_LIMITING = false",
 'ICON_LIBRARY_URL = "disabled"', "ALLOW_INSECURE_CALLBACK_URLS = false"]
def validate(caddy: str, pocket: str) -> list[str]:
    errors = [f"511: {n} fehlt" for n in CADDY_NEED if n not in caddy]
    errors += [f"512: {n} fehlt" for n in POCKET_NEED if n not in pocket]
    if "Strict-Transport-Security" in caddy.split("baselineHeaders = ''")[1].split("'';")[0] if "baselineHeaders = ''" in caddy else False:
        errors.append("511: HSTS in Baseline (gehoert nur auf HTTPS)")
    return errors
def main() -> int:
    errors = validate(CADDY.read_text(), POCKET.read_text())
    for e in errors: print(f"FAIL: {e}")
    if errors: return 1
    print("OK: Ingress-Haertung (#21/#30/#100/#31/#225): Baseline/handle_errors/persist_config/Log-Redaktion/Admin-API-Sperre + Pocket-Defaults explizit.")
    return 0
if __name__ == "__main__":
    sys.exit(main())
