#!/usr/bin/env python3
"""Text that names a move, ability, trainer class, Pokemon or Bag pocket spells it the way its table does.

The tables are what the battle screen, the summary, the learn messages and every buffer print:
  move     src/data/moves_info.h          .name
  ability  src/data/abilities.h           .name
  class    src/battle_main.c              gTrainerClasses
  species  src/data/pokemon/species_info  .speciesName
  pocket   src/strings.c                  gPocketNamesStringsTable (the put-away message's pocket)

The expansion renamed the Gen 3 run-together names (SOFTBOILED is Soft-Boiled, THUNDERPUNCH is
Thunder Punch), and some text kept the old spelling or carried a slip from its source game
(BIRDKEEPER for BIRD KEEPER, MR MIME for Mr. Mime). A player meets both spellings in one scene:
the Battle Frontier tutor's list row said SOFTBOILED and the confirm box under it says
Soft-Boiled. This fails text that spells a name with the same letters and other spaces, hyphens,
periods or accents inside it, and a capitalised "<NAME> POCKET" whose name is not a pocket the Bag has
(Scott's BERRY POCKET: the Bag and the line his own gift prints say BERRIES POCKET). Letter case is house style (Emerald and FireRed shout every noun),
and punctuation at either end of a phrase is the sentence's own, so neither fails.

Player text is read exactly as ValidateItemNameText.py reads it. Debug menus are not player text.

  python3 test/overworld/ValidateNameText.py            fail on a spelling the tables never show
  python3 test/overworld/ValidateNameText.py --report   every such spelling, allowlisted or not

A row in reference/name_text_allowlist.tsv excuses one (name, spelling) pair and says why.
"""
from collections import defaultdict
from pathlib import Path
import argparse
import re
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ValidateItemNameText as items  # noqa: E402

ROOT = items.ROOT
ALLOWLIST = ROOT / "test/overworld/reference/name_text_allowlist.tsv"
NOT_PLAYER_TEXT = ("src/debug.c", "src/battle_debug.c", "src/pokemon_sprite_visualizer.c")
NAME = r'(?:COMPOUND_STRING|_)\("((?:[^"\\]|\\.)*)"\)'
TABLE_FILES = {
    "move": "src/data/moves_info.h",
    "ability": "src/data/abilities.h",
    "class": "src/battle_main.c",
}


def table_names():
    """Kind -> set of names as the tables write them."""
    out = defaultdict(set)
    for kind in ("move", "ability"):
        for m in re.finditer(r"\.name = " + NAME, (ROOT / TABLE_FILES[kind]).read_text(encoding="utf-8")):
            out[kind].add(m.group(1))
    body = (ROOT / TABLE_FILES["class"]).read_text(encoding="utf-8")
    for m in re.finditer(r"\[TRAINER_CLASS_\w+\]\s*=\s*\{\s*_\(\"([^\"]*)\"\)", body):
        out["class"].add(m.group(1).replace("{PKMN}", "PKMN"))
    for path in sorted((ROOT / "src/data/pokemon/species_info").glob("*.h")):
        for m in re.finditer(r"\.speciesName = " + NAME, path.read_text(encoding="utf-8")):
            out["species"].add(m.group(1))
    return out


def letters(s):
    """What is left when spacing, punctuation, accents and gender signs are taken away."""
    return re.sub(r"[^A-Z0-9]", "", s.replace("é", "e").replace("É", "E").upper())


def inside(s):
    """The name's own separators: case folded, gender signs and edge punctuation dropped."""
    s = s.replace("é", "e").replace("É", "E").replace("♂", "").replace("♀", "").replace("{", "").replace("}", "").upper()
    return re.sub(r"^[^A-Z0-9]+|[^A-Z0-9]+$", "", s)


def collect():
    """(kind, name, spelling) -> sites."""
    names = table_names()
    canon = defaultdict(set)
    for kind, group in names.items():
        for name in group:
            if len(letters(name)) >= 4:
                canon[letters(name)].add((kind, name))
    hits = defaultdict(list)
    tables = {str(ROOT / f) for f in TABLE_FILES.values()}
    for path, lineno, text in items.player_strings():
        if path in NOT_PLAYER_TEXT or str(ROOT / path) in tables or "species_info" in path:
            continue
        for phrase in items.phrases(text):
            for kind, name in canon.get(letters(phrase), ()):
                if len(phrase.split()) > len(name.split()):
                    continue   # two words that happen to run together, like "boss's"
                if inside(phrase) != inside(name):
                    hits[(kind, name, phrase)].append((path, lineno))
    return hits


def pocket_hits():
    """Capitalised pocket names in "<NAME> POCKET" that the pocket table does not have -> sites."""
    body = (ROOT / "src/strings.c").read_text(encoding="utf-8")
    table = re.search(r"gPocketNamesStringsTable\[\]\s*=\s*\{(.*?)\};", body, re.S).group(1)
    pockets = set(re.findall(r'COMPOUND_STRING\("([^"]*)"\)', table))
    hits = defaultdict(list)
    for path, lineno, text in items.player_strings():
        if path in NOT_PLAYER_TEXT:
            continue
        flat = re.sub(r"\\[nlp]", " ", text)
        for m in re.finditer(r"((?:\S+\s+){0,2}\S+)\s+(?:POCKET|pocket)S?\b", flat):
            words = m.group(1).split()
            if not re.match(r"^[A-Z][A-Zé&]*$", words[-1]):
                continue   # "the appropriate POCKET", "{STR_VAR_3} POCKET"
            if not any(" ".join(words[-k:]) in pockets for k in (1, 2) if len(words) >= k):
                hits[("pocket", "/".join(sorted(pockets)), words[-1] + " POCKET")].append((path, lineno))
    return hits


def load_allowlist():
    if not ALLOWLIST.exists():
        return {}
    rows = ALLOWLIST.read_text(encoding="utf-8").splitlines()[1:]
    return {tuple(r.split("\t")[:2]): r.split("\t")[2] for r in rows if r.strip()}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--report", action="store_true")
    opts = ap.parse_args()
    hits = collect()
    hits.update(pocket_hits())
    allow = load_allowlist()
    if opts.report:
        for (kind, name, phrase), sites in sorted(hits.items()):
            mark = " (allowlisted)" if (name, phrase) in allow else ""
            print(f"{kind} {name!r} spelled {phrase!r} in {len(sites)} places{mark}, e.g. {sites[0][0]}:{sites[0][1]}")
        return 0
    bad, used = [], set()
    for key, sites in sorted(hits.items()):
        if key[1:] in allow:
            used.add(key[1:])
            continue
        bad.append((key, sites))
    for (kind, name, phrase), sites in bad:
        print(f"the {kind} table names this {name!r}, {len(sites)} place(s) spell it {phrase!r}")
        for path, lineno in sites:
            print(f"    {path}:{lineno}")
    stale = sorted(k for k in allow if k not in used)
    for name, phrase in stale:
        print(f"stale allowlist row, {phrase!r} is gone: {name}\t{phrase}\t{allow[(name, phrase)]}")
    if bad:
        print(f"FAIL: {len(bad)} names are spelled in text in a way their table never shows. Spell them "
              f"the way the table does, or add a row to {ALLOWLIST.relative_to(ROOT)} saying why not.")
        return 1
    print(f"PASS: every move, ability, trainer class, species and pocket name in text matches its table "
          f"({len(allow)} allowlisted, {len(stale)} stale)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
