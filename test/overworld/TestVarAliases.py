#!/usr/bin/env python3
"""ValidateVarAliases.py must find a collision wherever the source lives, tracked by Git or not."""

from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
CHECKER = "test/overworld/ValidateVarAliases.py"
HEADERS = ("include/constants/vars.h", "include/constants/vars_frlg.h")
# Both names sit on raw id 0x4020. Only the Hoenn one is read in the real tree.
COLLISION = "u16 Both(void)\n{\n    return VarGet(VAR_RECYCLE_GOODS) + VarGet(VAR_REPEL_STEP_COUNT_FRLG);\n}\n"


class VarAliases(unittest.TestCase):
    def run_checker(self, root):
        return subprocess.run([sys.executable, CHECKER], cwd=root, capture_output=True, text=True, check=False)

    def tree(self, root, source):
        for path in (CHECKER,) + HEADERS:
            (root / path).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy(ROOT / path, root / path)
        (root / "src").mkdir()
        (root / "data").mkdir()
        (root / "src/both.c").write_text(source)

    def test_collision_found_outside_a_git_checkout(self):
        with tempfile.TemporaryDirectory() as tmp:
            self.tree(Path(tmp), COLLISION)
            result = self.run_checker(tmp)
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("VAR_RECYCLE_GOODS", result.stdout)
        self.assertIn("VAR_REPEL_STEP_COUNT_FRLG", result.stdout)

    def test_collision_found_in_an_untracked_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            self.tree(Path(tmp), "")
            subprocess.run(["git", "init", "-q"], cwd=tmp, check=True)
            subprocess.run(["git", "add", "-A"], cwd=tmp, check=True)
            (Path(tmp) / "src/new.c").write_text(COLLISION)
            result = self.run_checker(tmp)
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)

    def test_one_live_name_passes(self):
        with tempfile.TemporaryDirectory() as tmp:
            self.tree(Path(tmp), "u16 One(void)\n{\n    return VarGet(VAR_RECYCLE_GOODS);\n}\n")
            result = self.run_checker(tmp)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_missing_source_folder_is_not_a_pass(self):
        with tempfile.TemporaryDirectory() as tmp:
            self.tree(Path(tmp), COLLISION)
            shutil.rmtree(Path(tmp) / "src")
            result = self.run_checker(tmp)
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertNotIn("PASS", result.stdout)


if __name__ == "__main__":
    unittest.main()
