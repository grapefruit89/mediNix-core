#!/usr/bin/env python3
"""Erzeugt und fuellt das GeoIP-Allowlist-Set fuer nftables (#87/#88).

Entscheidung Luigi 2026-12-27:
  * Quellen: IPinfo Lite (Land + ASN + AS-Name) + X4B-Listen (Datacenter/VPN).
  * Whitelist DE/AT/LT, nur Privatanschluesse; Hosting-/Datacenter-ASNs
    fliegen raus. LAN/Tailscale (interne Sets) bleiben immer erlaubt.
  * Erst log-only (`mode=log-only`) als Uebergang; `enforce` erst mit
    Evidenz: mindestens `MEDINIX_GEOIP_ENFORCE_AFTER_DAYS` Tage Beobachtung,
    0 geblockte legitime DE/AT/LT-Privatanschluesse, nachweislich korrekt
    durchgelassene Zugriffe aus DE/AT/LT ueber Mobilfunk und Festnetz,
    dokumentierte Trefferquote. Fehlt/verletzt die Evidenz, Abbruch (fail-closed).
  * Fail-closed: Die deklarative Kette im Modul droppt oeffentliche Ports, bis
    ein vollstaendiger Lauf die Allowlist schreibt. Fehlt IPinfo-Token/Liste,
    ist der Download kaputt oder ist die CIDR-Zahl zu klein, wird NICHTS
    freigeschaltet (kein Fail-open).
  * Signal-Sharing ist mit D1 (516-crowdsec) entschieden; GeoIP teilt nichts.

Konfiguration ueber Umgebungsvariablen (Modul 528 setzt sie):
  MEDINIX_GEOIP_OUT                  Ziel-Datei fuer die nft-Transaktion (Pflicht)
  MEDINIX_GEOIP_COUNTRIES            "DE,AT,LT" (Pflicht, leer = Abbruch)
  MEDINIX_GEOIP_PORTS                "80,443" (Default)
  MEDINIX_GEOIP_MODE                 log-only | enforce (Default log-only)
  MEDINIX_GEOIP_ENFORCE_AFTER_DAYS   Mindest-Beobachtungstage (Default 7)
  MEDINIX_GEOIP_EVIDENCE_FILE        JSON-Evidenz fuer enforce
  MEDINIX_GEOIP_MIN_CIDRS            Plausibilitaets-Untergrenze (Default 5000)
  MEDINIX_GEOIP_IPINFO_FILE          lokale IPinfo-Lite-CSV (Tests/Offline)
  MEDINIX_GEOIP_IPINFO_TOKEN_FILE    Datei mit IPinfo-Token (root-only Secret)
  MEDINIX_GEOIP_IPINFO_URL           Default https://ipinfo.io/data/ipinfo_lite.csv.gz?token=
  MEDINIX_GEOIP_X4B_DATACENTER_FILE  lokale X4B-Datacenter-Liste (Tests/Offline)
  MEDINIX_GEOIP_X4B_VPN_FILE         lokale X4B-VPN-Liste (Tests/Offline)
  MEDINIX_GEOIP_X4B_DATACENTER_URL   Default X4B datacenter/ipv4.txt
  MEDINIX_GEOIP_X4B_VPN_URL          Default X4B vpn/ipv4.txt
"""

from __future__ import annotations

import bisect
import csv
import gzip
import io
import ipaddress
import os
import re
import sys
import urllib.request
from pathlib import Path

IPINFO_URL = "https://ipinfo.io/data/ipinfo_lite.csv.gz?token="
X4B_DATACENTER_URL = "https://raw.githubusercontent.com/X4BNet/lists_vpn/main/output/datacenter/ipv4.txt"
X4B_VPN_URL = "https://raw.githubusercontent.com/X4BNet/lists_vpn/main/output/vpn/ipv4.txt"

TABLE = "medinix_geoip"
SET = "allow4"
CHAIN = "input"

ISP_RE = re.compile(
    r"(telekom|magenta|vodafone|telefonica|telef[oó]nica|\bo2\b|pyur|"
    r"tele columbus|m-net|netcologne|\ba1\b|hutchison|drei|telia|bit[eė]|"
    r"tele2|versatel|1&1)",
    re.I,
)
HOST_RE = re.compile(
    r"(host|cloud|server|datacenter|data ?center|dedicat|\bvps\b|virtual|"
    r"colocat|\bcolo\b|\bcdn\b|proxy|\bvpn\b|tunnel|infrastructure|"
    r"hetzner|ovh|digitalocean|linode|vultr|contabo|scaleway|amazon|aws|azure|google)",
    re.I,
)


def fetch(url: str) -> str:
    request = urllib.request.Request(
        url,
        headers={
            "User-Agent": "mediNix-geoip/3",
            "Accept-Encoding": "identity",
        },
    )
    with urllib.request.urlopen(request, timeout=90) as response:
        raw = response.read()
    if url.endswith(".gz") or raw[:2] == b"\x1f\x8b":
        raw = gzip.decompress(raw)
    return raw.decode("utf-8", "replace")


def read_source(file_env: str, url_env: str, default_url: str, suffix: str = "") -> str:
    local = os.environ.get(file_env, "")
    if local:
        return Path(local).read_text(encoding="utf-8")
    url = os.environ.get(url_env, default_url)
    return fetch(url + suffix)


def load_ipinfo_csv() -> list[dict[str, str]]:
    token = ""
    token_file = os.environ.get("MEDINIX_GEOIP_IPINFO_TOKEN_FILE", "")
    if token_file:
        token = Path(token_file).read_text(encoding="utf-8").strip()
    local = os.environ.get("MEDINIX_GEOIP_IPINFO_FILE", "")
    if local:
        text = Path(local).read_text(encoding="utf-8")
    else:
        if not token:
            raise SystemExit(
                "ABBRUCH: IPinfo-Lite-Token fehlt; kein Fail-open (Kette bleibt zu)"
            )
        url = os.environ.get("MEDINIX_GEOIP_IPINFO_URL", IPINFO_URL)
        text = fetch(url + token)
    rows = list(csv.DictReader(io.StringIO(text)))
    if not rows or "network" not in rows[0]:
        raise SystemExit("ABBRUCH: IPinfo-Lite-CSV ohne network-Spalte")
    return rows


def load_blocked_networks() -> tuple[list[int], list[int]]:
    texts = [
        read_source("MEDINIX_GEOIP_X4B_DATACENTER_FILE", "MEDINIX_GEOIP_X4B_DATACENTER_URL", X4B_DATACENTER_URL),
        read_source("MEDINIX_GEOIP_X4B_VPN_FILE", "MEDINIX_GEOIP_X4B_VPN_URL", X4B_VPN_URL),
    ]
    nets: list[ipaddress.IPv4Network] = []
    for text in texts:
        for line in text.splitlines():
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            try:
                net = ipaddress.ip_network(line, strict=False)
            except ValueError:
                continue
            if net.version == 4:
                nets.append(net)
    intervals = sorted((int(n.network_address), int(n.broadcast_address)) for n in nets)
    return [a for a, _ in intervals], [b for _, b in intervals]


def _blocked(net: ipaddress.IPv4Network, blocked: tuple[list[int], list[int]]) -> bool:
    starts, ends = blocked
    if not starts:
        return False
    first = int(net.network_address)
    last = int(net.broadcast_address)
    idx = bisect.bisect_right(starts, first) - 1
    if idx < 0:
        return False
    return starts[idx] <= first and last <= ends[idx]


def build(
    countries: set[str],
    rows: list[dict[str, str]],
    intervals: tuple[list[int], list[int]],
    min_cidrs: int,
    exclude_hosting: bool = True,
) -> list[str]:
    stats = {"total": 0, "keep": 0, "cc": 0, "x4b": 0, "host": 0, "isp": 0}
    nets: list[ipaddress.IPv4Network] = []
    for row in rows:
        stats["total"] += 1
        try:
            net = ipaddress.ip_network((row.get("network") or "").strip(), strict=False)
        except ValueError:
            continue
        if net.version != 4:
            continue
        country = (row.get("country_code") or row.get("country") or "").upper()
        if country not in countries:
            stats["cc"] += 1
            continue
        if exclude_hosting and _blocked(net, intervals):
            stats["x4b"] += 1
            continue
        as_name = (row.get("as_name") or row.get("asn_name") or row.get("as_domain") or "").strip()
        if exclude_hosting and ISP_RE.search(as_name):
            stats["isp"] += 1
        elif exclude_hosting and HOST_RE.search(as_name):
            stats["host"] += 1
            continue
        nets.append(net)
        stats["keep"] += 1
    collapsed = [str(n) for n in ipaddress.collapse_addresses(nets)]
    print(
        f"total={stats['total']} keep={stats['keep']} cidrs={len(collapsed)} "
        f"drop_cc={stats['cc']} drop_x4b={stats['x4b']} drop_host={stats['host']} "
        f"isp={stats['isp']}",
        file=sys.stderr,
    )
    if len(collapsed) < min_cidrs:
        raise SystemExit(
            f"ABBRUCH: nur {len(collapsed)} CIDRs (Minimum {min_cidrs}); "
            "fail-closed, Kette bleibt zu"
        )
    return collapsed


def split(value: str) -> list[str]:
    return [part.strip() for part in value.split(",") if part.strip()]


def emit(out: str, cidrs: list[str], ports: list[str], mode: str) -> None:
    elements = ",\n  ".join(cidrs)
    portset = ", ".join(ports)
    rules = [
        f"add rule inet {TABLE} {CHAIN} ip saddr @medinix_internal_v4 counter accept",
        f"add rule inet {TABLE} {CHAIN} ip6 saddr @medinix_internal_v6 counter accept",
        f"add rule inet {TABLE} {CHAIN} tcp dport {{ {portset} }} ip saddr @{SET} counter accept",
    ]
    if "443" in ports:
        rules.append(
            f"add rule inet {TABLE} {CHAIN} udp dport 443 ip saddr @{SET} counter accept"
        )
    for proto in ("tcp", "udp") if "443" in ports else ("tcp",):
        dport = f"{{ {portset} }}" if proto == "tcp" else "443"
        rules.append(
            f'add rule inet {TABLE} {CHAIN} {proto} dport {dport} limit rate 6/minute log prefix "geoip-drop " level info'
        )
        if mode == "enforce":
            rules.append(f"add rule inet {TABLE} {CHAIN} {proto} dport {dport} counter drop")
        else:
            rules.append(f"add rule inet {TABLE} {CHAIN} {proto} dport {dport} counter accept")
    lines = [
        f"flush set inet {TABLE} {SET}",
        f"add element inet {TABLE} {SET} {{\n  {elements}\n}}",
        f"flush chain inet {TABLE} {CHAIN}",
    ] + rules
    with open(out, "w", encoding="utf-8") as handle:
        handle.write("\n".join(lines) + "\n")


def validate_enforce_evidence(data: dict, min_days: int) -> None:
    if not isinstance(data, dict):
        raise SystemExit("ABBRUCH: Evidenz ist kein JSON-Objekt")
    days = data.get("observation_days")
    if not isinstance(days, (int, float)) or days < min_days:
        raise SystemExit(
            f"ABBRUCH: Evidenz zu kurz ({days!r} Tage, mindestens {min_days}); "
            "log-only bleibt aktiv"
        )
    legit = data.get("legit_private_blocked")
    if legit != 0:
        raise SystemExit(
            f"ABBRUCH: legitime DE/AT/LT-Privatanschluesse geblockt ({legit!r}); "
            "enforce verboten"
        )
    allowed_mobile = data.get("allowed_mobile_connections")
    if not isinstance(allowed_mobile, int) or allowed_mobile < 1:
        raise SystemExit(
            "ABBRUCH: keine nachweislich korrekt durchgelassenen Zugriffe aus "
            "DE/AT/LT ueber Mobilfunk im Beobachtungsfenster"
        )
    allowed_landline = data.get("allowed_landline_connections")
    if not isinstance(allowed_landline, int) or allowed_landline < 1:
        raise SystemExit(
            "ABBRUCH: keine nachweislich korrekt durchgelassenen Zugriffe aus "
            "DE/AT/LT ueber Festnetz im Beobachtungsfenster"
        )
    hits = data.get("would_block_hits")
    if not isinstance(hits, int) or hits < 1:
        raise SystemExit("ABBRUCH: keine belegten would-block-Treffer in der Evidenz")
    rate = data.get("hit_rate_percent")
    if not isinstance(rate, (int, float)) or not (0 <= rate <= 100):
        raise SystemExit("ABBRUCH: Trefferquote fehlt oder ist ungueltig")
    note = data.get("documented_note")
    if not isinstance(note, str) or not note.strip():
        raise SystemExit("ABBRUCH: dokumentierte Trefferquote (documented_note) fehlt")


def load_enforce_evidence(path: str, min_days: int) -> None:
    import json

    if not path:
        raise SystemExit("ABBRUCH: MEDINIX_GEOIP_EVIDENCE_FILE fehlt fuer enforce")
    try:
        data = json.loads(Path(path).read_text(encoding="utf-8"))
    except FileNotFoundError as exc:
        raise SystemExit(f"ABBRUCH: Evidenzdatei fehlt ({path}); enforce nicht zulaessig") from exc
    except Exception as exc:
        raise SystemExit(f"ABBRUCH: Evidenzdatei unlesbar ({path}): {exc}") from exc
    validate_enforce_evidence(data, min_days)


def main() -> int:
    out = os.environ.get("MEDINIX_GEOIP_OUT", "")
    if not out:
        raise SystemExit("ABBRUCH: MEDINIX_GEOIP_OUT fehlt")
    countries = {c.upper() for c in split(os.environ.get("MEDINIX_GEOIP_COUNTRIES", ""))}
    if not countries:
        raise SystemExit("ABBRUCH: MEDINIX_GEOIP_COUNTRIES ist leer (fail-closed)")
    ports = split(os.environ.get("MEDINIX_GEOIP_PORTS", "80,443")) or ["80", "443"]
    if "22" in ports:
        raise SystemExit("ABBRUCH: Port 22 gehoert nicht in den GeoIP-Filter")
    mode = os.environ.get("MEDINIX_GEOIP_MODE", "log-only")
    if mode not in ("log-only", "enforce"):
        raise SystemExit(f"ABBRUCH: unbekannter Modus {mode!r}")
    if mode == "enforce":
        min_days = int(os.environ.get("MEDINIX_GEOIP_ENFORCE_AFTER_DAYS", "7"))
        load_enforce_evidence(os.environ.get("MEDINIX_GEOIP_EVIDENCE_FILE", ""), min_days)
    min_cidrs = int(os.environ.get("MEDINIX_GEOIP_MIN_CIDRS", "5000"))
    exclude = os.environ.get("MEDINIX_GEOIP_EXCLUDE_ASNS", "1") == "1"
    rows = load_ipinfo_csv()
    intervals = load_blocked_networks() if exclude else ([], [])
    cidrs = build(countries, rows, intervals, min_cidrs, exclude_hosting=exclude)
    emit(out, cidrs, ports, mode)
    print(f"geschrieben: {out} ({len(cidrs)} CIDRs, Ports {', '.join(ports)}, mode={mode})", file=sys.stderr)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
