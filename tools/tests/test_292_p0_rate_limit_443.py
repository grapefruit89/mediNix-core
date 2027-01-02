#!/usr/bin/env python3
"""P0 #292: port 443 (tcp+udp) must be rate limited like port 80."""
import pathlib, sys
ROOT = pathlib.Path(__file__).resolve().parents[2]
m = (ROOT / "5-medinix-core/52-security/520-core-security.nix").read_text()
checks = {
    "tcp443-v4": "tcp dport 443" in m and "flood_https_v4" in m,
    "tcp443-v6": "flood_https_v6" in m,
    "udp443-quic": "udp dport 443" in m and "flood_quic_v4" in m and "flood_quic_v6" in m,
    "port80-kept": "flood_http_v4" in m,
}
failed = [k for k, v in checks.items() if not v]
for k, v in checks.items(): print(("ok  " if v else "FAIL"), k)
sys.exit(1 if failed else 0)
