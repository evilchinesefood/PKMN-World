# Johto playthrough — fresh save to the Hall of Fame

> **Note.** The run output this page cites (logs, screenshots and review pages) was removed from the repository in November 2026. It is still in git history before that removal. The results below are the record.

A continuous Johto campaign played by controller input under the patched `mgba-headless`, from
the new-game hub to the Hall of Fame. Earlier Johto work (the `johto-progression` folder, removed on 2026-11-16) played the
opening naturally and then warped into each later scene with its prerequisites set by hand.
This harness plays every story beat in order on one save. Each beat starts from the state the
previous beat left: Elm's lab, the Farfetch'd chase, the Radio Tower quiz, the Ecruteak Gym
pits, the Lighthouse floors, Chuck's boulders, the Rocket Hideout passwords and Murkrow, Pryce's
ice, the Underground switches, and the rest.

## Run it

```sh
make modern -j8
python3 test/overworld/johto-playthrough/run.py                  # the whole campaign
python3 test/overworld/johto-playthrough/run.py --from pryce --resume-dir /path/to/prior/case
python3 test/overworld/johto-playthrough/run.py --suite kurt_fast_ball.lua
python3 test/overworld/johto-playthrough/run.py --suite TakeWarp.lua
python3 test/overworld/johto-playthrough/run.py --suite RouteExitTie.lua
python3 test/overworld/johto-playthrough/run.py --suite MessageText.lua
python3 test/overworld/johto-playthrough/run.py --suite BattleMoveCursor.lua
python3 test/overworld/johto-playthrough/run.py --suite hard_tier_battles.lua --timeout 7000
```

`MessageText.lua` checks the text read by the runner. It reads Bruno’s and Agatha’s introductions
from the ROM, checks button and symbol names, and verifies that music, color and speaker
parameters stay out of the dialogue. It also checks that English trainer abbreviations,
Pokéblock labels and shop spacing use the correct font when a message switches languages.

`BattleMoveCursor.lua` gives Geodude three moves and starts a wild battle. The driver
crosses between Rock Polish and Defense Curl in both directions. The test checks the
cursor before each selection and the move the game used on the previous turn.

`RouteExitTie.lua` checks two equally short crossings from Route 120 to Route 121. The planner
must choose the same entry tile in either iteration order and still use the other crossing
when the first is blocked.

`TakeWarp.lua` tests how the playthrough detects an exit. The closed shutters in Goldenrod
Underground block the route to Storage, so the runner must report that it stayed in the room.
It can still walk back to the tunnel. A teleport pad in Saffron Gym tests a successful warp
within the same map. A ladder on Johto Victory Road changes floors during the delay before
a retry. The runner must stop at the landing without seeking the upstairs tile again.
In Dewford, the test checks that a temporary obstruction in the Pokémon Center cannot
block a path at the same coordinates inside the Gym.

`hard_tier_battles.lua` fights all 42 trainers that have a `Difficulty: Hard` party (every gym
leader, both Elite Fours, Wallace, Steven and the Kanto champion rematch) on the HARD tier, with
the three champion flags set and a Lv100 debug team of six. Each battle must start as a single (a
double for Tate & Liza), end in a win or a whiteout with control back, show a foe above that
trainer's NORMAL party level, and leave `VAR_DIFFICULTY` on HARD. It takes about six minutes.

The same runner plays Kanto, Hoenn and the three-region world campaign with
`--campaign kanto|hoenn|world`.
For Johto, `--starter 0` (the default) chooses Chikorita, `--starter 1` chooses Cyndaquil
and `--starter 2` chooses Totodile. The runner checks Elm's choice in both natural and assisted runs.
Use `--rom` and `--elf` for an explicit matching build, plus `--symbols` for its generated
symbols. `--nm`, `--arm-cc`, and `--cc` select tools; ARM offset probes retain the game's ABI.
Inherited `PW_*` settings are ignored. Select every variation through the CLI.
The Lua files still read `PW_*` variables, but `run.py` removes the inherited ones and sets its
own from the flags. For example, `--natural-attempts 30` becomes `PW_NATURAL_ATTEMPTS=30`.

The Full verification profile invokes these fresh, retry-free cases:

```sh
python3 test/overworld/johto-playthrough/run.py --campaign kanto --to rival_lab --lose rival_lab:trainer --no-retry
python3 test/overworld/johto-playthrough/run.py --campaign johto --to rival_and_police --lose rival_and_police:trainer --no-retry
python3 test/overworld/johto-playthrough/run.py --campaign hoenn --to route103 --lose route103:trainer --no-retry
```

Each requires an observed player-loss battle outcome, preserved active campaign and region,
scenario-specific recovery, completed replay or scripted continuation, and the requested stop.
Kanto's lab loss continues its script; Johto and Hoenn recover and replay unfinished rival beats.
A misspelled or unreachable loss/stop fails. `--no-retry` disables checkpoint and random-encounter
retries. These runs use the debug party and may use logged debug warps to return after a loss.

`run.py` regenerates symbols, constants, struct offsets and map ids from the ELF being tested
(`export.py`), then runs `play.lua`. Every invocation creates a unique case directory beneath `--out`
(default `_pwtest/johto-play/`). Each beat writes a checkpoint there. Resume with `--from`
and `--resume-dir` naming that previous case directory; new evidence stays separate. The evidence run is the one without `--from`.

## How it plays

- `nav.lua` reads the live map and presses buttons. It reads collision, elevation, metatile
  behaviour, objects, warps, connections and coord triggers. It does breadth-first pathfinding
  that models ledges, ice slides, surfing, waterfalls, directional walls and unspawned objects.
  It routes across maps from the ROM's map headers, and handles internal warps such as holes
  and floor-to-floor arrows. It advances dialogue, answers Yes/No and multichoice prompts by
  reading the message text, and drives battles through the battle controller.
- `beats.lua` lists the story beats, each with a completion predicate on the story vars and
  flags it is meant to write. A beat fails when its predicate is false.
- Battles are fought for real. Wild battles started by a script (Sudowoodo, the red Gyarados,
  the Electrodes, Ho-Oh) are fought; random encounters are fled.

### Concessions (what is not natural play)

- **Party.** A Lv100 Mewtwo and Rayquaza are added through the debug Give menu on arrival in
  Johto. Their met level is then lowered to 5 so Gen 8+ obedience lets them act. The menu's
  numeric field is written directly, not dialled in. The chosen starter, the Togepi
  Egg and every gift are still received normally. Rayquaza and Chikorita are the Surf/Strength/
  Waterfall/Fly and Cut learners the field moves require.
- **Healing.** HP and PP are restored with the debug menu's Heal Party after each trainer
  battle, instead of walking to a Pokémon Center.
- Everything else is walking, talking and battling through the game's own scripts.

## Losing on purpose

`--lose beat[:kind],...` loses the first matching battle of each named beat, checks the player ends
up in control in the right region with the party healed, then plays the beat again. `kind` is
`trainer` (default), `wild`, `any`, or a `TRAINER_` constant to single out one opponent. The faint
is forced: the party is fainted behind the lead, which drops to 1 HP knowing only Growl. Everything
after the faint is the game's own code. `kind` can also be a `SPECIES_` constant for one wild
Pokémon. A beat can pass a fourth argument with `check` (the story state a loss should leave),
`replayFrom` (restart from an earlier beat, for league rooms and Kanto's Victory Road, whose
boulders reset on a whiteout) or `replay` (what is left to do).
Otherwise the replay walks back, using the debug warp where the planner has no route. In partner
battles both sides go down. `evidence/early-losses.log` holds the early losses of all three regions
and `evidence/unusual-losses.log` holds the league, partner, double and scripted ones.

A beat can cross its grass without a random encounter, so a `wild` or `SPECIES_` loss that finds no
battle reloads the previous beat's checkpoint and tries again some frames later, up to three times.
The party the player should get back is the larger of the count at the start of the beat and the
count when the battle was thrown: Birch's rescue starts with no party, and a tag battle shrinks the
party while it runs. Early-loss specs that pass: `mr_pokemon:wild` in Johto (Elm's errand has no
grass) and `rescue_birch:any,route103:trainer,petalburg:wild,woods:trainer,roxanne:TRAINER_ROXANNE_1`
in Hoenn.

After Falkner, `--detour goldenrod --to detour_goldenrod` checks that Standard arrival
still leads to New Bark before Ilex Forest. The run picks up the Egg in Violet City, clears
the Route 32 gate and reaches Azalea. For this detour the Azalea checkpoint is named
`detour_goldenrod`.

## Excursions

`--detour <event>:<exit>[:<region>]` leaves a story event part way through, crosses to another
region, comes back by the home gate (and Fly where the event names a city), then lets the
campaign's own beats finish the event. `excursion.lua` holds the exits and each region's
`beats.lua` lists its events at the bottom. Run one from the checkpoint before the event, with
`--to` on the beat after it:

```sh
python3 test/overworld/johto-playthrough/run.py --campaign kanto --from card_key --to sabrina \
  --resume-dir <case>/evidence --detour silph:hubbag --no-retry
```

Exits are `hubsel` and `hubbag` (the Hub Pass by SELECT or from the Bag; the way back uses the
other), `rope`, `dig` and `teleport` (then the Hub Pass), and `stay`, which only runs the event's
refusal check. Dig and Teleport give a Lv30 Diglett or Abra first. Each detour checks that the same
team comes back in order, money is unchanged, and the event's key items are kept. If the map
disallows Dig or Teleport, the runner checks the refusal message, closes it and verifies control
on the same map. A refused Escape Rope must also stay in the Bag. If Dig or an Escape Rope leads
underwater, the runner checks that the Hub Pass refuses there and surfaces before using it again.

Events: Kanto `ss_anne` (before the captain), `ss_anne2` (after him, ship still in), `hideout`,
`tower`, `silph`; Johto `slowpoke_well`, `radio1` (before Petrel), `radio2` (before Archer),
`rocket_base`; Hoenn `weather`, `chimney`, `magma`, `aqua`, `pyre`, `space`, `underwater` (exit
`stay`: the Hub Pass refuses underwater), `seafloor`, `sootopolis` (before Steven), `sootopolis2`
(after his walk to the cave). Where the planner can't follow the way back (the Route 112 cable car,
the stairs to the Cave of Origin), the event's `check` does it with plain input.

## Result (October 31, 2026)

One uninterrupted run, from a fresh hub save to the Johto Hall of Fame, on ROM
`6434B3C6074481A1E07D50CB64FC2193` (branch `fix/johto-full-playthrough`, all fixes below applied):

- **83/83 checks:** the fresh-save check and all 82 beats. No beat retried, no state edited
  beyond the two concessions above.
- **Play:** 9,718 steps, 139 trainer battles, 118 wild encounters. Every gym leader, the Elite
  Four and Lance were beaten, plus Ho-Oh at Tin Tower (GOLD at Baoba's prompt). The game ends at
  home in New Bark with `FLAG_JOHTO_CHAMPION` and `FLAG_SYS_GAME_CLEAR` set.
- **Evidence:** `evidence/final-run-beats.log` has each beat,
  checkpoint, trainer battle and the final totals, and there are screenshots from the run.

On the same ROM, `test/overworld/run-all.sh` is 54/54 green. The #357 runners also passed then, 7/7 and 12/12.
They lived in the `johto-progression` folder, removed on 2026-11-16.

## Post-game

`--postgame` keeps playing past the Hall of Fame, with beats from `postgame.lua`. Without the
flag the campaign is unchanged. The beats play on from the champion save: all eight gym rematches
on the HARD tier (shards, one stone per leader, a second rematch paying no second stone), the
Hall of Fame respawns, Mt. Silver and Red (the first win plays the Hall of Fame, the rematch does not),
Route 25's Suicune, the Route 47 tower, and two more Elite Four runs.

Additional concessions, each logged by the beat that uses it: Master Balls are placed first in the
balls pocket for the catches, Route 25 is reached by debug warp, and the roaming beasts are moved to
the player's map so a hunt finishes. `VAR_AZALEA_TOWN_STATE` is set to 8 for the Celebi chain, because
the Unown puzzle is a screen the harness cannot drive. Everything after that value is played.

One uninterrupted run from a fresh hub save on ROM `E5F8155004D0811C1F0EE160B90F784D` passed 125/125
checks in 23,449 steps, with 1 retry (`pg_second_to_league`). The retry reloads a checkpoint, which
also clears the planner's remembered maps. `evidence/postgame-final-run.log`
has each beat.

## Natural difficulty (`--natural`)

`--natural` plays a region with a team caught in that region instead of the debug pair. The
hooks in `nav.lua` do nothing without it, so default campaigns are unchanged. `natural.lua` holds
the behaviour and `natural_regions.lua` holds each region's gyms, ace levels, grind allowances and
catches.

```sh
python3 test/overworld/johto-playthrough/run.py --out _pwtest/nat/johto --natural
python3 test/overworld/johto-playthrough/run.py --campaign kanto --out _pwtest/nat/kanto --natural --starter 1
python3 test/overworld/johto-playthrough/run.py --campaign hoenn --out _pwtest/nat/hoenn --natural
```

The mode sets Exp. Share on and Hard Mode off by writing the save, and Exp stays at 1x. It:

- scores moves from `gMovesInfo` and `gTypeEffectivenessTable`, checked against known moves at startup
- switches when the active Pokemon has no move that can hurt the foe
- heals at Centers, on the way between maps and before each beat when the team is hurt, and in
  full before a beat listed in `provision` (one that enters a stretch with no way back to a Center)
- buys Potions at Marts and uses them in battle and, where no Center is reachable, from the Bag;
  the runner also buys Full Restores and Revives at the three League counters in `shopMaps`
  (both Indigo Plateau lobbies and the League side of Ever Grande)
- uses available healing items between Elite Four opponents when replaying the League after a loss
- keeps up to three Potions while travelling solo in Hoenn so the runner can still buy Balls for
  the Route 101 catch. It can buy a single Ball with 600 on hand and keep 400 in reserve. If all Balls
  miss during a required catch, it can make one more trip to heal and buy supplies within the
  original step budget
- upgrades the weakest move, keeping a different attack type when a fourth move of the same
  type would leave the lead helpless against an immunity
- tries to flee random training encounters if the active Pokémon has no usable attack, fighting
  after two failed attempts. Scripted battles, trainers and targeted catches still take priority
- treats a whiteout as a loss: it grinds in grass and plays the beat again, up to six retries
  (`--natural-attempts` changes that)

Teams are Chikorita, Mareep, Wooper (Johto); Squirtle, Rattata, Geodude (Kanto); Torchic, Mudkip,
Electrike (Hoenn). A Togepi Egg and gift Pokemon stay in the party but are not counted as team.

After beating Brawly, the runner can go straight from the nurse to Mr. Briney without
returning to the Gym. On a Route 110 loss that sends the team back to Dewford, it sails
and visits the Slateport nurse to set a mainland return point. A loss on Mt. Chimney
repeats the trip through Fiery Path and the cable car ride. These two journeys need
scripted transport that the walking planner cannot find.

In Johto, the runner trains on Route 30 after losing to the rival in Cherrygrove.
Heading east toward Route 29 would start the rematch before reaching grass. The
Center search includes `CianwoodPokecenter` so the runner can heal on the island before Chuck.

In Hoenn, the runner waits until it has pushed the Magma Hideout boulders and left the
hideout before looking for a Center. On the north side of Ever Grande it uses the League
nurse. Extra training from the League lobby takes place just inside Victory Road's north
entrance so the team can return without crossing the Strength puzzle again.

### Results (November 10, 2026, ROM `7EF02FB9B011CAE8E9801644F288C75D`)

Logs are `evidence/natural-johto.log`, `natural-kanto.log` and `natural-hoenn.log`. Limits are the
plan's: enter at ace minus 3, win in 2 attempts, at most 1,000 grind steps (2,000 at Koga, Tate and
Liza, and the Champion). The team level is average (min to max), and attempts include losses to the
trainers on the way to the leader.

| Region | Reached | Whiteouts | Steps (baseline) | Potions used | Debug warps |
| --- | --- | --- | --- | --- | --- |
| Johto | Hall of Fame, 84/84 in one fresh run | 13 | 26,668 (9,718) | 96 | 0 |
| Kanto | Hall of Fame and home | 42 | 40,942 (8,857) | 41 | 0 |
| Hoenn | Hall of Fame and home | 24 | 27,113 (11,132) | 117 | 1 |

Debug heals were 0 in all three. Kanto and Hoenn are fresh runs to a League checkpoint, continued on
the same ROM after a harness-only fix (the battle time limit, the Victory Road replay and corridor)
and with `PW_NATURAL_ATTEMPTS=30`, because the default of six retries ran out. That setting is now
the `--natural-attempts 30` flag. Each of those two logs holds both parts in one file. The fresh run
comes first. The continuation follows a `# continued from the ... checkpoint` line: `to_league` for
Kanto and `to_victory_road` for Hoenn. Whiteouts, Potions and debug warps in the table are the last
`NAT-TOTAL` line of each log. The step totals for Kanto and Hoenn are not printed in the logs. The
logs give steps for each part only: 20,284 then 23,548 for Kanto, and 22,189 then 6,336 for Hoenn.
Each fresh part includes the steps between the checkpoint and the stop. Most of Kanto's
whiteouts were in the League: 13 at Bruno, 23 at Agatha and 3 at the Champion, grinding from level 52
to 79. Hoenn lost 9 times to the Champion.

| Johto gym | Level | Ace | Attempts | Grind |
| --- | --- | --- | --- | --- |
| Falkner | 10 (9-11) | 11 | 1 | 0 |
| Bugsy | 18 (17-20) | 16 | 1 | 0 |
| Whitney | 20 (19-21) | 21 | 1 | 0 |
| Morty | 25 (24-26) | 25 | 3 | 357 |
| Chuck | 33 (33-34) | 31 | 1 | 0 |
| Jasmine | 35 (35-36) | 36 | 5 | 2,354 |
| Pryce | 48 (47-49) | 38 | 1 | 0 |
| Clair | 56 (55-57) | 45 | 1 | 0 |
| League gate (Champion ace) | 64 (63-65) | 56 | 1 | 0 |

| Kanto gym | Level | Ace | Attempts | Grind |
| --- | --- | --- | --- | --- |
| Brock | 11 (10-12) | 14 | 1 | 237 |
| Misty | 19 (18-22) | 21 | 1 | 0 |
| Surge | 23 (21-25) | 24 | 1 | 0 |
| Erika | 34 (33-35) | 29 | 3 | 892 |
| Koga | 40 (39-41) | 43 | 1 | 154 |
| Sabrina | 41 (35-46) | 43 | 1 | 0 |
| Blaine | 44 (38-48) | 47 | 1 | 115 |
| Giovanni | 47 (41-51) | 50 | 1 | 683 |
| League gate (Champion ace) | 52 (48-57) | 63 | 1 | 319 |

| Hoenn gym | Level | Ace | Attempts | Grind |
| --- | --- | --- | --- | --- |
| Roxanne | 12 (11-13) | 15 | 3 | 537 |
| Brawly | 17 (17-17) | 19 | 2 | 0 |
| Wattson | 21 (17-23) | 24 | 1 | 199 |
| Flannery | 27 (23-29) | 29 | 1 | 0 |
| Norman | 28 (25-30) | 31 | 3 | 3,000 |
| Winona | 35 (32-37) | 33 | 1 | 0 |
| Tate and Liza | 41 (38-44) | 42 | 2 | 43 |
| Juan | 46 (43-49) | 46 | 2 | 0 |
| League gate (Champion ace) | 51 (49-54) | 58 | 1 | 0 |

The bot only attacks, switches on immunity and drinks Potions, so a person will do better. Treat
the numbers as an upper bound.

### Game bug found

A text printer still linked when the heap reset hung the return to the field at `src/malloc.c:97`.
The fix is in `src/load_save.c`; `text_printer_heap.lua` scores 4/5 without it and 5/5 with it.

### Confirmation (November 11, 2026, ROM `53D7AD96A8C2511110EA20F5E8EA0A96`)

Every campaign, variant and loss ran again on merged master: 46 full or partial runs, 23 checkpoint
losses and `test/overworld/run-all.sh`. With the fixes below, all passed with 0 retries and the
sweep was 55/55. No new game bug turned up. Everything that failed or retried along the way was the
harness:

- A loss check expected the party size at the throw, so tag battles and Birch's rescue looked wrong.
  It now takes the larger of the beat-start and throw counts.
- A `wild` or `SPECIES_` loss could cross its grass with no encounter. It now retries from the
  previous checkpoint, up to three times.
- The catching gate counted ball slots, not balls, and natural mode now buys balls when it runs low.
- A field potion left the Start menu open, which blocked the Silph Scope beat.
- `catch_cut_user` could catch a second Rattata on a retry.
- Hoenn's post-game rematches started with the lead low on PP. A retry's heal had hidden this.
- A double battle on Victory Road could pick the partner's slot forever. Send-outs now skip both
  battlers' members and give up on a slot the game refuses twice.
- Natural Kanto now buys Full Restores and Revives at the Plateau lobby, revives in the field, and
  aims Potions at the right menu slot.
- Natural Kanto walked into Victory Road at half HP with four Potions and whited out on 3F. The walk
  back found the boulders reset. It now heals in full and restocks before `to_victory_road`, and a
  loss inside replays from the entrance.

| Natural run | Checks | Steps | Whiteouts | Potions | Debug warps |
| --- | --- | --- | --- | --- | --- |
| Johto | 84/84 | 24,518 | 17 | 187 | 1 |
| Kanto | 57/57 | 30,931 | 25 | 148 | 0 |
| Hoenn | 86/86 | 25,328 | 25 | 157 | 1 |

## Bugs found and fixed

Each one was found in play, confirmed against the source, fixed, and re-played.

1. **Cianwood was a one-way trip.** Route 40's water-arrow row warps the player to Route 41
   (37..45,12). Nothing led back. Route 41 row 11 and Route 40 row 61 were ocean tiles with the
   collision bit set, an invisible wall on both sides of the strait. The return warps on Route 41
   sit on plain ocean, which never fires a warp. Fly unlocks only at Jasmine's badge, and Jasmine
   needs the Secret Potion from Cianwood. Any player without Teleport who sailed to Cianwood was
   stuck there. Clearing the collision on those 18 open-water cells restores the two-way sea, as
   in GSC/HGSS; the arrow warps still carry players south. `../lua/Route41SeaReturn.lua` covers it.
2. **A Pidgeotto sealed the Ice Path.** Route 44's Ice Path door can be entered only from
   (68,13), and a scenery Pidgeotto that never moves stood on that tile. The only land route to
   Blackthorn, and so to the eighth badge, was shut. It had been moved there when the static
   overworld Pokémon were moved out of walls; its upstream tile is inside the cliff. It now stands
   at (69,13), beside the approach rather than on it. `../lua/IcePathDoor.lua` covers it.
3. **Kurt's Fast Ball could lock the game.** After the Slowpoke Well, Kurt's gift was an ON_FRAME
   script keyed only on the story state. If the POKé BALLS pocket was full (16 ball types and no
   Fast Ball), the gift failed, the state stayed put, and the script fired again on the next
   frame. The player saw "take it", then "The BAG is full", forever, and could never open the
   Bag to make room. A long-time player carrying many ball types could hit it. The gift now runs
   once per entry to the house: a full bag gives control back, and the gift is offered again on
   the next visit. `kurt_fast_ball.lua` covers it.
4. **The Hall of Fame brought back a bird nobody could reach.** The first clear offers the bird the
   player did not pick. On a GOLD save a Tentacruel stayed on (35,86), the only tile below the Lugia
   chamber door, and beating it does not move it. On a SILVER save the sage kept the Tin Tower shut,
   because the Clear Bell never comes. Upstream cleared both at Pewter's Gramps, a scene that was not
   ported, so `JohtoHoF_RespawnLugia` and `JohtoHoF_RespawnHoOh` now do it. `pg_lugia_ko` fails at the
   door without the fix. `../lua/JohtoHofUnchosenBirdReach.lua` is 3/5 without it and 5/5 with it, and
   covers the SILVER branch the campaign does not play.

## Not bugs, recorded so nobody chases them again

- Route 39's pocket (29,40) at night does not trap the player. Derek walks in place on (28,40) once
  he is home, and the night Magnemite stands on the ledge landing (29,42), but a ledge hop never
  checks the landing for objects, so Down hops onto the Magnemite's cell. Pass 22's campaign B
  reached the pocket at night and gave up there because the planner refused that hop.
  `route39_pocket_hop.lua` plays the pocket from a `j_theater_surf` checkpoint (`--resume-dir`).
- Ice Path B3F's ladder to B4F, (14,8), is at elevation 3 with an elevation-4 ledge right below it,
  so it is reached only along row 8 from the ice slide up column 9. The planner once let warp goals
  skip the elevation check and stood on the ledge pushing north forever (`ice_path_ladder.lua`).
- Every rematch Hall of Fame puts Route 36's Sudowoodo back on the road. Upstream does the same, and
  the Squirtbottle clears it again.
- `MtSilver_1F_MoltresRoom` has no `B_OUTCOME_PLAYER_TELEPORTED` guard, unlike the other legendaries,
  but Teleport swaps party members in this build, so the outcome did not come up when it was forced.

- The Radio Tower quiz's question 3 ("KURT … uses apricorns as ingredients?") wants **No**. That
  is wrong by GSC canon, but in this game Kurt says "I make BALLS from BERRIES", and Whitney's line
  after the quiz ("I thought the answer to the third question was surely apricorns!") confirms it.
  An earlier commit on this branch changed the answer to YES on canon grounds; it was reverted.

- The Tin Tower guard sage returns to his template tile on paper, but `ON_TRANSITION` moves him
  aside again with `setobjectxyperm` once the Clear Bell has been shown.
- An ambient Pidgey wanders on the Burned Tower's one-tile-wide steps and can stand in the way
  for a while. It always moves on.
- Overworld wild encounters sometimes leave the script context waiting after
  `InteractWithOverworldWildEncounter` fails to start a battle. The player's controls are
  unlocked, so nothing is stuck.
