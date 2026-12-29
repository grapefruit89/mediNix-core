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
CADDY_RENDER = ROOT / "5-medinix-core/lib/caddy-render.nix"
POCKET = ROOT / "5-medinix-core/51-access/512-pocket-id.nix"
INGRESS_ACCESS = ROOT / "5-medinix-core/lib/ingress-access.nix"
SERVICE_DOC = ROOT / "5-medinix-core/51-access/510-ingress-SERVICE.md"
DEPLOY = ROOT / "5-medinix-core/52-security/522-deploy-lockdown.nix"


def caddy_source() -> str:
    """Combined 511 module + pure renderer (needles live in both files)."""
    return CADDY.read_text(encoding="utf-8") + "\n" + CADDY_RENDER.read_text(encoding="utf-8")
CADDY_NEED = ["baselineHeaders", "errorHandler", "handle_errors",
 "persist_config off", "request>headers>Referer delete",
 "request>headers>X-Api-Key delete",
 "request>headers>X-Auth-Request-Access-Token delete",
 "request>headers>X-Emby-Token delete",
 "request>headers>X-Emby-Authorization delete",
 "request>headers>X-MediaBrowser-Token delete",
 "request>headers>X-ND-Authorization delete",
 "handle_response @unauth",
 "redir * /oauth2/sign_in?rd={scheme}://{host}{uri}",
 "header_up X-Forwarded-Uri {uri}",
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
    # #223 F1: globale unauthenticatedPaths muessen die Ack-Pflicht ausloesen.
    if "vhostBypassPathsOf n m) != [ ]" in caddy:
        errors.append("511: publicBypassPaths prueft nur vhost-Bypass statt unauthenticatedPathsOf (#223 F1)")
    # #223 F3: Global-Caddy braucht bei managed-Firewall ebenfalls 80/443.
    if "!useGlobal && cfg.hostIntegration.firewall" in caddy:
        errors.append("511: Firewall-Ports im Global-Modus nicht geoeffnet (#223 F3)")
    # #223 F4: Identity-Strip auch im oauth2-Block.
    if caddy.count("${stripAuthHeaders}") < 2:
        errors.append("511: oauth2Block ohne stripAuthHeaders (#223 F2/F4)")
    if caddy.count("header_up X-Real-IP {client_ip}") < 2:
        errors.append("511: oauth2Block ohne header_up X-Real-IP (#223 F4)")
    # #223 F6: Baseline auch in Catch-All-TLS und landingLanHeaders.
    if caddy.count("${baselineHeaders}") < 3:
        errors.append("511: baselineHeaders nicht in Catch-All-TLS/Landing-LAN (#223 F6)")
    # #223 F7: UDS-Ratsche darf nicht global per IP-Prefix pruefen.
    if 'lib.hasInfix "reverse_proxy http://${ip}:"' in caddy:
        errors.append("511: UDS-Ratsche prueft globalen IP-Prefix (#223 F7)")
    if 'http://${ip}:${toString port}' not in caddy or "port = m.port or null;" not in caddy:
        errors.append("511: UDS-Ratsche ohne exakten Port-Vergleich (#223 F7)")
    if 'ing.mode != "standalone" || !config.services.caddy.enable' not in caddy:
        errors.append("511: F11-Konflikt standalone/services.caddy.enable nicht geprueft")
    # #223 Doku-Drift: WAN-Fehlermeldungen duerfen nicht dieselbe Menge zeigen.
    if "wanWithoutTls = lib.attrNames wanEnabled;" in caddy or "wanWithoutDomain = lib.attrNames wanEnabled;" in caddy:
        errors.append("511: wanWithoutTls/wanWithoutDomain identisch (#223)")
    return errors
# #250 LAN/WG: trustedCidrs-Enge + accessGroup-none-/lanAbort-Semantik.
# Die Eval-Wahrheit pruefen die Flake-Checks mediNix-negative-cidr-{public,
# cgnat-blanket,noncanonical} und mediNix-caddy-lan-wg-trusted; dieses Gate
# pinnt billig die Quell-Vertraege, damit sie nicht still zurueckfallen.
TRUSTED_NEED = [
    # isPrivateCidr: RFC6598 nur enges WG-Peer-Subnetz, kanonische Netzadresse.
    ("o1 == 100 && o2 >= 64 && o2 <= 127 && prefix >= 16", "CGNAT-Grenze >= /16 fehlt (#250)"),
    ("&& canonicalV4", "Kanonik-Pruefung (Host-Bits) fehlt (#250)"),
    # accessGroup = "none" faellt vor Rendering/Routen heraus.
    ('accessGroupOf cfg n m != "none"', 'enabledServicesOf filtert "none" nicht (#250)'),
    # lanAbort: expliziter Loopback-/Gateway-Deny vor dem CIDR-Abort.
    ('"127.0.0.0/8"', "lanAbort Loopback-Deny fehlt (#250)"),
    ('"::1/128"', "lanAbort ::1-Deny fehlt (#250)"),
    ("lib.optional (lanGateway != null) lanGateway", "lanAbort Gateway-Deny fehlt (#250)"),
    ("@blocked not remote_ip ${trustedCidrsStr}", "lanAbort CIDR-Abort fehlt (#250)"),
    # Doku-Vertrag 510: Enge, none-Semantik, Host-Teil ausgelagert.
    ("blanket `100.64.0.0/10` is a build error", "510: CGNAT-Enge nicht dokumentiert (#250)"),
    ('`accessGroup = "none"` means **no ingress at all**', "510: none-Semantik nicht dokumentiert (#250)"),
    ("grapefruit89/nix-private#20", "510: Host-Teil-Verweis nix-private#20 fehlt (#250)"),
]
def validate_trusted_cidrs(ingress_access: str, caddy_render: str, service_doc: str) -> list[str]:
    haystack = ingress_access + "\n" + caddy_render + "\n" + service_doc
    errors = [msg for needle, msg in TRUSTED_NEED if needle not in haystack]
    if "o2 <= 127 && prefix >= 10" in ingress_access:
        errors.append("CGNAT-Prefix wieder auf >= /10 aufgeweicht (#250)")
    return errors
def validate_reload(text: str) -> list[str]:
    errors = []
    for needle in ("reload caddy-media.service", "reload caddy.service",
                   "weder caddy-media.service noch caddy.service aktiv", "exit 1"):
        if needle not in text:
            errors.append(f"522 reload: {needle} fehlt (#223 F5)")
    return errors

def main() -> int:
    errors = validate(caddy_source(), POCKET.read_text())
    errors += validate_trusted_cidrs(INGRESS_ACCESS.read_text(), CADDY_RENDER.read_text(), SERVICE_DOC.read_text())
    errors += validate_reload(DEPLOY.read_text())
    for e in errors: print(f"FAIL: {e}")
    if errors: return 1
    print("OK: Ingress-Haertung (#21/#30/#100/#31/#225): Baseline/handle_errors/persist_config/Log-Redaktion/Admin-API-Sperre + Pocket-Defaults explizit.")
    return 0
if __name__ == "__main__":
    sys.exit(main())
