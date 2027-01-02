import importlib.util
import pathlib
import unittest

spec = importlib.util.spec_from_file_location(
    "ci_messgate", pathlib.Path(__file__).parents[1] / "ci-messgate.py"
)
gate = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gate)


def run(pr, wall, coverage=("a", "b"), conclusion="success"):
    return {
        "pr": pr,
        "wall_seconds": wall,
        "coverage": list(coverage),
        "jobs": [{"name": n, "conclusion": conclusion, "seconds": 10} for n in coverage],
    }


class Messgate(unittest.TestCase):
    def test_hard_limit_ok_target_missed(self):
        code, report = gate.evaluate({"runs": [run(1, 499), run(2, 485)], "missing": "x"})
        self.assertEqual(code, 0)
        self.assertIn("verfehlt", report)

    def test_hard_limit_breach(self):
        code, _ = gate.evaluate({"runs": [run(1, 700), run(2, 650)]})
        self.assertEqual(code, 1)

    def test_coverage_mismatch_refused(self):
        code, _ = gate.evaluate({"runs": [run(1, 100), run(2, 100, ("a",))]})
        self.assertEqual(code, 2)

    def test_red_run_refused(self):
        code, _ = gate.evaluate({"runs": [run(1, 100), run(2, 100, conclusion="failure")]})
        self.assertEqual(code, 2)


if __name__ == "__main__":
    unittest.main()
