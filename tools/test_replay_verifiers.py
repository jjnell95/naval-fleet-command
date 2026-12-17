"""Exercise the two replay drivers with controlled engine output, including under python -O."""
import contextlib
import io
import json
import runpy
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch


class ReplayChecks(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.out = Path(work.name)

    def run_driver(self, script, engine):
        args = [script, "godot", str(self.out), "--quick"]
        with patch.object(sys, "argv", args), patch("subprocess.run", side_effect=engine), \
                contextlib.redirect_stdout(io.StringIO()):
            runpy.run_path(str(Path(__file__).with_name(script + ".py")))

    def passage(self, *, checks=None, diverge=False, error=False, wrong_seed=False):
        def engine(command, stdout, **kwargs):
            options = dict(arg.split("=", 1) for arg in command if "=" in arg)
            target = Path(options["--out"])
            data = {"policy": options["--policy"], "seed": int(options["--seed"]) + int(wrong_seed),
                    "checks": {"ok": True} if checks is None else checks, "result": 1, "sim_time_s": 60}
            if diverge and "repeat" in target.name:
                data["sim_time_s"] += 1
            target.write_text(json.dumps(data), encoding="utf-8")
            if error:
                print("SCRIPT ERROR: deferred test failure", file=stdout)
            return subprocess.CompletedProcess(command, 0)
        self.run_driver("verify_northern_passage", engine)

    def continuation(self, *, empty="", missing="", different=False):
        def engine(command, **kwargs):
            options = dict(arg.split("=", 1) for arg in command if "=" in arg)
            mode = options["--mode"]
            target = Path(options["--save" if mode == "save" else "--out"])
            data = b"current save" if mode == "save" else b"state"
            if mode == "resume":
                self.assertEqual(Path(options["--save"]).read_bytes(), b"current save")
                if different:
                    data += b" changed"
            if mode != missing:
                target.write_bytes(b"" if mode == empty else data)
            return subprocess.CompletedProcess(command, 0)
        self.run_driver("verify_save_continuation", engine)

    def test_old_files_cannot_supply_a_missing_leg(self):
        self.passage()
        previous = (self.out / "escort-31.json").read_bytes()
        with self.assertRaisesRegex(SystemExit, "no new data"):
            self.run_driver("verify_northern_passage", lambda cmd, **kw: subprocess.CompletedProcess(cmd, 0))
        self.assertEqual((self.out / "escort-31.json").read_bytes(), previous)
        self.continuation()
        for mode in ("straight", "save", "resume"):
            for option in ("missing", "empty"):
                with self.subTest(mode=mode, option=option), self.assertRaisesRegex(SystemExit, "no new data"):
                    self.continuation(**{option: mode})

    def test_fresh_evidence_must_agree(self):
        with self.assertRaisesRegex(SystemExit, "replay differs"):
            self.passage(diverge=True)
        with self.assertRaisesRegex(SystemExit, "continuation differs"):
            self.continuation(different=True)

    def test_reject_a_failed_check_even_with_a_successful_exit(self):
        for checks in ({}, {"one": False}, {"one": "false"}):
            with self.subTest(checks=checks), self.assertRaisesRegex(SystemExit, "failed checks"):
                self.passage(checks=checks)
        with self.assertRaisesRegex(SystemExit, "policy or seed"):
            self.passage(wrong_seed=True)
        with self.assertRaisesRegex(SystemExit, "SCRIPT ERROR"):
            self.passage(error=True)


if __name__ == "__main__":
    unittest.main()
