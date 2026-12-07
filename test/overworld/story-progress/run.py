#!/usr/bin/env python3
"""Compile/run the production resolver with host save-bank accessors."""
from pathlib import Path
import json
import os
import re
import shlex
import sys
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[3]
HERE = Path(__file__).resolve().parent
compiler = shlex.split(os.environ.get("CC", "cc"))
if sys.platform == "darwin" and "CC" not in os.environ and "SDKROOT" not in os.environ:
    # Pair Xcode's compiler with its own SDK; a separately upgraded CLT SDK
    # can be too new for the selected Xcode linker (TAPI architecture errors).
    clang = Path(subprocess.check_output(["xcrun", "--find", "clang"], text=True).strip())
    for parent in clang.parents:
        if parent.name == "Developer":
            sdk = parent / "Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
            if sdk.is_dir():
                compiler = [str(clang), "-isysroot", str(sdk)]
            break
with tempfile.TemporaryDirectory(prefix="pw-story-") as scratch:
    binary = Path(scratch) / "story-test"
    map_data = ROOT / "src/data/region_map"
    sections = json.loads((map_data / "region_map_sections.json").read_text())["map_sections"]
    template = (map_data / "region_map_sections.constants.json.txt").read_text()
    header, loops = re.subn(
        r"## for map_section in map_sections\n(.*?)## endfor\n",
        lambda match: "".join(match[1].replace("{{ map_section.id }}", section["id"])
                              for section in sections), template, flags=re.S)
    header = header.replace("{{ doNotModifyHeader }}", "")
    if loops != 1 or "{{" in header or "##" in header:
        raise SystemExit("Unsupported map-section constants template")
    constants = Path(scratch) / "constants"
    constants.mkdir()
    (constants / "region_map_sections.h").write_text(header)
    subprocess.run([*compiler, "-DALL_REGIONS=1", "-std=gnu17", "-Wall", "-Wextra",
                    "-Werror", "-I", scratch, "-I", str(HERE / "shim"), "-I", str(ROOT / "include"),
                    str(HERE / "test.c"), "-o", str(binary)], check=True)
    result = subprocess.check_output([str(binary)], text=True)
    covered = set(re.findall(r'^COVERED (.+)$', result, re.M))
    sources = [ROOT/'src/story_progress.c', *sorted((ROOT/'src/data/story_progress').glob('*.inc'))]
    authored = {objective for source in sources for objective in
                re.findall(r'STORY_OBJECTIVE\(\s*\w+,\s*"([^"]+)"', source.read_text())}
    missing = authored - covered
    if missing:
        raise SystemExit('Untested objective IDs: ' + ', '.join(sorted(missing)))
    # The overview row prints only the first action line, so it must read as a whole instruction.
    text = r'((?:"(?:[^"\\]|\\.)*"\s*)+)'
    objective = re.compile(r'STORY_OBJECTIVE\(\s*\w+,\s*"([^"]+)",\s*STORY_\w+\([^)]*\),\s*'
                           + r',\s*'.join([text] * 5) + r'\)', re.S)
    actions = {match[1]: ''.join(re.findall(r'"((?:[^"\\]|\\.)*)"', match[4]))
               for source in sources for match in objective.finditer(source.read_text())}
    if set(actions) != authored:
        raise SystemExit('Could not read the action text of: ' + ', '.join(sorted(authored - set(actions))))
    fragments = [f'{name}: {action.split(chr(92) + "n")[0]!r}' for name, action in sorted(actions.items())
                 if not re.search(r'[.!?]$', action.split(chr(92) + 'n')[0])]
    if fragments:
        raise SystemExit('Overview action line is not a whole instruction:\n  ' + '\n  '.join(fragments))
    # Story spells Pokémon, Pokédex and Poké Ball with the é every other screen and sign uses.
    plain = [f'{match[1]}: {field!r}' for source in sources for match in objective.finditer(source.read_text())
             for field in (''.join(re.findall(r'"((?:[^"\\]|\\.)*)"', match[k])) for k in range(2, 7))
             if 'Poke' in field]
    if plain:
        raise SystemExit('Story text writes Poke without its é:\n  ' + '\n  '.join(plain))
    print(result.splitlines()[-1])
    print(f'All {len(authored)} authored objectives exercised against production C')
