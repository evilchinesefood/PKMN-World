#!/usr/bin/env python3
"""SavePatch.py must describe every tracked save fixture, from the command line, without failing."""

from pathlib import Path
import subprocess
import sys
import unittest


HERE = Path(__file__).resolve().parent
FIXTURES = sorted((HERE / "lua/fixtures").glob("*.srm"))


class Describe(unittest.TestCase):
    def describe(self, path):
        return subprocess.run([sys.executable, str(HERE / "SavePatch.py"), str(path)],
                              capture_output=True, text=True, check=False)

    def test_every_fixture_is_described(self):
        self.assertTrue(FIXTURES)
        for path in FIXTURES:
            with self.subTest(fixture=path.name):
                result = self.describe(path)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertIn("saveVersion", result.stdout)

    def test_warps_are_read_from_their_own_fields(self):
        # A save made in Petalburg City (map 0/0) at (20,18) by a player last healed in Littleroot.
        result = self.describe(HERE / "lua/fixtures/v15_p14_hoenn_feebas.srm")
        self.assertRegex(result.stdout, r"(?m)^  location +0/0 ")
        self.assertRegex(result.stdout, r"(?m)^  pos +\(20,18\)$")


if __name__ == "__main__":
    unittest.main()
