from __future__ import annotations

import shlex
from typing import Any

from .common import (
    EXIT_DEGRADED, EXIT_ERR, EXIT_OK, HostctlError, emit, host_lock,
    require_mutation_confirm, run_ssh,
)


def _stdout(raw: Any) -> str:
    if isinstance(raw, tuple):
        for item in raw:
            if isinstance(item, (str, bytes)):
                return _stdout(item)
        return ""
    if isinstance(raw, dict):
        raw = raw.get("stdout", raw.get("out", ""))
    elif hasattr(raw, "stdout"):
        raw = raw.stdout
    if isinstance(raw, bytes):
        return raw.decode("utf-8", "replace")
    return raw if isinstance(raw, str) else ""


def _parse(text: str) -> dict[str, str]:
    values: dict[str, str] = {}
    for line in text.splitlines():
        key, sep, value = line.partition("=")
        if sep and key.strip():
            values[key.strip()] = value.strip()
    return values


def cmd_vpn_leak_test(host_cfg: dict, ip: str, args) -> int:
    require_mutation_confirm(f"vpn-leak-test on {args.host}", yes=(args.yes or args.auto))
    with host_lock(args.host):
        vpn = host_cfg.get("vpn", {})
        iface = getattr(args, "interface", None) or vpn.get("interface") or "wg-medinix"
        test_user = vpn.get("testUser") or "sabnzbd"
        test_uid = int(vpn.get("testUid") or 5390)
        # Default = abgeleitete Tabelle aus 525 (Modulnummer 525 x 10).
        routing_table = int(vpn.get("routingTable") or 5250)
        nft_table = vpn.get("nftTable") or "medinix_vpn_filter"

        script = f"""set -u
TEST_USER={shlex.quote(str(test_user))}
TEST_UID={test_uid}
RT_TABLE={routing_table}
NFT_TABLE={shlex.quote(str(nft_table))}
IFACE={shlex.quote(str(iface))}
UID_VALUE=$(id -u "$TEST_USER" 2>/dev/null || true)
echo "UID=$UID_VALUE"
if nft list table inet "$NFT_TABLE" >/dev/null 2>&1; then echo "NFT_TABLE=ok"; else echo "NFT_TABLE=fail"; fi
if ip rule show | grep -w "$TEST_UID" >/dev/null 2>&1; then echo "RULE=ok"; else echo "RULE=fail"; fi
if ip route show table "$RT_TABLE" 2>/dev/null | grep -q .; then echo "ROUTE=ok"; else echo "ROUTE=fail"; fi
UP_IPV4=$(sudo -u "$TEST_USER" curl -fsS --max-time 6 https://ipv4.icanhazip.com 2>/dev/null || true)
echo "UP_IPV4=${{UP_IPV4:-fail}}"
if sudo -u "$TEST_USER" getent hosts example.com >/dev/null 2>&1; then UP_DNS=ok; else UP_DNS=fail; fi
echo "UP_DNS=$UP_DNS"
(
  trap 'ip link set "$IFACE" up >/dev/null 2>&1 || true' EXIT
  ip link set "$IFACE" down
  DOWN_IPV4_LEAK=0; sudo -u "$TEST_USER" curl -fsS --max-time 5 https://ipv4.icanhazip.com >/dev/null 2>&1 && DOWN_IPV4_LEAK=1 || true
  DOWN_DNS_LEAK=0; sudo -u "$TEST_USER" getent hosts example.com >/dev/null 2>&1 && DOWN_DNS_LEAK=1 || true
  NFT_DROPS=$(nft list table inet "$NFT_TABLE" 2>/dev/null | grep -i drop | tr '\\n' ';' || true)
  echo "DOWN_IPV4_LEAK=$DOWN_IPV4_LEAK"
  echo "DOWN_DNS_LEAK=$DOWN_DNS_LEAK"
  echo "NFT_DROPS=$NFT_DROPS"
)
"""
        try:
            raw = run_ssh(host_cfg, ip, "sudo -n bash -s", stdin_bytes=script.encode())
        except HostctlError as exc:
            emit({"host": args.host, "error": str(exc)}, as_json=args.json,
                 text_lines=[f"host={args.host} error={exc}"])
            return EXIT_ERR

    values = _parse(_stdout(raw))
    up_ipv4 = values.get("UP_IPV4") or "fail"
    up_dns = "ok" if values.get("UP_DNS") == "ok" else "fail"
    down_ipv4_leak = values.get("DOWN_IPV4_LEAK") == "1"
    down_dns_leak = values.get("DOWN_DNS_LEAK") == "1"
    leak_detected = down_ipv4_leak or down_dns_leak
    nft_drops = values.get("NFT_DROPS", "")
    user_uid = values.get("UID", "")
    nft_table_ok = values.get("NFT_TABLE") == "ok"
    rule_ok = values.get("RULE") == "ok"
    route_ok = values.get("ROUTE") == "ok"

    result = {
        "host": args.host,
        "interface": iface,
        "test_user": test_user,
        "test_uid": test_uid,
        "routing_table": routing_table,
        "nft_table": nft_table,
        "user_uid": user_uid,
        "nft_table_ok": nft_table_ok,
        "rule_ok": rule_ok,
        "route_ok": route_ok,
        "up_ipv4": up_ipv4,
        "up_dns": up_dns,
        "down_ipv4_leak": down_ipv4_leak,
        "down_dns_leak": down_dns_leak,
        "nft_drops": nft_drops,
        "leak_detected": leak_detected,
    }
    text_lines = [
        f"host={args.host} interface={iface} user={test_user} uid={test_uid}",
        f"checks user_uid={user_uid} nft={nft_table_ok} rule={rule_ok} route={route_ok}",
        f"vpn-up ipv4={up_ipv4} dns={up_dns}",
        f"vpn-down ipv4_leak={down_ipv4_leak} dns_leak={down_dns_leak} drops={nft_drops}",
        f"leak_detected={leak_detected}",
    ]
    emit(result, as_json=args.json, text_lines=text_lines)
    return EXIT_DEGRADED if leak_detected else EXIT_OK
