# Overworld test harness — field guide (PKMN-World)

How to drive this ROM headlessly and get evidence out of it. Written for anyone picking the
project back up cold.

> ## BizHawk is not used. The suites run on a patched headless mGBA.
>
> This file was called `BizHawkTesting.md` until November 2026. **Nothing in the repo
> launches BizHawk or EmuHawk, and no BizHawk workflow is supported.** Upstream ships Windows and
> Linux builds only — there is no macOS build, no Homebrew formula, no Apple Silicon target.
>
> Everything runs through `test/overworld/mgba-run.sh` / `test/overworld/run-all.sh` against a purpose-built
> `mgba-headless`, with `test/overworld/lua/mgba_shim.lua` supplying the EmuHawk Lua API the suites were
> originally written against. Build the emulator once: **[`test/overworld/mgba/README.md`](mgba/README.md)**.
>
> The BizHawk vocabulary survives inside the harness (`memory.read_u32_le`, `joypad.set`,
> `client.screenshot`) because the shim implements it. That is an API shape, not a supported
> emulator.

Companion docs:

- **[`test/overworld/lua/MANIFEST.md`](lua/MANIFEST.md)** — what each suite proves, the fixtures, and how
  to run the whole battery.
- **[`test/overworld/mgba/README.md`](mgba/README.md)** — building `mgba-headless`, the patch, determinism.
- [Ambient Pokémon placement](../../docs/verification/ambient-pokemon-placement.md) describes the reachability checks and their limits.
- [Regional travel review](../../docs/verification/regional-travel-review.md) records the travel safety checks.

Everything below was verified empirically against real runs. Where a technique has a known failure
mode it is called out — most of the pain in this project has come from harness quirks, not game bugs.

---

## 1. Build, then test the build you think you're testing

```bash
cd ~/Github/PKMN-World
make modern -j$(sysctl -n hw.ncpu)          # -> pokemonworld.gba (+ test/overworld/lua/symbols.lua)
```

`make modern` → `all` → `rom`, and `rom: $(ROM) $(LUA_SYMBOLS)` — so a normal build also
regenerates `test/overworld/lua/symbols.lua`. You do not need `make symbols` separately.
(Some in-tree comments in `lib.lua` and the generated `symbols.lua` still say a plain build leaves
symbols stale. That was true before the prerequisite was added; the Makefile is the authority.)

The build needs `PKG_CONFIG_PATH` pointing at Homebrew or the host graphics tools won't build —
devkitPro ships its own `pkg-config` earlier on PATH that cannot see Homebrew's libpng. See
`INSTALL.md`.

**A rebuild changes every address.** `symbols.lua` is regenerated with the ROM and every suite
reads its addresses from it, so this is handled for you — but never hardcode an address in a new
script, and never reuse a savestate across builds.

### Run one suite

```bash
test/overworld/mgba-run.sh test/overworld/lua/SmokeBoot.lua
test/overworld/mgba-run.sh test/overworld/lua/RefuseOldSave.lua pokemonworld.gba test/overworld/lua/fixtures/v13.srm
```

Arguments are `<suite.lua> [rom.gba] [save.srm]`; the ROM defaults to the repo build. Exit code is
**0** pass, **1** suite failure, **2** setup error. Evidence lands in `_pwtest/` (gitignored):
`<Suite>.log`, numbered `<Suite>_NN_<step>.png` screenshots, and a `<Suite>.PASS` / `.FAIL` sentinel.

### Run the whole battery

```bash
test/overworld/run-all.sh
```

Read [`lua/MANIFEST.md`](lua/MANIFEST.md) for the canonical required cases. A successful sweep requires every selected case to pass; optional personal-save coverage is separate.

### Integration stress passes

Use debug setup to reach the scene, then trigger the behavior under test with player inputs.
For a regression, run the same suite against the original and fixed ROMs, each with its matching
ELF. For input-mash failures, record the seed and scenario order so a timing change can be
replayed. For visual changes, compare screenshots after the fade or weather transition settles.
For a commit that deletes scripts or map events, `python3 test/overworld/ScriptRemovalDiff.py <old>
<new> [--maps <regex>] [--elf <old.elf> <new.elf>]` reads both revisions from git and lists changed and
removed labels with their old-tree reachability, removed identifiers with each reachable use, map.json
event index shifts, and, with the ELFs, script commands or specials whose handler changed.

On the integrated build, run the full Lua battery, `make check`, the host validators
(`python3 test/validate-host.py`), and both [world campaign orders](world-playthrough/README.md#post-game)
with `--postgame`. Record the revision, ROM hash, check counts and campaign retries before
clearing run output.

---

## 2. Save safety

A suite blind-presses A and Start for thousands of frames, and the shipped save profile has SAVE on
the start-menu wheel. Pointed at a real ROM/save pair, that is a live clobber path — it has
happened once already.

**`mgba-run.sh` already handles this.** It copies the ROM into a `mktemp -d` work directory under
the name `Verify1.gba` and copies any explicitly selected save fixture beside it as `Verify1.sav`. Each run owns a unique case directory; its synthetic saves and evidence remain isolated there. The command prints that exact directory. Two independent guards back that up:

1. **ROM/symbols binding** — `symbols.lua` records the md5 of the `.gba` it was generated from and
   `lib.new()` aborts against any other ROM. Without it the normal accident (rebuild, then launch a
   stale hand-copy) boots fine and reports every test green while exercising the *previous* build,
   because `gSaveblock3` is a fixed EWRAM symbol.
2. **Throwaway-ROM allowlist** — the ROM basename must match `^Verify`, `^MigChk` or `^FixGen`
   (`lib.lua:38`). Override deliberately with `opts.allowAnyRom = true`.

RefuseOldSave.lua exercises the supported-format boundary using copies of the tracked v3 and v13 flash images.

> A raw `.srm` battery save is 131072 bytes and is already mGBA's `.sav` format — converting one is
> a rename. A blank save is all `0xFF`. mGBA may append a 16-byte RTC trailer to a `.sav` it wrote;
> when comparing saves, compare the first 131072 bytes (`cmp -n 131072`), not the whole file.

---

## 3. Addresses: read them from `symbols.lua`, never by hand

`test/overworld/GenLuaSymbols.py` reads the freshly built `pokemonworld.elf` and emits
`test/overworld/lua/symbols.lua` — runtime addresses, a curated ABI-fixed struct-offset table, and the
ROM's md5/sha1. It is a build artifact: **gitignored, never committed.**

```lua
local S = require("symbols")
local F = require("lib").new(require("symbols"), "MySuite")
S.gMain            -- and CB2_Overworld, gSaveBlock1Ptr, gObjectEvents, gParties, sMartInfo, ...
S.SaveBlock1.money -- ABI-fixed struct offsets
S.SaveBlock3.usmSaved
```

If you need something the table does not carry, add it to `GenLuaSymbols.py` and rebuild — do not
paste a literal into a suite. Every address in this file's history rotted within a build or two.

Useful offsets (these are structural, not addresses):

- Player position: `*gSaveBlock1Ptr + 0x00` = x, `+0x02` = y (s16). Map group `+0x04`, map num `+0x05`.
- `WarpData` is 8 bytes: `0` group, `1` num, `2` warpId, **`3` pad**, `4` x, `6` y. Reading x at
  `+3` returns the coordinate shifted a byte left (39 reads as 9984) and looks like corruption.
- Object event: byte0 bit0 = alive/active; `+0x10` = x, `+0x12` = y (s16, **= map coord + 7**);
  `invisible` is `flags1` bit 5. Stride `0x24`.
- `struct Pokemon`: level `+0x54`, hp `+0x56`, maxHP `+0x58`.

> Struct layout must be computed with the repo's **exact CFLAGS** (`-mabi=apcs-gnu` changes layout).
> Config-based guesses have been 6 bytes off. Use an `offsetof` probe compiled with the real flags —
> `test/overworld/mgba/README.md` has a ready-made one-liner.
>
> The annotated `/*0x1270*/`-style offset comments in `include/global.h` **have been wrong before**
> (`bag` read `0x568`, a pre-expansion value, for the whole life of the expansion). They are also
> not uniformly wrong: an `offsetof` probe confirmed `objectEventTemplates` at `0xF94` exactly as
> annotated. Probe, don't assume, in either direction.

### The save blocks MOVE, twice per battle

`MoveSaveBlocks_ResetHeap()` (`src/load_save.c:251`) copies `SaveBlock1`, `SaveBlock2` and the
Pokemon storage into `gHeap`, calls `SetSaveBlocksPointers()` to slide all three to a **new base**,
and only then copies the data back. `CB2_InitBattle` runs it on every battle entry
(`src/battle_main.c:514`) and the field return runs it again (`src/overworld.c:3069`). The new base
is `(offset + Random()) & (SAVEBLOCK_MOVE_RANGE - 4)` away from the old one, so it genuinely differs
run to run and frame to frame.

Two consequences for a suite:

- **Never cache `F.sb1()` / `F.sb2()` / `F.sb3()` across a battle, a warp or a soft reset.** Call
  them again. A cached base reads another object's bytes; `src/pokedex_area_screen.c:129` carries
  the same warning for the game's own code.
- **A once-a-frame sampler of a save field can see a change that is not a write.** Between the
  pointer slide and the copy-back, the new base still holds whatever was there, so a watch reads a
  bogus value for a frame or two. `PikeLostRunStreakWrites` logged a `1 -> 0 -> 1` pair on
  consecutive frames this way, with the script context idle at the same address both times, and it
  looked exactly like a double write. Sample such a field **only while `CB2_Overworld` owns the
  screen** (which costs nothing when every writer is a script special), log the base with every
  sample, and treat a base change as a relocation rather than as a write.

---

## 4. Boot reliably

Use `F.boot(expectedGroup [, keepScene])` from `lib.lua`. It waits for the real overworld signal —
`gMain.callback2 == CB2_Overworld` with the low bit masked — rather than guessing at timing or using
a map-group heuristic (`grp == 0` at the title screen is a false positive that exits early), and it
re-tests the same condition after settling so a suite cannot run its assertions on the wrong map.

Two things to know:

- `boot()` fails loudly. A `BOOT FAIL (overworld=... grp=N want=M)` line usually means your
  `expectGroup` is wrong, not that the save is broken. Run a known-good suite as a control before
  blaming a fixture.
- The default post-boot cleanup calls `ensureFree()`, which **steps the player** — and a step runs
  the camera update's `TrySpawnObjectEvents`. If a suite's whole point is "nothing spawned it but
  the fix", pass `keepScene = true`.

**Never `savestate.load` across sessions.** Save blocks relocate on savestate load
(`gSaveBlock1Ptr` changes), desyncing any poke made earlier, and a `pcall` hides the failure while
the input stream drives the title screen into new-game chaos. **Write single-run scripts**:
boot → act → assert → exit.

---

## 5. Moving around

Blind hold-walking drifts. `lib.lua` gives you **coordinate-verified** stepping: `F.step(dir)`
presses until the coords actually change and then finishes the tile, returning false when blocked.
`F.leg` / `F.route` build paths on top, and `F.warpTo` warps through the debug menu and verifies
arrival.

Three traps that have each cost a run:

- **`F.warpTo` tests group+map only** (`lib.lua:362`). Called while already on the target map it
  returns *true* having warped nobody — **and leaves the debug menu open**, which then silently eats
  every later step. Always warp to a different map than the one you are on.
- **`F.step` is a coordinate-CHANGE detector.** A cutscene `applymovement` also changes coordinates,
  so a "press B until a step lands" loop breaks out mid-cutscene and samples the world hundreds of
  frames too early. One suite scored a full 17/17 against the *unfixed* ROM this way.
- **`F.ensureFree()` / `F.dismiss()` prove control with a Left/Right step**, so they always report
  "stuck" in a one-tile-wide corridor and they **ride an escalator** if you call them next to one.
  Step vertically, or away from the tile.

### Check collision before you trust a coordinate

Flood-check the layout's blockdata rather than trusting plan-specified tiles. This has caught a real
shipped bug — the Mt Moon trio was placed on an unreachable wall band, so the ambush could never fire:

```python
import json, struct
lay = json.load(open('data/layouts/layouts.json'))['layouts']
d   = json.load(open('data/maps/RegionHub/map.json'))
L   = [l for l in lay if l and l['id'] == d['layout']][0]
w, h = L['width'], L['height']
dat  = open(L['blockdata_filepath'], 'rb').read()
for y in range(h):
    row = ''
    for x in range(w):
        v = struct.unpack_from('<H', dat, 2*(y*w + x))[0]
        row += '.' if (v >> 10) & 3 == 0 else '#'   # bits 10-11 = collision
    print('%2d %s' % (y, row))
```

An NPC can legitimately **stand on a `#` tile** (the object itself is the obstacle) — you interact
from an adjacent walkable tile, so target the neighbour, not the NPC's own tile. (Real miss: the hub
Curator is at `(22,7)` and `(22,8)` is wall; the correct approach is `(22,6)` facing Down.)

For a static, whole-tree version of this check, `make validate` runs `test/overworld/ValidateMapEvents.py`
and friends — see MANIFEST.md §"Host-side validators". To ask whether the player can reach a cell at
all, run `python3 test/overworld/ValidateReachability.py --map <MapName> --list`: it floods every map
on the game's movement rules (elevation, ledges, Surf, Waterfall, Dive, connections, warps) and
prints how each item ball, hidden item, trainer and gift NPC on the map is reached.
`python3 test/overworld/ValidateAmbientBlockers.py --map <MapName>` uses the same flood to list
scriptless moving objects (ambient Pokemon) that can wander onto a door, its approach tile or a
one-tile passage the player must use to reach another exit.

---

## 6. The debug menu

Open with **hold R + tap Start** in the overworld. `F.dbg()` / `F.sel()` / `F.bOut()` drive it.

The root menu **opens at item 0 every time** (`ListMenuInit(&t,0,0)`) — the cursor does not persist
across fresh opens. The numeric spinner's active digit *does* persist within a warp session, and the
cursor persists inside the Utilities submenu between opens; a Time-Functions detour once broke the
next warp, so re-enter fresh.

Navigate by Down-count + A. **Indices verified against `src/debug.c` on this build:**

**Root:** `Utilities…(0)`, `PC/Bag…(1)`, `Party…(2)`, `Give X…(3)`, `Player…(4)`, `Scripts…(5)`,
`Trainers…(6)`, `Flags & Vars…(7)`, `Sound…(8)`, `ROM Info…(9)`, `Cancel(10)`

**Utilities:** `Fly to map…(0)`, `Warp to map warp…(1)`, `Set weather…(2)`, `Font Test…(3)`,
`Time Functions…(4)`, `Watch credits…(5)`, `Cheat start(6)`, `Berry Functions…(7)`,
`EWRAM Counters…(8)`, `Follower NPC…(9)`, `Wally Tutorial(10)`, `Steven Multi(11)`

**Party:** `Move Relearner(0)`, `Hatch an Egg(1)`, `Heal party(2)`, `Edit Pokemon(3)`, `Check EVs(4)`,
`Check IVs(5)`, `Give Pokerus(6)`, `Clear Pokerus(7)`, `Clear Party(8)`, `Set Party(9)`,
`Start Debug Battle(10)`

**Give X:** `Give item XYZ…(0)`, `Pokémon (Basic)(1)`, `Pokémon (Complex)(2)`, `Give Egg(3)`,
`Give Decoration…(4)`, `Max Money(5)`, `Max Coins(6)`, `Max Battle Points(7)`, `Daycare Egg(8)`

**Trainers:** the static array has 9 entries, but a **fresh open** dynamically filters to 7 rows:
`Choose trainer from map(0)`, `Trainer 1(1)`, `Trainer 2(2)`, `Partner(3)`, `Double Battle(4)`,
`Try Battle(5)`, `Recharge VS Seeker(6)`. The hidden `Matches` / `Rematch Ready` rows draw only once
a real fight is armed (e.g. via `Choose trainer from map`), which shifts `Try Battle` and
`Recharge VS Seeker` down.

**Flags & Vars:** `Set Flag XYZ…(0)`, `Set Var XYZ…(1)`, `Pokédex Flags All(2)`,
`Pokédex Flags Reset(3)`, then fourteen `Toggle …` entries.

### Warp targets: the map constant is `(num | group << 8)`

`MAP_GROUP(m) = m >> 8` — the **HIGH** byte is the group, the low byte the map num
(`MAP_REGION_HUB_2F = (1 | (100 << 8))` → group 100, num 1). The warp spinners are entered
**(group, num, warp)** in that order. Misreading the constant warps somewhere plausible-looking:
aiming at "Oldale PC 2F (3, 2)" with the bytes swapped landed in **Dewford's** PC 2F, which also
exists — always assert `grp()`/`mapn()` after a warp (`warpTo` does).

### Do NOT touch the Encounter-OFF / Trainer-See-OFF toggles

They raise `"Please define a usable flag in: include/config/overworld.h!"` (no
`OW_FLAG_NO_ENCOUNTER` configured) and the error msgbox **desyncs all following menu input** — the
next menu open lands on top of it and your D-pad walks the player. Collision-OFF is likely the same.
Pre-existing debug limitation, not a game bug.

### Spinners — two different mechanics

**Flag editor (`Set Flag XYZ…`) — step spinner, opens at Flag 1, no floor.** The `←+1→` indicator is
the *step*. Right/Left change the step (1→10→100→1000); Up/Down **add/subtract the step**. To land on
flag **N, add (N − 1)** decomposed by digit. Using the target's own digits instead of `target-1`
lands you off by one — that silently set the Route-118 flag instead of the Radio-Tower one in a real
run. **Screenshot before pressing A**: the editor shows `Flag / hex / TRUE-FALSE` live, so the shot
proves which flag you toggled.

**`F.spin(h, t, o)` — floor-then-build, and it is NOT `100h + 10t + o`.** It floors the digit with six
Downs and builds back up, and `Debug_HandleInput_Numeric` clamps at `min`. The warp spinners pass
`min = 0`, but the **item-id field passes `min = 1` and starts at 1** (`src/debug.c:2698`, `:2667`),
so it yields `1 + 100h + 10t + o`. `ITEM_SS_TICKET` (727) needs `spin(7, 2, 6)`; `spin(7, 2, 7)`
silently hands over item 728. Level fields clamp at max (asking for 100 is safe); give-item qty
defaults to 1.

### Warps desync sometimes — make them self-verifying

A warp immediately after Give-Pokémon / Clear-Party can desync (the menu closes early and the D-pad
walks the player). `F.warpTo` confirms arrival and retries. Flush debug state before the first warp
by opening the menu once and B-ing out.

R+Start opens nothing during a step, a Surf mount or anything else that holds the field controls.
`F.warpTo` waits up to 2,400 frames for a standing player with unlocked controls, and types the
spinner keys only once the debug menu's input task (`DebugTask_HandleMenuInput_General`) is live.
Before that check, a missed R+Start sent the spinner's D-pad keys to the player, who walked off and
started a Surf prompt that swallowed the next attempt too (`OweSurfLedgeFuzz`, seed 31337). While it
waits it presses B every 10 frames, which pages a scene's messages (the first Frontier visit in
`ArtisanCaveDeparture`) without answering a Yes/No with YES; the spinner's A presses used to do that
by accident. A warp that has to wait logs `WARP <tag> waited N frames`.

### Flags/vars you cannot set from the editor

The editor's cap is `FLAGS_COUNT - 1` = **`0x102F`** (`include/constants/flags.h:4187`).

- **Kanto trainer defeat flags** (`FLAG_KANTO_TRAINER_BASE`, `0x6400`+, 640 slots) and the **Johto
  bank** (`0x6000`+) live in SaveBlock3 and are far above that cap. You cannot inject a Kanto or
  Johto gym win from the editor — use **Trainers… → Try Battle** (same difficulty-driven party path).
- **Region vars** (`VAR_JOHTO_BASE 0xA080`+) live in `SaveBlock3.regionVars[]`, not the normal
  `0x4000` space — treat editor access to them as unproven and write them through RAM instead.

---

## 7. Menus and UI

**START opens the graphical wheel** (`src/unbound_start_menu.c`), not the classic list. Navigate with
D-pad Right/Left; A activates. **SELECT is icon-REORDER mode, not navigation.** Icon order is the
player's saved order (`SaveBlock3.usmSaved`) and therefore **profile-specific** — never hardcode it.
Read it from RAM, or `Left×8..12` to pin to slot 0 and count Rights from there.

> A script that assumed one profile's 7-icon order landed on **SAVE** on a 5-icon smoke-test profile
> and saved the game. Read the order.

**Bag** opens on Items; pockets wrap, so **one Left = Key Items** (Items/Balls/TMs/Berries/Key). New
key items append at the pocket end. An item slot is `{u16 id, u16 quantity}` and **only the quantity
is XORed** against `SaveBlock2.encryptionKey` (`BagPocket_GetSlotDataGeneric`, `src/item.c`) — the
id is plaintext, so a RAM read compares against the same value `checkitem` does.

**Party action menu** is built dynamically (`SetPartyMonFieldSelectionActions` in
`src/swsh_party_menu.c`, the only party menu since #636 deleted the classic `party_menu.c`).
Row count depends on the mon's field moves, so **FOLLOW is not at a
fixed index**. Screenshot the action list before selecting.

### Script multichoice: navigate by READING THE CURSOR

A Down pressed before the multichoice has drawn is **silently eaten** and the whole flow slides one
row — three Battle Net runs mis-selected a neighbouring mode this way, and generous settles did not
fix it. `menu.c`'s static `sMenu` backs script `multichoice` and yes/no boxes; `symbols.lua` carries
its address and `maxCursorPos` offset, and `F.mcur` / `F.menuLive` / `F.pick` wrap it.

Two things that make `sMenu` bite:

- **It is a static that KEEPS the last menu's fields.** Open the same board twice with only
  ListMenu traffic in between and the second wait returns true on its first probe, against the
  *first* pass's `maxCursorPos`. Zero `cursorPos` and `maxCursorPos` before re-waiting.
- **`menuLive()`/`pick()` press Down to probe**, which is unusable on a `message` + `waitmessage` +
  `multichoice` board (the probe lands mid-typewriter and the A press behind it selects row 0), and
  unusable on menus whose input handler **clamps** instead of wrapping (`Menu_ProcessInputNoWrap`) —
  a cursor driven past row 0 there can never come back.

---

## 8. Battles

Read the battle state instead of trusting the screen — `F.battleFlags()`, `F.battlers()`,
`F.outcome()` wrap `gBattleTypeFlags`, `gBattlersCount`, `gBattleOutcome`.

A forced switch after a faint refuses B and opens on the fainted Pokemon, so a fixed key cycle can
stay on it, and Down alone strands once its Send Out box is open. Drive the party screen with
`local partyKey = F.forcedSwitchKeys()` and press what `partyKey()` returns each poll.

A genuine solo player-vs-two-trainers double is `gBattleTypeFlags == 0x800D`
(`DOUBLE|TWO_OPPONENTS|TRAINER`), `gBattlersCount == 4`, **PARTNER bit (`0x400000`) clear**.

- **Wait for battle init before reading**: poll until `gBattlersCount > 0`, or you sample a
  half-initialised state and report a false failure. `gBattlersCount` is still 0 on the frame the
  overworld callback drops.
- **There is no `BATTLE_TYPE_WILD` bit.** A wild single battle is exactly `BATTLE_TYPE_IS_MASTER`,
  so `flags == 0` is not the test.
- **Assert `gBattleOutcome == 1` for a win.** "The battle ended" is not a verdict — a simultaneous
  KO gives a DRAW (`3`) and the game correctly pays nothing for it.

### Blind A-spam cannot reliably win

- A stray directional press drifts the battle menu FIGHT→POKéMON and strands `CB2` in a submenu.
  Use a **pure-A driver with no directional presses**.
- **Teams with Wobbuffet (Counter/Mirror Coat) stall pure-A indefinitely** — no attacking moves, so
  neither side faints and the run burns to the frame cap. A Lv100 sweeper is not sufficient; one such
  fight was won only by PP exhaustion.
- Down + A pressed during send-out text is silently eaten, so a "party menu" you think you opened may
  still be `Go! Buffie!`. Prove a menu open by watching `gMain.callback2` move and come back.

**Prefer deterministic proof over winning the fight.** To verify a defeat's *consequences*
(despawn/persistence), set the relevant hide flag via the flag editor and reload the map:

```
pre: trio present -> set FLAG_HIDE_* -> warp out+back: 0 -> warp out+back again: 0
```

That proves the exact `setflag` → hide → persist mechanic the victory path triggers, with no RNG.

**There are no level caps.** The Hard Mode bundle was retired in #387: the intro no longer asks,
`GetCurrentLevelCap()` (`src/caps.c`) returns `MAX_LEVEL`, and the old save bit is ignored. The only
difficulty left is `VAR_DIFFICULTY`, which turns HARD per region once that region's champion flag
is set (`SyncDifficultyForRegion`, `src/region_switch.c`) and picks the `Difficulty: Hard` parties.
`johto-playthrough/hard_tier_battles.lua` fights all of them.

Also: **the Frontier rejects duplicate species** — registering 3 identical mons silently self-cancels
registration. Give 3 **distinct** species.

---

## 9. NPCs and followers

**Wandering NPCs need live-position chasing.** Read the target's object-event coords each step and
close in, then face + A. Fixed-target nav misses them.

**A following Pokémon steals your A-press.** With a follower out, A can pet it ("*X is suddenly
playful*") instead of talking to your target. Combined with a wandering NPC this makes blind
interaction unreliable. Remove the follower or approach from a side it isn't on.

**`active` is not `visible`.** `ScrCmd_applymovement` pockets the follower for the duration of a
scripted walk, and a pocketed follower stays *active* in `gObjectEvents` parked on its last tile. An
active-only check reads it as still on the map and reports a phantom desync that grows as the player
walks away. Read `invisible` (`ObjectEvent.flags1` bit 5).

A follower given by the debug party also carries `OBJ_EVENT_MON`, so exclude it by local id (**254**)
when scanning for map-placed overworld Pokémon.

---

## 10. Evidence

`F.shot(name)` screenshots and names the file `<Suite>_NN_<name>.png`, so a **shorter rerun does not
overwrite a longer previous run's shots**. That cuts both ways: stale screenshots from a killed run
survive and mislead — a blue-screen shot from an aborted run was misread as a fresh failure this way.
Clear `_pwtest/` between runs, or check the log's shot list for what this run actually wrote.

A campaign beat often ends on the frame a warp lands, mid fade-in. `play.lua` therefore takes each beat's
screenshot on a savestate branch once `gPaletteFade` is idle and palette RAM has held still for 8 frames
(at most 120), then rewinds, so the run's own frames are unchanged. Stillness alone misses slow fades: a
delay-8 `FadeScreen` (the white fade-in after Sootopolis's Rayquaza scene) holds each step for 18 frames. The log says `shot <beat> waited N frames` when it had to wait. Any
other `F.shot` is raw: a dark or washed-out frame there is a fade, not a palette bug.

`F.objdump()` dumps live object events to prove spawn/despawn. `OBJECT_EVENTS_COUNT = 16` including
the player **and** an active follower → ~14 map objects usable, and the spawn window is ~20 wide ×
17 tall, so on a dense map objects can silently fail to spawn. Walking the map and dumping counts is
how you catch it.

### Crash screens are readable — and the colour lies

`F.crashScreen()` decodes the assert screen straight out of VRAM and returns
`"FILE.C:LINE: MESSAGE"`; `F.reportCrash(tag)` logs it, screenshots it, and returns true so a walk
loop can `if F.reportCrash("step"..i) then break end`. Verified end to end against a planted
`fatalf`, and against `INCLUDE/MOVE.H:232: INVALID MOVE: 2580`: asserts in headers
(`SanitizeMoveId`, `SanitizeSpeciesId`) name a `.H` file, and the decoder matches both. **Never
key off the blue/red palette** — by the time anything reads `BG_PLTT` it holds the interrupted
scene's colours, not the mode colour.

> **`gMain.callback2` is not an assert-screen detector.** `AssertfCrashScreen`
> (`src/assertf.c`) sets `REG_IME = 0` and busy-loops on `REG_VCOUNT` waiting for START *inside*
> `CB2_Overworld`'s own call stack, so `F.ow()` still reads `CB2_Overworld` with the crash screen up.
> What stops is the main loop — interrupts off means `VBlankIntr` never runs and
> `gMain.vblankCounter1` **freezes**. Sample that. And do not press Start during a segment that
> might crash: the screen is resumable and Start dismisses it.
>
> `assertf` compiles to `(void)0` under `#if RELEASE` (`include/assertf.h`), and `RELEASE` is set
> only by `make release` / `tidyrelease`. These checks discriminate against `make modern` builds —
> against a true RELEASE build the assert is absent and the check goes green vacuously.

---

## 11. Checklist before reporting a result

1. Did the run load the **build you intended**? The runner prints `md5 :` and the guard aborts on a
   mismatch — but check the line.
2. Are you reading `symbols.lua` rather than a pasted address?
3. Did you assert on **RAM**, not on a screenshot you eyeballed? A wrong metatile still draws
   *something*; a screenshot assert passes on a broken build.
4. Are the screenshots you're reading from **this run** (not a stale leftover)?
5. Is the "failure" actually a **harness** failure — nav stuck, pure-A stall, wrong flag,
   `warpTo` no-op, `sMenu` holding the last menu's fields? Prove the mechanic deterministically
   before blaming the game.
6. Did you prove the check **discriminates**? Stash the fix, rebuild, and confirm the suite goes red.
   One suite scored a full 17/17 against the unfixed ROM.
