#!/usr/bin/env python3
"""Hoenn and Johto sign metatiles carry Kanto's signpost behaviour (#1244).

The walk-away close, the Start close and reading a sign by walking up into it all key on the sign's
metatile behaviour being MB_SIGNPOST (GetFacingSignpostType in src/field_control_avatar.c). Kanto's FRLG
tilesets mark their signs that way; the Hoenn and Johto tilesets did not. This tool derives the sign
metatiles from the maps and writes the behaviour, so the list is regenerated from data, never by hand.

Data shape:
  sign event  a bg_event on an Emerald or Johto layout whose script label names a sign (SIGN_NAME) or
              is listed in EXTRA_SIGNS
  sign tile   (tileset, local metatile index) under a sign event, read through the layout's blockdata
              (512 primary metatiles on "emerald" layouts, 640 on "johto")
  tagged      every sign tile, minus the tiles of KEEP_UNTAGGED events

    SignMetatiles.py           check (exit 1 names each problem):
                                 1. every sign tile carries MB_SIGNPOST
                                 2. no Emerald-format (u16) metatile carries MB_SIGNPOST unless it is a sign tile
                                 3. every bg event on an Emerald or Johto layout that sits on a signpost tile is
                                    a sign event
                                 4. every sign event on an Emerald or Johto layout sits on a signpost tile, or
                                    KEEP_UNTAGGED says why not
                                 5. every bg event on a signpost tile, in any region, is a script event facing
                                    any way or north: walking into a sign ignores the event's facing and would
                                    read a hidden item's data as a script
                                 6. every sign script on a Hoenn or Johto signpost tile changes no flag, var,
                                    object or screen state once its first message is up, because walking away
                                    or Start replaces the script there (EventScript_CancelMessageBox); REVIEWED
                                    names the scripts read by hand
                                 7. no script on a signpost tile, in any region, calls a special that stops the
                                    script (waitstate=1 in data/specials.inc) unless WAITING_SPECIALS says why
                                    it is safe: the walk-into-sign check runs on any frame the field is
                                    unlocked, so a special that unlocks it before the script ends reads the
                                    sign again
    SignMetatiles.py --write   write MB_SIGNPOST into every sign tile's attributes, then check
    SignMetatiles.py --list    print the sign tiles with their events
"""
import argparse
import collections
import glob
import json
import os
import re
import struct
import sys

import ValidateOwMonPlacements as maps

SIGN_NAME = re.compile(r"Sign|Notice|TrainerTips|TrailBoard")
# Signs whose script label does not say so (each is a signboard graphic).
EXTRA_SIGNS = {
    "BattleFrontier_RankingHall_EventScript_PalaceArenaPyramidRecordsSIgn": "label typo; twin of the Dome Pike Factory records sign",
    "CianwoodCity_EventScript_Pharmacy": "the pharmacy's street sign",
    "GoldenrodDeptStore1_EventScript_Directory": "the store's floor directory board",
    "NationalPark_BugContest_EventScript_RelaxationSquare": "the park's square sign",
    "Route124_DivingTreasureHuntersHouse_EventScript_ShardTradeBoard": "the shard trade board on the wall",
}
# Sign events left without the signpost behaviour, and why.
KEEP_UNTAGGED = {}
# Sign scripts on signpost tiles that act after a message, read by hand and safe to close early.
REVIEWED = {
    "IcePath_B1F_EventScript_Sign": "warps only after YES; the Yes/No box stops the script, so it cannot be closed there",
    "OlivinePort_EventScript_DeparturesNotice": "olivine_departure_notice only buffers text, checks a ticket and prints",
}
# Specials that stop the script, called from a signpost tile, read by hand.
WAITING_SPECIALS = {
    "ShowBerryCrushRankings": "Task_ShowRankings hands the script back locked; releaseall and end unlock (#1244)",
}

# Script commands: the ones that put text up (a close can land after them), and the ones that change
# nothing a close could skip. Anything else after the first message fails check 6.
MESSAGE_COMMANDS = {"msgbox", "message", "braillemsgbox", "braillemessage"}
INERT_COMMANDS = {
    "lock", "lockall", "faceplayer", "msgbox", "message", "waitmessage", "waitbuttonpress", "closemessage",
    "release", "releaseall", "end", "return", "textcolor", "bufferstring", "buffernumberstring",
    "bufferitemname", "bufferspeciesname", "checkitem", "checkplayergender", "goto", "call", "switch",
    "case",
}
BRANCH = re.compile(r"^(goto|call)_if_\w+$|^goto_if_(not_)?defeated$")
READ_ONLY_SPECIALVARS = {"GetSafariZoneStepsRemaining", "CountPlayerMuseumPaintings",
                         "GetRecordedCyclingRoadResults"}

LAYOUT_SPLIT = {"emerald": maps.NUM_METATILES_IN_PRIMARY, "johto": maps.NUM_METATILES_IN_PRIMARY_FRLG,
                "frlg": maps.NUM_METATILES_IN_PRIMARY_FRLG}
HOENN_JOHTO = ("emerald", "johto")


class Attributes:
    """Metatile attribute blobs, keyed by FILE: gTileset_General and gTileset_GeneralNight share one."""

    def __init__(self):
        files = maps.load_tileset_attributes()
        widths = maps.check_attribute_widths(files)
        self.file = {name: attr for name, (attr, _) in files.items()}
        self.width = {attr: widths[name] for name, (attr, _) in files.items()}
        self.blobs = {}

    def mask(self, f):
        return maps.METATILE_ATTR_BEHAVIOR_MASK if self.width[f] == 2 else maps.METATILE_ATTR_BEHAVIOR_MASK_FRLG

    def blob(self, f):
        if f not in self.blobs:
            with open(os.path.join(maps.ROOT, f), "rb") as fh:
                self.blobs[f] = bytearray(fh.read())
        return self.blobs[f]

    def behavior(self, tile):
        f, i = tile
        w = self.width[f]
        return int.from_bytes(self.blob(f)[i * w:(i + 1) * w], "little") & self.mask(f)

    def set_behavior(self, tile, value):
        f, i = tile
        w, blob = self.width[f], self.blob(f)
        old = int.from_bytes(blob[i * w:(i + 1) * w], "little")
        blob[i * w:(i + 1) * w] = ((old & ~self.mask(f)) | value).to_bytes(w, "little")

    def save(self, f):
        with open(os.path.join(maps.ROOT, f), "wb") as fh:
            fh.write(self.blob(f))


def bg_events(attrs):
    """Every bg event with the tile under it: map, version, x, y, type, facing, script, and tile, the
    (attribute file, local metatile index) the layout's blockdata places there."""
    layouts = {l["id"]: l for l in json.load(open(os.path.join(maps.ROOT, "data/layouts/layouts.json")))["layouts"] if l}
    out = []
    for path in sorted(glob.glob(os.path.join(maps.ROOT, "data/maps/*/map.json"))):
        m = json.load(open(path))
        layout = layouts.get(m.get("layout"))
        if not layout:
            continue
        with open(os.path.join(maps.ROOT, layout["blockdata_filepath"]), "rb") as f:
            raw = f.read()
        cells = struct.unpack(f"<{len(raw) // 2}H", raw)
        split = LAYOUT_SPLIT[layout["layout_version"]]
        for b in m.get("bg_events", []):
            x, y = b["x"], b["y"]
            if not (0 <= x < layout["width"] and 0 <= y < layout["height"]):
                continue
            mt = cells[y * layout["width"] + x] & maps.MAPGRID_METATILE_ID_MASK
            ts, i = (layout["primary_tileset"], mt) if mt < split else (layout["secondary_tileset"], mt - split)
            out.append({"map": m["id"], "version": layout["layout_version"], "x": x, "y": y,
                        "type": b["type"], "facing": b.get("player_facing_dir"), "script": b.get("script"),
                        "tile": (attrs.file[ts], i)})
    return out


def is_sign(e):
    s = e["script"] or ""
    return e["type"] == "sign" and (bool(SIGN_NAME.search(s.split("EventScript_")[-1])) or s in EXTRA_SIGNS)


def where(e):
    return f"{e['map']} ({e['x']},{e['y']}) {e['script'] or e['type']}"


def tile_name(tile):
    return f"{tile[0].split('/')[-2]} {tile[1]:#05x}"


def script_bodies():
    """label -> commands, and label -> the label after it in the same file (where a body falls through)."""
    body, after = {}, {}
    paths = glob.glob(os.path.join(maps.ROOT, "data/**/*.inc"), recursive=True) + \
        glob.glob(os.path.join(maps.ROOT, "data/*.s"))
    for path in paths:
        cur = None
        for line in open(path, encoding="utf-8", errors="replace"):
            line = line.split("@")[0].strip()
            m = re.match(r"^(\w+)::?$", line)
            if m:
                if cur:
                    after[cur] = m.group(1)
                cur = m.group(1)
                body[cur] = []
            elif cur and line and not line.startswith("."):
                body[cur].append(re.split(r"[\s,]+", line))
    return body, after


def act_after_message(scripts, label):
    """The first command that changes state once a message is up, as 'label: command', or None."""
    body, after = scripts
    seen = set()
    stack = [(label, False)]
    while stack:
        lab, shown = stack.pop()
        while lab and (lab, shown) not in seen:
            seen.add((lab, shown))
            if lab not in body:
                return f"{lab}: missing label"
            for toks in body[lab]:
                cmd = toks[0]
                if shown and cmd not in INERT_COMMANDS and not BRANCH.match(cmd) and not (
                        cmd == "specialvar" and len(toks) > 2 and toks[2] in READ_ONLY_SPECIALVARS):
                    return f"{lab}: {' '.join(toks)}"
                if cmd in MESSAGE_COMMANDS:
                    shown = True
                if cmd in ("end", "return", "goto"):
                    if cmd == "goto":
                        stack.append((toks[1], shown))
                    lab = None
                    break
                if cmd == "call" or BRANCH.match(cmd) or cmd == "case":
                    stack.append((toks[-1], shown))
                    shown = shown or cmd.startswith("call")  # a call may have put a message up
            else:
                lab = after.get(lab)
    return None


def waiting_specials():
    out = set()
    for line in open(os.path.join(maps.ROOT, "data/specials.inc"), encoding="utf-8"):
        m = re.match(r"\s*def_special\s+(\w+).*\bwaitstate=1", line)
        if m:
            out.add(m.group(1))
    return out


def specials_called(scripts, label):
    """Every special a script can reach, through goto, call, branches and fall-through."""
    body, after = scripts
    seen, out, stack = set(), set(), [label]
    while stack:
        lab = stack.pop()
        while lab and lab not in seen and lab in body:
            seen.add(lab)
            for toks in body[lab]:
                cmd = toks[0]
                if cmd == "special" and len(toks) > 1:
                    out.add(toks[1])
                elif cmd == "specialvar" and len(toks) > 2:
                    out.add(toks[2])
                if cmd in ("end", "return", "goto"):
                    if cmd == "goto":
                        stack.append(toks[1])
                    lab = None
                    break
                if cmd == "call" or BRANCH.match(cmd) or cmd == "case":
                    stack.append(toks[-1])
            else:
                lab = after.get(lab)
    return out


def check(attrs, events):
    sp = maps.load_behavior_names()["MB_SIGNPOST"]
    problems = []
    signs = [e for e in events if e["version"] in HOENN_JOHTO and is_sign(e)]
    tagged = tagged_tiles(events)
    signpost = lambda tile: attrs.behavior(tile) == sp
    for tile in sorted(tagged):
        if not signpost(tile):
            problems.append(f"sign tile {tile_name(tile)} is not MB_SIGNPOST (run --write)")
    for f in sorted(attrs.width):
        if attrs.width[f] == 2:
            for i in range(len(attrs.blob(f)) // 2):
                if signpost((f, i)) and (f, i) not in tagged:
                    problems.append(f"{tile_name((f, i))} is MB_SIGNPOST but no sign event sits on it")
    scripts = script_bodies()
    for e in events:
        if not signpost(e["tile"]):
            if e in signs and e["script"] not in KEEP_UNTAGGED:
                problems.append(f"sign {where(e)} is not on a signpost tile")
            continue
        if e["version"] in HOENN_JOHTO and not is_sign(e):
            problems.append(f"{where(e)} sits on signpost tile {tile_name(e['tile'])} but is not a sign")
        if e["type"] != "sign" or e["facing"] not in ("BG_EVENT_PLAYER_FACING_ANY", "BG_EVENT_PLAYER_FACING_NORTH"):
            problems.append(f"{where(e)} on a signpost tile is a {e['type']} event facing {e['facing']}")
        elif e["version"] in HOENN_JOHTO and e["script"] and e["script"] not in REVIEWED:
            act = act_after_message(scripts, e["script"])
            if act:
                problems.append(f"{where(e)}: a walk-away close would skip '{act}'")
    waiting = waiting_specials()
    for e in events:
        if signpost(e["tile"]) and e["script"]:
            for sp_name in sorted((specials_called(scripts, e["script"]) & waiting) - set(WAITING_SPECIALS)):
                problems.append(f"{where(e)} on a signpost tile calls {sp_name}, which stops the script")
    for name in WAITING_SPECIALS:
        if name not in waiting:
            problems.append(f"WAITING_SPECIALS names {name}, which is not a waitstate special")
    for label in KEEP_UNTAGGED:
        if not any(e["script"] == label for e in signs):
            problems.append(f"KEEP_UNTAGGED names {label}, which no sign event uses")
    for label in list(EXTRA_SIGNS) + list(REVIEWED):
        if not any(e["script"] == label for e in events):
            problems.append(f"{label} is listed but no bg event uses it")
    if problems:
        print(f"FAIL - {len(problems)} sign tile problem(s):")
        for p in problems:
            print(f"  {p}")
        return 1
    on = sum(1 for e in events if signpost(e["tile"]))
    print(f"PASS - {len(tagged)} Hoenn and Johto sign metatiles in {len({t[0] for t in tagged})} attribute files "
          f"carry MB_SIGNPOST; {len(signs)} sign events; {on} bg events on signpost tiles, none acts after its message")
    return 0


def tagged_tiles(events=None):
    """(attribute file, index) of every Hoenn and Johto sign tile; HnsMetatileBehaviors allows MB_SIGNPOST there."""
    events = events if events is not None else bg_events(Attributes())
    signs = [e for e in events if e["version"] in HOENN_JOHTO and is_sign(e)]
    kept = {e["tile"] for e in signs if e["script"] in KEEP_UNTAGGED}
    return {e["tile"] for e in signs} - kept


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--write", action="store_true")
    group.add_argument("--list", action="store_true")
    args = parser.parse_args()
    attrs = Attributes()
    events = bg_events(attrs)
    tiles = tagged_tiles(events)
    if args.list:
        by = collections.defaultdict(list)
        for e in events:
            by[e["tile"]].append(e)
        for tile in sorted(tiles):
            print(f"{tile_name(tile)}: " + "; ".join(where(e) for e in by[tile]))
        return 0
    if args.write:
        sp = maps.load_behavior_names()["MB_SIGNPOST"]
        changed = sorted(t for t in tiles if attrs.behavior(t) != sp)
        for tile in changed:
            attrs.set_behavior(tile, sp)
        for f in sorted({t[0] for t in changed}):
            attrs.save(f)
        print(f"wrote MB_SIGNPOST on {len(changed)} metatiles in {len({t[0] for t in changed})} attribute files")
    return check(attrs, events)


if __name__ == "__main__":
    sys.exit(main())
