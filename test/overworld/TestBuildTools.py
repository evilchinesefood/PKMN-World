#!/usr/bin/env python3
"""Run after make tools. Exercise the actual host utilities on disposable files."""
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
FIX = ROOT / 'tools/gbafix/gbafix'
GFX = ROOT / 'tools/gbagfx/gbagfx'


def check_header(base):
    folder = base / ('a' * 120) / ('b' * 120)
    folder.mkdir(parents=True)
    rom = folder / 'demo.v1.gba'
    rom.write_bytes(bytes(1000))
    subprocess.run([FIX, rom, '-p', '-t', '-cBPEE', '-m01', '--silent'], check=True)
    data = rom.read_bytes()
    assert data[0xA0:0xB2] == b'demo.v1'.ljust(12, b'\0') + b'BPEE01'
    assert data[1000:] == b'\xff' * 24
    assert (sum(data[0xA0:0xBE]) + 0x19) % 256 == 0
    subprocess.run([FIX, rom, '-p', '--silent'], check=True)
    assert rom.read_bytes() == data

    for original, options in [(data, ['-cX', '-m01']), (data, ['-m1']), (bytes(16), ['-t']),
                              (b'\x7fELF' + bytes(252), ['-t'])]:
        rom.write_bytes(original)
        result = subprocess.run([FIX, rom, *options], capture_output=True)
        assert result.returncode > 0 and result.stderr and rom.read_bytes() == original


def check_graphics(base):
    folder = base / 'sub.dir'
    folder.mkdir()
    icon = folder / 'party.icon.png'
    shutil.copyfile(ROOT / 'graphics/pokemon/pikachu/icon.png', icon)
    reference = base / 'expected.4bpp'
    subprocess.run([GFX, icon, reference], check=True)
    subprocess.run([GFX, './sub.dir/party.icon.png', '4bpp'], cwd=base, check=True)
    assert icon.with_suffix('.4bpp').read_bytes() == reference.read_bytes()
    assert not (base / '.4bpp').exists()

    palette = base / 'colors.pal'
    subprocess.run([GFX, icon, palette], check=True)
    palette.rename(base / 'colors')
    subprocess.run([GFX, reference, 'output.png', '-palette', 'colors'], cwd=base, check=True)
    assert (base / 'output.png').read_bytes().startswith(b'\x89PNG')


if __name__ == '__main__':
    with tempfile.TemporaryDirectory() as directory:
        check_header(Path(directory))
        check_graphics(Path(directory))
    print('PASS: gbafix header, padding and invalid inputs, gbagfx paths and palette')
