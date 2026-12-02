#!/usr/bin/env python3
"""Check that the Safari Zone can track a Pokeblock on every feeder tile at once.

SafariZoneActivatePokeblockFeeder (src/safari_zone.c) stores a placed Pokeblock in the first free
entry of sPokeblockFeeders. With no free entry the Pokeblock is used up and the feeder stays empty.
This fails when the layouts hold more feeder tiles than NUM_POKEBLOCK_FEEDERS.
"""

from pathlib import Path
import json
import re
import struct
import sys

ROOT = Path(__file__).resolve().parents[2]


def define(path, name):
    match = re.search(rf"#define\s+{name}\s+(\w+)", (ROOT / path).read_text())
    if not match:
        sys.exit(f"{name} not found in {path}")
    return int(match.group(1), 0)


def main():
    cap = define("src/safari_zone.c", "NUM_POKEBLOCK_FEEDERS")
    feeder = define("include/constants/metatile_labels.h", "METATILE_Lilycove_PokeblockFeeder")
    total = 0
    for layout in json.loads((ROOT / "data/layouts/layouts.json").read_text())["layouts"]:
        if not layout or layout.get("secondary_tileset") != "gTileset_Lilycove":
            continue
        data = (ROOT / layout["blockdata_filepath"]).read_bytes()
        count = sum(1 for (cell,) in struct.iter_unpack("<H", data) if cell & 0x3FF == feeder)
        if count:
            print(f"{layout['id']}: {count}")
        total += count
    print(f"Feeder tiles: {total}, NUM_POKEBLOCK_FEEDERS: {cap}")
    if total == 0:
        sys.exit("no feeder tiles found, the check is reading the wrong data")
    if total > cap:
        sys.exit(f"{total} feeder tiles but only {cap} feeder entries")


if __name__ == "__main__":
    main()
