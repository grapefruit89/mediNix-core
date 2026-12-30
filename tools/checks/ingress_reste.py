#!/usr/bin/env python3
"""Ingress-Reste (#205/#234): Routen-Matrix, Callback-Drift, Blocky-Bindung,
Caddy-Admin/JSON-Contract und 517-Anker als lokaler Struktur-Gate.

Kein Host-Beweis: die Live-Routen-Matrix auf q958 und der Live-Login
517 bleiben Rest (nix-private#19 bzw. #234). Dieser Gate fixiert nur,
was deklariert ist, damit Drift vor dem Deploy rot wird:
- forward_auth nur fuer accessGroup public (stream/idp nie, kein
  302 auf auth fuer oidc-native Dienste), Admin-API nur !isLocal+idp
  aus private_ranges, LAN nur per lanAbort.
- Kein literales http://-Callback/Redirect (ausser localhost/127/.lan),
  Pocket-ID ALLOW_INSECURE_CALLBACK_URLS=false, 517-Issuer https,
  Pocket-ID APP_URL https.
- Blocky (515) bindet per Default nur Loopback; Wildcard-Listener
  (0.0.0.0/[::]) sind per Assertion verboten, LAN-IP explizit setzen.
- Caddy-Admin-API (JSON-Contract) nur per Unix-Socket, nie TCP/:2019,
  persist_config off (Nix bleibt SSoT), auto_https nur deklariert.
- 517 verlinkt 511/512 per #_1-access-Anker und der Anker existiert.
"""
from __future__ import annotations
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ACCESS = ROOT / "5-medinix-core/51-access"
RENDER = ROOT / "5-medinix-core/lib/caddy-render.nix"
ALLOWED_GROUPS = {"public", "stream", "idp", "internal", "none"}
HTTP_CALLBACK = re.compile(r"http://([^\s\"'`]+)", re.I)
CALLBACK_HINT = ("callback", "redirect", "oauth2", "oidc")
LOCAL_HOSTS = ("localhost", "127.0.0.1", "[::1]")


def _need(errors, text, needle, label):
    if needle not in text:
        errors.append(f"{label}: {needle!r} fehlt")


def validate(render, blocky, oauth, caddy, pocket, nix_texts):
    errors = []
    # Routen-Matrix (deklariert, #205)
    _need(errors, render, 'accessGroupOf name m == "public"', "Routen-Matrix forward_auth nur public")
    _need(errors, render, "forward_auth", "Routen-Matrix")
    _need(errors, render, "redir * /oauth2/sign_in?rd={scheme}://{host}{uri} 302", "Routen-Matrix 302 nur oauth2-Block")
    _need(errors, render, 'adminBlock = lib.optionalString (!isLocal && accessGroupOf name m == "idp")', "Admin-API nur WAN-IdP")
    _need(errors, render, "not remote_ip private_ranges", "Admin-API private_ranges")
    _need(errors, render, "respond @admin-outside 403", "Admin-API 403")
    _need(errors, render, "lanAbort", "LAN lanAbort")
    groups = set()
    for text in nix_texts.values():
        groups.update(re.findall(r'accessGroup\s*=\s*"([a-z-]+)"', text))
    unknown = groups - ALLOWED_GROUPS
    if unknown:
        errors.append(f"Routen-Matrix: unbekannte accessGroup {sorted(unknown)}")
    # Callback-Drift (#205)
    _need(errors, pocket, "ALLOW_INSECURE_CALLBACK_URLS = false", "Callback-Drift 512")
    _need(errors, pocket, 'APP_URL = "https://', "Callback-Drift APP_URL https")
    _need(errors, oauth, 'lib.hasPrefix "https://" oa.oidcIssuerUrl', "Callback-Drift 517 Issuer https")
    for path, text in sorted(nix_texts.items()):
        for line in text.splitlines():
            if line.lstrip().startswith("#"):
                continue
            for match in HTTP_CALLBACK.finditer(line):
                url = match.group(1).lower()
                if not any(hint in url for hint in CALLBACK_HINT):
                    continue
                host = url.split("/")[0]
                if host.startswith(LOCAL_HOSTS) or ".lan" in host or "example" in host:
                    continue
                errors.append(f"Callback-Drift: http-Callback in {path}: {match.group(0)}")
    # Blocky-LAN-Bindung (#205)
    if 'default = [ "0.0.0.0:53" ]' in blocky:
        errors.append("Blocky: Wildcard-Default 0.0.0.0:53 (LAN-IP explizit setzen, #205)")
    _need(errors, blocky, 'default = [ "127.0.0.1:53" ]', "Blocky Loopback-Default")
    _need(errors, blocky, "listenAddresses must not be a wildcard", "Blocky Wildcard-Assertion")
    # Caddy-Admin/JSON-Contract (#205)
    _need(errors, render, "admin unix//run/caddy/admin.sock", "Caddy-Admin Unix-Socket")
    _need(errors, render, "persist_config off", "Caddy persist_config off")
    for forbidden in ("admin 0.0.0.0", ":2019", "admin off"):
        if forbidden in render or forbidden in caddy:
            errors.append(f"Caddy-Admin/JSON-Contract: {forbidden!r} verboten (nur Unix-Socket)")
    # 517-Anker (#234)
    _need(errors, oauth, "511-caddy.nix#_1-access", "517 Anker 511")
    _need(errors, oauth, "512-pocket-id.nix#_1-access", "517 Anker 512")
    _need(errors, caddy, "# _1 access", "511 Anker-Ziel")
    _need(errors, pocket, "# _1 access", "512 Anker-Ziel")
    return errors


def load():
    nix_texts = {
        str(p.relative_to(ROOT)): p.read_text(encoding="utf-8")
        for p in sorted((ROOT / "5-medinix-core").rglob("*.nix"))
    }
    return (
        RENDER.read_text(encoding="utf-8"),
        (ACCESS / "515-blocky.nix").read_text(encoding="utf-8"),
        (ACCESS / "517-oauth2-proxy.nix").read_text(encoding="utf-8"),
        (ACCESS / "511-caddy.nix").read_text(encoding="utf-8"),
        (ACCESS / "512-pocket-id.nix").read_text(encoding="utf-8"),
        nix_texts,
    )


def main() -> int:
    errors = validate(*load())
    for error in errors:
        print(f"FAIL: {error}")
    if errors:
        return 1
    print("OK: Ingress-Reste (#205/#234): Routen-Matrix deklariert, keine "
          "http-Callbacks, Blocky Loopback-Default ohne Wildcard, "
          "Caddy-Admin nur Unix-Socket, 517-Anker loesen auf.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
