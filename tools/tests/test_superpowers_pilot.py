import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).parents[1] / "checks"))
import superpowers_pilot as sp


class SuperpowersPilotTest(unittest.TestCase):
    def test_landlock_only_derived_paths(self):
        self.assertEqual(sp.validate_landlock_paths(["/var/lib/jellyfin"]), [])
        self.assertTrue(sp.validate_landlock_paths(["/"]))
        self.assertTrue(sp.validate_landlock_paths(["/etc/passwd"]))
        self.assertTrue(sp.validate_landlock_paths(["/var/lib/../etc"]))

    def test_cgroup_order_and_limits(self):
        self.assertLess(sp.CGROUP_CLASSES["critical"]["oom_score_adjust"],
                        sp.CGROUP_CLASSES["transcode"]["oom_score_adjust"])
        self.assertEqual(sp.validate_cgroup_class("standard", 100, 200), [])
        self.assertTrue(sp.validate_cgroup_class("standard", 200, 100))
        self.assertTrue(sp.validate_cgroup_class("unknown", 100, 200))

    def test_watchdog_notify_only_no_timer_polling(self):
        self.assertEqual(sp.validate_watchdog(True, False), [])
        self.assertTrue(sp.validate_watchdog(False, False))
        self.assertTrue(sp.validate_watchdog(True, True))

    def test_dns_invariants(self):
        self.assertEqual(sp.DNS_POLICY["dot"], "strict")
        self.assertFalse(sp.DNS_POLICY["wildcard_bind_allowed"])
        self.assertEqual(sp.DNS_POLICY["mdns_scope"], "lan-only")


if __name__ == "__main__":
    unittest.main()
