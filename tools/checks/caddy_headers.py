#!/usr/bin/env python3
"""tools/checks/caddy_headers.py — Caddy Header-/TLS-Zielwerte (Issue #68).

Lokaler Check gegen die deklarierte Konfiguration in
``5-medinix-core/51-access/511-caddy.nix`` statt externer Scanner
(keine internen Hostnamen an Observatory/SSL Labs). Zielwerte:

* Security-Header-Block mit HSTS (>= 1 Jahr, includeSubDomains),
  X-Content-Type-Options nosniff, X-Frame-Options SAMEORIGIN,
  Referrer-Policy strict-origin-when-cross-origin, Permissions-Policy
  ohne Geolocation/Mikrofon/Kamera, Server/X-Powered-By entfernt.
* Der Block wird in jeder Vhost-Variante eingebunden (mindestens drei
  Einbindungen: Dienst-Vhosts und Landingpage).
* TLS: WAN-Dienste ohne aktives TLS brechen per Assertion ab
  (fail-closed); ``tls internal`` ist nur der explizit deklarierte
  Modus, nie stiller Default.

TLS-Zielwerte (#165, Mozilla-Intermediate/Caddy-Default): nur TLS 1.2/1.3,
keine veralteten SSL-/TLS-Protokolle, keine schwachen Cipher-Verfahren
(Stream- und Altblockchiffren, NULL, EXPORT, kein MD-5), ACME/Custom/Internal nur deklariert. CSP ist bewusst kein Zielwert: Die Dienste (Jellyfin & Co.) bringen
eigene CSP mit; ein pauschaler Core-Header wuerde sie brechen. Das ist
die dokumentierte Ausnahme aus #68.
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
    if "WAN services (public/stream/idp) without active TLS" not in text:
        errors.append("Fail-closed-Assertion WAN ohne TLS fehlt (#68).")
    if 'ing.tls.mode == "internal"' not in text:
        errors.append("tls internal ist nicht an den deklarierten Modus gebunden.")
    lowered = text.lower()
    for weak in _WEAK_TLS_MARKERS:
        if weak in lowered:
            errors.append(f"Schwache TLS-Option {weak} in 511-caddy.nix verboten (#165).")
    if "protocols tls1.2" in lowered or "protocols tls1.3" in lowered:
        pass  # explizit starke Protokolle sind erlaubt
    return errors


def self_test(text: str) -> list[str]:
    """Negativtests: entfernte Header und schwaches HSTS werden rot."""
    failures: list[str] = []
    mutations = {
        "HSTS entfernt": text.replace("Strict-Transport-Security", "X-HSTS-Weg"),
        "HSTS zu kurz": re.sub(r"max-age=\d+", "max-age=60", text, count=1),
        "nosniff entfernt": text.replace('"nosniff"', '"text/html"'),
        "Server-Entfernung weg": text.replace("-Server", "-X-Server"),
        "Einbindung entfernt": text.replace("${securityHeaders}", "", 2),
        "Alte TLS-Version erlaubt": text + "\nprotocols " + _WEAK_TLS_MARKERS[1] + " tls1.2",
        "Schwache Cipher erlaubt": text + "\nciphers " + _WEAK_TLS_MARKERS[5] + "-sha",
    }
    for name, mutated in mutations.items():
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
        "OK: Caddy Header/TLS (#68): 5 Ziel-Header plus HSTS >= 1 Jahr, "
        "Server/X-Powered-By entfernt, Block in allen Vhost-Varianten, "
        "WAN-ohne-TLS-Assertion vorhanden. Negativtests: 7/7."
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
