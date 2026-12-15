#!/usr/bin/env python3
"""Export ELF symbols, C constants and map ids for the Johto playthrough harness.

    export.py <out_dir>    -> pwsym.lua, pwconst.lua, pwmaps.lua, pwoff.lua, pwchar.lua

Everything is read from the build being tested (pokemonworld.elf and the headers it was built
from), so no address or constant is copied from another build.
"""
import argparse
import os
import shlex
import shutil
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('out', type=Path)
parser.add_argument('--elf', type=Path, default=ROOT / 'pokemonworld.elf')
parser.add_argument('--nm')
parser.add_argument('--arm-cc')
parser.add_argument('--cc', default=os.environ.get('CC', 'cc'))
args = parser.parse_args()

def arm_tool(explicit, name):
    override = explicit or os.environ.get('ARM_CC' if name.endswith('-gcc') else 'ARM_NM')
    if override:
        return override
    devkit = os.environ.get('DEVKITARM')
    if devkit and (Path(devkit) / 'bin' / name).is_file():
        return str(Path(devkit) / 'bin' / name)
    found = shutil.which(name)
    if not found:
        parser.error(f'{name} not found; use --nm/--arm-cc or set DEVKITARM')
    return found

NM = arm_tool(args.nm, 'arm-none-eabi-nm')
GCC = arm_tool(args.arm_cc, 'arm-none-eabi-gcc')
CC = shlex.split(args.cc)
out = args.out.resolve()
out.mkdir(parents=True, exist_ok=True)

syms, every = {}, {}
for line in subprocess.check_output([NM, str(args.elf.resolve())], text=True).splitlines():
    p = line.split()
    if len(p) == 3 and re.fullmatch(r'[A-Za-z_]\w*', p[2]):
        syms[p[2]] = int(p[0], 16)
        every.setdefault(p[2], []).append(int(p[0], 16))
# Statics share names across files (HandleInputChooseAction has three), and nm's order among them
# changes between builds, so one value per name can silently be the wrong function.
all_lua = ''.join(f"{k}={{{','.join(f'0x{a:x}' for a in v)}}},\n" for k, v in sorted(every.items()) if len(v) > 1)
(out / 'pwsym.lua').write_text('return {\n' + ''.join(
    f'{k}=0x{v:x},\n' for k, v in sorted(syms.items())) + '_all={\n' + all_lua + '},\n}\n')

HEADERS = ['constants/flags.h', 'constants/vars.h', 'constants/items.h', 'constants/species.h',
           'constants/moves.h', 'constants/metatile_behaviors.h', 'constants/opponents.h',
           'constants/event_objects.h', 'constants/battle.h', 'constants/pokemon.h', 'constants/global.h', 'constants/field_specials.h', 'constants/event_object_movement.h',
           'constants/region_map_sections.h', 'constants/abilities.h']
PREFIX = r'(?:FLAG|VAR|ITEM|SPECIES|MOVE|MB|TRAINER|OBJ_EVENT_GFX|BATTLE_TYPE|B_OUTCOME|B_TRAINER|TYPE|PLAYER_AVATAR_FLAG|COLLISION|DIR|MOVEMENT_TYPE|MAPSEC|ABILITY)_\w+'
names = set()
scan, seen = list(HEADERS), set()
while scan:
    h = scan.pop()
    if h in seen or not (ROOT / 'include' / h).exists():
        continue
    seen.add(h)
    text = (ROOT / 'include' / h).read_text(errors='replace')
    scan += re.findall(r'#include "(constants/\w+\.h)"', text)
    names.update(re.findall(r'^\s*#define\s+(' + PREFIX + r')\b(?!\()', text, re.M))
    names.update(re.findall(r'^\s*(' + PREFIX + r')\s*(?:=|,)', text, re.M))
src = ['#include <stdio.h>', '#include <stdint.h>', '#include <limits.h>', '#include "constants/pokemon.h"', '#include "gba/types.h"', '#include "constants/global.h"'] + [f'#include "{h}"' for h in HEADERS + sorted(seen - set(HEADERS))]
src.append('int main(void){')
src += [f'printf("{n}=%ld\\n",(long)({n}));' for n in sorted(names)]
src.append('return 0;}')
def build(src, td):
    c, exe = Path(td) / 'c.c', Path(td) / 'c'
    c.write_text('\n'.join(src))
    return exe, subprocess.run(CC + ['-w', '-std=gnu17', '-I', str(ROOT / 'include'), '-I', str(ROOT / 'gflib'),
                                '-DALL_REGIONS=1', '-DMODERN=1', '-o', str(exe), str(c)],
                               capture_output=True, text=True)


with tempfile.TemporaryDirectory() as td:
    for _ in range(60):
        exe, r = build(src, td)
        if r.returncode == 0:
            break
        # Clang reports the failing expression directly; GCC may report the error in a
        # header and identify this generated printf only in a macro-expansion note.
        # Match this source's full path, never a similarly named header or another file.
        diagnostic = (re.escape(str(Path(td) / 'c.c'))
                      + r':(\d+):\d+: (?:error:|note: in expansion of macro\b)')
        locations = {int(n) for n in re.findall(diagnostic, r.stderr)}
        lines = {i for i in locations
                 if 1 <= i <= len(src) and src[i - 1].startswith('printf(')}
        if not lines:
            sys.exit(r.stderr[:4000])
        src = [l for i, l in enumerate(src, 1) if i not in lines]
    else:
        sys.exit(r.stderr[:4000])
    vals = subprocess.check_output([str(exe)], text=True)
(out / 'pwconst.lua').write_text('return {\n' + ''.join(
    f'{l.strip()},\n' for l in vals.splitlines() if l.strip()) + '}\n')

groups = json.loads((ROOT / 'data/maps/map_groups.json').read_text())
rows = []
for gi, g in enumerate(groups['group_order']):
    for mi, name in enumerate(groups[g]):
        rows.append(f'{name}={{g={gi},m={mi}}},')
(out / 'pwmaps.lua').write_text('return {\n' + '\n'.join(rows) + '\n}\n')
print(f'{len(syms)} symbols, {len(vals.splitlines())} constants, {len(rows)} maps -> {out}')

# Struct offsets, compiled with the ROM's own ABI (-mabi=apcs-gnu is load-bearing: without it
# every SaveBlock1 offset comes out 40 bytes low and still looks plausible).
with tempfile.TemporaryDirectory() as td:
    obj = Path(td) / 'o.o'
    subprocess.run([GCC, '-c', '-iquote', 'include', '-iquote', 'gflib', '-std=gnu17', '-DMODERN=1', '-DTESTING=0',
                    '-DEMERALD', '-DALL_REGIONS=1', '-Wno-trigraphs', '-mthumb', '-mthumb-interwork', '-O2',
                    '-mabi=apcs-gnu', '-mtune=arm7tdmi', '-march=armv4t', '-o', str(obj),
                    str(Path(__file__).with_name('offsets.c'))], cwd=ROOT, check=True)
    offs = {}
    for line in subprocess.check_output([NM, '-S', str(obj)], text=True).splitlines():
        p = line.split()
        if len(p) == 4 and p[3].startswith('p_'):
            offs[p[3][2:]] = int(p[1], 16) - 1
# Calibrate against the offsets src/load_save.c pins with STATIC_ASSERTs.
assert (offs['sb1_flags'], offs['sb1_vars'], offs['sb1_money']) == (5524, 6042, 1168), offs
(out / 'pwoff.lua').write_text('return {\n' + ''.join(f'{k}={v},\n' for k, v in sorted(offs.items())) + '}\n')
print('offsets:', offs)

# The same bytes can name English symbols and Japanese letters. Keep the
# Japanese font separate so an English {PKMN} never decodes as two kana.
chars, japanese, sequences = {}, {}, {}
spacing = {'NBSP': ' ', 'ZWS': '', 'UNK_SPACER': ' '}
font = chars
for line in (ROOT / 'charmap.txt').read_text(errors='replace').splitlines():
    if line == '@ Hiragana':
        font = japanese
    m = re.match(r"^'(.+?)'\s*=\s*([0-9A-Fa-f]{2})\s*$", line)
    if m:
        ch = m.group(1).replace('\\', '\\\\').replace('"', '\\"')
        font.setdefault(int(m.group(2), 16), ch)
    # Named glyphs precede the kana tables. PK can also stand alone, so
    # consume a multi-byte glyph only when its entire spelling matches.
    glyph = re.fullmatch(r'([A-Z0-9_]+)\s*=\s*([0-9A-F]{2}(?: [0-9A-F]{2})*)', line)
    if font is chars and glyph:
        name = glyph[1]
        code = bytes.fromhex(glyph[2])
        if code[0] < 0xF7:
            if len(code) == 1:
                chars[code[0]] = spacing.get(name, '{' + name + '}')
            else:
                sequences[code[0]] = (name, code[1:])
    # Two-byte button and symbol tokens share their encodings with some sound IDs.
    token = re.match(r'^([A-Z0-9_]+)\s*=\s*(F[89]) ([0-9A-F]{2})\b', line)
    if token and not token[1].startswith(('SE_', 'MUS_')):
        chars[int(token[2] + token[3], 16)] = '{' + token[1] + '}'


def char_entries(table):
    return ''.join(f'[{k}]="{v}",\n' for k, v in sorted(table.items()))


with (out / 'pwchar.lua').open('w') as f:
    f.write('return {\n' + char_entries(chars))
    f.write('japanese={\n' + char_entries(japanese) + '},\nsequences={\n')
    for first, (name, tail) in sorted(sequences.items()):
        f.write(f'[{first}]={{name="{{{name}}}",' + ','.join(map(str, tail)) + '},\n')
    f.write('},\n}\n')
