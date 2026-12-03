#!/usr/bin/env python3
"""Report back-and-forth walkers that can pin the player in a dead end for good.

A back-and-forth walker (MOVEMENT_TYPE_WALK_{UP_AND_DOWN,DOWN_AND_UP,LEFT_AND_RIGHT,RIGHT_AND_LEFT},
MovementType_WalkBackAndForth in src/event_object_movement.c, as in pokeemerald) whose next cell is
blocked walks in place until the cell clears. When the player is the blocker and has no other way
out, it never does. A walker that is a trainer also stops for good where it battles the player: one
that walks up has its movement type set to face the player (PlayerFaceApproachingTrainer), and so
does one the player talks to first (SetTrainerFacingDirection, data/scripts/trainer_battle.inc).

The walker follows Step2 and GetCollisionAtCoords: it starts at its template cell and elevation
with directionSequenceIndex 0, steps onto collision-0 cells with no directional wall and no
elevation mismatch (ObjectEventUpdateElevation tracks its elevation), treats a cell past its range
box (IsCoordOutsideObjectEventMovementRange, a 4-bit range, 0 bumped to 1 for the types
sMovementTypeHasRange lists) as COLLISION_OUTSIDE_RANGE, and walks in place for good against a
wall. Static objects are walls, both those always on the map and, in a second pass, those a hide
flag can remove; cut trees, rocks, boulders and whirlpools are not, since a field move clears them.
The cycle is deterministic, so the search records every step it takes.

A trainer walker sees along its heading up to its sight range, along cells it could walk
(CheckPathBetweenTrainerAndPlayer ignores its range), and stops on the cell before the player.

The player moves by ValidateReachability's rules (on foot, surfing or diving; without Surf,
Waterfall or Dive where the player stands on foot, since they may not have them yet). Objects block
a step only: a ledge hop (ShouldJumpLedge never looks at objects) and a warp land on an occupied
cell. With the walker on cell W and the player on P (reached at an elevation compatible with the
walker's, AreElevationsCompatible), R is every cell the player reaches from P without stepping onto
W or a static object. A way off the map (a warp from a cell or the door north of it, or a
connection) frees the player. A trainer that stopped never moves again. A walker that walks in
place moves on once the player steps aside, so a cell of R off the walker's path ahead frees the
player, and so does reaching the end of its path: only when every cell of R lies on the path ahead
does the walker push the player to the end of R and hold them. A walker that parks for good on P
itself holds P from a few steps after it spawns, so it pins only a player who can get onto P first.

Route 39's Derek walks from (29,40) to (23,40) and back; below (29,40) a ledge drops onto the night
Magnemite's cell (29,42), and the hop frees the player. The Bug Contest Pinsir parks on the pocket
(35,42) four steps after it spawns; the player needs twelve from where it spawns.

Usage:
    python3 test/overworld/ValidatePinTraps.py [--root DIR] [--map MAP_NAME]
"""

import argparse
import collections
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ValidateAmbientBlockers import axes, ranged_types  # noqa: E402
from ValidateReachability import DIRS, FOOT, Reach, elevation_after, mismatch  # noqa: E402

WALKERS = {"MOVEMENT_TYPE_WALK_UP_AND_DOWN", "MOVEMENT_TYPE_WALK_DOWN_AND_UP",
           "MOVEMENT_TYPE_WALK_LEFT_AND_RIGHT", "MOVEMENT_TYPE_WALK_RIGHT_AND_LEFT"}
DIR_NAMES = {"DIR_NORTH": "N", "DIR_SOUTH": "S", "DIR_WEST": "W", "DIR_EAST": "E"}
OPPOSITE = {"N": "S", "S": "N", "E": "W", "W": "E"}
OUTSIDE = "outside"
# Obstacles the player clears with a field move are not walls.
CLEARABLE = {"EventScript_CutTree", "EventScript_RockSmash", "EventScript_StrengthBoulder", "EventScript_Whirlpool"}
FIELD_MOVES = frozenset({"surf", "waterfall", "dive"})


def initial_directions(root):
    with open(os.path.join(root, "src/event_object_movement.c")) as f:
        src = f.read()
    body = re.search(r"gInitialMovementTypeFacingDirections\[\w*\]\s*=\s*\{(.*?)\};", src, re.S).group(1)
    table = {m.group(1): DIR_NAMES[m.group(2)]
             for m in re.finditer(r"\[(MOVEMENT_TYPE_\w+)\]\s*=\s*(DIR_\w+)", body) if m.group(2) in DIR_NAMES}
    missing = WALKERS - set(table)
    if missing:
        raise SystemExit("FAIL: no initial direction parsed for %s" % ", ".join(sorted(missing)))
    return table


def compatible(a, b):
    """AreElevationsCompatible."""
    return a in (0, 15) or b in (0, 15) or a == b


def is_trainer(ev):
    return ev.get("trainer_type", "TRAINER_TYPE_NONE") in ("TRAINER_TYPE_NORMAL", "TRAINER_TYPE_SEE_ALL_DIRECTIONS",
                                                           "TRAINER_TYPE_BURIED")


def sight(ev):
    try:
        return int(str(ev.get("trainer_sight_or_berry_tree_id", "0")), 0)
    except ValueError:
        return 0


class Subject:
    def __init__(self, mid, name, index, ev, initial, ranged):
        self.mid, self.name, self.index, self.ev = mid, name, index, ev
        self.walker = ev.get("movement_type") in WALKERS
        self.trainer = is_trainer(ev)
        self.x0, self.y0 = ev["x"], ev["y"]
        rx, ry = int(ev.get("movement_range_x", 0)) & 15, int(ev.get("movement_range_y", 0)) & 15
        if ev.get("movement_type") in ranged:
            rx, ry = rx or 1, ry or 1
        self.rx, self.ry = rx, ry
        self.out = initial.get(ev.get("movement_type"))

    def outside(self, x, y):
        return (self.rx and abs(x - self.x0) > self.rx) or (self.ry and abs(y - self.y0) > self.ry)

    def label(self):
        ev = self.ev
        return "%s obj %d %s %s at (%d,%d) %s" % (
            self.name, self.index, re.sub(r"^OBJ_EVENT_GFX_", "", ev.get("graphics_id", "")),
            ev.get("script", "NULL"), self.x0, self.y0, ev.get("movement_type", "").replace("MOVEMENT_TYPE_", ""))


def static_cells(world, mid, always):
    """Cells held by an object that never moves: with `always`, only those with no hide flag
    (on the map in every state); without, every one (on the map in some state)."""
    out = set()
    for ev in world.maps[mid].get("object_events") or []:
        if ev.get("type", "object") != "object" or "x" not in ev or axes(ev.get("movement_type", "")):
            continue
        if ev.get("script") in CLEARABLE:
            continue
        if always and str(ev.get("flag", "0")) not in ("0", "", "NULL"):
            continue
        out.add((ev["x"], ev["y"]))
    return out


def collision(reach, subj, x, y, elev, d, walls, ranged=True):
    """GetCollisionAtCoords for the object stepping from (x, y) towards d, with the static
    objects in `walls` and no other object. Returns (collision, (x, y, elevation) after)."""
    dx, dy = DIRS[d]
    nx, ny = x + dx, y + dy
    if ranged and subj.outside(nx, ny):
        return OUTSIDE, None
    w, h = reach.cells.size(subj.mid)
    if not (0 <= nx < w and 0 <= ny < h):
        return "wall", None
    _, cur_elev, cur_beh = reach.cells.base(subj.mid, x, y)
    coll, nelev, nbeh = reach.cells.base(subj.mid, nx, ny)
    if coll or reach.rules.dir_blocked(cur_beh, nbeh, d) or mismatch(elev, nelev) or (nx, ny) in walls:
        return "wall", None
    return None, (nx, ny, elevation_after(cur_elev, nelev, elev))


def cycle(reach, subj, walls):
    """Run Step1/Step2 from the template until the walker's state repeats.

    Returns (steps, statue): each step is (W, elevation, direction) for a move from W, and statue
    is (cell, elevation) when the walker ends up walking in place against a wall for good after
    having moved, else None.
    """
    x, y, elev, seq = subj.x0, subj.y0, int(subj.ev.get("elevation", 0)), 0
    seen, out = set(), []
    while (x, y, elev, seq) not in seen:
        seen.add((x, y, elev, seq))
        home = (x, y) == (subj.x0, subj.y0)
        d = subj.out if seq == 0 else OPPOSITE[subj.out]
        if seq and home:
            seq, d = 0, subj.out
        coll, nxt = collision(reach, subj, x, y, elev, d, walls)
        if coll == OUTSIDE:
            seq += 1
            d = OPPOSITE[d]
            coll, nxt = collision(reach, subj, x, y, elev, d, walls)
        if coll:
            return out, (None if home and not out else ((x, y), elev))
        out.append(((x, y), elev, d))
        x, y, elev = nxt
        seq = min(seq, 1)
    return out, None


def region(moves, starts, mid, blocked):
    """Cells of `mid` the player reaches from `starts` by `moves`, and whether any move leaves the
    map (the cells are partial once it does)."""
    seen, stack = set(starts), list(starts)
    while stack:
        s = stack.pop()
        for t in moves(s):
            if t[0] != mid:
                return {c[1:3] for c in seen}, True
            # Objects block a step only: a ledge hop (ShouldJumpLedge) and a warp ignore them.
            if (abs(t[1] - s[1]) + abs(t[2] - s[2]) > 1 or t[1:3] not in blocked) and t not in seen:
                seen.add(t)
                stack.append(t)
    return {c[1:3] for c in seen}, False


class Search:
    def __init__(self, root):
        self.reach = Reach(root)
        seen = self.reach.flood(self.reach.seeds(), set())
        self.player = collections.defaultdict(set)
        for s in seen:
            self.player[s[:3]].add(s)
        # A cell the player reaches without Surf, Waterfall or Dive may be reached before them.
        self.reach.locked = FIELD_MOVES
        self.on_foot = {s for s in self.reach.seeds() if s[4] == FOOT}
        stack = list(self.on_foot)
        while stack:
            for t in self.reach.moves(stack.pop()):
                if t[4] == FOOT and t not in self.on_foot:
                    self.on_foot.add(t)
                    stack.append(t)
        self.initial = initial_directions(root)
        self.ranged = ranged_types(root)
        self._entries = {}
        self._moves = {}

    def subjects(self, only=None):
        out = []
        for mid, m in sorted(self.reach.world.maps.items()):
            if only and m["name"] != only:
                continue
            for i, ev in enumerate(m.get("object_events") or [], 1):
                if ev.get("type", "object") != "object" or "x" not in ev:
                    continue
                subj = Subject(mid, m["name"], i, ev, self.initial, self.ranged)
                if subj.walker:
                    out.append(subj)
        return out

    def starts(self, mid, p, elev):
        return [s for s in self.player.get((mid,) + p, ()) if compatible(s[3], elev)]

    def free(self, starts, mid, blocked):
        """Whether a player on `starts` with `blocked` cells shut gets off the map. A player who
        can stand there without the water moves may not have them yet."""
        locked = FIELD_MOVES if any(s in self.on_foot for s in starts) else frozenset()
        return region(lambda st: self.moves(st, locked), starts, mid, blocked)

    def moves(self, state, locked):
        key = (locked, state)
        if key not in self._moves:
            self.reach.locked = locked
            self._moves[key] = tuple(self.reach.moves(state))
        return self._moves[key]

    def entries(self, mid):
        """Player states on `mid` that start a map load: a warp or fly arrival, and a step in from
        another map."""
        if mid not in self._entries:
            self.reach.locked = frozenset()
            found = {s for s in self.reach.seeds() if s[0] == mid}
            for states in self.player.values():
                for s in states:
                    if s[0] != mid:
                        found.update(t for t in self.reach.moves(s) if t[0] == mid)
            self._entries[mid] = found
        return self._entries[mid]

    def first_on(self, subj, park, steps, p):
        """Whether the player can stand on p, the cell the walker parks on for good, before the
        walker gets there. The walker is spawned at its template cell by a map load, or when the
        player brings that cell into view after both it and the parked cell went out of view
        (TrySpawnObjectEvents, RemoveObjectEventIfOutsideView: the player sees x - 10 to x + 9 and
        y - 9 to y + 7). It then walks a cell per 16 frames, and the player covers one per 16 on
        foot, 8 running and 4 on a bike. The search counts the player's moves to p from those
        starts, with every water move allowed."""
        mid, m = subj.mid, self.reach.world.maps[subj.mid]
        def seen(state, c):
            return c[0] - 10 <= state[1] <= c[0] + 9 and c[1] - 9 <= state[2] <= c[1] + 7
        home = (subj.x0, subj.y0)
        starts = set(self.entries(mid))
        starts.update(st for (sm, _, _), states in self.player.items() if sm == mid
                      for st in states if not seen(st, home) and not seen(st, park))
        speed = 4 if m.get("allow_cycling") else 2 if m.get("allow_running") else 1
        self.reach.locked = frozenset()
        frontier, depth, visited = list(starts), 0, set(starts)
        while frontier and depth < speed * len(steps):
            if any(st[1:3] == p for st in frontier):
                return True
            nxt = []
            for st in frontier:
                for t in self.reach.moves(st):
                    if t[0] == mid and t not in visited:
                        visited.add(t)
                        nxt.append(t)
            frontier, depth = nxt, depth + 1
        return False

    def pins(self, subj):
        """(P, W, how) for each way the walker holds a player standing on P for good."""
        reach, mid = self.reach, subj.mid
        maybe = static_cells(reach.world, mid, False) - {(subj.x0, subj.y0)}
        always = static_cells(reach.world, mid, True) - {(subj.x0, subj.y0)}
        hits = set()
        for walls in (always, maybe):
            steps, statue = cycle(reach, subj, walls)
            if subj.trainer:
                for (tx, ty), telev, d in set(steps):
                    dx, dy = DIRS[d]
                    x, y, elev = tx, ty, telev
                    for _ in range(sight(subj.ev)):
                        p = (x + dx, y + dy)
                        starts = self.starts(mid, p, elev)
                        if starts and not self.free(starts, mid, maybe | {(x, y)})[1]:
                            hits.add((p, (x, y), "stops after a battle facing %s" % d))
                        coll, nxt = collision(reach, subj, x, y, elev, d, walls, ranged=False)
                        if coll:
                            break
                        x, y, elev = nxt
            for i, (w, welev, d) in enumerate(steps):
                dx, dy = DIRS[d]
                p = (w[0] + dx, w[1] + dy)
                starts = self.starts(mid, p, welev)
                if not starts:
                    continue
                cells, leaves = self.free(starts, mid, maybe | {w})
                # The walker's path ahead: the cells it steps into from W while it keeps heading d.
                ahead, j = [], i
                while j < len(steps) and steps[j][2] == d and (j == i or steps[j][0] == ahead[-1]):
                    ahead.append((steps[j][0][0] + dx, steps[j][0][1] + dy))
                    j += 1
                if not leaves and cells <= set(ahead):
                    if statue and p == statue[0] and not self.first_on(subj, statue[0], steps, p):
                        continue
                    hits.add((p, w, "walks in place stepping %s" % d))
            if statue:
                (sx, sy), selev = statue
                for dx, dy in DIRS.values():
                    p = (sx + dx, sy + dy)
                    starts = self.starts(mid, p, selev)
                    if starts and not self.free(starts, mid, maybe | {(sx, sy)})[1]:
                        hits.add((p, (sx, sy), "walks in place against a wall"))
        return sorted(hits)


def evaluate(root, only=None):
    search = Search(root)
    subjects = search.subjects(only)
    findings = [(s, h) for s, h in ((s, search.pins(s)) for s in subjects) if h]
    return subjects, findings


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--root", default=os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
    ap.add_argument("--map", metavar="MAP_NAME", help="check only this map's objects")
    args = ap.parse_args()

    subjects, findings = evaluate(args.root, args.map)
    for subj, hits in findings:
        print("PINS     %s" % subj.label())
        for (px, py), (wx, wy), how in hits:
            print("           player on (%d,%d), object on (%d,%d) %s" % (px, py, wx, wy, how))
    walkers = sum(s.walker for s in subjects)
    print("checked %d back-and-forth walkers (%d trainers): %d can pin the player in a dead end"
          % (walkers, sum(s.trainer for s in subjects), len(findings)))
    if findings:
        print("FAIL: move each object, its lane or what closes the dead end so the player keeps a way out")
        return 1
    print("PASS: no object can pin the player in a dead end")
    return 0


if __name__ == "__main__":
    sys.exit(main())
