#!/usr/bin/env python3
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "checks"))
import vpn_killswitch as vk


def sabnzbd_contract_failures(module: str, vm: str) -> list[str]:
    """#161: Config-/Quota-Beweis-Grenze und VM-Negativkontrolle als Vertrag.

    Statisches Gate, kein Ersatz fuer den gruenen vm-long-Full-Lauf.
    Quota-Verhalten ist hier bewusst NICHT behauptet: in 539 ist kein
    Quota gesetzt, das bleibt ehrlicher Rest in #161 (kein Fake-Beweis).
    """
    failures = []
    required_module = [
        ("allowConfigWrite = false", "allowConfigWrite muss false bleiben"),
        ("config.services.sabnzbd.allowConfigWrite == false", "Assertion gegen UI-Config-Drift fehlt"),
        ("config_lock = true", "config_lock fehlt"),
        ("inet_exposure = 0", "inet_exposure-Default nicht gepinnt"),
        ("host_whitelist = sabHostWhitelist", "exakte host_whitelist fehlt"),
        ("openFirewall = false", "SABnzbd darf keine Firewall oeffnen"),
        ('SocketBindAllow = [ "ipv4:tcp:${toString port}" ]', "SocketBindAllow nicht exakt IPv4/Port"),
        ("bindsTo = lib.optionals", "BindsTo an VPN-Unit fehlt"),
        ('"wireguard-${vpnIf}.service"', "BindsTo-Ziel wireguard-Unit fehlt"),
    ]
    for needle, msg in required_module:
        if needle not in module:
            failures.append(msg)
    if "ipv6:tcp" in module or "ipv6:udp" in module:
        failures.append("SocketBindAllow erlaubt IPv6")
    required_vm = [
        ("vm-lan-probe", "LAN-Listener fuer Negativkontrolle fehlt"),
        ("su -s /bin/sh sabnzbd -c 'curl -sSf --connect-timeout 3 http://{lan_ip}:18080/'", "LAN-Egress-Negativprobe als SABnzbd-UID fehlt"),
        ("http://[2001:db8::1]/", "IPv6-Egress-Negativprobe fehlt"),
        ("getent hosts example.com", "DNS-Negativprobe fehlt"),
        ('machine.execute("ip link del dev wg0")', "VPN-down-Szenario fehlt"),
        ('machine.wait_until_fails("systemctl is-active sabnzbd.service")', "BindsTo-Stopp bei VPN-down nicht geprueft"),
    ]
    for needle, msg in required_vm:
        if needle not in vm:
            failures.append(msg)
    if vm.count("machine.fail(") < 4:
        failures.append("Negativproben duerfen kein Softpass sein (machine.fail)")
    return failures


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
            self.text.replace("unreachable default", "default"),
            self.text.replace("uidrange", "uid"),
            self.text.replace("meta nfproto ipv6 counter drop", ""),
        ]
        for mutated in mutations:
            self.assertTrue(vk.validate(mutated))

    def test_sabnzbd_contract_161(self):
        root = Path(__file__).resolve().parents[2]
        module = (root / "5-medinix-core/53-ingestion/539-sabnzbd.nix").read_text()
        vm = (root / "tests/vm/long.nix").read_text()
        self.assertEqual(sabnzbd_contract_failures(module, vm), [])

    def test_sabnzbd_mutations_red_161(self):
        root = Path(__file__).resolve().parents[2]
        module = (root / "5-medinix-core/53-ingestion/539-sabnzbd.nix").read_text()
        vm = (root / "tests/vm/long.nix").read_text()
        mutations = [
            (module.replace("config_lock = true", "config_lock = false"), vm),
            (module.replace("allowConfigWrite = false", "allowConfigWrite = true"), vm),
            (module.replace("inet_exposure = 0", "inet_exposure = 5"), vm),
            (module.replace('"ipv4:tcp:', '"ipv6:tcp:'), vm),
            (module, vm.replace("getent hosts example.com", "true")),
            (module, vm.replace('machine.wait_until_fails("systemctl is-active sabnzbd.service")', "pass")),
        ]
        for mutated_module, mutated_vm in mutations:
            self.assertTrue(sabnzbd_contract_failures(mutated_module, mutated_vm))


if __name__ == "__main__":
    unittest.main(verbosity=2)
