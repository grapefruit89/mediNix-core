#!/usr/bin/env python3
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "checks"))
import vpn_killswitch as vk


class TestVpnKillswitch(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = vk.VPN.read_text()

    def test_repo_green(self):
        self.assertEqual(vk.validate(self.text), [])

    def test_vm_leak_test_present(self):
        vm = (Path(__file__).resolve().parents[2] / "tests/vm/long.nix").read_text()
        for needle in ("tcpdump", "wan-leak.pcap", "Negativkontrolle", "53999"):
            self.assertIn(needle, vm)

    def test_mutations_red(self):
        mutations = [
            self.text.replace("meta skuid", "meta skgid"),
            self.text.replace("udp dport { 53, 853, 5353 } counter drop", ""),
            self.text.replace("unreachable", "blackhole"),
            self.text.replace("User = uid", "User = name"),
            self.text + "\n# fwmark\n",
            self.text + "\n# vpnKillSwitch\n",
            self.text.replace("meta nfproto ipv6 counter drop", ""),
        ]
        for mutated in mutations:
            self.assertTrue(vk.validate(mutated))


if __name__ == "__main__":
    unittest.main(verbosity=2)
