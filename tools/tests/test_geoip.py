#!/usr/bin/env python3
"""Tests fuer GeoIP #87/#88: IPinfo Lite + X4B, fail-closed, log-only."""
from __future__ import annotations

import importlib.util
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "packages/geoip-allow/build_allow_sets.py"
MODULE = ROOT / "5-medinix-core/52-security/528-geoip.nix"

spec = importlib.util.spec_from_file_location("geoip_allow", SCRIPT)
geo = importlib.util.module_from_spec(spec)
assert spec.loader is not None
spec.loader.exec_module(geo)

failures: list[str] = []
checks = 0


def expect(name: str, cond: bool) -> None:
    global checks
    checks += 1
    if not cond:
        failures.append(name)


rows = [
    {"network": "81.1.0.0/16", "country": "DE", "asn": "3320", "as_name": "Deutsche Telekom AG"},
    {"network": "82.2.0.0/16", "country": "DE", "asn": "24940", "as_name": "Hetzner Online GmbH"},
    {"network": "83.3.0.0/16", "country": "DE", "asn": "9009", "as_name": "Telekom Cloud"},
    {"network": "84.4.0.0/16", "country": "US", "asn": "1", "as_name": "Example"},
    {"network": "85.5.0.0/16", "country": "AT", "asn": "2", "as_name": "Privat ISP"},
    {"network": "86.6.0.0/16", "country": "LT", "asn": "3", "as_name": "Hosting Ltd"},
]
# X4B blockt 85.5.0.0/16 trotz erlaubtem Land.
blocked = (
    [int(geo.ipaddress.ip_address("85.5.0.0"))],
    [int(geo.ipaddress.ip_address("85.5.255.255"))],
)

kept = geo.build({"DE", "AT", "LT"}, rows, blocked, min_cidrs=1)
expect("ipinfo-erlaubt-residential", "81.1.0.0/16" in kept)
real_row = {
    "network": "87.7.0.0/16",
    "country": "Germany",
    "country_code": "DE",
    "asn": "AS3320",
    "as_name": "Deutsche Telekom AG",
    "as_domain": "telekom.de",
}
kept_real = geo.build({"DE"}, [real_row], blocked, min_cidrs=1)
expect("ipinfo-country-code", "87.7.0.0/16" in kept_real)
expect("x4b-blockt-at", "85.5.0.0/16" not in kept)
expect("hosting-name-blockt", "82.2.0.0/16" not in kept and "86.6.0.0/16" not in kept)
expect("isp-schlaegt-hosting", "83.3.0.0/16" in kept)
expect("land-blockt", "84.4.0.0/16" not in kept)

try:
    geo.build({"DE"}, rows, blocked, min_cidrs=500)
    expect("min-cidrs-bricht-ab", False)
except SystemExit:
    expect("min-cidrs-bricht-ab", True)

with tempfile.TemporaryDirectory() as tmp:
    log_only = Path(tmp) / "log.nft"
    enforce = Path(tmp) / "enf.nft"
    geo.emit(str(log_only), ["80.1.0.0/16"], ["80", "443"], "log-only")
    geo.emit(str(enforce), ["80.1.0.0/16"], ["80", "443"], "enforce")
    log_text = log_only.read_text()
    enf_text = enforce.read_text()
    expect("intern-zuerst", log_text.index("medinix_internal_v4") < log_text.index("@allow4"))
    expect("log-only-loggt-und-erlaubt", 'log prefix "geoip-drop "' in log_text and "counter accept" in log_text)
    expect("enforce-droppt", "counter drop" in enf_text)
    expect("udp443-allowlist", "udp dport 443 ip saddr @allow4 counter accept" in enf_text)

module_text = MODULE.read_text()
expect("modul-fail-closed-drop", "counter drop" in module_text and "udp dport 443 counter drop" in module_text)
expect("modul-log-only-default", 'default = "log-only";' in module_text)
expect("modul-ipinfo-token-pflicht", "ipinfoTokenCredential" in module_text and "IPinfo Lite" in module_text)
expect("modul-sealed-loadcredential", "LoadCredentialEncrypted = lib.optional (" in module_text and "LoadCredential = lib.optional (" not in module_text)
expect("ipinfo-url-gzip", geo.IPINFO_URL == "https://ipinfo.io/data/ipinfo_lite.csv.gz?token=")
expect("sharing-aktiv", "centralApi" in (ROOT / "5-medinix-core/51-access/516-crowdsec.nix").read_text() and "signalSharing" not in (ROOT / "5-medinix-core/51-access/516-crowdsec.nix").read_text())
expect("scharfschalt-kriterium", "enforceAfterDays" in module_text and "enforceEvidenceFile" in module_text)
good_evidence = {
    "observation_days": 7,
    "legit_private_blocked": 0,
    "allowed_mobile_connections": 12,
    "allowed_landline_connections": 34,
    "would_block_hits": 42,
    "hit_rate_percent": 3.5,
    "documented_note": "7 Tage log-only, DE/AT/LT-Trefferquote 3.5%",
}
geo.validate_enforce_evidence(good_evidence, 7)
expect("evidenz-7-tage-gruen", True)
for label, mut in (
    ("evidenz-zu-kurz-rot", {"observation_days": 6}),
    ("legit-geblockt-rot", {"legit_private_blocked": 1}),
    ("mobilfunk-nicht-nachgewiesen-rot", {"allowed_mobile_connections": 0}),
    ("festnetz-nicht-nachgewiesen-rot", {"allowed_landline_connections": 0}),
    ("trefferquote-fehlt-rot", {"hit_rate_percent": None}),
    ("notiz-fehlt-rot", {"documented_note": ""}),
):
    bad = dict(good_evidence); bad.update(mut)
    try:
        geo.validate_enforce_evidence(bad, 7)
        expect(label, False)
    except SystemExit:
        expect(label, True)
try:
    geo.load_enforce_evidence("", 7)
    expect("enforce-ohne-datei-rot", False)
except SystemExit:
    expect("enforce-ohne-datei-rot", True)

expect("stale-guard-212", "mediNix-geoip-stale-guard" in module_text and "maxAgeHours" in module_text and "GeoIP-Allowlist veraltet" in module_text)

if failures:
    print(f"FAIL geoip-tests: {failures} ({checks} Checks)")
    raise SystemExit(1)
print(f"OK geoip-tests: {checks} Checks (IPinfo Lite + X4B, fail-closed, log-only/enforce).")
