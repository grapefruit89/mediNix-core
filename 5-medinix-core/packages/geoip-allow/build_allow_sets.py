#!/usr/bin/env python3
"""Erzeugt ein nftables-Set mit erlaubten Quell-CIDRs.

Politik (Vorlage: Unraid-Host 2026-12-11): nur Laender X, und davon nur
Privatpersonen — Rechenzentren, Hosting-ASNs und Cloud-Anbieter fliegen raus.
Das ist ein Rauschfilter, keine Sicherheitsgrenze: ein Angreifer ueber einen
Wohn-VPN-Exit kommt durch, ein Bot aus einem Hetzner-Netz nicht.

Datenquellen:
  https://iptoasn.com/data/ip2asn-v4.tsv.gz   (BGP-Praefix -> ASN, Land, Org)
  https://github.com/brianhama/bad-asn-list    (bekannte Abuse-ASNs)

Ausgabe ist ein nft-Transaktionsskript, das nur das Set neu fuellt. Die
Tabellen-/Ketten-Definition steht deklarativ im NixOS-Modul; hier wird nichts
angelegt, nur ersetzt. Bei zu wenigen Treffern bricht das Skript ab und laesst
das alte Set stehen (fail-open statt Aussperren).
"""

from __future__ import annotations

import argparse
import csv
import gzip
import io
import ipaddress
import re
import sys
import urllib.request

V4_URL = "https://iptoasn.com/data/ip2asn-v4.tsv.gz"
BAD_URL = "https://raw.githubusercontent.com/brianhama/bad-asn-list/master/bad-asn-list.csv"

# Hosting-/Cloud-ASNs, die in DE/AT/LT liegen, aber keine Privatpersonen sind.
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
            "altes Set bleibt stehen"
        )
    return collapsed


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", required=True, help="Ziel-NFT-Datei")
    parser.add_argument("--countries", default="DE,AT,LT")
    parser.add_argument("--min-cidrs", type=int, default=5000)
    args = parser.parse_args()

    countries = {c.strip().upper() for c in args.countries.split(",") if c.strip()}
    if not countries:
        raise SystemExit("ABBRUCH: keine Laender angegeben")

    blocked = set(DATACENTER_ASNS) | load_bad_asns()
    cidrs = build(countries, blocked, args.min_cidrs)

    body = ",\n  ".join(cidrs)
    with open(args.out, "w", encoding="utf-8") as handle:
        handle.write("flush set inet medinix_geoip allow4\n")
        handle.write("add element inet medinix_geoip allow4 {\n  ")
        handle.write(body)
        handle.write("\n}\n")
    print(f"geschrieben: {args.out} ({len(cidrs)} CIDRs)", file=sys.stderr)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
