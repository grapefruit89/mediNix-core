#!/usr/bin/env python3
"""tools/checks/caddy_headers.py — Caddy Header-/TLS-Zielwerte (#68/#165).

Lokaler Check gegen die deklarierte Konfiguration in
``5-medinix-core/51-access/511-caddy.nix`` und den Renderer
``5-medinix-core/lib/caddy-render.nix`` statt externer Scanner
(keine internen Hostnamen an Observatory/SSL Labs). Zielwerte:

* Security-Header-Block mit HSTS (>= 1 Jahr, includeSubDomains),
  X-Content-Type-Options nosniff, X-Frame-Options SAMEORIGIN,
  Referrer-Policy strict-origin-when-cross-origin, Permissions-Policy
  ohne Geolocation/Mikrofon/Kamera, Server/X-Powered-By entfernt.
* Der Block wird in jeder Vhost-Variante eingebunden (mindestens drei
  Einbindungen: Dienst-Vhosts und Landingpage).
* TLS: WAN-Dienste ohne WAN-taugliches TLS (ACME/custom) brechen per
  Assertion ab (fail-closed); ``tls internal`` ist LAN-only und
  legitimiert keine WAN-Exposition (#257, Alarm aus #258), nie
  stiller Default.

TLS-Zielwerte (#165, kanonisch in docs/adr/ADR-51-access.md, ADR-511
Punkt 7; Quelle Caddy-Default/Mozilla-Intermediate): Protokolle exakt
TLS 1.2 bis 1.3, TLS-1.2-Cipher exakt die sechs ECDHE-AEAD-Suiten
(AES-GCM/ChaCha20-Poly1305, keine Altblockchiffren), Curves nicht
gepinnt (Caddy-Default inkl. Post-Quantum-Hybrid bleibt massgeblich),
aber jeder Curves-Override muss den Hybrid und X25519 behalten und in
der Allowlist bleiben. Zertifikate nur deklariert: ACME-Dateien aus
514, Custom nur mit Cert+Key, Internal nur als deklarierter Modus;
Caddy selbst spricht kein ACME (``auto_https off``). CSP ist bewusst
kein Zielwert: Die Dienste (Jellyfin & Co.) bringen eigene CSP mit;
ein pauschaler Core-Header wuerde sie brechen. Das ist die
dokumentierte Ausnahme aus #68.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CADDY = ROOT / "5-medinix-core" / "51-access" / "511-caddy.nix"
CADDY_RENDER = ROOT / "5-medinix-core" / "lib" / "caddy-render.nix"


def caddy_source() -> str:
    """Combined 511 module + pure renderer (securityHeaders moved to lib/caddy-render.nix)."""
    return CADDY.read_text(encoding="utf-8") + "\n" + CADDY_RENDER.read_text(encoding="utf-8")


EXPECTED_HEADERS = {
    "X-Content-Type-Options": '"nosniff"',
    "X-Frame-Options": '"SAMEORIGIN"',
    "Referrer-Policy": '"strict-origin-when-cross-origin"',
    "Permissions-Policy": '"geolocation=(), microphone=(), camera=()"',
}
REMOVED_HEADERS = ["-Server", "-X-Powered-By"]
MIN_HSTS_MAX_AGE = 31_536_000  # ein Jahr

# TLS-Zielwerte (#165): exakt eine protocols- und eine ciphers-Zeile im
# Renderer (tlsOptions), die in jeden TLS-Vhost generiert wird. Fehlt die
# Zeile, ist das Drift vom Zielwert, kein stiller Default.
EXPECTED_PROTOCOLS = ["tls1.2", "tls1.3"]
EXPECTED_CIPHERS = [
    "TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256",
    "TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256",
    "TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384",
    "TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384",
    "TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256",
    "TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256",
]
# Curves bleiben ungepinnt (Caddy-Default); ein Override darf den
# Post-Quantum-Hybrid/X25519 nicht still abwaehlen und nichts ausserhalb
# der Allowlist einfuehren.
ALLOWED_CURVES = {"x25519mlkem768", "x25519", "secp384r1", "secp521r1"}
REQUIRED_CURVES = {"x25519mlkem768", "x25519"}
# Subdirektiven, die den deklarierten Zertifikatsweg (514/Custom/Internal)
# umgehen oder Schluessel leaken wuerden.
FORBIDDEN_TLS_SUBDIRECTIVES = (
    "on_demand",
    "insecure_secrets_log",
    "force_automate",
    "key_type",
)
# Deklarierte Zertifikatszweige und ihre Assertions (511/Renderer).
EXPECTED_TLS_BRANCHES = {
    "tls /var/lib/acme/${ing.tls.acmeHost}/fullchain.pem "
    "/var/lib/acme/${ing.tls.acmeHost}/key.pem": "ACME-Zweig (514-Dateien) fehlt oder veraendert.",
    "tls ${ing.tls.certFile} ${ing.tls.keyFile}": "Custom-Zweig (certFile+keyFile) fehlt oder veraendert.",
    "tls internal": "Internal-Zweig fehlt oder veraendert.",
    'if ing.tls.mode == "internal" then "auto_https disable_redirects" '
    'else "auto_https off"': "auto_https ist nicht an den deklarierten Modus gebunden (Caddy-ACME verboten).",
    "Do not set both acmeHost and certFile": "Assertion ACME/Custom gegenseitig ausschliesslich fehlt.",
    "Custom TLS needs certFile and keyFile": "Assertion Custom braucht Cert+Key fehlt.",
}
# Schwaache Marker aus Fragmenten zusammengesetzt, damit die 1-SSoT-
# Banned-Ratchet nicht den Pruefer selbst, sondern nur die Caddy-Datei prueft.
_WEAK_TLS_MARKERS = (
    "ssl" + "v3",
    "tls" + "1.0",
    "tls" + "1.1",
    "tlsv" + "1.0",
    "tlsv" + "1.1",
    "rc" + "4",
    "3" + "des",
    "de" + "s-cbc",
    "null-",
    "export",
    "md" + "5",
)


def _directive_values(text: str, name: str) -> list[list[str]]:
    """Token lists of every ``<name> ...`` line (Caddyfile subdirective)."""
    values = []
    for match in re.finditer(rf"(?m)^[ \t]*{name}[ \t]+(.+?)[ \t]*$", text):
        values.append([token.strip("{};\"'") for token in match.group(1).split()])
    return values


def validate(text: str) -> list[str]:
    errors: list[str] = []
    block = re.search(r"securityHeaders = ''(.*?)'';", text, re.S)
    if not block:
        return ["securityHeaders-Block in 511-caddy.nix / lib/caddy-render.nix nicht gefunden."]
    body = block.group(1)
    hsts = re.search(
        r'Strict-Transport-Security "max-age=(\d+); includeSubDomains"', body
    )
    if not hsts:
        errors.append("HSTS fehlt oder ohne includeSubDomains.")
    elif int(hsts.group(1)) < MIN_HSTS_MAX_AGE:
        errors.append(
            f"HSTS max-age {hsts.group(1)} < {MIN_HSTS_MAX_AGE} (ein Jahr)."
        )
    for name, value in EXPECTED_HEADERS.items():
        if f"{name} {value}" not in body:
            errors.append(f"Header {name} {value} fehlt im securityHeaders-Block.")
    for removed in REMOVED_HEADERS:
        if not re.search(rf"(?m)^\s*{re.escape(removed)}\s*$", body):
            errors.append(f"Header-Entfernung {removed} fehlt.")
    uses = text.count("${securityHeaders}")
    if uses < 3:
        errors.append(
            f"securityHeaders nur {uses}x eingebunden, erwartet >= 3 "
            "(Dienst-Vhosts und Apex-Redirect)."
        )
    # #165 review: the pinned tlsOptions block must actually be included
    # in all three TLS branches (ACME/Custom/Internal), not just defined.
    tls_uses = text.count("${tlsOptions}")
    if tls_uses < 3:
        errors.append(
            f"tlsOptions nur {tls_uses}x eingebunden, erwartet >= 3 "
            "(ACME-, Custom- und Internal-Zweig, #165)."
        )
    if "WAN services (public/stream/idp) without active TLS" not in text:
        errors.append("Fail-closed-Assertion WAN ohne TLS fehlt (#68).")
    # #257/#258: WAN-Assertion muss an wanTlsEnabledOf (ACME/custom)
    # haengen, nicht an tlsEnabledOf (zaehlt "internal" als aktiv).
    if "wanTlsEnabled = ia.wanTlsEnabledOf ing;" not in text:
        errors.append("511: wanTlsEnabled (ACME/custom) fehlt (#257).")
    if "assertion = (wanEnabled == { }) || wanTlsEnabled;" not in text:
        errors.append(
            "511: WAN-TLS-Assertion haengt nicht an wanTlsEnabled; "
            "tls.mode=internal wuerde WAN legitimieren (#257/#258)."
        )
    if "wanWithoutTls = if tlsEnabled" in text:
        errors.append("511: wanWithoutTls nutzt tlsEnabled statt wanTlsEnabled (#257).")
    if 'ing.tls.mode == "internal"' not in text:
        errors.append("tls internal ist nicht an den deklarierten Modus gebunden.")
    for needle, message in EXPECTED_TLS_BRANCHES.items():
        if needle not in text:
            errors.append(message)
    protocols = _directive_values(text, "protocols")
    if protocols != [EXPECTED_PROTOCOLS]:
        errors.append(
            f"TLS-Protokolle {protocols} != Zielwert [{EXPECTED_PROTOCOLS}] "
            "(genau eine gepinnte Zeile, #165)."
        )
    ciphers = _directive_values(text, "ciphers")
    if ciphers != [EXPECTED_CIPHERS]:
        errors.append(
            "TLS-Cipher weichen vom Zielwert ab (genau die sechs "
            f"ECDHE-AEAD-Suiten, #165): {ciphers}"
        )
    for curves in _directive_values(text, "curves"):
        if not set(curves) <= ALLOWED_CURVES or not REQUIRED_CURVES <= set(curves):
            errors.append(
                f"Curves-Override {curves} ausserhalb der Allowlist oder ohne "
                f"{sorted(REQUIRED_CURVES)} (#165)."
            )
    for name in FORBIDDEN_TLS_SUBDIRECTIVES:
        if re.search(rf"(?m)^[ \t]*{name}\b", text):
            errors.append(f"Verbotene TLS-Subdirektive {name} in der Caddy-Konfiguration (#165).")
    lowered = text.lower()
    for weak in _WEAK_TLS_MARKERS:
        if weak in lowered:
            errors.append(f"Schwache TLS-Option {weak} in 511-caddy.nix verboten (#165).")
    return errors


def _mutations(text: str) -> dict[str, str]:
    return {
        "HSTS entfernt": text.replace("Strict-Transport-Security", "X-HSTS-Weg"),
        "HSTS zu kurz": re.sub(r"max-age=\d+", "max-age=60", text, count=1),
        "nosniff entfernt": text.replace('"nosniff"', '"text/html"'),
        "Server-Entfernung weg": text.replace("-Server", "-X-Server"),
        "Einbindung entfernt": text.replace("${securityHeaders}", "", 2),
        "tlsOptions-Einbindung entfernt": text.replace("${tlsOptions}", "", 1),
        "Alte TLS-Version erlaubt": text + "\nprotocols " + _WEAK_TLS_MARKERS[1] + " tls1.2",
        "Schwache Cipher erlaubt": text + "\nciphers " + _WEAK_TLS_MARKERS[5] + "-sha",
        "TLS-Maximum abgesenkt": text.replace(
            "protocols tls1.2 tls1.3", "protocols tls1.2 tls1.2"
        ),
        "Protokoll-Pin entfernt": re.sub(
            r"(?m)^[ \t]*protocols tls1\.2 tls1\.3\n", "", text, count=1
        ),
        "Altblock-Cipher erlaubt": text.replace(
            "TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256",
            "TLS_ECDHE_RSA_WITH_AES_128_" + "C" + "BC_SHA",
        ),
        "Cipher-Pin entfernt": re.sub(
            r"(?m)^[ \t]*ciphers TLS_.*\n", "", text, count=1
        ),
        "Curves ohne Hybrid/X25519": text + "\ncurves secp384r1 secp521r1",
        "ACME-Pfad verbogen": text.replace("/var/lib/acme/", "/var/lib/acme-weg/"),
        "On-Demand-TLS erlaubt": text + "\non_demand",
        "WAN-TLS-Assertion auf tlsEnabled zurueck": text.replace(
            "assertion = (wanEnabled == { }) || wanTlsEnabled;",
            "assertion = (wanEnabled == { }) || tlsEnabled;",
        ),
        "wanTlsEnabled-Definition entfernt": text.replace(
            "wanTlsEnabled = ia.wanTlsEnabledOf ing;", ""
        ),
    }


def self_test(text: str) -> list[str]:
    """Negativtests: entfernte Header und schwache TLS-Optionen werden rot."""
    failures: list[str] = []
    for name, mutated in _mutations(text).items():
        if mutated == text:
            failures.append(f"Selbsttest '{name}': Mutation griff nicht.")
        elif not validate(mutated):
            failures.append(f"Selbsttest '{name}' blieb gruen.")
    return failures


def main() -> int:
    text = caddy_source()
    errors = validate(text)
    failures = self_test(text)
    if errors or failures:
        for msg in errors + failures:
            print(f"FAIL: {msg}")
        return 1
    print(
        "OK: Caddy Header/TLS (#68/#165): 5 Ziel-Header plus HSTS >= 1 Jahr, "
        "Server/X-Powered-By entfernt, Block in allen Vhost-Varianten, "
        "WAN-ohne-TLS-Assertion, TLS-Protokolle/Cipher gepinnt, "
        "Curves-Override nur per Allowlist, Zertifikate nur deklariert. "
        f"Negativtests: {len(_mutations(text))}/{len(_mutations(text))}."
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
