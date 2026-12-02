#!/usr/bin/env python3
"""Fail when a Hoenn var and an FRLG var share a raw id and both names are in use.

vars_frlg.h keeps some FRLG names on raw ids that overlay vars.h. That is only safe
while one side of the pair is never read or written. A new feature that claims a
"VAR_UNUSED" slot in vars.h can silently collide with a live FRLG scene var.
"""

from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
DEFINE = re.compile(r"#define\s+(VAR_\w+)\s+(0x[0-9A-Fa-f]+)\b")
# Saved vars only. 0x8000 and up are script temporaries that both sets share by design.
SAVED = range(0x4000, 0x4100)
# (Hoenn name, FRLG name) pairs proven safe to share an id. Empty today.
ALLOWED = set()


def defines(path):
    found = {}
    for line in (ROOT / path).read_text().splitlines():
        match = DEFINE.match(line)
        if match and int(match.group(2), 16) in SAVED:
            found.setdefault(int(match.group(2), 16), []).append(match.group(1))
    return found


def used(name):
    result = subprocess.run(
        ["git", "grep", "-lw", name, "--", "src", "data", "include", ":!include/constants/vars.h",
         ":!include/constants/vars_frlg.h"],
        cwd=ROOT, capture_output=True, text=True, check=False,
    )
    return [line for line in result.stdout.splitlines() if line]


def main():
    hoenn = defines("include/constants/vars.h")
    frlg = defines("include/constants/vars_frlg.h")
    failures = []
    for var_id in sorted(set(hoenn) & set(frlg)):
        for h_name in hoenn[var_id]:
            for f_name in frlg[var_id]:
                if h_name == f_name or (h_name, f_name) in ALLOWED:
                    continue
                h_used, f_used = used(h_name), used(f_name)
                if h_used and f_used:
                    failures.append(f"0x{var_id:04X}: {h_name} ({h_used[0]}) and {f_name} ({f_used[0]}) are both in use")
    if failures:
        print("FAIL: saved var ids shared by two live names")
        print("\n".join(failures))
        return 1
    print(f"PASS: no live Hoenn/FRLG var id collisions ({len(set(hoenn) & set(frlg))} shared ids checked)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
