"""Check the scenario sweep with controlled game output, including under python -O."""
import json
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from smoke_scenarios import REPORT, SAMPLE_S, WATCH_S, run_case


class ScenarioChecks(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.out = Path(folder.name)
        self.scenario = self.out / "convoy.json"
        self.scenario.write_text('{"terrain": {"land": [{}, {}]}}', encoding="utf-8")

    def run_game(self, *, watch=True, message="", reports=1, code=0, timeout=False, **updates):
        data = dict(scenario="convoy", seed=13, seconds=120.25, result=1,
                    autopilot=True, landmasses=2, aground=0)
        data.update(updates)

        def engine(command, stdout, **kwargs):
            self.assertIn("--seed=13", command)
            self.assertEqual("--stop-at-result" in command, watch)
            self.assertIn(f"--fastforward={WATCH_S if watch else SAMPLE_S}", command)
            print(message, file=stdout)
            if timeout:
                raise subprocess.TimeoutExpired(command, kwargs["timeout"])
            for _ in range(reports):
                print(REPORT + json.dumps(data), file=stdout)
            return subprocess.CompletedProcess(command, code)

        with patch("subprocess.run", side_effect=engine):
            return run_case("godot", self.out, self.scenario, 13, watch)

    def test_sample_requires_its_full_duration_and_accepts_an_open_mission(self):
        for result in (0, 1, 2):
            self.assertTrue(self.run_game(watch=False, seconds=SAMPLE_S, result=result)["ok"])
        self.assertFalse(self.run_game(watch=False, seconds=SAMPLE_S - 0.25)["ok"])

    def test_watch_accepts_victory_and_defeat_on_an_exact_tick(self):
        for result in (1, 2):
            row = self.run_game(result=result)
            self.assertTrue(row["ok"])
            self.assertEqual(row["seconds"], 120.25)
        self.assertTrue(self.run_game(seconds=WATCH_S)["ok"])
        self.assertFalse(self.run_game(seconds=WATCH_S, result=0)["ok"])
        for seconds in (0, -1, True, None, 0.1, float("nan"), float("inf"), WATCH_S + 0.25):
            with self.subTest(seconds=seconds):
                self.assertFalse(self.run_game(seconds=seconds)["ok"])

    def test_incomplete_or_unrelated_results_cannot_pass(self):
        for field, value in (("seed", 2), ("scenario", "other"), ("autopilot", False),
                             ("autopilot", 1), ("landmasses", 0), ("aground", None),
                             ("aground", False), ("result", True), ("result", 4),
                             ("reports", 0), ("reports", 2), ("code", 1)):
            with self.subTest(field=field, value=value):
                self.assertFalse(self.run_game(**{field: value})["ok"])
        self.assertFalse(self.run_game(reports=0, message=REPORT + "{")["ok"])
        grounded = self.run_game(aground=2)
        self.assertFalse(grounded["ok"])
        self.assertEqual(grounded["aground"], 2)

    def test_log_errors_fail_even_if_the_game_exits_zero(self):
        for error in ("ERROR: missing resource", "  FATAL: stopped", "SCRIPT ERROR: invalid call",
                      "Parse Error", "Aircraft has no home"):
            with self.subTest(error=error):
                self.assertFalse(self.run_game(message=error)["ok"])

    def test_timeout_retains_the_new_partial_log(self):
        self.assertTrue(self.run_game()["ok"])
        row = self.run_game(timeout=True, message="loading")
        self.assertFalse(row["ok"])
        self.assertIsNone(row["aground"])
        self.assertIn("timed out", row["error"])
        self.assertEqual((self.out / "convoy-13.log").read_text(encoding="utf-8"), "loading\n")


if __name__ == "__main__":
    unittest.main()
