#!/usr/bin/env python3
"""Text that names an item spells it the way src/data/items.h does.

The expansion renamed many items and kept the old names as aliases in
include/constants/items.h ("Pre-Gen VI name" and friends). Only the table's `.name` reaches the
player: it is what the Bag draws, what `bufferitemname` copies, and what every obtain, putaway and
hand-over message prints. Script text that still spells an alias is naming something the game does
not have, and the two names meet whenever one conversation prints both. Three classes fail:

  legacy  a phrase that spells an alias constant whose name is a different name from the table's
          (DEVON GOODS for Devon Parts, OAK'S PARCEL for Parcel, ITEMFINDER for Dowsing Machine).
  spacing a phrase that spells the table's name with different spaces, punctuation or accents
          (EXP.SHARE against ten EXP. SHARE, Poke Flute for Poké Flute, Secret Potion for
          SecretPotion).
  mixed   mixed-case text that capitalises the name differently from the table (SquirtBottle for
          Squirtbottle). Mixed-case text is the game's own writing, not a shouted noun.

Letter case alone in shouted text is not one of them. Text carried over from Emerald and FireRed
shouts every noun, so POTION and BIG MUSHROOM are a house style this check has no opinion on;
--report lists them.

Player text is every `.string`, every `_()` and COMPOUND_STRING literal, and the five text fields of
each Story objective (STORY_OBJECTIVE wraps them in COMPOUND_STRING inside the macro, so the literals
in its calls are player text too).

  python3 test/overworld/ValidateItemNameText.py            fail on the three classes above
  python3 test/overworld/ValidateItemNameText.py --report   every spelling of every item name

A row in reference/item_name_text_allowlist.tsv excuses one (name, spelling) pair and says why. A
row whose pair is gone is reported as stale, not failed, so it can be dropped after the fix lands.

A TM or HM gift with its own line (`giveitem_msg` or `msgreceiveditem`) names the TM and then the
move it teaches, "TOSH received TM27 Return from the little girl.", as the shared obtain line does
(#1205). The move is the one include/constants/tms_hms.h gives the item, spelled as
src/data/moves_info.h does, so a line typed with the wrong move, or left behind by a TM reshuffle,
fails. No allowlist row excuses one.
"""
from collections import defaultdict
from pathlib import Path
import argparse
import re
import sys

ROOT = Path(__file__).resolve().parents[2]
ALLOWLIST = ROOT / "test/overworld/reference/item_name_text_allowlist.tsv"
ITEM_TABLE = "src/data/items.h"
MAX_WORDS = 4
WORD = re.compile(r"[A-Za-z][A-Za-z'’-]*")
LITERAL = re.compile(r'(?:_|COMPOUND_STRING)\(\s*((?:"(?:[^"\\]|\\.)*"\s*)+)\)')
DOT_STRING = re.compile(r'^\s*\.string\s+"((?:[^"\\]|\\.)*)"')
TEXT = r'((?:"(?:[^"\\]|\\.)*"\s*)+)'
STORY = re.compile(r'STORY_OBJECTIVE\(\s*\w+,\s*"[^"]*",\s*STORY_\w+\([^)]*\),\s*'
                   + r',\s*'.join([TEXT] * 5) + r'\)', re.S)


def norm(s):
    return re.sub(r"[^A-Za-z0-9]", "", s.replace("é", "e")).upper()


def fold(s):
    """Case ignored, everything else kept: what separates a spacing slip from a shouted noun."""
    return s.upper()


def item_names():
    out, current = {}, None
    for line in (ROOT / ITEM_TABLE).read_text(encoding="utf-8", errors="replace").splitlines():
        m = re.match(r"^\s*\[(ITEM_\w+)\]\s*=", line)
        if m:
            current = m.group(1)
            continue
        m = re.search(r'\.name = \w+\("((?:[^"\\]|\\.)*)"\)', line)
        if m and current and current not in out:
            out[current] = m.group(1)
    return out


def legacy_spellings(names):
    """Alias constant -> the canonical name, for aliases that really are a different name."""
    body = (ROOT / "include/constants/items.h").read_text(encoding="utf-8", errors="replace")
    out = {}
    for m in re.finditer(r"^\s*(ITEM_\w+)\s*=\s*(ITEM_\w+),\s*//", body, re.M):
        alias, target = m.group(1)[len("ITEM_"):], m.group(2)
        if target in names and norm(alias) != norm(names[target]):
            out.setdefault(norm(alias), (names[target], m.group(1)))
    return out


def player_strings():
    """(path, lineno, text) for every string a player can read."""
    out = []
    for path in sorted((ROOT / "data").glob("**/*.inc")) + [ROOT / "data/event_scripts.s"]:
        if not path.exists():
            continue
        for n, line in enumerate(path.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            m = DOT_STRING.match(line)
            if m:
                out.append((str(path.relative_to(ROOT)), n, m.group(1)))
    for sub in ("src", "include"):
        for path in sorted(p for ext in ("*.c", "*.h", "*.inc") for p in (ROOT / sub).glob("**/" + ext)):
            rel = str(path.relative_to(ROOT))
            body = path.read_text(encoding="utf-8", errors="replace")
            for m in LITERAL.finditer(body):
                text = "".join(re.findall(r'"((?:[^"\\]|\\.)*)"', m.group(1)))
                out.append((rel, body[:m.start()].count("\n") + 1, text))
            for m in STORY.finditer(body):
                for k in range(1, 6):
                    text = "".join(re.findall(r'"((?:[^"\\]|\\.)*)"', m.group(k)))
                    out.append((rel, body[:m.start(k)].count("\n") + 1, text))
    return out


def phrases(text):
    """Every run of 1..MAX_WORDS adjacent words, as the player reads them across a line break."""
    flat = re.sub(r"\\[nlp]", " ", text)
    words = list(WORD.finditer(flat))
    for i in range(len(words)):
        for k in range(1, min(MAX_WORDS, len(words) - i) + 1):
            yield flat[words[i].start():words[i + k - 1].end()]


def collect():
    """(name, spelling) -> sites, split into the two failing classes and the case-only rest."""
    names = item_names()
    canonical = defaultdict(set)
    for name in names.values():
        canonical[norm(name)].add(name)
    legacy = legacy_spellings(names)
    hits = {kind: defaultdict(list) for kind in ("legacy", "spacing", "mixed", "case")}
    spelled_right = defaultdict(int)
    for path, lineno, text in player_strings():
        for phrase in phrases(text):
            key = norm(phrase)
            # A plural names the item too: TINYMUSHROOMS is the squeezed Tiny Mushroom (#1304).
            # Only an "s" after a letter, so a possessive (BIKE'S) stays out.
            if key not in canonical and key not in legacy and re.search(r"[A-Za-z][sS]$", phrase) \
                    and norm(phrase[:-1]) in canonical:
                phrase = phrase[:-1]
                key = norm(phrase)
            # Shouted text is upper case apart from the é that POKé keeps lower case.
            shouted = phrase.replace("é", "E").isupper()
            if key in legacy and not phrase.islower():
                hits["legacy"][(legacy[key][0], phrase)].append((path, lineno))
            elif key in canonical:
                for name in canonical[key]:
                    if phrase == name:
                        continue
                    # The table's own .name is not another text agreeing with it.
                    if fold(phrase) == fold(name):
                        if path == ITEM_TABLE:
                            continue
                        if not shouted and not phrase.islower() and len(phrase.split()) == len(name.split()):
                            hits["mixed"][(name, phrase)].append((path, lineno))
                        else:
                            spelled_right[name] += 1
                        continue
                    # More words than the name has is two words that happen to run together,
                    # like the move PROTECT followed by "or" reading as Protector. Mixed-case
                    # text that capitalises every word is naming the item: Secret Potion.
                    split = len(phrase.split()) > len(name.split())
                    named = not shouted and all(w[0].isupper() for w in phrase.split())
                    kind = "case" if split and not named else "spacing"
                    hits[kind][(name, phrase)].append((path, lineno))
    # A spacing slip used to count only when other text spelled the same name the table's way.
    # That gate excused every name whose only mention is the wrong one, which is most of them:
    # AURORATICKET, DEEPSEATOOTH, DEEPSEASCALE, BRIGHTPOWDER and RAGECANDYBAR are each the only
    # text in the game that names their item, so the check passed on all five while the Bag beside
    # them wrote Aurora Ticket and Deep Sea Tooth (stress pass 18, issue #1122).
    #
    # What the corroboration was standing in for is narrower: `phrases` cuts at a letter, so a
    # period or a brace at either end of the name is not in the phrase at all and the text is
    # innocent. The Celadon sign really does write GUARD SPEC. and the blender really does write
    # {POKEBLOCK} CASE. Punctuation anywhere INSIDE the name is the text's own, so Vs. Seeker
    # written VS SEEKER is a slip like the rest.
    edge = re.compile(r"^[^A-Za-z0-9]+|[^A-Za-z0-9]+$")
    moved = [k for k in hits["spacing"] if fold(edge.sub("", k[0])) == fold(k[1])]
    for k in moved:
        hits["case"][k] = hits["spacing"].pop(k)
    return hits, spelled_right


def tmhm_moves():
    """ITEM_TMnn, ITEM_HMnn and ITEM_TM_<MOVE> -> (the item's ITEM_TM_<MOVE> key, the MOVE_ it teaches)."""
    body = (ROOT / "include/constants/tms_hms.h").read_text(encoding="utf-8")
    tm_part, hm_part = body.split("#define FOREACH_HM")
    out = {}
    for kind, part in (("TM", tm_part), ("HM", hm_part.split("#define")[0])):
        for n, move in enumerate(re.findall(r"F\((\w+)\)", part), 1):
            key = f"ITEM_{kind}_{move}"
            out[f"ITEM_{kind}{n:02d}"] = out[key] = (key, f"MOVE_{move}")
    return out


def move_names():
    out, current = {}, None
    for line in (ROOT / "src/data/moves_info.h").read_text(encoding="utf-8", errors="replace").splitlines():
        m = re.match(r"^\s*\[(MOVE_\w+)\]\s*=", line)
        if m:
            current = m.group(1)
            continue
        m = re.search(r'\.name = COMPOUND_STRING\("((?:[^"\\]|\\.)*)"\)', line)
        if m and current and current not in out:
            out[current] = m.group(1)
    return out


def tmhm_gift_lines():
    """(path, lineno, label, wanted, text) for each TM or HM gift that prints its own line."""
    gift = re.compile(r"^\s*(?:giveitem_msg|msgreceiveditem)\s+(\w+),\s*(ITEM_[TH]M\w*)\b", re.M)
    machines, items, moves = tmhm_moves(), item_names(), move_names()
    texts, calls = {}, []
    for path in sorted((ROOT / "data").glob("**/*.inc")):
        body = path.read_text(encoding="utf-8", errors="replace")
        calls += [(path, body[:m.start()].count("\n") + 1, *m.groups()) for m in gift.finditer(body)]
        label = None
        for line in body.splitlines():
            m = re.match(r"^(\w+)::", line)
            if m:
                label = m.group(1)
                texts[label] = ""
            elif DOT_STRING.match(line) and label:
                texts[label] += DOT_STRING.match(line).group(1)
            elif line.strip():
                label = None
    out = []
    for path, lineno, label, item in calls:
        key, move = machines[item]
        text = re.sub(r"\\[nlp]", " ", texts.get(label, "")).replace("$", "")
        out.append((str(path.relative_to(ROOT)), lineno, label, f"{items[key]} {moves[move]}", text))
    return out


def load_allowlist():
    if not ALLOWLIST.exists():
        return {}
    rows = ALLOWLIST.read_text(encoding="utf-8").splitlines()[1:]
    return {tuple(r.split("\t")[:2]): r.split("\t")[2] for r in rows if r.strip()}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--report", action="store_true")
    opts = ap.parse_args()
    hits, spelled_right = collect()
    if opts.report:
        for kind in ("legacy", "spacing", "mixed", "case"):
            print(f"==== {kind}: {len(hits[kind])} spellings ====")
            for (name, phrase), sites in sorted(hits[kind].items(), key=lambda kv: (-len(kv[1]), kv[0])):
                print(f"  {name!r} spelled {phrase!r} in {len(sites)} places, "
                      f"e.g. {sites[0][0]}:{sites[0][1]}")
        return 0
    allow = load_allowlist()
    bad, used = [], set()
    for kind in ("legacy", "spacing", "mixed"):
        for key, sites in sorted(hits[kind].items()):
            if key in allow:
                used.add(key)
                continue
            bad.append((kind, key, sites))
    for kind, (name, phrase), sites in bad:
        print(f"{kind}: the item table names this {name!r}, {len(sites)} place(s) spell it {phrase!r}")
        for path, lineno in sites:
            print(f"    {path}:{lineno}")
    stale = sorted(k for k in allow if k not in used)
    for name, phrase in stale:
        print(f"stale allowlist row, {phrase!r} is gone: {name}\t{phrase}\t{allow[(name, phrase)]}")
    gifts = tmhm_gift_lines()
    unnamed = [g for g in gifts if g[3] not in g[4]]
    for path, lineno, label, wanted, text in unnamed:
        print(f"tm gift: {label} should name {wanted!r} but reads {text!r}\n    {path}:{lineno}")
    if bad:
        print(f"FAIL: {len(bad)} item names are spelled in text in a way the Bag never shows. "
              "Spell them the way src/data/items.h does, or add a row to "
              f"{ALLOWLIST.relative_to(ROOT)} saying why not.")
    else:
        print(f"PASS: every item name in text matches src/data/items.h "
              f"({len(spelled_right)} names spelled out, {len(allow)} allowlisted, {len(stale)} stale)")
    if unnamed:
        print(f"FAIL: {len(unnamed)} of {len(gifts)} TM and HM gift lines do not name the move the item teaches.")
    else:
        print(f"PASS: all {len(gifts)} TM and HM gift lines name the TM and its move")
    return 1 if bad or unnamed else 0


if __name__ == "__main__":
    sys.exit(main())
