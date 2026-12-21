#!/usr/bin/env python3
"""Erzeugt und fuellt das GeoIP-Allowlist-Set fuer nftables.

Politik: nur erlaubte Laender, und davon nur Privatpersonen — Rechenzentren,
Hosting-ASNs und Cloud-Anbieter fliegen raus. Das ist ein Rauschfilter, keine
Sicherheitsgrenze.

FAIL-OPEN: Die Drop-Regeln entstehen erst NACH erfolgreichem Download und
einer plausiblen CIDR-Zahl. Bricht irgendetwas ab, bleibt die Kette auf dem
deklarativen Stand des Moduls (nur interne Netze akzeptiert, Policy accept) —
niemand sperrt sich selbst aus.

Konfiguration ueber Umgebungsvariablen (das Modul setzt sie):
  MEDINIX_GEOIP_OUT            Ziel-Datei fuer die nft-Transaktion (Pflicht)
  MEDINIX_GEOIP_COUNTRIES      "DE,AT,LT" (Pflicht, leer = Abbruch)
  MEDINIX_GEOIP_PORTS          "80,443" (Default)
  MEDINIX_GEOIP_EXCLUDE_ASNS   "1" = Hosting-/Cloud-ASNs verwerfen (Default)
  MEDINIX_GEOIP_MIN_CIDRS      Plausibilitaets-Untergrenze (Default 5000)
"""

from __future__ import annotations

import csv
import gzip
import io
import ipaddress
import os
import re
import sys
import urllib.request

V4_URL = "https://iptoasn.com/data/ip2asn-v4.tsv.gz"
BAD_URL = "https://raw.githubusercontent.com/brianhama/bad-asn-list/master/bad-asn-list.csv"
TABLE = "medinix_geoip"
SET = "allow4"
CHAIN = "input"

# Hosting-/Cloud-ASNs, die in erlaubten Laendern liegen, aber keine
# Privatpersonen sind.
DATACENTER_ASNS = {
    24940, 16276, 16509, 396982, 15169, 8075, 14061, 51167, 197540, 8560,
    6724, 13335, 20940, 63949, 20473, 12876, 31898, 45102, 132203, 28753,
    60781, 9009, 212238, 60068, 202425, 49367, 210644, 136787, 29802, 36352,
    46606, 40676, 32244, 36351, 26496, 54290, 62567, 199524, 51852,
}

# Ein ISP-Name schlaegt ein Hosting-Keyword: "Telekom Cloud" bleibt drin.
ISP_RE = re.compile(
    r"(telekom|magenta|vodafone|telefonica|telef[oó]nica|\bo2\b|pyur|"
    r"tele columbus|m-net|netcologne|\ba1\b|hutchison|drei|telia|bit[eė]|"
    r"tele2|versatel|1&1)",
    re.I,
)
HOST_RE = re.compile(
    r"(host|cloud|server|datacenter|data ?center|dedicat|\bvps\b|virtual|"
    r"colocat|\bcolo\b|\bcdn\b|proxy|\bvpn\b|tunnel|infrastructure)",
    re.I,
)


def fetch(url: str) -> str:
    request = urllib.request.Request(url, headers={"User-Agent": "mediNix-geoip/1"})
    with urllib.request.urlopen(request, timeout=90) as response:
        payload = response.read()
    if url.endswith(".gz"):
        return gzip.decompress(payload).decode("utf-8", "replace")
    return payload.decode("utf-8", "replace")


def load_bad_asns() -> set[int]:
    asns: set[int] = set()
    try:
        for row in csv.reader(io.StringIO(fetch(BAD_URL))):
            if row and row[0].strip().isdigit():
                asns.add(int(row[0]))
    except Exception as exc:  # noqa: BLE001 - die Quelle ist optional
        print(f"WARN bad-asn-list nicht lesbar: {exc}", file=sys.stderr)
    return asns


def build(countries: set[str], blocked: set[int], min_cidrs: int) -> list[str]:
    stats = {"total": 0, "keep": 0, "cc": 0, "asn": 0, "host": 0, "isp": 0}
    nets: list[ipaddress.IPv4Network] = []
    for line in fetch(V4_URL).splitlines():
        parts = line.split("\t")
        if len(parts) < 5:
            continue
        stats["total"] += 1
        try:
            asn = int(parts[2])
        except ValueError:
            asn = 0
        country = parts[3].upper()
        org = parts[4]
        if country not in countries:
            stats["cc"] += 1
            continue
        if asn in blocked:
            stats["asn"] += 1
            continue
        if ISP_RE.search(org):
            stats["isp"] += 1
        elif HOST_RE.search(org):
            stats["host"] += 1
            continue
        try:
            first = ipaddress.ip_address(parts[0])
            last = ipaddress.ip_address(parts[1])
            nets.extend(ipaddress.summarize_address_range(first, last))
            stats["keep"] += 1
        except ValueError:
            continue

    collapsed = [str(n) for n in ipaddress.collapse_addresses(nets)]
    print(
        f"total={stats['total']} keep={stats['keep']} cidrs={len(collapsed)} "
        f"drop_cc={stats['cc']} drop_asn={stats['asn']} drop_host={stats['host']} "
        f"isp={stats['isp']}",
        file=sys.stderr,
    )
    if len(collapsed) < min_cidrs:
        raise SystemExit(
            f"ABBRUCH: nur {len(collapsed)} CIDRs (Minimum {min_cidrs}); "
            "Kette bleibt offen (fail-open)"
        )
    return collapsed


def split(value: str) -> list[str]:
    return [part.strip() for part in value.split(",") if part.strip()]


def emit(out: str, cidrs: list[str], ports: list[str]) -> None:
    elements = ",\n  ".join(cidrs)
    portset = ", ".join(ports)
    rules = [
        # Interne Netze bleiben die erste Regel — inline-Listen durch die
        # vom Modul deklarierten Sets ersetzt.
        f"add rule inet {TABLE} {CHAIN} ip saddr @medinix_internal_v4 counter accept",
        f"add rule inet {TABLE} {CHAIN} ip6 saddr @medinix_internal_v6 counter accept",
        f"add rule inet {TABLE} {CHAIN} tcp dport {{ {portset} }} ip saddr @{SET} counter accept",
        f'add rule inet {TABLE} {CHAIN} tcp dport {{ {portset} }} limit rate 6/minute log prefix "geoip-drop " level info',
        f"add rule inet {TABLE} {CHAIN} tcp dport {{ {portset} }} counter drop",
    ]
    # HTTP/3 laeuft auf UDP/443 und wuerde sonst den GeoIP-Filter umgehen,
    # weil 511 UDP/443 fuer Caddy oeffnet. Nur bei konfiguriertem 443 aktiv.
    if "443" in ports:
        rules += [
            f"add rule inet {TABLE} {CHAIN} udp dport 443 ip saddr @{SET} counter accept",
            f'add rule inet {TABLE} {CHAIN} udp dport 443 limit rate 6/minute log prefix "geoip-drop " level info',
            f"add rule inet {TABLE} {CHAIN} udp dport 443 counter drop",
        ]
    lines = [
        f"flush set inet {TABLE} {SET}",
        f"add element inet {TABLE} {SET} {{\n  {elements}\n}}",
        # Erst hier, nach erfolgreichem Download: vorher bleibt die Kette im
        # deklarativen Fail-Open-Zustand (nur interne Freigabe).
        f"flush chain inet {TABLE} {CHAIN}",
    ] + rules
    with open(out, "w", encoding="utf-8") as handle:
        handle.write("\n".join(lines) + "\n")


def main() -> int:
    out = os.environ.get("MEDINIX_GEOIP_OUT", "")
    if not out:
        raise SystemExit("ABBRUCH: MEDINIX_GEOIP_OUT fehlt")

    countries = {c.upper() for c in split(os.environ.get("MEDINIX_GEOIP_COUNTRIES", ""))}
    if not countries:
        raise SystemExit("ABBRUCH: MEDINIX_GEOIP_COUNTRIES ist leer (fail-open)")

    ports = split(os.environ.get("MEDINIX_GEOIP_PORTS", "80,443")) or ["80", "443"]
    if "22" in ports:
        raise SystemExit("ABBRUCH: Port 22 gehoert nicht in den GeoIP-Filter")

    exclude = os.environ.get("MEDINIX_GEOIP_EXCLUDE_ASNS", "1") == "1"
    min_cidrs = int(os.environ.get("MEDINIX_GEOIP_MIN_CIDRS", "5000"))

    blocked: set[int] = set()
    if exclude:
        blocked = set(DATACENTER_ASNS) | load_bad_asns()

    cidrs = build(countries, blocked, min_cidrs)
    emit(out, cidrs, ports)
    print(f"geschrieben: {out} ({len(cidrs)} CIDRs, Ports {', '.join(ports)})", file=sys.stderr)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
