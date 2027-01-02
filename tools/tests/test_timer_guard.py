"""Negativtests fuer tools/checks/timer_guard.py (Issue #167)."""

import importlib.util
import pathlib
import unittest

SPEC = importlib.util.spec_from_file_location(
    "timer_guard",
    pathlib.Path(__file__).resolve().parents[1] / "checks" / "timer_guard.py",
)
timer_guard = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(timer_guard)


class TimerGuardTest(unittest.TestCase):
    def test_new_timer_is_red(self):
        errors = timer_guard.validate({"brand-new": {"x.nix"}}, {"known": "ok"})
        self.assertTrue(any("brand-new" in e for e in errors))

    def test_known_timer_is_green(self):
        self.assertEqual(
            timer_guard.validate({"known": {"x.nix"}}, {"known": "ok"}), []
        )

    def test_vanished_timer_is_red(self):
        self.assertTrue(timer_guard.validate({}, {"known": "ok"}))

    def test_find_timers_quoted_and_comment(self):
        text = '# systemd.timers.ignored\nsystemd.timers."a-b" = {};\nsystemd.timers.c = {};'
        self.assertEqual(timer_guard.find_timers(text), {"a-b", "c"})


if __name__ == "__main__":
    unittest.main()
