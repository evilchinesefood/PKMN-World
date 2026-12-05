#!/usr/bin/env python3
"""Keep the MapCrawl* suites' map table in step with the shipped map data.

test/overworld/lua/mapcrawl.lua carries three hand-maintained tables the suites crawl from: the
number of maps in each map group, the (group, num) pairs the crawl skips, and the maps whose header
song is MUS_NONE on purpose. A new map, a reordered map group or a map that newly loses its song
would silently fall out of the crawl, so this check reads data/maps/map_groups.json (the same JSON
the build turns into src/data/map_group_count.h) and the map JSON beside it and compares.

Source files only: src/data/map_group_count.h and include/constants/region_map_sections.h are build
products and do not exist in a clean checkout, which is what CI runs.
"""

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LUA = ROOT / "test/overworld/lua/mapcrawl.lua"


def lua_table(name, text):
    """The body of a `M.<name> = { ... }` table, brace matched."""
    start = text.index("M.%s = {" % name) + len("M.%s = " % name)
    depth, i = 0, start
    while i < len(text):
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
            if depth == 0:
                return text[start + 1:i]
        i += 1
    raise AssertionError("unterminated table M.%s" % name)


def map_table():
    groups = json.loads((ROOT / "data/maps/map_groups.json").read_text())
    order = groups["group_order"]
    names = {}
    for gi, group in enumerate(order):
        for mi, name in enumerate(groups[group]):
            names[(gi, mi)] = name
    return order, groups, names


def main():
    text = LUA.read_text()
    order, groups, names = map_table()
    bad = []

    counts = [int(n) for n in re.findall(r"-?\d+", lua_table("COUNTS", text))]
    want = [len(groups[g]) for g in order]
    if counts != want:
        bad.append("COUNTS does not match data/maps/map_groups.json:\n  lua  %s\n  data %s"
                   % (counts, want))

    skip = dict(re.findall(r'\["(\d+\.\d+)"\]\s*=\s*"([^"]*)"', lua_table("SKIP", text)))
    for key, reason in sorted(skip.items()):
        g, m = (int(v) for v in key.split("."))
        have = names.get((g, m))
        claimed = reason.split(":")[0].split(",")[0].strip()
        if have is None:
            bad.append("SKIP %s names no map" % key)
        elif have != claimed:
            bad.append("SKIP %s says %s but the map there is %s" % (key, claimed, have))

    # Every map the crawl visits whose header song is MUS_NONE must be listed, with a reason, and
    # nothing else may be: an allowlist that outlives its map hides the next map to lose its song.
    silent = dict(re.findall(r'\["(\d+\.\d+)"\]\s*=\s*"([^"]*)"', lua_table("SILENT", text)))
    found = set()
    docs = {}
    for (gi, mi), name in names.items():
        path = ROOT / "data/maps" / name / "map.json"
        if not path.is_file():
            bad.append("data/maps/%s/map.json is missing" % name)
            continue
        docs[(gi, mi)] = json.loads(path.read_text())
        if docs[(gi, mi)].get("music") == "MUS_NONE" and "%d.%d" % (gi, mi) not in skip:
            found.add("%d.%d" % (gi, mi))
    for key in sorted(found - set(silent)):
        bad.append("map %s (%s) has MUS_NONE and is not in SILENT" % (key, names[tuple(int(v) for v in key.split("."))]))
    for key in sorted(set(silent) - found):
        bad.append("SILENT %s is stale: that map is skipped or has a song" % key)

    # A warp whose own tile is walled in on all four sides is a pit unless no player can land on
    # it. The crawl allows the ones in KNOWN_BOXED; this check holds them to the reason they give,
    # so a door newly wired into one of them fails here rather than stranding a save.
    boxed = dict(re.findall(r'\["(\d+\.\d+\.\d+)"\]\s*=\s*"([^"]*)"',
                            lua_table("KNOWN_BOXED", text)))
    by_const = {d["id"]: key for key, d in docs.items()}
    incoming = {}
    for key, doc in docs.items():
        for warp in doc.get("warp_events") or []:
            dest = by_const.get(warp["dest_map"])
            if dest is None:
                continue
            incoming.setdefault("%d.%d.%s" % (dest[0], dest[1], warp["dest_warp_id"]), []).append(
                names[key])
    for key, reason in sorted(boxed.items()):
        g, m, w = (int(v) for v in key.split("."))
        have = names.get((g, m))
        claimed = reason.split(",")[0].strip()
        if have is None:
            bad.append("KNOWN_BOXED %s names no map" % key)
            continue
        if have != claimed:
            bad.append("KNOWN_BOXED %s says %s but the map there is %s" % (key, claimed, have))
        warps = docs.get((g, m), {}).get("warp_events") or []
        if w >= len(warps):
            bad.append("KNOWN_BOXED %s: %s has only %d warps" % (key, have, len(warps)))
        # One entry is reachable on purpose: the tunnel's east half is rock until its ON_TRANSITION
        # script swaps the dug-out layout in, and the warp back out only exists on that layout.
        scripts = ROOT / "data/maps" / have / "scripts.inc"
        swaps = scripts.is_file() and "setmaplayoutindex" in scripts.read_text()
        if incoming.get(key) and not swaps:
            bad.append("KNOWN_BOXED %s (%s) is the destination of %s and %s never swaps its layout,"
                       " so a player can land on it"
                       % (key, have, ", ".join(sorted(set(incoming[key]))), have))

    lanes = dict((n, [int(a), int(b)]) for n, a, b
                 in re.findall(r"(\w+)\s*=\s*\{\s*(\d+),\s*(\d+)\s*\}", lua_table("LANES", text)))
    frlg = [i for i, g in enumerate(order) if g.endswith("_Frlg")]
    johto = [i for i, g in enumerate(order)
             if not g.endswith("_Frlg") and i > max(frlg) and g != "gMapGroup_RegionHub"]
    hub = [i for i, g in enumerate(order) if g == "gMapGroup_RegionHub"]
    want_lanes = {
        "Hoenn": [0, min(frlg) - 1],
        "Kanto": [min(frlg), max(frlg)],
        "Johto": [min(johto), max(johto)],
        "Hub": [min(hub), max(hub)],
    }
    if lanes != want_lanes:
        bad.append("LANES %s does not match the map groups %s" % (lanes, want_lanes))
    covered = set()
    for first, last in lanes.values():
        covered |= set(range(first, last + 1))
    if covered != set(range(len(order))):
        bad.append("the lanes leave map groups %s uncrawled"
                   % sorted(set(range(len(order))) - covered))

    # The crawl clears the no-banner flag by poking bit 0 of sSpecialFlags[0], which is only that
    # flag while it is the first special flag.
    flags_h = (ROOT / "include/constants/flags.h").read_text()
    popup_flag = re.search(r"#define FLAG_HIDE_MAP_NAME_POPUP\s+\(SPECIAL_FLAGS_START \+ (0x[0-9A-Fa-f]+)\)",
                           flags_h)
    lua_bit = re.search(r"M\.POPUP_FLAG_BIT\s*=\s*(0x[0-9A-Fa-f]+)", text)
    if not popup_flag or not lua_bit:
        bad.append("cannot read FLAG_HIDE_MAP_NAME_POPUP or M.POPUP_FLAG_BIT")
    else:
        want_bit = 1 << (int(popup_flag.group(1), 16) % 8)
        if int(popup_flag.group(1), 16) >= 8 or int(lua_bit.group(1), 16) != want_bit:
            bad.append("M.POPUP_FLAG_BIT is %s but FLAG_HIDE_MAP_NAME_POPUP is SPECIAL_FLAGS_START + %s"
                       % (lua_bit.group(1), popup_flag.group(1)))

    # Each allowed stack must still be a pair of alternates: one tile, two objects, two different
    # hide flags. A map whose objects genuinely collide must not hide behind this list.
    stacked = dict(re.findall(r'\["(\d+\.\d+)"\]\s*=\s*"([^"]*)"',
                              lua_table("KNOWN_STACKED", text).replace('"\n', '" ')))
    for key, reason in sorted(stacked.items()):
        g, m = (int(v) for v in key.split("."))
        have = names.get((g, m))
        if have is None:
            bad.append("KNOWN_STACKED %s names no map" % key)
            continue
        if have != reason.split(",")[0].strip():
            bad.append("KNOWN_STACKED %s says %s but the map there is %s"
                       % (key, reason.split(",")[0].strip(), have))
        tiles = {}
        alternates = False
        for obj in docs.get((g, m), {}).get("object_events") or []:
            spot = (obj["x"], obj["y"])
            flag = obj.get("flag") or "0"
            if spot in tiles and flag != "0" and tiles[spot] != "0" and tiles[spot] != flag:
                alternates = True
            tiles[spot] = flag
        if not alternates:
            bad.append("KNOWN_STACKED %s (%s) has no tile with two differently flagged objects"
                       % (key, have))

    sections = json.loads((ROOT / "src/data/region_map/region_map_sections.json").read_text())
    none_id = len(sections["map_sections"])

    # The pop-up oracle lets a Kanto section with an FRLG map preview show the preview instead of
    # the banner. The exempt sections are sMapPreviewScreenData's, by index into the same table the
    # ROM numbers mapsecs from, so adding or removing a preview must move the Lua set with it.
    sec_order = {sec["id"]: i for i, sec in enumerate(sections["map_sections"])}
    preview_src = (ROOT / "src/map_preview_screen.c").read_text()
    want_preview = sorted(sec_order[m] for m in re.findall(r"\.mapsec = (MAPSEC_\w+)", preview_src))
    have_preview = sorted(int(n) for n in
                          re.findall(r"\[(\d+)\]\s*=\s*true", lua_table("PREVIEW_MAPSECS", text)))
    if have_preview != want_preview:
        bad.append("PREVIEW_MAPSECS does not match sMapPreviewScreenData:\n  lua  %s\n  data %s"
                   % (have_preview, want_preview))
    lua_none = int(re.search(r"M\.MAPSEC_NONE\s*=\s*(\d+)", text).group(1))
    if lua_none != none_id:
        bad.append("M.MAPSEC_NONE is %d but region_map_sections.json has %d sections"
                   % (lua_none, none_id))

    for line in bad:
        print("FAIL " + line)
    live = len(names) - len(skip)
    print("MapCrawl tables: %d map groups, %d maps crawled, %d skipped, %d silent by design"
          % (len(order), live, len(skip), len(silent)))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
