#!/usr/bin/env python3
"""Generate the Sky Charm seam table: how close a flier may come to each map edge (issue #1150).

The engine draws the cells it copies in from a connected map with the tilesets of the map the
player is on (src/fieldmap.c Fill*Connection, src/field_camera.c DrawMetatileAt). The source games
keep every seam a walker can see drawable both ways, but the Sky Charm flies over the trees and
cliffs that held walkers back, and its camera (7 columns either side, 5 rows above and below, the
fifth row half shown) then shows neighbour cells no walker ever saw, drawn as building fronts,
black voids or patchwork. The owner chose to stop flight short of those seams rather than repaint
them.

What this decides, from the data alone:

  * which maps a flier can be on: every outdoor map (the takeoff types CanUseOverworldFlight
    allows) and anything joined to one by a connection, less the maps behind seams
    IsConnectionClosedAt always closes;
  * for each such map, the cells around it exactly as InitBackupMapLayoutConnections fills them,
    connection by connection in map.json order;
  * which of those cells draw wrongly: the 16x16 picture the near map's tilesets give the cell's
    metatile, by day and by night, differs from the one its own map's tilesets give (tile pixels,
    flips, palette colours at 15-bit precision, top layer over bottom, colour 0 transparent over
    black, and night palettes swapped in as UpdateAltBgPalettes does);
  * which of those a walker can already see: any cell inside the camera of a cell the walker
    flood of ValidateReachability.py reaches on that map. No flight rule can hide those, so they
    must draw as the same thing: other shades are allowed, another picture fails the run;
  * for every other wrong cell, the flier positions whose camera would show it. Each such set is
    a strip along one edge, so the table holds, per map and edge, runs of edge positions with the
    number of cells nearest that edge a flier may not enter;
  * crossing: a flier steps over a seam only from an open edge cell, so an edge cell is closed too
    when the cell it crosses into is closed on the far map.

Not modelled: tile animations (each tileset's base art is compared) and the light palettes'
glow, which only change colours, never which picture a cell shows.

The strips stop fliers, not walkers, so a flier could land in a pocket no walker reaches and walk
to a seam on foot (issue #1162). The owner chose to refuse a landing only in a sealed pocket from
which a walker can bring a wrong cell on screen. From every cell a flier may land on
(ValidateReachability's landing rule) the walker search runs with every field move, every terrain
swap a map's scripts can make, and objects (Cut trees, Strength boulders, Rock Smash rocks) out of
the way. A landing is sealed when no walk reaches an exit: a warp event, the cell south of one, or
a cracked-floor hole. Crossing a connection is an ordinary step, so a pocket that crosses into the
open world is open and one that crosses into another pocket is not. A sealed landing is refused
when some walk from it stands where the camera holds one of the wrong cells above, on whatever map
the walk has reached; harmless pockets (pastures, snowfields) stay landable. The refused cells are
written as runs along rows. The same search, through warps, must find no other landing that can
see a wrong cell, or the generator fails.

The output is COMMITTED (src/data/flight_seams.h and src/data/flight_pockets.h), like the
cleared-obstacle table, and --check (validate-host.py and the pre-push hook) fails when a map,
connection or tileset edit changes the answer until the tables are regenerated.

Usage:
    python3 test/overworld/GenFlightSeams.py            # rewrite the headers, print a summary
    python3 test/overworld/GenFlightSeams.py --check    # exit 1 if a committed header is stale or a landing leaks
    python3 test/overworld/GenFlightSeams.py --report   # one line per blocked seam and per map with pockets
"""
import collections
import json
import os
import re
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ValidateReachability as VR  # noqa: E402
from ValidateBattleScenes import ROOT, png_pixels  # noqa: E402
from ValidateFrostyGrass import read, read_pal  # noqa: E402

OUT = os.path.join(ROOT, "src", "data", "flight_seams.h")
POCKETS = os.path.join(ROOT, "src", "data", "flight_pockets.h")

VIEW_X, VIEW_Y = 7, 5        # camera reach from the player's cell; row 5 is half on screen
MAP_OFFSET = 7               # include/fieldmap.h: rows and columns copied in from each neighbour
# GetNumMetatilesInPrimary (= GetNumTilesInPrimary) and GetNumPalsInPrimary by layout_version.
SPLIT = {"emerald": (512, 6), "frlg": (640, 7), "johto": (640, 7)}
CLASH = 10                   # 15-bit colour steps two tilesets' takes on the same water or rock may differ by
NUM_PALS_TOTAL = 13          # slots 13-15 hold the UI palettes, the same under any tileset
EDGE = {"down": "CONNECTION_SOUTH", "up": "CONNECTION_NORTH",
        "left": "CONNECTION_WEST", "right": "CONNECTION_EAST"}
STEP = {"down": "S", "up": "N", "left": "W", "right": "E"}


def always_closed():
    """Maps IsConnectionClosedAt never lets the player cross into."""
    body = re.search(r"\bIsConnectionClosedAt\(s16 x, s16 y\)\n\{(.*?)\n\}",
                     read("src/field_player_avatar.c"), re.S).group(1)
    return set(re.findall(r"case (MAP_\w+):\s*return TRUE;", body))


class Tilesets:
    """gTileset_X -> tile pixels, palettes, metatiles and night swap mask, from the headers."""

    def __init__(self):
        text = read("src/data/tilesets/graphics.h") + read("src/graphics.c") + read("src/data/tilesets/metatiles.h")
        self.files = {n: (p, a) for n, p, a in
                      re.findall(r"(\w+)\[\]\s*=\s*INC(?:GFX|BIN)_U\d+\(\"([^\"]+)\"([^)]*)\)", text)}
        self.pal_files = {n: re.findall(r"\"([^\"]+\.pal)\"", body)
                          for n, body in re.findall(r"(\w+)\[\]\[16\]\s*=\s*\{(.*?)\};", text, re.S)}
        self.sets = {}
        for name, body in re.findall(r"const struct Tileset (gTileset_\w+)\s*=\s*\{(.*?)\};",
                                     read("src/data/tilesets/headers.h"), re.S):
            swap = re.search(r"\.swapPalettes\s*=\s*([^,]+),", body)
            self.sets[name] = {
                "tiles": re.search(r"\.tiles\s*=\s*(\w+)", body).group(1),
                "palettes": re.search(r"\.palettes\s*=\s*(\w+)", body).group(1),
                "metatiles": re.search(r"TILESET_METATILES\((\w+),", body).group(1),
                "swap": sum(1 << int(b) for b in re.findall(r"1\s*<<\s*(\d+)", swap.group(1))) if swap else 0,
            }
        self._tiles, self._pals, self._meta = {}, {}, {}

    def tiles(self, name):
        """The 8x8 tiles (64 palette indices each) the tileset loads into VRAM."""
        key = self.sets[name]["tiles"]
        if key not in self._tiles:
            path, args = self.files[key]
            rows = png_pixels(os.path.join(ROOT, re.sub(r"(\.4bpp.*|\.png)$", "", path) + ".png"))
            cols = len(rows[0]) // 8
            tiles = [tuple(rows[t // cols * 8 + j][t % cols * 8 + i] & 15 for j in range(8) for i in range(8))
                     for t in range(cols * (len(rows) // 8))]
            limit = re.search(r"-num_tiles (\d+)", args)
            self._tiles[key] = tiles[:int(limit.group(1))] if limit else tiles
        return self._tiles[key]

    def palette(self, name, slot):
        """Sixteen 15-bit colours; palette 0 colour 0 is forced black when a map loads."""
        key = (self.sets[name]["palettes"], slot)
        if key not in self._pals:
            paths = self.pal_files[key[0]]
            self._pals[key] = tuple((r >> 3, g >> 3, b >> 3) for r, g, b in read_pal(paths[slot]))
        return self._pals[key]

    def metatiles(self, name):
        key = self.sets[name]["metatiles"]
        if key not in self._meta:
            data = open(os.path.join(ROOT, self.files[key][0]), "rb").read()
            self._meta[key] = [struct.unpack_from("<8H", data, i) for i in range(0, len(data) - 15, 16)]
        return self._meta[key]


class Look:
    """The picture a metatile id draws under one map's tilesets, by day and by night."""

    def __init__(self, tilesets):
        self.ts = tilesets
        self._cache = {}

    def __call__(self, primary, secondary, version, natural, metatile):
        key = (primary, secondary, version, natural, metatile)
        if key not in self._cache:
            self._cache[key] = self.draw(primary, secondary, version, natural, metatile)
        return self._cache[key]

    def layer(self, primary, secondary, split, pal_split, natural, entry):
        """(64 pixel indices or an opaque token, 16 day colours, 16 night colours) of one tile entry."""
        tile, pal = entry & 0x3FF, entry >> 12
        owner, index = (primary, tile) if tile < split else (secondary, tile - split)
        tiles = self.ts.tiles(owner)
        if index >= len(tiles):
            pixels = ("unloaded tile", owner, index)
        else:
            pixels = tiles[index]
            if entry & 0x400:
                pixels = tuple(pixels[j * 8 + 7 - i] for j in range(8) for i in range(8))
            if entry & 0x800:
                pixels = tuple(pixels[(7 - j) * 8 + i] for j in range(8) for i in range(8))
        if pal >= NUM_PALS_TOTAL:
            day = night = tuple(("ui palette", pal, i) for i in range(16))
        else:
            owner = primary if pal < pal_split else secondary
            day = night = self.ts.palette(owner, pal)
            bit = pal if pal < pal_split else pal - pal_split
            if natural and pal and self.ts.sets[owner]["swap"] & (1 << bit):
                night = self.ts.palette(owner, (pal + 9) % 16)
        return pixels, day, night

    def same_design(self, a, b, metatile):
        """Whether a metatile is one design in two primary tilesets that draw it their own way (the leaves
        of Johto's two forests): the same tile entries, whose art and colours differ."""
        return all(metatile < SPLIT[c[2]][0] for c in (a, b)) and \
            self.ts.metatiles(a[0])[metatile] == self.ts.metatiles(b[0])[metatile]

    def draw(self, primary, secondary, version, natural, metatile):
        split, pal_split = SPLIT[version]
        half, local = (primary, metatile) if metatile < split else (secondary, metatile - split)
        table = self.ts.metatiles(half)
        if local >= len(table):
            return ("past the tileset", half, local)  # DrawMetatileAt reads whatever follows it
        layers = [self.layer(primary, secondary, split, pal_split, natural, e) for e in table[local]]
        out = []
        for y in range(16):
            for x in range(16):
                q, p = (y // 8) * 2 + x // 8, (y % 8) * 8 + x % 8
                colour = "black"
                for pixels, day, night in (layers[4 + q], layers[q]):  # top layer over bottom
                    if isinstance(pixels[0], str):
                        colour = pixels + (p,)
                        break
                    if pixels[p]:
                        colour = (day[pixels[p]], night[pixels[p]])
                        break
                out.append(colour)
        return tuple(out)


def clashes(a, b):
    """Whether two pictures of a cell show different things, not one thing in slightly different shades."""
    if isinstance(a[0], str) or isinstance(b[0], str):
        return a != b
    return any(p != q and ("black" in (p, q) or any(isinstance(v, str) or isinstance(w, str) or abs(v - w) > CLASH
                                                    for c, d in zip(p, q) for v, w in zip(c, d)))  # by day, by night
               for p, q in zip(a, b))


def build():
    reach = VR.Reach(ROOT)
    world = reach.world
    closed = always_closed()
    reach.closed = closed
    walkers = collections.defaultdict(set)
    for mid, x, y, _, _ in reach.flood(reach.seeds(), set()):
        walkers[mid].add((x, y))

    def conns(mid):
        return [c for c in world.maps[mid].get("connections") or []
                if c["map"] in world.maps and c["direction"] in EDGE]

    def size(mid):
        return world.blocks(world.layouts[world.maps[mid]["layout"]])

    def context(mid):
        layout = world.layouts[world.maps[mid]["layout"]]
        return (layout["primary_tileset"], layout["secondary_tileset"], layout.get("layout_version", "emerald"),
                world.maps[mid].get("map_type") in VR.OUTDOOR)  # MapHasNaturalLight

    # Maps a flier can be on: outdoor maps, then whatever a connection joins to one. A map behind an
    # always-closed seam (Saffron's stand-in, with no warps) holds no player at all.
    fliers = {mid for mid, m in world.maps.items() if m.get("map_type") in VR.OUTDOOR} - closed
    stack = list(fliers)
    while stack:
        for c in conns(stack.pop()):
            if c["map"] not in fliers and c["map"] not in closed:
                fliers.add(c["map"])
                stack.append(c["map"])

    look = Look(Tilesets())
    margins = collections.defaultdict(dict)          # map -> {(edge, along): cells closed nearest that edge}
    seams = collections.defaultdict(lambda: [0, 0])  # (map, edge, neighbour) -> [wrong cells fliers see, margin]
    wrong = collections.defaultdict(set)             # map -> cells around it drawn wrongly that no walker sees
    clash = []                                       # (map, x, y, neighbour, metatile) a walker sees drawn as something else
    for mid in sorted(fliers):
        w, h, _ = size(mid)
        # InitBackupMapLayoutConnections: later connections overwrite earlier ones.
        around = {}
        for c in conns(mid):
            cw, ch, cblocks = size(c["map"])
            d, off = c["direction"], int(c["offset"])
            if d == "down":
                cells = ((x, h + k, x - off, k) for k in range(MAP_OFFSET) for x in range(-MAP_OFFSET, w + MAP_OFFSET + 1))
            elif d == "up":
                cells = ((x, -1 - k, x - off, ch - 1 - k) for k in range(MAP_OFFSET) for x in range(-MAP_OFFSET, w + MAP_OFFSET + 1))
            elif d == "left":
                cells = ((-1 - k, y, cw - 1 - k, y - off) for k in range(MAP_OFFSET) for y in range(-MAP_OFFSET, h + MAP_OFFSET))
            else:
                cells = ((w + k, y, k, y - off) for k in range(MAP_OFFSET + 1) for y in range(-MAP_OFFSET, h + MAP_OFFSET))
            for x, y, cx, cy in cells:
                if 0 <= cx < cw and 0 <= cy < ch:
                    around[(x, y)] = (c, cblocks[cy * cw + cx] & 0x3FF)
        # Walker cells as a prefix-sum grid: does any walker's camera hold a given cell?
        sums = [[0] * (w + 1) for _ in range(h + 1)]
        for y in range(h):
            row = 0
            for x in range(w):
                row += (x, y) in walkers[mid]
                sums[y + 1][x + 1] = sums[y][x + 1] + row

        def walker_sees(x, y):
            x0, x1 = max(0, x - VIEW_X), min(w - 1, x + VIEW_X)
            y0, y1 = max(0, y - VIEW_Y), min(h - 1, y + VIEW_Y)
            return x0 <= x1 and y0 <= y1 and sums[y1 + 1][x1 + 1] - sums[y0][x1 + 1] - sums[y1 + 1][x0] + sums[y0][x0] > 0

        here = context(mid)
        for (x, y), (c, metatile) in around.items():
            there = context(c["map"])
            seen, own = look(*here, metatile), look(*there, metatile)
            if c["map"] == mid or seen == own:
                continue
            if walker_sees(x, y):
                if clashes(seen, own) and not look.same_design(here, there, metatile):
                    clash.append((mid, x, y, c["map"], metatile))
                continue
            wrong[mid].add((x, y))
            d = c["direction"]
            # The fliers whose camera holds (x, y): a strip along edge d, `margin` cells deep.
            if d in ("down", "up"):
                along, margin = x, VIEW_Y - (y - h if d == "down" else -1 - y)
                lo, hi = max(0, x - VIEW_X), min(w - 1, x + VIEW_X)
            else:
                along, margin = y, VIEW_X - (x - w if d == "right" else -1 - x)
                lo, hi = max(0, y - VIEW_Y), min(h - 1, y + VIEW_Y)
            if margin <= 0 or lo > hi:
                continue
            for t in range(lo, hi + 1):
                margins[mid][(d, t)] = max(margins[mid].get((d, t), 0), margin)
            seam = seams[(mid, d, c["map"])]
            seam[0] += 1
            seam[1] = max(seam[1], margin)

    def closed_depth(mid, x, y):
        """FlightSeamDepth in src/field_player_avatar.c."""
        w, h, _ = size(mid)
        dist = {"down": (x, h - 1 - y), "up": (x, y), "left": (y, x), "right": (y, w - 1 - x)}
        return sum(max(0, margins[mid].get((d, dist[d][0]), 0) - dist[d][1]) for d in EDGE)

    # Crossing: an open edge cell whose step over the seam lands on a closed far cell is closed too.
    crossings = []
    for mid in sorted(fliers):
        w, h, _ = size(mid)
        edge_cells = {"down": [(x, h - 1) for x in range(w)], "up": [(x, 0) for x in range(w)],
                      "left": [(0, y) for y in range(h)], "right": [(w - 1, y) for y in range(h)]}
        for d, cells in edge_cells.items():
            for x, y in cells:
                t = x if d in ("down", "up") else y
                far = reach.neighbour(mid, x, y, STEP[d])
                if (d, t) not in margins[mid] and far and far[0] != mid and far[0] in fliers and closed_depth(*far):
                    crossings.append((mid, d, t, far[0]))
    for mid, d, t, _ in crossings:
        margins[mid][(d, t)] = 1

    rows = []
    for mid in sorted(margins):
        for d in EDGE:
            run = None
            for t in sorted(t for (e, t) in margins[mid] if e == d) + [None]:
                m = margins[mid].get((d, t))
                if run and (t != run[1] + 1 or m != run[2]):
                    rows.append((mid, d) + tuple(run))
                    run = None
                if t is not None and run is None:
                    run = [t, t, m]
                elif t is not None:
                    run[1] = t

    # Pockets see every terrain swap a map's scripts can make, so a cell is sealed only if no
    # version of its map lets a walker out. A walker crosses only the connections the ROM loads:
    # tools/mapjson leaves a map's out when its map.json sets connections_no_include (Saffron City).
    reach.cells = VR.Cells(world, reach.runtime_variants())
    for mid, m in world.maps.items():
        if m.get("connections_no_include"):
            reach.conn[mid] = []
    return (rows, seams, crossings, clash) + pockets(reach, fliers, wrong)


def pockets(reach, fliers, wrong):
    """(refused, leaks): the landing cells in sealed pockets (no walk reaches an exit) from which a walk
    brings a wrong cell on screen, and the landing cells outside them that can see one (issue #1162)."""
    hole = reach.rules.v["MB_CRACKED_FLOOR_HOLE"]
    exits = set()
    for mid, m in reach.world.maps.items():
        for wv in m.get("warp_events") or []:
            exits.update(((mid, wv["x"], wv["y"]), (mid, wv["x"], wv["y"] + 1)))
        w, h = reach.cells.size(mid)
        exits.update((mid, x, y) for y in range(h) for x in range(w)
                     if any(o[2] == hole for o in reach.cells.options(mid, x, y)))
    # The player cells whose camera holds a wrong cell.
    views = {(mid, x + dx, y + dy) for mid, cells in wrong.items() for x, y in cells
             for dx in range(-VIEW_X, VIEW_X + 1) for dy in range(-VIEW_Y, VIEW_Y + 1)}
    # Walk forward from every landing, through warps too, then back from the exits and from the views.
    starts = [s for mid in sorted(fliers) for s in reach.landing_cells(mid)]
    nexts, seen, stack = {}, set(starts), list(starts)
    while stack:
        s = stack.pop()
        nexts[s] = list(reach.moves(s))
        for n in nexts[s]:
            if n not in seen:
                seen.add(n)
                stack.append(n)
    back = collections.defaultdict(list)
    for s, ns in nexts.items():
        for n in ns:
            back[n].append(s)

    def reaching(cells):
        stack = [s for s in nexts if s[:3] in cells]
        found = set(stack)
        while stack:
            for s in back[stack.pop()]:
                if s not in found:
                    found.add(s)
                    stack.append(s)
        return found

    free, seeing = reaching(exits), reaching(views)
    return ({s[:3] for s in starts if s in seeing and s not in free},
            {s[:3] for s in starts if s in seeing and s in free})


def render(rows, seams):
    edges = {(mid, d) for mid, d, _, _, _ in rows}
    body = "\n".join("    { %s, %d, %d, %s, %d }," % (mid, first, last, EDGE[d], margin)
                     for mid, d, first, last, margin in rows)
    return """// AUTO-GENERATED by test/overworld/GenFlightSeams.py from data/maps, data/layouts and the tilesets
// -- do not edit by hand. Regenerate with `make flightseams`; `make validate` fails if this is stale.
//
// Where a Sky Charm flier must stop short of a map edge so its camera never shows a neighbour's
// cells drawn wrongly with this map's tilesets (issue #1150). Each row is a run of positions along
// one edge, from `first` to `last`, and how many cells nearest that edge a flier may not enter
// there. %d rows on %d edges keep fliers off %d seams.
static const struct FlightSeam sFlightSeams[] =
{
%s
};
""" % (len(rows), len(edges), len(seams), body)


def map_numbers():
    """Each map's MAP_ constant, group << 8 | number, in the order tools/mapjson assigns them."""
    with open(os.path.join(ROOT, "data", "maps", "map_groups.json"), encoding="utf-8") as fh:
        groups = json.load(fh)
    numbers = {}
    for g, group in enumerate(groups["group_order"]):
        for n, name in enumerate(groups[group]):
            with open(os.path.join(ROOT, "data", "maps", name, "map.json"), encoding="utf-8") as fh:
                numbers[json.load(fh)["id"]] = g << 8 | n
    return numbers


def render_pockets(cells):
    number = map_numbers()
    runs = []
    for mid, x, y in sorted(cells, key=lambda c: (number[c[0]], c[2], c[1])):
        if runs and runs[-1][:2] == [mid, y] and runs[-1][3] == x - 1:
            runs[-1][3] = x
        else:
            runs.append([mid, y, x, x])
    body = "\n".join("    { %s, %d, %d, %d }," % tuple(r) for r in runs)
    return """// AUTO-GENERATED by test/overworld/GenFlightSeams.py from data/maps, data/layouts and the map scripts
// -- do not edit by hand. Regenerate with `make flightseams`; `make validate` fails if this is stale.
//
// Where a Sky Charm flier may not land: cells from which a walker can reach no warp but can walk until
// a neighbour's cells drawn with the wrong tilesets are on screen (issue #1162). Each row is a run of
// cells on one map row, from `first` to `last`, sorted by map number and row for
// IsFlightPocketAt's binary search. %d rows refuse %d cells on %d maps.
static const struct FlightPocket sFlightPockets[] =
{
%s
};
""" % (len(runs), len(cells), len({c[0] for c in cells}), body)


def main():
    rows, seams, crossings, clash, pockets, leaks = build()
    tables = ((OUT, render(rows, seams)), (POCKETS, render_pockets(pockets)))
    summary = "%d rows, %d seams blocked, %d crossing cells closed; %d pocket cells on %d maps" % (
        len(rows), len(seams), len(crossings), len(pockets), len({c[0] for c in pockets}))
    if "--report" in sys.argv:
        for (mid, d, nid), (cells, margin) in sorted(seams.items()):
            print("%-34s %-5s %-34s wrong cells %3d, stops up to %d short" % (mid, d, nid, cells, margin))
        for (mid, d, far), n in sorted(collections.Counter((m, d, f) for m, d, _, f in crossings).items()):
            print("%-34s %-5s %-34s %3d edge cells cross into closed cells" % (mid, d, far, n))
        for mid, n in sorted(collections.Counter(c[0] for c in pockets).items()):
            print("%-34s %4d landing cells refused" % (mid, n))
        print(summary)
        return 0
    if clash:
        print("FAIL: %d neighbour cells a walker can see draw as something else with the near map's tilesets:" % len(clash))
        for mid, x, y, far, metatile in clash[:20]:
            print("  %s shows metatile %d of %s wrongly at (%d,%d)" % (mid, metatile, far, x, y))
        print("  Give the near map's tileset the same picture at that metatile id, or move the cell.")
        return 1
    if leaks:
        print("FAIL: %d landing cells outside the pocket table have a walk that shows a wrong cell:" % len(leaks))
        for mid, x, y in sorted(leaks)[:20]:
            print("  %s (%d,%d)" % (mid, x, y))
        print("  The pocket table refuses only sealed pockets (issue #1162); these can reach an exit too.")
        return 1
    if "--check" in sys.argv:
        stale = []
        for path, text in tables:
            try:
                have = open(path, encoding="utf-8").read()
            except OSError:
                have = None
            if have != text:
                stale.append(os.path.relpath(path, ROOT))
        if stale:
            print("FAIL: stale against the maps, scripts and tilesets: " + ", ".join(stale))
            print("  Run `make flightseams` and commit the result: a map, connection, script or tileset")
            print("  edit moved where Sky Charm fliers stop short of a seam (issue #1150) or may land (#1162).")
            return 1
        print("OK: flight seam and pocket tables current: " + summary)
        return 0
    for path, text in tables:
        with open(path, "w", encoding="utf-8") as fh:
            fh.write(text)
    print("wrote src/data/flight_seams.h and src/data/flight_pockets.h: " + summary)
    return 0


if __name__ == "__main__":
    sys.exit(main())
