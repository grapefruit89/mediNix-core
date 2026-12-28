#!/usr/bin/env python3
"""525 VPN-Killswitch-Invarianten (#29).

Statisches Gate gegen die Scratch-Patterns aus #29: Per-UID-Mark,
DNS-Lock, Default-Drop, uidrange-Fallback und unreachable-Default
muessen in 525-vpn.nix vorhanden bleiben. Kein Ersatz fuer den
VM-Leak-Test (tests/vm/long.nix: tcpdump-Null-Leak + Negativ-
kontrolle + Tunnel-Stopp) — dessen gruener Full-Lauf bleibt der Beweis.
Endpoint-Allow-Regel ist bewusst keine Invariante: der WireGuard-
Handshake laeuft nicht unter der konfinierten Dienst-UID.
"""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
VPN = ROOT / "5-medinix-core/52-security/525-vpn.nix"

REQUIRED = [
    ("meta skuid", "Per-UID-Mark/Filter (skuid) fehlt"),
    ("jump kill_", "Killswitch-Chain je Instanz fehlt"),
    ("ct direction reply", "Established/Reply nur als Antwortpaket fehlt"),
    ("udp dport { 53, 853, 5353 } counter drop", "DNS-Lock UDP fehlt"),
    ("tcp dport { 53, 853 } counter drop", "DNS-Lock TCP fehlt"),
    ("meta nfproto ipv6 counter drop", "IPv6-Drop bei IPv4-only VPN fehlt"),
    ("counter drop", "Default-Drop am Chain-Ende fehlt"),
    ("uidrange", "uidrange-Fallback (Fail-Closed ohne nftables) fehlt"),
    ("unreachable default", "unreachable-Default in VPN-Tabelle fehlt"),
    ("fwmark", "fwmark-Policy-Routing fehlt"),
]


def validate(text):
    return [msg for needle, msg in REQUIRED if needle not in text]


def main():
    errors = validate(VPN.read_text())
    if errors:
        for error in errors:
            print(f"FAIL vpn_killswitch: {error}")
        return 1
    print(f"OK vpn_killswitch: {len(REQUIRED)} Invarianten in 525 vorhanden (#29).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
