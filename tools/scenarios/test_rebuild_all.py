"""Exercise the actual subprocess boundary with small, isolated builders."""
import contextlib
import io
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import rebuild_all


class ScenarioChecks(unittest.TestCase):
    def setUp(self):
        workspace = tempfile.TemporaryDirectory()
        self.addCleanup(workspace.cleanup)
        self.root = Path(workspace.name)
        self.scripts = self.root / "tools/scenarios"
        self.scripts.mkdir(parents=True)
        self.data = self.root / "data"
        self.data.mkdir()
        self.mission = self.data / "mission.json"
        self.mission.write_bytes(b'{"name":"my draft"}')

    def run_check(self, *steps):
        names = []
        for i, step in enumerate(steps):
            path = self.scripts / f"builder{i}.py"
            names.append(path.name)
            path.write_text("from pathlib import Path\n"
                            "data = Path(__file__).resolve().parents[2] / 'data'\n"
                            "mission = data / 'mission.json'\n" + step + "\n", encoding="utf-8")
        with mock.patch.object(rebuild_all, "SEQUENCE", names), contextlib.redirect_stdout(io.StringIO()):
            return rebuild_all.check(self.root)

    def test_steps_see_previous_output_without_touching_original(self):
        before = self.mission.stat().st_mtime_ns
        changed = self.run_check("mission.write_bytes(b'first')",
                                 "assert mission.read_bytes() == b'first'\n"
                                 "mission.write_bytes(b'{\"name\":\"my draft\"}')")
        self.assertEqual(changed, [])
        self.assertEqual(before, self.mission.stat().st_mtime_ns)

    def test_changed_missing_and_removed_files_are_reported_in_order(self):
        (self.data / "extra").write_bytes(b"other")
        changed = self.run_check("mission.write_bytes(b'{\"name\":\"new text\"}')\n"
                                 "(data / 'new').write_bytes(b'added')\n"
                                 "(data / 'extra').unlink()")
        self.assertEqual(changed, [Path("extra"), Path("mission.json"), Path("new")])
        self.assertEqual(self.mission.read_bytes(), b'{"name":"my draft"}')
        self.assertFalse((self.data / "new").exists())
        self.assertTrue((self.data / "extra").exists())

    def test_failed_builder_cannot_leave_a_partial_file(self):
        with self.assertRaises(subprocess.CalledProcessError):
            self.run_check("mission.write_bytes(b'{')\nraise SystemExit(1)")
        self.assertEqual(self.mission.read_bytes(), b'{"name":"my draft"}')


if __name__ == "__main__":
    unittest.main()
