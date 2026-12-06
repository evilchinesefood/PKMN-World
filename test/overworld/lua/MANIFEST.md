# Tracked overworld Lua suites

The [canonical case list](../cases.tsv) classifies fresh-game and fixture cases as `required` or `manual`.
`run-all.sh` selects required rows for Full and their marked subset for Smoke. Host validation
rejects missing rows, unclassified new suites, and changes to mandatory fixture mappings. This document describes
coverage; historical assertion counts below are observations, not the current required count.

The suites run under pinned, patched headless mGBA on Linux and macOS. See the
[native verification guide](../mgba/README.md) for setup and explicit Build, Smoke, and Full modes.
[README.md](../README.md) documents boot signals, the debug menu, warp byte order,
and collision checks used by the suites.

## Coverage and shared files

Most cases start a fresh game. Refusal cases use tracked historical saves.
These scenarios are debug-assisted and can modify RAM or use debug travel. They are not a
natural playthrough or complete campaign-balance test.

Smoke selects SmokeBoot, WorldTitle, StoryProgress, and RefuseV13.
StoryProgress reads all three campaign reminders while travelling between Kanto, Johto,
Hoenn, and the hub, then saves, reboots, and Continues. Its companion host checks live in
[story-progress](../story-progress/).

| File | Role |
|---|---|
| `lib.lua` | Shared boot, input, navigation, assertion, screenshot, and verdict helpers. |
| `symbols.lua` | Generated build addresses, ABI offsets, and ROM identity. Never committed. |
| `mgba_shim.lua` | mGBA compatibility entry point. Loads the selected suite and immutable symbols. |

## Run a focused suite or sweep

```sh
make modern -j8
test/overworld/mgba-run.sh test/overworld/lua/SmokeBoot.lua pokemonworld.gba
test/overworld/mgba-run.sh test/overworld/lua/RefuseOldSave.lua pokemonworld.gba test/overworld/lua/fixtures/v13.srm
test/overworld/run-all.sh pokemonworld.gba
```

Use GNU make on macOS, normally `gmake`. The mode command `python3 test/verify.py smoke`
selects GNU make and handles the build/bootstrap automatically.

The focused arguments are `<suite.lua> [rom.gba] [save.srm]`. Explicit `--elf`, `--symbols`,
and `--out` options select build inputs and an output parent. Each invocation creates a unique
run/case directory for logs, screenshots, and sentinels. No command clears sibling evidence.
Missing fixture arguments mean a fresh game; inherited `PW_SAVE` is not a fixture selection.

Both focused and batch runs use the same verdict check. Process exit zero alone is insufficient.
A selected suite must write a fresh PASS with its name, matching ROM hash, and positive equal
passed/total assertion counts. A FAIL, crash, timeout, missing verdict, or bad binding fails.
Missing or corrupt required fixtures fail the sweep. The summary lists selected, passed,
failed, and excluded coverage and the exact input identities.

No runner automatically selects a personal save.

## Explicit controls and input guards

Use `--rtc` to select the console epoch and `--timeout` for a focused wall-clock limit.
The default RTC is `1704110400`, or 2024-01-01 12:00 UTC, advancing with emulated frames.
`MGBA_HEADLESS` selects the emulator executable. Profiles ignore inherited case selectors.
Suite-specific controls use explicit `--env KEY=VALUE` arguments. For example, an owner-save
check can pass `--env PW_EXPECT_GRP=75 --env PW_EXPECT_MAP=6` deliberately.

The runner reconstructs the ROM from the selected ELF with the normal build recipe and
compares it before generating symbols. It then uses immutable copies of the ROM and symbols.
The Lua helper also checks their ROM hash. This rejects an unrelated ELF even if a new symbols
file could otherwise be stamped with the selected ROM's hash.

The emulator receives a disposable `Verify1.gba` with a copied fixture beside it. The name
satisfies the helper's ROM allowlist, and game writes cannot alter the input fixture or a
personal save.

## Never call `bit.*`

Use the native Lua operators — `&`, `|`, `~` (binary XOR and unary NOT), `<<`, `>>`. The BizHawk Lua
host printed a deprecation warning on **every** `bit.band` / `bit.bxor` / `bit.lshift` call: harmless
once, catastrophic inside a per-frame loop. A suite that read one bitfield per frame emitted roughly
60 warnings a second for an hour, filled the console and took the host machine down with it. The
current mGBA host does not even provide `bit`, so a stray call is now a hard error instead. `lib.lua`
is clean; keep it that way.

---

## The suites

| Suite | Needs | What it covers |
|---|---|---|
| [`SmokeBoot.lua`](#smokebootlua) | fresh new game | Harness self-test: symbols + lib load, boot to the hub, party / step / object dump all read correctly. |
| `WorldTitle.lua` | fresh boot, ALL_REGIONS | Native title tiles/maps/palette and layer registers; World wordmark's four-pixel offset; centered PRESS START; scrolling fog and wrap; Start/A, service-chord guard, clear-save cancel, music-end intro loop; SELECT quickstart and its badge disabled. Screenshots at each transition. Release/LTO symbols: `GenLuaSymbols.py pokemonworld-release.elf [nm] --title`, then set `PW_TITLE_SYMBOLS` to that generated file. |
| [`HubIntroTour.lua`](#hubintrotourlua) | fresh new game | The World Transit intro tour — all five reachable paths on one fresh game. |
| [`HubIntroTourFollower.lua`](#hubintrotourfollowerlua) | fresh new game | The same escort with a follower out, at the exact sprite budget. |
| [`EscortStress.lua`](#escortstresslua) | fresh new game | Cherrygrove guide gent, Violet Earl and Pewter gym guide escorts run from every reachable start and mashed through: no freeze, no menu, right final tile, flags landed. |
| [`HubStairsGate.lua`](#hubstairsgatelua) | fresh new game | The champion-gated hub escalator: refusal, admission, and the ride back down. |
| [`HubArrivalWhiteout.lua`](#hubarrivalwhiteoutlua) | fresh new game | Crossing each World Transit hub gate with the whiteout respawn deliberately pointed at another region, then fainting: the cross must re-arm the destination region's own respawn (never the hub, which nothing ever sets), the landing must be that region's player house, and the cutscene must say the player scurried back home rather than to a Pokemon Center. |
| [`DebugParty.lua`](#debugpartylua) | fresh new game | Debug Set/Clear Party writes the party count and spawns the follower. |
| [`VerifyBagLayout.lua`](#verifybaglayoutlua) | fresh new game | The expanded bag + item PC really shipped, and survives a save + core reboot. |
| [`VerifyBedroomPC.lua`](#verifybedroompclua) | fresh new game | All four bedroom PCs, and the table-*pointer* test that distinguishes them. |
| [`VerifyPCScreen.lua`](#verifypcscreenlua) | fresh new game | Building-PC screen animation on the two layouts that were broken. |
| [`OwMonSprites.lua`](#owmonspriteslua) | fresh new game | Map-placed overworld Pokémon carry the `OBJ_EVENT_MON` bit, on seven Johto maps. |
| [`VioletMart.lua`](#violetmartlua) | fresh new game | Violet City's mart clerk stocks both tiers instead of blue-screening. |
| [`MartInBagFourDigits.lua`](#martinbagfourdigitslua) | fresh new game | The mart's "IN BAG:" counter past one stack: 900, 2,200 and 10,990 Potions at the Violet City clerk, showing that the four digit field is reachable (pockets spill a buy across slots) and that a total too large for it prints the engine's '?' marker, not a wrong figure. |
| [`JohtoDayNightWorld.lua`](#johtodaynightworldlua) | fresh new game | The remaining day/night layout swaps, and three NPCs that had never spawned. |
| [`JohtoDayNightLive.lua`](#johtodaynightlivelua) | fresh new game | Johto's day/night world updates with no map reload, both directions, and on Continue. |
| [`NationalParkTiles.lua`](#nationalparktileslua) | fresh new game | Metatile-attribute width: the two arrow warps and the encounter band. |
| [`TinTowerRoof.lua`](#tintowerrooflua) | fresh new game | The Tin Tower roof after the night map's deletion, driven by the real clock. |
| [`UnionCaveLaprasWeekdayClock.lua`](#unioncavelaprasweekdayclocklua) | fresh new game | Union Cave B2F's Friday Lapras gate on Thursday and on Friday, the debug Get-time readout against the day the scripts see, and a console clock standing behind the date the wall clock was set on. |
| [`WeekdaySiblingDayGuess.lua`](#weekdaysiblingdayguesslua) | fresh new game | The Johto weekday siblings ask which day is theirs: Tuscany on Route 29 and Monica on Route 40, a wrong day first and then their own. |
| [`WeekdaySiblingFamilyOrder.lua`](#weekdaysiblingfamilyorderlua) | fresh new game | The other six weekday siblings, each given the day before theirs, the day after theirs and then their own day, then talked to again the same day, where the family states its own birth order. |
| [`DailyGiverClockNeighbours.lua`](#dailygiverclockneighbourslua) | fresh new game | The clock consumers next to #1127: six Hoenn daily givers and the Mossdeep launch tally across a real midnight rollover, a clock behind the wall-clock date, a year forward and a day back. |
| [`BerryTreeClockJumps.lua`](#berrytreeclockjumpslua) | fresh new game | Berry trees in all three regions across a day forward, a year forward and a day back, read through the tree's own script. |
| [`JohtoNightLights.lua`](#johtonightlightslua) | fresh new game | Johto street lamps, the Olivine beacon and Whirl Islands glow lichen draw their own lights, not Poke Mart signs. |
| [`OlivineHarborBoard.lua`](#olivineharborboardlua) | fresh new game | The OLIVINE board's BATTLE FRONTIER row now demands the S.S. TICKET. |
| [`OlivineSeaBorder.lua`](#olivineseaborderlua) | fresh new game | Olivine's south-west and south-east sea corners, which no connection covers, draw sea rather than the old forest border, including after swimming in from Route 40. |
| [`JohtoSealedSea.lua`](#johtosealedsealua) | fresh new game | The uncovered sea corners of Cherrygrove, Route 26 and Route 34 stay off screen: the rocks and fences that seal them block real input, and no reachable view holds an undefined cell. |
| [`AlteringCaveResidents.lua`](#alteringcaveresidentslua) | fresh new game | Habitat traces and wild encounters in both Altering Caves. |
| [`CinnabarFerryMooring.lua`](#cinnabarferrymooringlua) | fresh new game | Cinnabar and Route 20 share one ferry after either Sevii pass. |
| [`SSAquaKantoCrossing.lua`](#ssaquakantocrossinglua) | fresh new game | The S.S. Aqua Kanto crossing in both directions, plus the persisted ferry departure record. |
| [`BnetTerminal1F.lua`](#bnetterminal1flua) | fresh new game | The Battle Net wall terminal on one map per placement row, and the BP payout invariants. |
| [`LevelUpSummary.lua`](#levelupsummarylua) | fresh new game | The post-battle "Your team grew stronger!" box, which `make check` cannot reach by construction. |
| [`CatchSummaryStress.lua`](#catchsummarystresslua) | fresh new game | The catch flow into the level-up summary with real input: Pokedex page, nickname, naming screen, full-party swap of every kind, PC with one free slot, evolutions, doubles, 23 ball types and seeded mashes, with party and PC decoded every case. |
| [`BattleYesNoFrames.lua`](#battleyesnoframeslua) | fresh new game | The framed battle Yes/No box at every offline site (learn move and its summary round trip, evolution after battle and from a Rare Candy, nickname, full-party swap, a wild double, Shift switch, forfeit), read out of VRAM under any Options frame and mashed. |
| [`EvolutionMashStress.lua`](#evolutionmashstresslua) | fresh new game | Every evolution path (after battle, cancel, forget-move prompt, Shedinja, chains, whiteout, stone, Rare Candy, soft reset) mashed without a crash, strand or corrupt party. |
| [`EconomyStress.lua`](#economystresslua) | fresh new game | The wallet at 0 and at the cap: mart buys and sells at their edges, buy-list mashing, trainer prizes, whiteouts at every Money Loss rate, and the Game Corner coin desk. |
| [`DoorAnimsRegistered.lua`](#dooranimsregisteredlua) | fresh new game | Animated doors really resolve a `sDoorAnimGraphicsTable` row on the seventeen maps whose tilesets borrow another tileset's door metatile. |
| [`JohtoVictoryRoadTiles.lua`](#johtovictoryroadtileslua) | fresh new game | The three Johto Victory Road floors draw as a cave, not as a secret base, after the `layout_version` retag. |
| [`JohtoTilesetArt.lua`](#johtotilesetartlua) | fresh new game | The Johto League rooms, Hall of Fame and Cianwood shop draw pokemonHnS's art, not the same-named FRLG or Emerald tileset's. |
| [`JohtoHeadbuttTutor.lua`](#johtoheadbutttutorlua) | fresh new game | The Ilex Forest Headbutt tutor can teach Headbutt (his menu marked every Pokemon NOT ABLE) and sets `FLAG_GET_HEADBUTT`. |
| [`JohtoGiftReceipts.lua`](#johtogiftreceiptslua) | fresh new game | Bill's Eevee, Kirk's Shuckie, Randy's Kenya, the Karate King's Tyrogue and both Dragon's Den Dratini print "received", and a gift a full party sends to a box says which PC. |
| [`AlphFossilLab.lua`](#alphfossillablua) | fresh new game | The Ruins of Alph lab and Devon's lab revive fossils on separate machines; a pre-split save's pending Johto fossil still comes back at Alph. |
| [`JohtoPortedMenus.lua`](#johtoportedmenuslua) | fresh new game | The weekday siblings take their own day and the Alph researcher offers all five fossils: the HnS scripts' `MULTI_*` rows mean the same choice here. |
| [`KantoPortedScenes.lua`](#kantoportedsceneslua) | fresh new game | The Viridian school whiteboard explains the condition its cell names, the Pewter gym guide and Jigglypuff scenes play FRLG's songs, and the Route 12 fishing guru's brother calls the record Magikarp the same size: the pokefirered scripts' names mean the same thing here. |
| [`JohtoPlaceNames.lua`](#johtoplacenameslua) | fresh new game | Goldenrod's coin clerk, the Johto Safari Zone's welcome attendant and Victory Road's Owen name Johto places, not Mauville, Hoenn and Petalburg. |
| [`GoldenrodPrizeClerk.lua`](#goldenrodprizeclerklua) | fresh new game | Goldenrod's Pokemon prize clerk: her own no-Coin-Case line, refusals at 0 and 119 coins, Abra at exactly 120, no charge for a NO, and a full-party Dratini to box 1 with the PC notice. |
| [`LotteryTerminalLamp.lua`](#lotteryterminallamplua) | fresh new game | The Radio Tower lottery terminal's lamp against the clerk: green on entry, gold for a prize kept for a full Bag, red after the draw, green again when the clerk offers the next day's draw to a player who stayed at the counter over midnight, and green when midnight passes while the player stands in the lobby talking to nobody. |
| [`LotteryMasterBallFullBalls.lua`](#lotterymasterballfullballslua) | fresh new game | The lottery jackpot, a MASTER BALL for a full five-digit match, drawn at both counters with every Poke Balls slot a 999-stack: the prize is named, not conjured, held in the counter's own var, and handed over once a slot is freed. |
| [`RibbonTitleAfterDetour.lua`](#ribbontitleafterdetourlua) | fresh new game | The summary's A Title prompt still works on the Info page after the Move Relearner returns to a party Pokemon's summary and after START Rename returns to a boxed Pokemon's summary. |
| [`GoldenrodNameRaterShelves.lua`](#goldenrodnameratershelveslua) | fresh new game | The Name Rater house shelves read as bookshelves and no longer offer a Unique Shiny Colors setting or a Challenge Viewer, neither of which exists. |
| [`GoldenrodElevatorRides.lua`](#goldenrodelevatorrideslua) | fresh new game | The Goldenrod Department Store elevator to every floor and the basement, the current floor, both cancels, and seeded mashes through the doors and fades. |
| [`AlphSlidingPuzzles.lua`](#alphslidingpuzzleslua) | fresh new game | All four Ruins of Alph sliding puzzles solved with real input: quit-and-retry, the floor drop to B1F, each reward picked up, and the Kabuto sensor and reward-room door. |
| [`JohtoHeadbuttTrees.lua`](#johtoheadbutttreeslua) | fresh new game | A Johto tree answers A: the small-tree refusal without the Headbutt flag or a Pokemon that could know Headbutt, then "used Headbutt!" and a wild battle from the map's Headbutt table. |
| [`JohtoHeadbuttTreeStress.lua`](#johtoheadbutttreestresslua) | fresh new game | Headbutt played adversarially: a catch with a party of one, to the PC with six, refused with full boxes, seeded mashes during the shake, trees on a map edge and a tree from each side it can be faced. `JohtoHeadbuttNoTable.lua` runs row `JohtoHeadbuttNoTable`: the Johto Safari Zone's trees and the Goldenrod rooftop tree at four times of day with a full party. |
| [`JohtoViridianIndigoTiles.lua`](#johtoviridianindigotileslua) | fresh new game | Route 28, Route 26 North and the Johto Indigo Plateau draw pokemonHnS's art, and their window glass is blue by day and amber at night. |
| [`JohtoBerrySlots.lua`](#johtoberryslotslua) | fresh new game | Nine Johto berry trees no longer share save slots with nine other Johto trees. |
| [`KantoBerryOldSaves.lua`](#kantoberryoldsaveslua) | fresh new game | A save made beside a Kanto berry tree before the 5fac7e7f4d revision, resumed by Continue: every moved tree answers on its new tile and nothing stays on the old one, the added Route 6 and Route 25 plots appear, each harvest empties only its own slot, and a second save, reload and map change agree. |
| [`ContinueGainedObjects.lua`](#continuegainedobjectslua) | `fixtures/v14_game_corner.srm`, `fixtures/v14_cozmos_house.srm`, `fixtures/v14_mirage_tower_fossils.srm` | A real save from before PR #870, made in a map that has gained an object event or changed an object's sprite since, resumed by Continue: every saved template slot names the map's object, no stray object stands at the map corner, every live object wears its template's sprite, and the new object is on its tile and answers A (or stays hidden). |
| [`LabHealerStress.lua`](#labhealerstresslua) | fresh new game | The four laboratory healers with a wholly fainted party and a seeded mash of every button through the heal, then a save and Continue in front of the machine. |
| [`JohtoContactFullBag.lua`](#johtocontactfullbaglua) | fresh new game | Wade's daily Berry and Liz's rematch Lemonade against a full Bag pocket: nothing is lost, nothing is given twice. |
| [`AzaleaGymRide.lua`](#azaleagymridelua) | fresh new game | Azalea Gym Ariados ride carriers are species graphics, not a generic Lass. |
| [`DayCareFlowers.lua`](#daycareflowerslua) | fresh new game | Route 34 Day Care and Goldenrod Flower Shop flower tiles actually animate. |
| [`DaycareFullPartyEgg.lua`](#daycarefullpartyegglua) | fresh new game | A Route 34 daycare egg with a full party of 6 does not overwrite slot 5. |
| [`JohtoTradeOddEgg.lua`](#johtotradeoddegglua) | fresh new game | Blackthorn's Emy trades her own Mr. Mime for a Dodrio; the Route 34 Odd Egg goes only to one of the seven answers, and the answer picks the baby. |
| [`EncountersIncenseLink.lua`](#encountersincenselinklua) | fresh new game | Flat wild tables, Route 123 Roselia, Rose Incense mart, quest compile-out, Center 2F sealed. |
| [`EncountersIncenseLink_MainMenu.lua`](#encountersincenselink_mainmenulua) | fresh new game | Mystery Gift is compiled out of the title/main menu even with the flag set. |
| [`FollowerOutdoors.lua`](#followeroutdoorslua) | fresh new game | Grass/Bug followers comment on the outdoors (sniff / breeze / deep breath). |
| [`FrontierMidSave.lua`](#frontiermidsavelua) | fresh new game | A paused Battle Tower SAVE_LINK persists SaveBlock3 past the old 5-sector window. |
| [`HubNurseMonitor.lua`](#hubnursemonitorlua) | fresh new game | World Transit hub nurse heal spawns the FRLG 32x16 monitor, not Hoenn 24x16. |
| [`JohtoFlyTeleport.lua`](#johtoflyteleportlua) | fresh new game | Fly and Teleport land on Johto heal aprons, not Center doors. |
| [`IcePathDoor.lua`](#icepathdoorlua) | fresh new game | Route 44's Ice Path door can be walked into: nothing stands on (68,13), its only approach tile. |
| [`AmbientWanderBlockers.lua`](#ambientwanderblockerslua) | fresh new game | Wandering Pokemon in Ecruteak, Blackthorn, Mt. Silver and Route 26 never stand on a door, its approach tile or the Burned Tower stair corridor. |
| [`WalkerPocketTraps.lua`](#walkerpockettrapslua) | fresh new game | Back-and-forth walkers beside one-cell pockets (Route 39's Derek at night, beaten and unbeaten, and Eugene; the Bug Contest Pinsir in a real contest) never pin the player. |
| [`JohtoHofLegendaries.lua`](#johtohoflegendarieslua) | fresh new game | Johto HOF rematch does not re-arm already-caught Mew/Deoxys. |
| [`SouthernIslandLatiHofRespawn.lua`](#southernislandlatihofrespawnlua) | fresh new game | Southern Island's Lati knocked out through the pedestal's own script, proved gone, then a real Hall of Fame ceremony and a Continue from the title: the title must bring the unresolved encounter back. Registered for Johto; a `…Hoenn` `PW_CASE_NAME` plays the control round. |
| [`JohtoMusicPass.lua`](#johtomusicpasslua) | fresh new game | Johto outdoor maps, cycling, and Radio Tower occupation play MUS_HG_*. |
| [`JohtoWhirlpool.lua`](#johtowhirlpoollua) | fresh new game | Whirlpool without the Glacier Badge refuses; with it, the slide walks over the blockers. |
| [`JohtoBadgeFieldMoves.lua`](#johtobadgefieldmoveslua) | fresh new game | Johto Flash and Rock Smash work from the Zephyr Badge, Cut from Hive, Strength from Plain, Fly from Storm, as the gym leaders, the HM givers and pokemonHnS say. |
| [`JohtoWhiteoutHeal.lua`](#johtowhiteoutheallua) | fresh new game | Johto whiteout lands on the Violet apron, Center heals store aprons, FRLG monitor. |
| [`KenyaMail.lua`](#kenyamaillua) | fresh new game | Randy's Kenya gift carries RetroMail; Route 31 sleeper removes her; TM41 bag-full is first. |
| [`FamilyOptions.lua`](#familyoptionslua) | fresh new game | Four choices on every rate control and Text Speed, staged writes, reopen, real save/Continue, and global regional travel. |
| [`FamilyOptionsFieldStress.lua`](#familyoptionsfieldstresslua) | fresh new game | Options from the main menu (before New Game and Continue) and from the Start menu with a follower, a Repel, rain and Surf, restoring the field each time. |
| [`RepelExpiryEdges.lua`](#repelexpiryedgeslua) | fresh new game | A Repel or Max Repel running out on a warp step, a ledge hop, the Surf mount and dismount, and the step into a trainer's sight; the prompt answered with one left and with none. `RepelExpiryEdgesSuper.lua` and `RepelForcedMoves.lua` run rows `RepelExpiryEdgesSuper` (the same with a Super Repel, and No to the prompt and the spray menu) and `RepelForcedMoves` (ice, spin tiles, a slide, the muddy slope, a current, a ledge chain, an escalator). |
| [`InstantTextStress.lua`](#instanttextstresslua) | fresh new game | Instant text mashed through nurses in all three regions, building PCs, the Pokedex, Trainer Card, PokeNav, Name Raters, Move Relearners, a Day Care, TV, a catch with nickname, Cut, Rock Smash, Strength and Flash, Safari Zone time's up and Bug-Catching Contest judging. |
| [`OptionFrameScreenTour.lua`](#optionframescreentourlua) | fresh new game | Each of the 20 window frame types chosen on the real Options screen and then carried through 17 UI screens, shot after the palette settles and checked against every other frame type's palette; one case per third of the table plus an Instant text run. |
| [`OptionsScreenMashStress.lua`](#optionsscreenmashstresslua) | fresh new game | The Options screen played adversarially: the 16-row scrolling list walked past both ends, seeded button and chord mashes, open/close races during the fade, and a real save of every row read back across a soft reset, with every stored field range-checked. |
| [`StartOptionsStateStress.lua`](#startoptionsstatestresslua) | fresh new game | Start-menu Options during a DexNav search, in a Flash-dark cave before and after Flash, on both bikes, mid fishing chain, in both Safari Zones, in the Bug-Catching Contest and a Frontier lobby, restoring each state. |
| [`ContinueOddMoments.lua`](#continueoddmomentslua) | fresh new game | Save then Continue (soft reset or power cut) while surfing with a follower, underwater, next to a visible wild Pokemon, aboard the S.S. Anne and S.S. Aqua, and in the hub after a Hub Pass fired from Surf: same map, tile, party, region, whiteout point and avatar state, and control returns. |
| [`FishingAcrossRegions.lua`](#fishingacrossregionslua) | fresh new game | Old, Good and Super Rod through SELECT in New Bark, Vermilion and Route 104 (a battle against a species from the map's fishing table), "Not even a nibble" on three maps with fishable water and no table, seeded mash casts, casts while surfing, and the region's own adviser (Oak, Elm, Dad) for a rod facing land. |
| [`WaterFieldMoves.lua`](#waterfieldmoveslua) | fresh new game | Surf on and off ten times with a follower (sprite slots, tile VRAM and palette tags stay flat), Waterfall up and back down in all three regions, no Dive on Route 41's deep water, and Dive and emerge on Route 124. |
| [`ContinueDarkCave.lua`](#continuedarkcavelua) | fresh new game | Save then Continue in Flash-dark Dark Cave on the arrow warp the player arrived on, and again after FLASH: tile, facing, song, follower and flash state come back, and the warp still leaves. |
| [`ItemBallFullPocket.lua`](#itemballfullpocketlua) | fresh new game | An item ball with a full Items pocket and 999 Potions: refused and left alone; with one free slot, taken onto a new stack; and a berry ball against a maxed Berries stack, which cannot spill. |
| [`ItemPcStorageEdges.lua`](#itempcstorageedgeslua) | fresh new game | The bedroom PC's ITEM STORAGE at its edges: the withdraw and toss rollers, 999 in and out, a full Items pocket, a full 150-slot PC, a key item refused and SORT. |
| [`MauvilleGymFollowerBarrier.lua`](#mauvillegymfollowerbarrierlua) | fresh new game | Mauville Gym switch 2 pressed from the tiles its barriers cover: the follower goes into its ball instead of standing in the beam, and comes back out on the next step. |
| [`CianwoodFlyGate.lua`](#cianwoodflygatelua) | fresh new game | Chuck's wife follows `VAR_GETFLY`, not a held HM02: no "lost to you" before Chuck, the already-have line on the give, then the repeat line. |
| [`CardKeyDescription.lua`](#cardkeydescriptionlua) | fresh new game | The Radio Tower Director's CARD KEY obtain box names no Silph Co.; Bag shots of the CARD KEY and BASEMENT KEY descriptions. |
| [`TextWidthTour.lua`](#textwidthtourlua) | fresh new game | One fixed-input pass over 211 screenshots of the screens that centre or size text with `GetStringWidth`, for pixel-diffing two builds; the BW battle action labels (normal, Hoenn Safari, Kanto Safari) are centred in their buttons. |
| [`AlphSlidingPuzzleMash.lua`](#alphslidingpuzzlemashlua) | fresh new game | Seeded mashes on all four Ruins of Alph sliding puzzles keep every board invariant; B beats A on one frame; a final placement with A and L leaves the cursor upright and the board solved. |
| [`RevisedHintLines.lua`](#revisedhintlineslua) | fresh new game | The six rewritten NPC and sign lines (Elm, both Goldenrod bike clerks, the 2F youngster, the Radio Tower quiz, the Pallet notice, the Six Island old man) through their real triggers, with the bike gift's refuse, bag-full and accept branches. |
| [`HatchMetLocation.lua`](#hatchmetlocationlua) | fresh new game | Eggs hatched in Ecruteak and in four Johto sections at or past 0xFD record the right met location, summary memo and Protein friendship bonus; no bonus for a special area, even in the Hub 2F; gifts there read SPECIAL AREA; an OT that is a prefix of a seven-letter player name is an outsider (EXP, obedience, memo). |
| [`RelearnerLongLearnset.lua`](#relearnerlonglearnsetlua) | fresh new game | Fallarbor's relearner lists all 29 of Gallade's and 24 of Zangoose's relearnable moves, scrolls to both ends, survives a mash and teaches the last one into a full moveset. |
| [`CapacityArrivals.lua`](#capacityarrivalslua) | fresh new game | Nineteen Pokémon givers in three regions with the party and every PC box full, accepted and mashed at Instant and Mid text: nothing given or moved, control back; with one free slot the gift lands there once and takes the typed nickname. |
| [`BattleNetShardEdges.lua`](#battlenetshardedgeslua) | fresh new game | The Battle Net BP clerk, stone vendor and Director at short, exact and full-pocket balances, and menu mashes that must conserve BP and shards. |
| [`IndigoVictoryRoadExits.lua`](#indigovictoryroadexitslua) | fresh new game | Victory Road's top exit and the league town above it join both ways on foot in Johto, Kanto and Hoenn; the Johto Indigo Plateau's south stairs lead down Route 23 to the cave mouth. |
| [`PromptSafetyEvIv.lua`](#promptsafetyevivlua) | fresh new game | Intro skips difficulty selection; outfit B stays on the picker; EV/IV START flips page. |
| [`RedGyarados.lua`](#redgyaradoslua) | fresh new game | Lake of Rage Red Gyarados is MON\|SHINY\|GYARADOS in the overworld and in battle. |
| [`Route41SeaReturn.lua`](#route41seareturnlua) | fresh new game | The Route 40/41 strait is two-way: surf north from a Route 41 sea arrival onto Route 40 past its arrow row. |
| [`Route41SurfBgm.lua`](#route41surfbgmlua) | fresh new game | FldEff_UseSurf on Route 41 plays MUS_HG_SURF, not Hoenn MUS_SURF. |
| [`Route41SurfArrival.lua`](#route41surfarrivallua) | fresh new game | Each Route 41 sea arrival starts the player surfing on its tile, and the player can surf south from it. |
| [`LanceMultiBattle.lua`](#lancemultibattlelua) | fresh new game | The Rocket HQ multi battle starts with four battlers (Ariana, Lance, the Grunt) and its trainer intro does not assert. |
| [`LanceMultiOutcome.lua`](#lancemultioutcomelua) | fresh new game | Lance's Rocket HQ multi battle, reached through Ariana's trigger: a forfeit (Normal and Hard) whites out and re-arms the ambush, a win runs the generator cutscene. |
| [`Route37CrossingProbe.lua`](#route37crossingprobelua) | fresh new game | Walking the Route 36/37 connection both ways with a follower does not crash. |
| [`DayNightCrossingProbe.lua`](#daynightcrossingprobelua) | fresh new game | The Johto day/night flip at every alignment with the Route 36/37 crossing, both ways. |
| [`SlowpokeWellRescue.lua`](#slowpokewellrescuelua) | fresh new game | Slowpoke Well Jessie/James gate, Kurt no longer seals Proton, Rocket walk-out. |
| [`TohjoCelebi.lua`](#tohjocelebilua) | fresh new game | A full-HP Celebi follower arms the Tohjo Falls Giovanni scene. |
| [`ExpansionHealthboxes.lua`](#expansionhealthboxeslua) | fresh new game | Issue #120 A: Safari leftover-ball text (FillSpriteRect left=55), singles nick/HP numbers, doubles healthboxes. |
| [`CatchTutorial.lua`](#catchtutoriallua) | fresh new game | Issue #120 B: Viridian Old Man tutorial does not say WALLY; Petalburg Wally control still does. |
| [`DayNightTint.lua`](#daynighttintlua) | fresh new game | Issue #120 C: day/night palette tint on Hoenn/Kanto/Johto routes, cave control, night fade-in. |
| [`RainPaletteSlots.lua`](#rainpaletteslotslua) | fresh new game | Object palettes loaded mid-rain take exactly the rain colour map, and every slot returns to its unfaded colours when rain stops in place. |
| [`DroughtNightTint.lua`](#droughtnighttintlua) | fresh new game | Drought keeps the day/night tint: Sootopolis's abnormal weather at 22:30 is darker than at 14:30 at every drought stage, and the drought fade-in never outshines the settled night palette. |
| [`HubPassReCross.lua`](#hubpassrecrosslua) | fresh new game | The Hoenn hub gate seeds Littleroot ONCE on **both** gender branches; re-crossing does not rewind; `hoennIntroDone` only latches arrival narration, while the Stone Badge alone unlocks Slateport. |
| [`HoennHofHome.lua`](#hoennhofhomelua) | fresh new game | After the Hoenn Hall of Fame, Continue lands outside Brendan's or May's own door; Birch's scene, Mom calling the champion home once, then the S.S. Ticket scene from the front door, the stairs or a whiteout, never in the rival's house. |
| [`MomCallFromRoute101.lua`](#momcallfromroute101lua) | fresh new game | After the first Hoenn Hall of Fame, a champion who leaves the lab some other way and walks back in from Route 101 still gets Mom's call: she appears once at their own door, the current map stays Littleroot and the camera inside it, and the camera ends on the player. |
| [`HofCreditsMash.lua`](#hofcreditsmashlua) | fresh new game | The Hall of Fame in all three regions mashed to the title (no credits roll by design), Continue lands on each region's respawn with control, and soft resets during the Hoenn ceremony's save. |
| [`FrontEndSoftReset.lua`](#frontendsoftresetlua) | fresh boot | A+B+Start+Select on the copyright screen, intro, title, main menu, new-game speech, gender choice, naming screen, field and between CONTINUE and the field; every Continue lands on the saved tile. |
| [`MapPopupStress.lua`](#mappopupstresslua) | fresh new game | Gen 8 map-name pop-ups thrashed across seams in all three regions, a door warp mid pop-up and pop-ups over rain, thunder and ash; the window registers return to the field's. |
| [`FrostyGrassFieldEffect.lua`](#frostygrassfieldeffectlua) | fresh new game | The grass rustle, the overworld wild encounter grass hop and DexNav's shaking grass on Mt. Silver's frosty grass take the frosted palette by day and under the night tint; Route 101 keeps the green one. Cut on that grass throws frosted clippings and leaves snow, and Cut on Route 101 and Route 30 changes nothing outside its reach. |
| [`CutGrassKantoJohto.lua`](#cutgrasskantojohtolua) | fresh new game | CUT from the party screen clears tall grass, long grass and wheat in Kanto (Viridian Forest, Route 13) and Johto (Routes 29, 33 and 39, National Park) to stubble on the ground under it, changes nothing outside its reach, and the grass grows back when the map reloads; Route 101 is the control. |
| [`CutGrassStubble.lua`](#cutgrassstubblelua) | fresh new game | CUT leaves stubble (the ground with short stalks of its own grass) in Hoenn, Kanto and Johto, including Fortree's long grass roots, the wheat and Mt. Silver's frosty grass; no step on stubble starts a wild battle while steps on the grass beside it do; the stubble survives a battle and a save and Continue on the same map (also with the cut on the saved view's last row, where Continue must cut the roots below again), crosses a map seam while on screen, and the grass grows back after leaving and returning. |
| [`LinkEraRemnants.lua`](#linkeraremnantslua) | fresh new game | No reachable tile, NPC or daily line still offers the retired link features (the Johto gym-sign doorsteps, the Frontier Maniac's daily rotation, the Route 114 berry man), and the kept records boards open and close. |
| [`RefuseOldSave.lua`](#refuseoldsavelua) | `fixtures/v3.srm`, `fixtures/v13.srm` | The historical v3 and outgoing v13 saves are refused at load. |
| [`TrimmedJohtoScenes.lua`](#trimmedjohtosceneslua) | fresh new game | The hub Curator, Mr. Pokemon's egg scene, Olivine's ticket woman, the S.S. Aqua cabin bed and the Safari Zone Gate incense clerk under seeded mashes, after 5ac8745870 cut their dead branches. |
| [`SaveGateStress.lua`](#savegatestresslua) | fresh new game | Forged flash images (older, newer, damaged) each get their own main menu verdict, and NEW GAME over a refused cart replaces it cleanly, power cuts included. |
| [`RelearnerHeartsMash.lua`](#relearnerheartsmashlua) | fresh new game | The move relearner's contest hearts checked every frame under seeded mashes of the summary relearner (both pages, the forget-move screen) and the Fallarbor, Blackthorn and Two Island relearners: none on the battle page or under a Yes/No, all 16 for a contest-page move, never stale; two Bs leave the summary relearner, B at a scripted give-up keeps the list. |
| [`DexNavHudFrames.lua`](#dexnavhudframeslua) | fresh new game | DexNav's search HUD on a Hoenn, Kanto and Johto route with five Options frame types and four weathers: its frame tiles (0x223..) and palette 13 hold the ROM art, the message box and selected-frame tiles and palettes 14/15 stay untouched, and a sign, a walk and the Start menu leave BG0 clean. |
| [`HofKantoFrames.lua`](#hofkantoframeslua) | fresh new game | The Kanto Hall of Fame trainer panel with all 20 Options frame types (three under a mash): the frame tiles and palette 14 in VRAM are that frame's ROM art, the panel uses them with its text on palette 15; then the Viridian PC's Hall of Fame viewer. |
| [`BagPartyStates.lua`](#bagpartystateslua) | fresh new game | The SwSh Bag's party slot art with a held item, a fainted Pokemon, an Egg, poison, paralysis and sleep at three and six members, through Potion > Use and Give target walks: every slot's BG2 pixels and palettes read back exact. |
| [`DexNavFogGrass.lua`](#dexnavfoggrasslua) | fresh new game | DexNav's shaking grass under clear weather, horizontal fog and diagonal fog, by day and by night: the drawn 16x16 target cell's mean colour stays within 20 of the same cell with the sprite hidden (#739). |
| [`LiveSignsStress.lua`](#livesignsstresslua) | fresh new game | The state-dependent signs and markers of PRs #873 to #968 in play: the three Safari trail boards, all 11 Hoenn Pokeblock feeders plus one seen and crossed from the neighbouring area and run down to its last step, harvest marks, the Goldenrod salon notice, the Shoal Cave expert, every Silph Co. warp pad label, the Kanto Route 23 badge plaques and guards, the gift Castform with no room, the National Park contest mats, the Olivine beacon, the Union Cave Friday clue, the Ilex Forest Farfetch'd prints, and the Sprout Tower and Johto Route 23 signs. |
| [`PikeFortuneEye.lua`](#pikefortuneeyelua) | fresh new game | The Battle Pike fortune teller's gold eye over five whole challenges: it lies before the arch she names and nowhere else, the room behind that arch is of the kind her fortune describes, a decline draws none, and the Pike Queen's warning draws none. |
| [`PikeFortuneEyeEntrants.lua`](#pikefortuneeyelua) | fresh new game | The same gold eye checks over two more challenges, with chosen entrants and a chosen follower that must walk behind the player again afterwards. |
| [`PikeFortuneEyeQueen.lua`](#pikefortuneeyelua) | fresh new game | The same gold eye checks over the challenge that ends in the Pike Queen's room: her warning comes, and asking again draws no eye. |

| [`VoltorbFlipStress.lua`](#voltorbflipstresslua) | fresh new game | Goldenrod's Voltorb Flip table played with real input: no Coin Case, a Voltorb on the first flip, clears, cash-outs, memo marks, the coin cap, the climb to Lv. 8 and back, B on the frame after a deciding flip, and seeded mashes. |
| [`MomSavingsStress.lua`](#momsavingsstresslua) | fresh new game | Mom's savings account in New Bark Town driven with real input: the one-time offer, refusals with an empty wallet or account, the amount picker's limits, deposits and withdrawals, both 999,999 caps, the saving switch, the share of real trainer winnings, and a seeded mash. |
| [`PokedexRegionCursor.lua`](#pokedexregioncursorlua) | fresh new game | The numerical Pokedex list collapses unseen runs to one row each, and the list opens on a real row after the player changes region in REGION DEX mode. |
| [`PokedexJohtoRegionDex.lua`](#pokedexjohtoregiondexlua) | fresh new game | REGION DEX mode lists the region the player stands in: the Gen 2 natives in Johto, Kanto's dex in Pallet Town, Hoenn's in Oldale Town. |
| [`PokedexSearchStress.lua`](#pokedexsearchstresslua) | fresh new game | The Pokedex search played in all three regions with and without the National Dex: every first-letter group, every body colour, one and two types, all six sort orders, an empty dex, one result, none, the result pages, the row the list comes back to, and seeded mashes. It also reads the list page's SEEN/CAUGHT figures off their digit sprites and compares them with the list beside them. |
| [`RoamerArrivalCue.lua`](#roamerarrivalcuelua) | fresh new game | Entei and Raikou roam freely while the player crosses the Route 30 / Route 31 seam and a house door about 180 times: the "?" and cry fire exactly on the loads that leave a beast on the player's route, and never after a Continue beside Petalburg City. |
| [`RidingMusicOption.lua`](#ridingmusicoptionlua) | fresh new game | The Ride Music option switched on the real Options screen while biking and surfing, from the Start menu and from the main menu before Continue, and Fallarbor Town's night track across nightfall, daybreak, a route seam, a door and a Continue. |
| [`RoamerColdContinue.lua`](#roamercoldcontinuelua) | fresh new game | Entei and Raikou after six cold Continues in Petalburg City (map 0/0): both are already on a Johto route before any map change, and the pond beside the save spot gives only its own wild Pokemon. |
| [`JohtoContactDays.lua`](#johtocontactdayslua) | fresh new game | Joey, Wade and Liz on the day the number is swapped: the first battle uses up that day's rematch, and a number swapped on a later day leaves the rematch and the Berry on offer. |
| [`JohtoContactRollover.lua`](#johtocontactrolloverlua) | fresh new game | Joey, Wade and Liz registered on one day and played across a real clock day change, with midnight passing on the Match Call list: one rematch or Berry each per game day, and the list and the phone agree with the flags. |
| [`MatchCallFullList.lua`](#matchcallfulllistlua) | fresh new game | The Match Call list holding all 88 contacts a save can register, opened in Johto: every row valid and in order, scrolled and paged to both ends, the last, a middle and Joey's rows called and checked, and a seeded mash. |
| [`KirkShuckieReturn.lua`](#kirkshuckiereturnlua) | fresh new game | Handing Kirk's SHUCKIE back from the tile it sits on puts it at Kirk's other side, not under the player. |
| [`OldSaveAppendedObjects.lua`](#oldsaveappendedobjectslua) | fresh new game | A save made in a house before an object was appended to it resumes with no second player sprite at the map origin, and the new object is shown or hidden as on a fresh visit. |
| [`OldSaveAddedObjects.lua`](#oldsaveaddedobjectslua) | fresh new game | A save made inside Bill's House, the Weather Institute's upper floor or Silph Co. 7F before each gained its gift Pokemon object, resumed by Continue: nothing spawns from the empty template slot, the room's objects come back as saved, and the next entry loads the full table. |
| [`ContinueOnAddedObjectTile.lua`](#continueonaddedobjecttilelua) | fresh new game | A save made on the tile where a later ROM put a new object (the Petalburg Woods and Ilex Forest rangers, the Viridian Forest camper), resumed by Continue: the object is back on its tile and the player resumes beside it, not under it. |
| [`HeldItemIconStress.lua`](#helditemiconstresslua) | fresh new game | The held item icon of Knock Off, Thief and Covet after #1054, by the player and by the foes, in a wild single, a wild double and the tag battle beside Steven, with rain, the HP percentage, Instant text, Battle Status between turns and A/B mashed through the animations. |
| [`KurtBallAffinityTalk.lua`](#kurtballaffinitytalklua) | fresh new game | Kurt's line naming the types each of his seven BALLS favours: the BALL and type names per menu row, No returns to the menu with the berries kept, Yes makes five BALLS, and with no berries he names them in the plural. |
| [`VictoryCatchStress.lua`](#victorycatchstresslua) | fresh new game | The Union Cave Lapras and its Victory Catch with real input: Yes and No, an empty Ball pocket, no room, the locked Ball pocket, a Ball before the win, a full party to the PC and swapped in, a poison faint, Explosion, Final Gambit, Perish Song, running, an evolution on the catch EXP, the winning move's recoil and Life Orb cost paid once before the offer, other weekdays and seeded mashes. |
| [`PichuChaseStress.lua`](#pichuchasestresslua) | fresh new game | The spiky-eared Pichu chase in Viridian Forest with real input: no Pichu before the Celebi, both hints, a save and Continue beside it, a run, a knock-out, a whiteout, a catch with a full party, and the chase again under seeded mashes. |
| [`PichuChaseLeftovers.lua`](#pichuchaseleftoverslua) | fresh new game, or an old save | Leaving Viridian Forest in the middle of the spiky-eared Pichu chase by Escape Rope, Dig, Teleport, Fly and the Hub Pass and coming back; the hints and the battle under Instant text, Set and Shift; and saves from before the chase had its own var, split forest first and Mt. Moon first. |
| [`IcefallLoreleiLapras.lua`](#icefallloreleilapraslua) | fresh new game | Lorelei's Lapras in the back of Icefall Cave, played through the real scene with real input: Mid and Instant text, both genders, a full party led by a Lapras, an Onix following, a loss to the grunt and the replay, a save before the trigger cut by a soft reset at the Lapras cue, a save and Continue after the scene, re-entry, a save in the pre-#970 layout, wild Pokemon let into the room, and seeded mashes. |
| [`KurtBallThrows.lua`](#kurtballthrowslua) | fresh new game | Kurt's seven BALLS thrown through the Bag at matching and non-matching types, at catch rate 3 and 255, at Lv. 1 and Lv. 100, by weight for the Heavy Ball and under every CATCH RATE option, with the shake checks counted against odds the suite works out itself; then the Ball on the summary screen, through the PC, a save and Continue. |
| [`KurtBallThrowsPlain.lua`](#kurtballthrowslua) | fresh new game | Part of `KurtBallThrows.lua`: each Ball against a type it has no affinity for, and critical captures with a full Pokedex. |
| [`KurtBallThrowsOwn.lua`](#kurtballthrowslua) | fresh new game | Part of `KurtBallThrows.lua`: a Ball's own effect together with a matching type (the better one, never both) and the Level Ball's own steps. |
| [`KurtBallThrowsFloor.lua`](#kurtballthrowslua) | fresh new game | Part of `KurtBallThrows.lua`: catch rate 3 targets at Lv. 1 and Lv. 100, where the old Heavy Ball wrap made a certain catch. |
| [`KurtBallThrowsOption.lua`](#kurtballthrowslua) | fresh new game | Part of `KurtBallThrows.lua`: every CATCH RATE option on an affinity throw, a plain throw and the floor. |
| [`CaptureLines.lua`](#capturelineslua) | fresh new game | The lines a catch prints with NICKNAMES off: room in the party, a full party in every region before and after its PC owner is known, a full box, a Safari Zone catch, and one of Kurt's BALLS blocked by a trainer and dodged by the Pokemon Tower ghost. |
| [`GiftCompanions.lua`](#giftcompanionslua) | fresh new game | Bill's Eevee, the Weather Institute Castform, the Silph Co. Lapras and the Dragon's Den Dratini standing beside their givers: there before the gift, still there when the gift is refused for lack of room, gone at once when it is given, and still gone after a save and Continue in the room and on the next visit. |
| [`VermilionHarborRoof.lua`](#vermilionharborrooflua) | fresh new game | A surfer beside Vermilion's ferry pier cannot ride onto the Port Terminal's roof corners at (32,33) and (36,33). |
| [`VermilionHarborOldSave.lua`](#vermilionharboroldsavelua) | fresh new game, and three saves from the parent ROM | A save made in Vermilion's harbor before the Port Terminal was built, continued: the harbor is this ROM's on the first frame, the new door works both ways, and a surfer saved where the terminal stands resumes on the pier, not under its roof. |
| [`KirkShuckieOldSave.lua`](#kirkshuckieoldsavelua) | fresh new game, and three saves from the parent ROM | A save from before Kirk's errand told its two endings apart: no SHUCKIE stands beside Kirk while the player still owns it in the party or a PC box, and one handed back still does. |
| [`DaisyBrushSameVisit.lua`](#daisybrushsamevisitlua) | fresh new game | DAISY's grooming brush is on her table the moment a champion of another region is handed the TOWN MAP, and stays off it without a Hall of Fame entry. |
| [`CopycatDollShelf.lua`](#copycatdollshelflua) | fresh new game | Copycat's shelf shows the POKé DOLL as soon as the MIMIC lesson ends, stays empty when the offer is declined or the party screen is cancelled, and holds one doll after re-entry. |
| [`SafariFeederPair.lua`](#safarifeederpairlua) | fresh new game | Two loaded Pokeblock feeders in the Hoenn Safari Zone's Northwest area, in both placement orders: the nearer feeder's block is the active one inside its five-step radius, none is outside both, and wild natures beside the second feeder follow its block. |
| [`DecorWalk.lua`](#decorwalklua-manual) | fresh new game, or a save made on one map | Manual. Reads every sign and talks to every object on the 127 maps the map-decoration work of #870 to #982 touched, walks the 30 most-changed with seeded button noise on foot, by bike or surfing, by day or night, and resumes a save made on the parent ROM standing on one of them. |
| [`RangeInteractMash.lua`](#rangeinteractmashlua) | fresh new game | Every sign, object and NPC whose script changed in PRs #870 to #1008 (136 listed), talked to, mashed and, for the picture windows, boards, terminals and paid talks, soft reset mid-script: control returns, no window or scope view stays open, and with everything full nothing is received or lost. |
| [`RangeInteractMashAdded.lua`](#rangeinteractmashlua) | fresh new game | Part of `RangeInteractMash.lua`: the 54 subjects the range added, each talked to and then mashed with every button while its script holds control. |
| [`SaveV14FirstWrite.lua`](#savev14firstwritelua) | `fixtures/v14.srm` (loaded by the suite) | A real v14 save migrates on Continue, and a power cut on every sampled frame of its first v15 write loads the v14 save or the v15 save whole, with every stored record untitled and intact. |
| [`TimerBallLongBattle.lua`](#timerballlongbattlelua) | fresh new game | A Timer Ball thrown after 10, 49, 50, 51 and 52 real turns of a wild battle, and with the turn counter at its ceiling of 255, is the 4x Ball it should be and catches a full-HP Caterpie for certain. |
| [`SeaCottageCellSeparator.lua`](#seacottagecellseparatorlua) | fresh new game | Bill's Sea Cottage PC (#977) played for both genders: Bill walks into the teleporter, a save and Continue, the cell separator's blinking monitor under a mash, the S.S. Ticket refused with a full Key Items pocket, and the archive monitor and Eevee list across a re-entry and a Continue. |
| [`OldSaveNewWalls.lua`](#oldsavenewwallslua) | eight saves from the parent ROM (loaded by the suite) | A save made before #870 on a cell that is a wall on this ROM (the Goldenrod Game Corner's Voltorb Flip table, TwoIsland, both Safari Zones, Johto Route 23), resumed by Continue: the player stands on an open tile and walks out along a path the live map grid allows. |
| [`DunsparceTunnelVein.lua`](#dunsparcetunnelveinlua) | fresh new game | The gold vein in the dug-out Dunsparce Tunnel read from both open sides before and after the Nugget behind its boulder is found, after a revisit and after a save, soft reset and Continue; without the National Pokedex the vein's cell is solid rock. |
| [`RelearnerCategorySwitch.lua`](#relearnercategoryswitchlua) | fresh new game | Select switching categories in the summary's Move Relearner: the cycle skips an empty TM category, a switch from the bottom row, teaching a TM and a Tutor move then switching, B on and after the Select frame, the forget-move screen, and a seeded mash at Instant text. |
| [`TownMapScreenStress.lua`](#townmapscreenstresslua) | fresh new game | The TOWN MAP key item's screen in the Hub, Hoenn, Johto, Kanto and the Sevii Islands: the right region map, every one of the 28x15 cells swept for a map section from another region, all four corners, the title window per region, a button mash and the heap. |
| [`PokeRiderFlyFrees.lua`](#pokeriderflyfreeslua-manual) | fresh new game, ROM built with `OW_FLAG_POKE_RIDER` on | Manual. R-to-Fly from the TOWN MAP and the PokeNav map: each fades out and frees its screen (handler and `gPokenavResources` back to NULL), lands in the chosen town, and leaves the heap as the field had it. |
| [`PokenavCityZoomKey.lua`](#pokenavcityzoomkeylua) | fresh new game | The zoomed PokeNav map's city panel in Hoenn, Johto, Kanto and Sevii: the animated city-map key may only be on screen when a city picture is actually drawn behind it. |
| [`PokenavMapHubZoom.lua`](#pokenavmaphubzoomlua) | fresh new game | The PokeNav map opened in the World Transit hub, where the section is off every region map: the map is frozen and unzoomable, no player icon, the help bar offers no zoom, and B, the heap and the sprite count come back; Slateport is the zoomable control. |
| [`ResetTransitStress.lua`](#resettransitstresslua) | fresh new game | Save then soft reset inside a transition, under a seeded button mash: Escape Rope, Dig, Teleport, a door warp, a stair warp, a wild battle's opening, and each of the hub attendants' crossings to Kanto, Johto and Hoenn; the post-league save in all three regions; a reset at three points of the Johto and Kanto Hall of Fame, holding the chord through the induction's own save; a whiteout's respawn; and the Johto league badge gate across a reset. |
| [`CeladonRoofDrinkTrade.lua`](#celadonroofdrinktradelua) | fresh new game | The Celadon dept. store roof: the vending machine's repeat loop and its money and full-pocket edges, and the thirsty girl's drink-for-TM trade with the TM pocket full, where the can used to be taken before the TM's room was checked. |
| [`Route43Toll.lua`](#route43tolllua) | fresh new game | The Route 43 gate while Mahogany's Rocket plot runs: the toll at 2,000, 300, 0, 499 and the money cap, a second pass charged again, and the gate after the Rockets leave, where the policeman's TM must not set its flag without reaching the Bag. |
| [`CeladonPrizeRoomEdges.lua`](#celadonprizeroomedgeslua) | fresh new game | The Celadon Game Corner prize room's two item clerks at their coin and pocket edges: no Coin Case, one coin short, exact price, a TM already owned, and a full TM Case or Items pocket. |
| [`HiddenItemPocketEdges.lua`](#hiddenitempocketedgeslua) | fresh new game | Hidden items dug into the two one-stack pockets: the SS Anne kitchen berries against a full Berry Pouch, a 999 stack and a 998 stack, and Route 113's hidden TM against a full TM Case. |
| [`MoveManiacMushroomFee.lua`](#movemaniacmushroomfeelua) | fresh new game | Two Island's Move Maniac, the only move tutor in this world that charges: the fee gate at nothing and at one tiny mushroom, a lesson declined at the "Teach X?" prompt, and the fee board billing the mushroom the player picked. |
| [`LeagueLossRetry.lua`](#leaguelossretrylua) | fresh new game | Losing the real champion battle in each region: where the whiteout lands, the heal, the money charged against the region's own badges, the Elite Four reset, the first member having to be refought, and a champion rematch won through to the Hall of Fame. |
| [`WhiteoutAdvice.lua`](#whiteoutadvicelua) | fresh new game | The nurse's post-whiteout advice follows the region the player is in: the beginner POTIONS line appears only before that region's first gym, read out of `gStringVar4` in Hoenn, Kanto and Johto. |
| [`FrontierWhiteoutAdvice.lua`](#frontierwhiteoutadvicelua) | fresh new game | A whiteout whose respawn is the Battle Frontier Pokemon Center gives the campaign's own advice: the Kanto and Johto campaigns are crossed into through the hub attendant with real input, and the beginner POTIONS page must not appear once that campaign's own first gym is beaten. |
| [`FrontierBrainSymbolAward.lua`](#frontierbrainsymbolawardlua) | fresh new game | Frontier Brains fought and beaten for the first time outside the Battle Pike: the Battle Dome's Tucker in the final of a real Lv. 50 tourney and the Battle Palace's Spenser in battle 7, their symbols, the Brain's Battle Point bonus, and the Ranking Hall and Frontier Pass read afterwards on that real streak. |
| [`FrontierHofPcRegion.lua`](#frontierhofpcregionlua) | fresh new game | The Hall of Fame PC at the Battle Frontier opens the campaign's own Hall of Fame: a Kanto champion crossed in through the hub gets FireRed's viewer there, as at the Viridian City PC, and Johto and Hoenn get Emerald's. |
| [`HofPcTopBarPalette.lua`](#hofpctopbarpalettelua) | fresh new game | The Hall of Fame PC's top bar is painted by the viewer that drew it, not by the map: a Kanto champion opens the same FireRed viewer at the Battle Frontier PC and at Viridian City's, and a Johto champion the same Emerald viewer at the Frontier and at Cherrygrove City's, and the bar's palette slot must hold the same sixteen colours both times. One run plays both arms; `HofPcTopBarPaletteKanto` and `HofPcTopBarPaletteJohto` narrow a manual run to one. |
| [`CatchOddsBadgeBankByMap.lua`](#catchoddsbadgebankbymaplua) | fresh new game | A Ball's odds are measured against the campaign's badges, not the map's: a Kanto or Johto champion throws NET BALLS worth a certain catch at a wild MAGIKARP in their own first Pokemon Center's town and in Artisan Cave, whose map section is region-agnostic, a zero-badge row proves the missing-badge malus is visible to the suite at all, and the Johto arm adds a four-badge mid-campaign pair in Artisan Cave that tells the campaign's own count from a zero. One run plays both arms; `CatchOddsBadgeBankByMapKanto` and `CatchOddsBadgeBankByMapJohto` narrow a manual run to one. |
| [`JohtoFrontierPassCardAndHatch.lua`](#johtofrontierpasscardandhatchlua) | fresh new game | A Johto champion with no Hoenn clear rides the hub's Frontier attendant, walks out of the reception gate on to Battle Frontier Outside West, and reads the screens nobody had read there: the ESCAPE ROPE's and the MACH BIKE's refusal advice, and the Trainer Card behind the FRONTIER PASS, which must open on the same Johto badge page it opens on in Johto. Then an Egg hatched in Artisan Cave, and another on a late Johto map, for the met location each one records. |
| [`FrontierEscapeAttempts.lua`](#frontierescapeattemptslua) | fresh new game | Nothing walks out of a Battle Frontier challenge by the back door: the Escape Rope, Teleport and the HUB PASS tried with real input in the Battle Dome lobby and inside a real Lv. 50 Battle Pyramid challenge, and a Dome challenge lost for real, which ends in the lobby and not at the Pokemon Center. |
| [`EarlyLeagueGates.lua`](#earlyleaguegateslua) | fresh new game | A player handed a flier and HM moves but no badges is driven at all three league frontiers, over all three fly maps and up to the hub's Sky Charm counter: every gate refuses in-world, the fly maps list only visited towns of their own region, and the charm follows the Fly badge. |
| [`ElevatorRidesStress.lua`](#elevatorridesstresslua) | fresh new game | The Celadon, Rocket Hideout and Lilycove elevators to every floor, the current floor, EXIT and B, seeded mashes, the Lift Key refusal, walking out onto each floor's door with the follower, and a soft reset mid-ride after a save inside the Celadon car. |
| [`CableCarRides.lua`](#cablecarrideslua) | fresh new game | The Mt. Chimney cable car: NO, both directions plain and mashed, a ride at Instant text, the walk out, the follower, the station exits, and a soft reset mid-scene after a save in the station. |
| [`BugContestJudgingText.lua`](#bugcontestjudgingtextlua) | fresh new game | The contest judge's lines as they print: "Are you ready for this?", and each placing named once, with the player's catch placed second and third by branching the judge's roll. |
| [`BugContestOutOfBalls.lua`](#bugcontestoutofballslua) | fresh new game | Throwing the last contest ball ends the contest once the battle is over: judging after a catch, the forfeit after a miss, the team back at the gate. |
| [`VsSeekerRegions.lua`](#vsseekerregionslua) | fresh new game | The VS Seeker on Johto and Hoenn routes refuses without touching the shared step counter, rematch offers, flags or trainers, charged, uncharged and mashed; indoors in Kanto it gives OAK's line. |
| [`HoennHofResetSweep.lua`](#hoennhofresetsweeplua-manual) | fresh new game | Manual. Soft resets and power cuts swept across the whole Hall of Fame sequence: a real champion win, the post-battle scene, the walk in, every frame offset of the induction's own save (each slot sector and both Hall of Fame sectors), the record displays, the warp home, two inductions back to back, the PC's HALL OF FAME viewer, and the same write swept in Kanto and Johto. |
| [`BirchRatingNoMythicals.lua`](#birchratingnomythicalslua) | fresh new game | Prof. Birch's Match Call rating of a complete Hoenn Pokedex says it is complete when he is called from Hoenn, Johto and Kanto alike. |
| [`OakRatingKantoComplete.lua`](#oakratingkantocompletelua) | fresh new game | Prof. Oak rates a complete Kanto Pokedex, with or without Mew, as entirely complete, and one species short as not. |
| [`RegionTransitChaos.lua`](#regiontransitchaoslua) | fresh new game | Soft resets and power cuts inside FLY in all three regions, the Magnet Train, the S.S. Aqua and the hub attendants, with a full party, a full Items pocket and the wallet at an edge, continue with nothing lost and the crossing still works. |
| [`OldSavePass14.lua`](#oldsavepass14lua) | `fixtures/v15_p14_hoenn_feebas.srm`, `fixtures/v15_p14_johto_fly.srm`, `fixtures/v15_p14_kanto_dex.srm` (loaded by the suite) | Saves made on the ROM before stress pass 14 continue where they were saved, and pass 14's Prism Scale, Johto REGION DEX, Sky Charm keeper and Kanto PokeNav zoom fixes reach them. |
| [`DayCareRegionsStress.lua`](#daycareregionsstresslua) | fresh new game | Day Care and breeding at Route 117, Four Island, Route 34 and Route 5 with real input: deposits through each picker, the man's verdict and Egg spot, Egg moves, a Flame Body hatch met in the right place, full-party and 0-money refusals, levels and a move learned in care; a boxed Ditto with another trainer's Charmander, and a pair with no shared Egg group. |
| [`NameRaterRegions.lua`](#nameraterregionslua) | fresh new game | The Slateport, Goldenrod and Lavender Name Raters: NO, backing out of the picker, an Egg, another trainer's Pokemon, NO to a new name, an unchanged and an emptied name, a twelve-letter name typed on the keyboard, a second visit, and (Slateport) a Pokemon in a PC box. |
| [`DecorShopStress.lua`](#decorshopstresslua) | fresh new game | Lilycove 5F's doll clerk and Fortree's desk clerk one dollar short, at the exact price and with that decoration category's PC space full. |
| [`SecretBaseDecorFlow.lua`](#secretbasedecorflowlua) | fresh new game | Decorating the Route 118 red cave base as Brendan, then as May: place a desk, TOSS refused while in use, a soft reset at a chair's "place it here?" prompt after a save, then PUT AWAY. |
| [`FishingWaterKinds.lua`](#fishingwaterkindslua) | fresh new game | Old, Good and Super Rod at sea, lake, river, pond, cave and Safari Zone water in all three regions by day, and one spot per region at night: each bite is from that map's fishing table, a Safari battle only in Safari mode, no Safari step or ball spent by a cast, control back with the rod away. |
| [`FishingFeebasRoute119.lua`](#fishingfeebasroute119lua) | fresh new game | Feebas on Route 119 at the spot the save's trend seed picks (Emerald's algorithm reproduced over the shipped layout), level 20-25, the rest from Route 119's table; a neighbouring water tile never gives Feebas. |
| [`FishingChainStress.lua`](#fishingchainstresslua) | fresh new game | The fishing chain counter (a bite adds one, a nibble and a map load reset it), a bite with a full party and full boxes, soft resets at four points of a cast, and the rod used from the Bag at night and facing land. |
| [`FishingFastWaterSeafoam.lua`](#fishingfastwaterseafoamlua) | fresh new game | Every rod casts from Seafoam Islands' stairs into the running current (#1141). Runs `FishingRodEdgeStress.lua`'s fast-water case. |
| [`FishingRodEdgeStress.lua`](#fishingrodedgestresslua) | fresh new game | The rods refused facing a waterfall, a bite from a bridge and under one, an A/B mash through the bite prompt, casts with the follower out, and a refused ball with full storage in each region. |
| [`PartySurfWaterEdges.lua`](#partysurfwateredgeslua) | fresh new game | SURF from the party menu, A at the water and an Old Rod cast at fast water, Cycling Road, a waterfall, bridges and ordinary water in all three regions, and on every shore tile beside fast water; DexNav water searches and overworld wild Pokemon beside currents, a waterfall and bridges (row `PartySurfWaterEdges`; `PartySurfFastWaterShores.lua`, `PartySurfFastWaterShoresSevii.lua` and `PartySurfWaterEdgesDexNav.lua` run the rows of the same names). |
| [`BugContestTimeLastBall.lua`](#bugcontesttimelastballlua) | fresh new game | The contest's 8-minute limit running out during a battle: with the last ball thrown the contest ends once ("The contest is over!"), with a ball left "Time's up!" comes on the first step, never both. |
| [`BugContestEndReasonText.lua`](#bugcontestendreasontextlua) | fresh new game | What the Bug-Catching Contest announces when it ends early: retiring through the attendant, and a fifth real catch filling the party, must not say "Time's up!" with minutes left on the 8-minute clock. |
| [`HofPcMixedRegions.lua`](#hofpcmixedregionslua) | fresh new game | The Hall of Fame PC viewer at a Johto PC (the Emerald viewer's Johto branch) and the Viridian PC, paging three records inducted in Hoenn, Johto and Kanto (two, three and six members, one an Egg): member and record steps, both ends, A off the oldest and B mid-way back to the PC menu. |
| [`PokedexEmptyListEnds.lua`](#pokedexemptylistendslua) | fresh new game | REGION DEX with nothing seen from the region's dex is an empty list: the D-pad, A, LIST TOP and LIST BOTTOM must keep the cursor on row 0; with one row both ends land on it and open it. |
| [`DayCareMailPc.lua`](#daycaremailpclua) | fresh new game | Route 117 (and, through `DayCareMailRoute34.lua` and `DayCareMailRoute5.lua`, the other two Day Cares): a Mail holder handed over and taken back keeps its letter byte for byte. `DayCareRefusalPc.lua`: Route 117's refusals while the PC holds Pokemon, a boxed Pokemon taken through the storage picker. |
| [`RecallFullPcEggs.lua`](#recallfullpceggslua) | fresh new game | Gate recall into every PC box full with a full party, Eggs and a Mail holder: both previews list Eggs without their species, the exact six-for-six swap keeps every Pokemon, Egg and letter, and a short recall is refused with keep-current still crossing. |
| [`BagAfterTmMenu.lua`](#bagaftertmmenulua) | fresh new game | After the TM/HM pocket's USE/CANCEL menu: REGISTER in the same Bag visit and SELECT mounting the bike (twice), then the battle Bag opening on the TM pocket with its one-row CANCEL menu and a Potion used on the lead. |
| [`BagTmMenuPcDeposit.lua`](#bagtmmenupcdepositlua) | fresh new game | The TM/HM pocket's USE/CANCEL menu over the longest list the game can draw (all 58 machines, loaded by the game's own fill) on the first, middle and last row, every other pocket's menu straight after it, and the Bag the PC's ITEM STORAGE opens, where a TM and an HM are both refused as important items. |
| [`SecretBaseMidFlow.lua`](#secretbasemidflowlua) | fresh new game | Leaving the red cave base's PC flow at every prompt with B or NO (PC menu, PACK UP, DECORATE lists, placing, PUT AWAY, TOSS), the exit mat refused while a desk and a mat are held, walking out and back, both genders with a save and reset, then a seeded mash. |
| [`SecretBaseDeskLoad.lua`](#secretbasedeskloadlua) | fresh new game | Each of the nine desks loaded with a doll, a cushion and a second doll (plants and the small desks refused), then put away with them on it: the list, doll objects, flags, tiles and PC counts after, with saves and resets. |
| [`SecretBaseFullMove.lua`](#secretbasefullmovelua) | fresh new game | Filling the red cave base to sixteen decorations (the seventeenth refused), then as May moving the base with Secret Power: the old base emptied, the new base clean, every decoration still owned, and a NO to moving back. |
| [`NamingKeyboardStress.lua`](#namingkeyboardstresslua) | fresh new game | The naming keyboard for the player name, a box name and a Name Rater nickname: Select cycling every page, the automatic case flip, full names then B and Start, Back at 0 letters, all-space names and a seeded mash, each checked in save data and on screen. |
| [`MapCrawlHoenn.lua`](#the-mapcrawl-suites) | fresh new game | Runtime crawl of every Hoenn map (groups 0-33) through the real warp path, asserting the live field on each arrival. |
| [`MapCrawlKanto.lua`](#the-mapcrawl-suites) | fresh new game | The same crawl over Kanto and the Sevii Isles (groups 34-74). |
| [`MapCrawlJohto.lua`](#the-mapcrawl-suites) | fresh new game | The same crawl over Johto (groups 75-99). |
| [`MapCrawlHub.lua`](#the-mapcrawl-suites) | fresh new game | The same crawl over the World Transit hub (group 100). |
| [`MapCrawlHoennNight.lua`](#the-mapcrawl-suites) | fresh new game | The Hoenn crawl with the clock wound to 22:30, so night-gated objects are the ones on the map. |
| [`MapCrawlKantoNight.lua`](#the-mapcrawl-suites) | fresh new game | The Kanto crawl at 22:30. |
| [`MapCrawlJohtoNight.lua`](#the-mapcrawl-suites) | fresh new game | The Johto crawl at 22:30, where the day/night HIDE flags swap the object pairs. |
| [`MapCrawlHubNight.lua`](#the-mapcrawl-suites) | fresh new game | The hub crawl at 22:30. |
| [`FrontierFlightBadgeRegion.lua`](#frontierflightbadgeregionlua) | fresh new game | The badge that unlocks flight on a Battle Frontier map must be the campaign's, not Hoenn's: a Kanto, Johto or Hoenn player with that region's Fly badge flies with the SKY CHARM at home and must fly outside the Frontier gate too. |
| [`EvolutionStonePathsStress.lua`](#evolutionstonepathsstresslua) | fresh new game | Evolution stones down their awkward paths: a fainted mon, a wrong species, the last stone in the pocket, nicknames kept across the scene, the Pokedex flags in two regions, a cancelled evolution retried next level, the party screen and summary after, and a soft reset inside a Bag-started scene. |
| [`EvolutionHoldItemGates.lua`](#evolutionholditemgateslua) | fresh new game | The held-item gates on evolution: Everstone against a level-up and against a stone, the Linking Cord on the three trade evolutions and on a species that has none, Kadabra through an Everstone, friendship below and at the bar, and a Nincada holding an item when Shedinja arrives. |
| [`ChampionTicketGate.lua`](#championticketgatelua) | fresh new game | Olivine's ticket woman played by a real KANTO LEAGUE CHAMPION: the title earned in the Kanto Hall of Fame itself, then the AURORA TICKET and the Birth Island ship flag handed over on one A press, once. |
| [`JohtoHofSnorlaxRespawn.lua`](#johtohofsnorlaxrespawnlua) | fresh new game | A Route 12 SNORLAX knocked out for good, then the Johto league cleared twice: the first title restores nothing, the second puts both Kanto SNORLAX back and the encounter plays again. |
| [`HarborTicketLadder.lua`](#harborticketladderlua) | fresh new game | The World Transit Harbor Master's four tickets drawn one Hall of Fame at a time, out of order, repeated, and against a Key Items pocket packed to its cap. |
| [`MtSilverRedRetry.lua`](#mtsilverredretrylua) | fresh new game | The SILVER gate before and after the Johto title, the ROUTE 28 door, RED lost to with a Magikarp and then beaten, and the rematch that must not play a second Hall of Fame. |
| [`KantoLeagueRoomDoors.lua`](#kantoleagueroomdoorslua) | fresh new game | Each Kanto ELITE FOUR room entered at its own rung, its entry sealed and its north door shut, then the fight thrown: the whiteout must put the ladder back to the bottom. |
| [`KantoLeagueRoomDoorsLadder1.lua`](#kantoleagueroomdoorslua) | fresh new game | LORELEI and BRUNO beaten for real and both doors walked through. |
| [`KantoLeagueRoomDoorsLadder2.lua`](#kantoleagueroomdoorslua) | fresh new game | AGATHA and LANCE beaten for real, including LANCE's long room, whose sealed entry is the only one that was walkable to begin with. |
| [`KantoLeagueRoomDoorsCrown.lua`](#kantoleagueroomdoorslua) | fresh new game | The CHAMPION's room starting its own fight, the Hall of Fame, Continue, and a champion's rematch whiteout that must cost the ladder and nothing else. |
| [`FieldStateAfterWildBattle.lua`](#fieldstateafterwildbattlelua) | fresh new game | A wild battle started while surfing, on each bike and with a follower out, in all three regions: the avatar flags, the region's surf or cycling theme, the tile, the follower and a walkable field after the run, day and night and under a seeded mash. |
| [`CaveAndRodBattleReturn.lua`](#caveandrodbattlereturnlua) | fresh new game | A wild battle from Granite Cave with and without Flash and from the Old Rod on Route 104's beach: the flash level and the window after the battle, the water battle environment the rod picks, and the player back on foot facing the sea. |
| [`TrainerSightFieldReturn.lua`](#trainersightfieldreturnlua) | fresh new game | Route 116's Karen spotting the player mid-ledge-jump, on foot and on each bike: the avatar flags, the map or cycling music, the tile, the follower's catch-up, the beaten trainer still on the map and not challenging again, day and night and under a seeded mash. |
| [`RegionDexCountScreens.lua`](#regiondexcountscreenslua) | fresh new game | The Pokedex count drawn on the Trainer Card, in the save window and on the Continue screen, in all three regions, inside the Pokedex-grant scene and again after the National Dex turns on, read as screen pixels with a tamper control. |
| [`DexMilestoneRewards.lua`](#dexmilestonerewardslua) | fresh new game | The World Transit hub's Pokedex researcher at 149, 150, 299 and 300 caught and on a complete National Dex: each prize once, nothing before its threshold, and a full bag that refuses the prize without consuming the claim. |
| [`PyramidBagRefusalAdvice.lua`](#pyramidbagrefusaladvicelua) | fresh new game | The Battle Pyramid bag's "time and place" refusal gives the campaign's mentor, not DAD's, for a Kanto or Johto player. |
| [`FrontierCampaignTour.lua`](#frontiercampaigntourlua) | fresh new game | All seven Battle Frontier lobbies plus the Ranking Hall, Exchange Service Corner, Mart, Pokemon Center and reception gate, entered on a Kanto campaign and then a Johto one: each facility's own attendant talked to, the campaign region held and control returned. |
| [`MapWeatherBattleHandoff.lua`](#mapweatherbattlehandofflua) | fresh new game | Map weather handed to a battle and back: Mt Silver snow, the Route 111 sandstorm trigger, Route 113 ash and the Lake of Rage thunderstorm, each read as battle weather and field terrain and then as the map's own weather on the tile the battle left. |
| [`TrainerSightOnIceAndWater.lua`](#trainersightoniceandwaterlua) | fresh new game | A trainer spotting the player where an ordinary step cannot end: at the end of a Mahogany gym ice slip, and from the water onto a surfing player on Route 103. |
| [`TrainerLossAndResetEdges.lua`](#trainerlossandresetedgeslua) | fresh new game | Losing a real trainer battle on purpose (whiteout point, money, heal, his flag, the rematch) and the four-button reset held during the battle's intro transition and on the first frame the field comes back. |
| [`FieldStartFullStorage.lua`](#fieldstartfullstoragelua) | fresh new game | SWEET SCENT, HONEY, a smashed rock and a Headbutt tree each opening a wild battle with the party at six: the ball refused with every box slot taken, then caught into the one slot freed. |
| [`HubDexRewardTiers.lua`](#hubdexrewardtierslua) | fresh new game | The World Transit hub's dex researcher at every tier: the progress line, 150 (PP MAX), 300 (MASTER BALL), a complete dex with a full and an empty Items pocket (ten RARE CANDY and the promised diploma), the all-claimed line, and the tier-3 scene again under a seeded mash. |
| [`KantoAideDexGifts.lua`](#kantoaidedexgiftslua) | fresh new game | Prof. Oak's five aides: a dex with no Kanto entry in it, one species short, NO at the offer, a full Items pocket, the threshold, and a repeat visit, against the numbers and gift each one quotes. |
| [`DiplomaRepeatVisits.lua`](#diplomarepeatvisitslua) | fresh new game | Celadon's and Lilycove's game designers with an empty dex, with their own region complete, again in the same map visit, and again after leaving and returning. |
| [`PyramidFloorTrainerFlags.lua`](#pyramidfloortrainerflagslua) | fresh new game | One Battle Pyramid floor walked from trainer to trainer as a champion: a trainer whose own battled-bit is clear must battle when talked to, so two different trainers are beaten on one floor. |
| [`PyramidSevenFloorClimb.lua`](#pyramidsevenfloorclimblua) | fresh new game | A whole Lv. 50 Battle Pyramid round climbed floor by floor to the summit as a champion: the stairs on all seven floors, the battles the floors start, an item ball picked up, the Pyramid bag opened on a middle floor, and the Pyramid King fought at streak 21 for the Brave Symbol. |
| [`PyramidQuitWithoutSavingPenalty.lua`](#pyramidquitwithoutsavingpenaltylua) | fresh new game | The four-button reset held mid-challenge on a Battle Pyramid floor with a floor's streak already earned: Continue lands in the lobby, which disqualifies the run, hands the held BAG back and clears the streak and its active flag, leaving the champion's own state alone. |
| [`PikeChampionLoss.lua`](#pikechampionlosslua) | fresh new game | A Battle Pike challenge lost for real as a champion: the three entrants faint to real attacks in a room, the loss ends in the Pike lobby and not at a Pokemon Center, it moves no money, leaves no streak, pays no Battle Points, and the campaign, badges, champion flag and HARD difficulty survive it. |
| [`PikeChampionQueen.lua`](#pikechampionqueenlua) | fresh new game | The Battle Pike Queen fought as a champion: a seeded Lv. 50 streak of 14 puts Lucy in the seventh room of a real challenge, and her silver symbol, the eleven-point award and the champion's own state are read afterwards. |
| [`SafariJohtoLastBallPrompt.lua`](#safarijohtolastballpromptlua) | fresh new game | The Johto Safari Zone's out-of-balls prompt, which pass 17 never played: the last ball thrown in a real wild battle in Low Mid's grass, the prompt that follows, paying 500 to continue on Johto's own 500-step clock, declining, and the walk back out to the gate. |
| [`SafariEntryFeeAndRefusals.lua`](#safarientryfeeandrefusalslua) | fresh new game | All three Safari Zone counters refusing and admitting: money 0, one short, exactly 500 and 999,999, NO at the offer, a full party, two seeded mashes, and a refused player walking at the door to prove the counter is a turnstile and not a suggestion. |
| [`SafariKantoBaitHoldsMon.lua`](#safarikantobaitholdsmonlua) | fresh new game | The Kanto Safari Zone attendant's promise that BAIT makes a Pokemon less likely to flee, measured by feeding the same wild Pokemon bait on every turn and counting the ones that run anyway. |
| [`DojoHitmonBallsStayTaken.lua`](#dojohitmonballsstaytakenlua) | fresh new game | The Saffron Dojo's two Hitmon balls: one each, both takeable in one visit (#240's QoL), and neither standing there or handing over a second Hitmon after the room is left and re-entered twice. |
| [`CeladonPrizeMonsCoinsBox.lua`](#celadonprizemonscoinsboxlua) | fresh new game | Celadon's Pokemon prize clerk beyond the ABRA row `CeladonSlotsPrizes` plays: all five rows at their own price and FireRed's level, then a full-party prize boxed with and without the nickname keyboard, which her coins box stays open across, against the live window table. |
| [`IngameTradeRegionsStress.lua`](#ingametraderegionsstresslua) | fresh new game | All 17 in-game trades in three regions played through their own NPCs: the species asked and offered, the received Pokemon's nickname, OT, ID, gender, ability, held item, Mail, IVs, ball, level and METLOC_IN_GAME_TRADE, the Pokemon handed over gone, the flag set and the second visit silent; plus a wrong offer, an Egg offered, a decline, a boxed trade whose Mail goes to the PC, a held item given away, a save and soft reset, the summary memo and a seeded mash. |
| [`GoldenrodPrizeMonNicknameKeyboard.lua`](#goldenrodprizemonnicknamekeyboardlua) | fresh new game | Goldenrod's Pokemon prize clerk across the nickname keyboard with her coins box live: a party prize whose name is typed to the twelve-character cap, so substruct 0's `nickname11` and `nickname12` are written and the checksum repaired over them; the slot `getpartysize - 1` names, with five members already aboard; a refused nickname as the control; and a full-party prize that goes to the PC without a keyboard, all against the live window table. |
| [`SaveWindowHubLocation.lua`](#savewindowhublocationlua) | fresh new game | The place the save window names when the player saves in the World Transit hub, on both floors and after a Continue, with Slateport City as the named control. |
| [`ContinueSealedSceneEscape.lua`](#continuesealedsceneescapelua) | fresh new game | A Start-menu save, the player's own soft reset and Continue inside eight rooms whose only way out is a script, a trainer or one warp tile, each compared with a fresh entry to the same room. |
| [`ViridianTeachyTvGone.lua`](#viridianteachytvgonelua) | fresh new game | Viridian City's tutorial old man, talked to with no badge, with the BOULDERBADGE, and at the state a finished catching tutorial leaves: no box he prints may name the TEACHY TV, an item the FRLG port dropped and no save can hold. |
| [`MatchCallSafariZonesRefuse.lua`](#matchcallsafarizonesrefuselua) | fresh new game | A random Match Call paced for in all three Safari Zones and, as the control, in Mossdeep City: Hoenn's zone, Kanto's FRLG zone and Johto's HGSS zone must all refuse the call that Mossdeep must ring. |
| [`RubyPathFrlgBoulderRocks.lua`](#rubypathfrlgboulderrockslua) | fresh new game | Kanto's own FRLG-variant breakable rock refused with no badge and with every JOHTO badge, then smashed by the Marsh Badge alone. |
| [`RubyPathFrlgBoulderRocksCross.lua`](#rubypathfrlgboulderrockslua) | fresh new game | Ruby Path B2F crossed for real: two FRLG rocks smashed, Strength refused then granted at the boulder's own prompt, three FRLG boulders pushed, out by the B3F ladder. |
| [`RubyPathFrlgBoulderRocksPersist.lua`](#rubypathfrlgboulderrockslua) | fresh new game | A smash and a push, then a save, soft reset and Continue, then a map reload: the rocks stay smashed, the boulder comes back on its template tile. |
| [`RubyPathFrlgBoulderRocksMash.lua`](#rubypathfrlgboulderrockslua) | fresh new game | A seeded mash of every button through a smash and through a push. |
| [`RubyPathFrlgBoulderRocksFollower.lua`](#rubypathfrlgboulderrockslua) | fresh new game | A field move the follower performs, and where EventScript_FollowerSwap leaves the player. |
| [`BerryForestPouchGone.lua`](#berryforestpouchgonelua) | fresh new game | LOSTELLE's Berry Forest rescue played twice, with the Berries pocket full and with room: no box she prints may name the BERRY POUCH, a container the FRLG port dropped and no save can hold. |
| [`TownMapSafariFerryUnderwater.lua`](#townmapsafariferryunderwaterlua) | fresh new game | The TOWN MAP screen opened afloat on the S.S. AQUA, in the Magnet Train station, underwater off Route 124, in the Battle Frontier and inside all three Safari Zones: the right region's map, the player's own section under the cursor, both ends of the cursor range, a mash, and the field and heap back. |
| [`MatchCallRacesBattlesAndDoors.lua`](#matchcallracesbattlesanddoorslua) | fresh new game | A random Match Call raced against the two things that can take the same step: 300 steps of Route 110 tall grass with no Repel, every wild battle fled on the spot, and 200 steps on and off the Mossdeep Pokemon Center door. |
| [`MatchCallOnIceAndBike.lua`](#matchcalloniceandbikelua) | fresh new game | A random Match Call on terrain the player does not fully steer: 220 sliding tiles of Ice Path B2F, where no call may ring because every ice tile in the game is on a cave floor, and 220 steps of Route 110 on the MACH BIKE, where they must. |
| [`FastWaterSurfRefusal.lua`](#fastwatersurfrefusallua) | fresh new game | Pressing A on the fast water at Four Island's beach: the current-too-fast refusal must print for every party, and ordinary deep water must still offer SURF. |
| [`SurfWaterfallDiveMash.lua`](#surfwaterfalldivemashlua) | fresh new game | Surf on and off, a fainted Surf user, the Route 119 waterfall and a Route 124 dive, each driven through a seeded mash of every button. |
| [`FieldMoveBadgeMatrix.lua`](#fieldmovebadgematrixlua) | fresh new game | Every HM field move picked from the party menu in Hoenn, at the exact badge its own region's text names and one badge short, with the other two regions fully badged, and with ROCK CLIMB and DEFOG, which no badge can unlock. |
| [`FieldMoveBadgeMatrixKanto.lua`](#fieldmovebadgematrixlua) | fresh new game | The same matrix in Kanto, against FireRed's badge order. |
| [`FieldMoveBadgeMatrixJohto.lua`](#fieldmovebadgematrixlua) | fresh new game | The same matrix in Johto, against pokemonHnS's badge order. |
| [`CoinDeskBuyEdges.lua`](#coindeskbuyedgeslua) | fresh new game | The Celadon and Mauville coin desks with no COIN CASE and with one found in Johto: money 0, one short of each row, exact prices, 9,950 coins held (49 fit, for 980) and a full case, B and EXIT, and seeded mashes across many talks, each with the money, the coins and the clerk's exact last line. |
| [`PrizeCounterEdges.lua`](#prizecounteredgeslua) | fresh new game | Mauville's doll and TM counters, Celadon's item counter with 999 held and Goldenrod's Pokemon counter with full storage, plus every row of the Mauville and Goldenrod lists quoting the coins its purchase takes. |
| [`RouletteAndSlotsEdges.lua`](#rouletteandslotsedgeslua) | fresh new game | The Mauville and Goldenrod roulette tables at 0 to 3 coins, near and at 9,999, declined, and soft reset mid-spin, plus Mauville's slot machine at 0, 1, 2, 9,998 and 9,999 coins and through a mash and Celadon's at 0, 1 and 9,999, each banking the count the game showed. |
| [`EggGiftOfferEdges.lua`](#egggiftofferedgeslua) | fresh new game | The four Egg gifts (Lavaridge, Elm's aide, the Odd Egg, the Water Labyrinth) with six in the party and under a mash, refused and asked again, asked twice, with an empty party, on another region's campaign, across a save and soft reset, and (the aide) with the Items pocket full. |
| [`EggHatchStepEdges.lua`](#egghatchstepedgeslua) | fresh new game | The hatch step against a warp tile, a ledge, a trainer's sight line, the hub's stairs trigger, a Surf mount and dismount, each Safari Zone and its last step, a Frontier lobby, a save and soft reset, a typed nickname, NICKNAMES off and a mash. |
| [`DayCareAcrossRegions.lua`](#daycareacrossregionslua) | fresh new game | A Johto deposit withdrawn in Hoenn after a hub trip, at $999,999 and with a full party, with level-up moves past four known moves; Route 5 and Four Island holding Pokemon at once, paid at $0 and the exact fee. |
| [`FieldMoveBadgeMatrixFacing.lua`](#fieldmovebadgematrixlua) | fresh new game | A Hoenn campaign presses A on a Cut tree, a Rock Smash rock and a Strength boulder in all three regions, at a water edge (and the Battle Frontier shore), a waterfall, Route 124's deep water and B beneath it, a Route 41 whirlpool and a Route 29 Headbutt tree, with the right badge, another region's badge, none, the tool item, and with and without a capable Pokemon. |
| [`FieldMoveBadgeMatrixFacingKanto.lua`](#fieldmovebadgematrixlua) | fresh new game | The same facing matrix for a Kanto campaign. |
| [`FieldMoveBadgeMatrixFacingJohto.lua`](#fieldmovebadgematrixlua) | fresh new game | The same facing matrix for a Johto campaign. |
| [`FieldMoveBadgeMatrixMash.lua`](#fieldmovebadgematrixlua) | fresh new game | Seeded mashes of every button from the YES of each facing use (Cut per region, Surf, Waterfall, Dive, a whirlpool, a Headbutt battle) to control. |
| [`EggHatchAcroBikeRails.lua`](#egghatchacrobikerailslua) | fresh new game | An Egg hatching on the Acro Bike: Route 119's rails (mid rail, last tile, vertical, isolated stone), a moving bunny hop and a wheelie along a rail, a wheelie ledge hop, the Hoenn Safari Zone South rail and the North bumpy slope; position, bike state and riding on after the scene. |
| [`EggSummaryEntryPoints.lua`](#eggsummaryentrypointslua) | fresh new game | The SwSh summary on an Egg from the party menu, a PC box, the Route 117 Day Care box picker, the Route 34 party picker and the boxes R opens from it: the Info page only, Up/Down through Eggs on Info and past them elsewhere, seeded mashes, where B lands, and the Day Care never taking an Egg. |
| [`RematchOffersRegionTravel.lua`](#rematchoffersregiontravellua) | fresh new game | A Hoenn Match Call rematch request and a champion leader request carried through real hub crossings to Kanto and Johto, a VS Seeker use and battles there, a Johto save and Continue: both requests survive untouched and are fought on return, and the Kanto offers clear on the first map load. |
| [`VsSeekerEverywhere.lua`](#vsseekereverywherelua) | fresh new game | The VS Seeker on every kind of map in the three regions: 0, 99 and 100 charge steps, nobody or only beaten or only unbeaten trainers on screen, towns, caves, Safari Zones, the four route-typed maps FireRed refuses, surfing, the bicycle and the cycling road, the hub, underwater and Frontier maps, with mashes. |
| [`FrontierCampaignWaterPrompts.lua`](#frontiercampaignwaterpromptslua) | fresh new game | A Kanto and then a Johto campaign travel to the Battle Frontier through the hub attendant and the reception gate with real input, press A at the Frontier East shore and, surfing below the Frontier East falls, at the waterfall, against their own badge, the other banks, no badge, the tool item, and with and without a capable Pokemon. |

Every entry below is **`evidence`**: it asserts a real, load-bearing contract, and where a
discrimination check was run it is recorded in the entry. (The other tier the harness
recognises is `probe` — exploratory or diagnostic, where a failure may be a harness quirk.
There are no probe suites in the tree right now.)

### `SmokeBoot.lua`

symbols + lib load on a fresh build; boot to hub, empty party, step + object dump read correctly. The harness self-test.

### `HubIntroTour.lua`

A fresh game offers the tour on arrival. Declining releases the player on the crest. The Curator offers a replay before handing out the Hub Pass and Pokévial. The suite accepts the replay from two different adjacent tiles, checks all nine stops in order, then reloads the map and checks the guide's position, facing and movement state.

### `HubIntroTourFollower.lua`

The player brings a follower to the Curator and accepts his replay. All nine stops must run in order. The suite samples follower visibility and distance during the walk, then checks the guide is home after the tour and the player has control.

### `EscortStress.lua`

Every escort the hack ships outside the hub tour, started from its real trigger and then mashed: A, B, Start, Select, L, R and all four directions cycle every few frames from the moment the guide moves until the script context shuts down. Cherrygrove guide gent: decline at a coord trigger (state 1, gent stays), the talk re-offer from (57,9), and the Top / Mid / Bottom triggers, each ending on (41,16) with the gent removed, `FLAG_HIDE_GUIDE_GENT_CHERRYGROVE` set, the house copy shown and `VAR_CHERRYGROVE_CITY_STATE` 1. Violet Earl, talked to from the south and from the east (the only two open sides, and the two `VAR_FACING` cases the script switches on), both ending on (38,38) with Earl hidden. Pewter gym guide via the coord trigger, from the west, and from the Route 3 side, where `VAR_FACING` is WEST and the script skips the walk by design. Every run asserts no vblank stall or crash screen, Start never opened the menu mid-walk (so a mid-escort save is unreachable), the field callback never changed, the final tile, and that a real step lands afterwards. **The guide's removal is read at script end:** Pewter's script clears `FLAG_HIDE_PEWTER_CITY_GYM_GUIDE`, so he respawns home on the next camera update by design.

### `HubStairsGate.lua`

Issue #59 part C, the full staircase cycle live: a non-champion stepping onto the (2,14) apron is bounced back with the ACCESS DENIED message and control returns; a champion (flag set + map re-entered, so ON_TRANSITION disarms the gate) walks the same path, boards the escalator and rides to RegionHub_2F; the descent lands on (1,14) and `EscalatorWarpIn_End` auto-walks the player east onto the apron with control returned — the D1 guard behaviour on the new warp pair. ★ Two traps this suite paid for: a coord-event script that merely `end`s leaves the field controls LOCKED (script startup locks them and only a release path unlocks), so the admitted case must make the event stop MATCHING (the ON_TRANSITION var-arm idiom) rather than run a no-op branch; and `ensureFree()` beside an escalator RIDES it — prove control away from the tile.

### `DebugParty.lua`

Issue #44's debug party actions, in a real ROM. `DebugAction_Party_SetParty` filled `gParties` and never wrote `gPartiesCount`, so the game saw an empty party and the action failed **silently** — the menu just closed. This suite is the half `make check` structurally cannot cover: `battle_main.c` recomputes every party count from the array under `#if TESTING`, so the value self-corrects in a test build and the bug is only observable in a shipped ROM. Asserts the count on Set Party, that the follower spawns **on the same frame with no map reload** and is the party's lead (`graphicsId & 0x8FFF` == Wobbuffet), that Clear Party removes both count and follower, that Set → Clear → Set round-trips without leaving the map, and that a debug battle runs with a published player count. **★ Two traps this suite paid for:** the follower spawns *invisible under the player* and emerges on the first step, so sampling it after any `drain()` (which steps via `ensureFree()`) cannot tell "spawned hidden then stepped out" from "spawned visible" — sample before the drain; and Down + A pressed during the battle's send-out text is silently eaten, so the first run "opened" a party menu that was really still `Go! Buffie!` and the count assertion passed for the wrong reason. The menu is now proven open by `gMain.callback2` moving to `CB2_UpdatePartyMenu` and back, which a screenshot cannot establish — and closing it again is the anti-lockup check, since `maxMonIndex = count - 1` underflows to 255 at count 0.

### `VerifyBagLayout.lua`

Issue #24's expanded bag + item PC really shipped (Items 60 / Key Items 99 / PC 150), and a slot past the old 30-slot cap survives a save + core reboot.

> **Why pointer gaps and not just capacities:** `gBagPockets[p].capacity` is assigned from
> `BAG_*_COUNT` at runtime, so reading it back only proves the *constant* changed. What #24
> actually did was resize `struct Bag` inside SaveBlock1. Consecutive pockets are contiguous
> fields, so the gap between two pocket pointers **is** the earlier pocket's real slot count × 4 —
> that distinguishes "the header says 99" from "the save block genuinely holds 99". The suite also
> pins `bag` at `+0x6F8`, which is the runtime check on the `include/global.h` offset comments
> (they were stale for the whole life of the expansion and read `0x568`, a pre-expansion value).

> **Occupancy is seeded by a direct RAM write, deliberately.** Driving `PC/Bag → Fill…` was
> tried first and is not usable as evidence: debug submenu cursor state is documented to persist
> between opens, so a run where the fill silently never fires reports `occupied=0` — which is
> indistinguishable from a real defect. It produced exactly that false negative once.

### `VerifyBedroomPC.lua`

Issue #55's playtest checklist — all four bedroom PCs on one fresh new game. `6d86b3c2` stopped New Bark and Pallet offering a DECORATION entry the decoration system was never adapted to, by adding a third top-menu table selected on `gMapHeader.mapLayoutId`, and shipped without ever being run. **★ The load-bearing assertion is the table POINTER, not the count:** `sBedroomPC_NoDecorOptionOrder` and `sPlayerPC_OptionOrder` have identical contents *and* an identical count (both `{ITEMSTORAGE, MAILBOX, TURNOFF}`), so only the pointer distinguishes them — which is why `PlayerPC_TurnOff` (`src/player_pc.c:518`) must compare pointers while `InitPlayerPCMenu` (`:423`) must stay a row-count test (the two window templates differ in nothing but `.height` 6 vs 8). The two tests genuinely go in opposite directions and the suite checks both keys independently, plus `gWindows[sMenu.windowId].window.height == 2 × rows` for the "snug box" — which is assertable in RAM, not screenshot-only, because `AddWindow` copies the template verbatim. TURN OFF is verified by watching `sGlobalScriptContext.scriptPtr` enter the map's own shutdown script: if the pointer test were ever converted to a count test, both 3-option bedrooms would fall through to `ScriptContext_Enable()` and no script would run, which is exactly what that watch catches. **★ Both Littleroot bedrooms are gender-gated** (Brendan's MALE-only, May's FEMALE-only), so one run covers all four by seeding `SaveBlock2.playerGender` (+8). **★ Two pre-existing New Bark defects it had to be written around, neither caused by the fix:** #57 — its PC reuses Littleroot Brendan's gender-gated script, so a female player can never open it (the suite asserts the bug's *presence*, so it turns red the day #57 is fixed); #58 — its PC tile is metatile 648, behaviour `MB_NORMAL`, and the map holds no `MB_PC` tile, so the screen never animates and a `tileAt` "screen turned off" assert would pass on a build where the shutdown script never ran. New Bark asserts the tile is *inert* instead. **★ Use New Bark warp 1, never warp 0** — from (9,2) every southward route crosses the `coord_event` wall-clock triggers at (9,3)/(10,3), which hijack the run. **★ Never `F.pick`/`F.menuLive` on the 3-option menu** — they press Down to probe, and `Menu_ProcessInputNoWrap` *clamps* instead of wrapping, so a cursor driven past row 0 can never return. Full doll *placement* is deliberately not claimed: the shipped change cannot reach it, so the suite asserts the boundary of the changed code (DECORATION is present and really enters `DoPlayerRoomDecorationMenu`).

### `VerifyPCScreen.lua`

Issue #47's building-PC screen animation, on the two layouts that were broken. Johto centres picked their PC metatile by **region**, so "not Kanto" fell through to Hoenn's `METATILE_Building_PC_On` (5) — and mt 5 in `gTileset_Johto_Building` is a plain `MB_NORMAL` wall, which is why the reported symptom was both "the screen looks wrong" *and* "I couldn't use it again until I left and came back": the tile stopped being a PC, and only a map reload restored the blockdata. `RegionHub`'s PC had a second, unrelated failure — `IsBuildingPCTile` hardcoded `isFrlg = FALSE`, so the hub's **u32** attributes were read as u16 and its PC reported behaviour `0x5A` instead of `MB_PC`, so neither detector fired and it never animated at all. The suite reads the **live map grid** (`gBackupMapLayout`) across the whole 5-flicker cadence rather than screenshotting, because the wrong metatile still draws *something* — a screenshot assert would pass on the broken build. The load-bearing checks are the ones that fail on the old ROM: mt 4/5 must **never** appear at a Johto PC tile, the tile must still read 98 after the PC closes, and the PC must **re-open without leaving the map**, which is the user-visible regression itself.

### `OwMonSprites.lua`

Issue #49's map-placed overworld Pokémon, on seven Johto maps (Route 35, Route 36, National Park, Ecruteak City, Bellchime Trail, Route 46 and the Whirl Islands' Lugia chamber). All 741 were authored with `OBJ_EVENT_GFX_OW_MON`, which has no `OBJ_EVENT_MON` bit, so `GetObjectEventGraphicsInfo` skipped `SpeciesToGraphicsInfo` and indexed `gObjectEventGraphicsInfoPointers[]` onto `gObjectEventGraphicsInfo_Follower` — `TAG_NONE` tiles, `OBJ_EVENT_PAL_TAG_DYNAMIC` palette, no `.images` — and nothing fills those slots for a map-placed object, so the sprite drew whatever was resident. The assertion is on the **bit**: pre-fix every one of these objects reads `graphicsId == 240` with bit 14 clear, so the suite fails against the old ROM instead of passing on nothing. It then checks the masked species against the exact set each `map.json` places, because `OW_SUBSTITUTE_PLACEHOLDER = TRUE` makes a *wrong* species a silent Substitute doll rather than a crash. Counts are deliberately not asserted exactly: only the nearest objects spawn (`OBJECT_EVENTS_COUNT` 16 against up to 64 templates — BellchimeTrail sits at exactly 64) and the whole `FLAG_NIGHT_POKEMON` half is hidden, so an exact count would be flaky by construction; ≥1 spawned plus "every spawned one is legitimate" is the honest pair. Screenshots per map cover the visual half of the acceptance.

### `VioletMart.lua`

Issue #48's Violet City mart clerk. The clerk ran `pokemart 0`, so `SetShopItemsForSale(NULL)` tripped its `assertf` and blue-screened right after "How may I serve you?" — a runtime-only failure that built, linked and booted clean, which is why a playtest was the only thing that ever found it. Asserts on `sMartInfo`, not on a screenshot: the assert's own recovery block leaves `itemCount` at 0 with the dummy list, so requiring a specific non-zero count and the exact item ids fails against the old build instead of passing vacuously. Covers **both** stock tiers, including the one normal play cannot reach — the shared Cherrygrove script branches on `VAR_NEWBARK_TOWN_STATE >= 5`, and New Bark's only land exit is gated on Mom's farewell (the sole writer of 5), so the 2-item tier is dead data in a real playthrough. A debug warp arrives with the var still 0 and gets it for free; the run then writes 5 and re-opens to check the 4-item list players actually see, which is also what proves the region-var write reached `GetVarPointer`'s SaveBlock3 branch rather than agreeing with itself. **★ Two traps this suite paid for:** `sMartInfo` is a `static` that KEEPS the last shop's list after it closes, so a second read returns the first shop's stock unless it is cleared first; and `gText_HowMayIServeYou` is `"Welcome!\pHow may I serve you?"` — the `\p` is a page break that waits for a button, so a single A press opens the conversation but never reaches `pokemart`.

### `JohtoDayNightWorld.lua`

The rest of issue #52's playtest checklist, which #56 inherited and which nobody had ever run. Covers the two remaining `setmaplayoutindex` swaps (`MtSilver_SummitDay`, `GoldenrodCity_DepartmentStore_7F` — TinTowerRoof.lua has the third) in both directions, and three human NPCs that had never once spawned for any player: Route 35's Policeman Dirk (local id 8, three tiles from warp 2, so no navigation), and the Goldenrod Underground haircut brothers — a genuine day/night **pair** on one column, which is the strongest available shape because the negative half is asserted too. **★ Every warp deliberately targets a different map than the current one**, because `warpTo`'s success test is group+map only: called while already on the target it returns true having warped nobody *and* leaves the debug menu open, which then silently eats every later step. That is why the day and night passes are interleaved instead of run map-by-map. The Underground needs exactly one step down before sampling: from warp 2 at (12,10) the spawn window (`y in [py-7, py+9]`) reaches the night brother at y=16 but misses the day one at y=20 by a single row. `TRAINER_KEITH` (Route 34) and `TRAINER_JAMIE` (Route 39) are deliberately **not** covered — both sit ~30 tiles from their nearest warp, which is navigation cost behind no new mechanism.

### `JohtoDayNightLive.lua`

Issue #56 item 1: Johto's day/night world updates **without a map reload**. #52 shipped `UpdateJohtoDayNightFlags()` into the two map loaders only, so crossing 19:59 → 20:00 while standing still changed nothing on screen. Route 37 is the bed because it is unusually clean: local id 5 (VULPIX, `FLAG_NIGHT_POKEMON`) and local id 11 (PIDGEY, `FLAG_DAY_POKEMON`) sit on adjacent tiles three rows above warp 0, and only four of the map's 18 templates fall in `TrySpawnObjectEvents`' window from there — two of which are `LIGHT_SPRITE`s that take no `gObjectEvents` slot — so there is no slot pressure to confound a "did it spawn" check. **The "no map reload" clause is proved by polling `gMain.callback2` on every frame of the wait**, because every reload path in the engine (`CB2_LoadMap`, `CB2_ReturnToField`, a battle) swaps it away from `CB2_Overworld`; no positional check could establish it, since the player never moves either way. The flip is driven **both** directions, which rules out a one-shot latch that fires once and never re-arms, and it carries the **polarity** check that no compile-time gate can: an inverted build compiles, boots, tints correctly and inverts the whole world. A final phase covers item 3 — Continue — where the discriminating assertion is that the stale **day** mon is *gone*: `SpawnObjectEventsOnReturnToField` replays the saved `gObjectEvents` array verbatim and never re-reads the hide flags, and the camera update only ever ADDS objects, so nothing but the latched refresh can remove one that is in view. That phase must call `boot(group, keepScene = true)`: the default cleanup runs `ensureFree()`, which **steps the player**, and a step runs the camera update's own `TrySpawnObjectEvents` — spawning the night mon for a reason unrelated to the fix and making the check vacuous. **★ Two clock levers, and you need BOTH — this suite failed once for getting it wrong.** `SaveBlock2.localTimeOffset` (`+0x98`) is the only lever that survives a warp, because `LoadMapFromWarp` zeroes `sHoursOverride` at `src/overworld.c:989`, eighteen lines *before* the day/night hook at `:1007`; `gLocalTime = sRtc - localTimeOffset`, so winding the offset forward winds the clock back. But the offset **is save data**, so winding it after saving is undone by the reload — the first run of the Continue phase duly reported `resumed: clock 14:30`. Building "a save whose flags disagree with its own clock" (which in real play comes from the RTC advancing while the game is off) therefore needs `sHoursOverride`, which lives in **EWRAM and is not saved**: wind the offset to night, override the displayed hour back to day, save, then `client.reboot_core()` clears the override and the reloaded save reads night against day flags and day objects. **★ The TOD tick is not once a minute:** `gTimeUpdateCounter` is `3600 / FakeRtc_GetSecondsRatio()`, measured at **180 frames (~3 s)** on this config, which is why the suite's waits complete in ~150 frames rather than ~3600. Zero the counter to force a tick on the next frame, which is what `SetTimeOfDay` itself does.

### `NationalParkTiles.lua`

Issue #53's metatile-attribute width, on the worst-affected layout. `MapGridGetMetatileAttributeAt` took the width from `mapLayout->isFrlg`, but the width belongs to the **blob**: National Park is a `"johto"` layout whose primary is `gTileset_General_Frlg`, natively u32, so it was read at u16 stride — metatile `m` landing on byte `2m` made even ids return another metatile's behaviour and odd ids return ~0 = `MB_NORMAL`. 455 of the map's 2688 tiles were wrong. The load-bearing checks are the two **arrow warps**, because they are deterministic and they were a softlock: `TryArrowWarp` needs `IsArrowWarpMetatileBehavior` and `TryStartWarpEventScript` needs `IsWarpMetatileBehavior` — which does not include arrow warps — so with (12,49)/(13,49)/(40,19) all reading `MB_NORMAL` none of the park's five warp events could fire by either route, and entering it was a one-way trip. The grass half covers the acceptance clause: 207 walkable encounter tiles became 412, and the suite walks the 22-tile band at y=29 that the fix creates, after a 35-step control walk over tiles that are non-encounter under **both** reads — so the first battle of the run cannot be "a battle happened after walking about". **★ Four traps this suite paid for, three of which made a correct fix look broken:** the Bug Contest layout's four south-gate tiles carry a `coord_event` (the attendant's retire prompt) and `TryStartStepBasedScript` runs coord events *before* the arrow-warp check, so `MB_SOUTH_ARROW_WARP` is unreachable there by design and asserting it fails on a working build — that phase now checks the retire prompt instead, as a regression test; an alternating two-tile grass probe spends half its steps on bare ground and duly reported a battle starting on the bare tile, hence the contiguous band; **there is no `BATTLE_TYPE_WILD` bit** — a wild single battle is exactly `BATTLE_TYPE_IS_MASTER`, so `flags == 0` is not the test; and `gBattlersCount` is still 0 the frame the overworld callback drops, so it must be sampled after the transition settles or a real battle reads as none. Also: the park places 15 overworld Pokémon and walking into one starts a wild battle from any tile, so the suite dumps its neighbours at battle start and refuses the attribution if a map-placed mon was in bump range — **excluding the follower by local id (254), because the debug party's Wobbuffet lead makes the player's own pet carry `OBJ_EVENT_MON` too.**

### `TinTowerRoof.lua`

Issue #50's deletion of `MAP_TIN_TOWER_ROOF_NIGHT`, driven at **both** day/night states on one fresh new game — **and, since issue #56 item 2, driven by the real clock rather than by hand-seeded flags.** #52's map-load hook recomputes both flags from the RTC before `ON_TRANSITION` runs, so the old seed was overwritten in flight and whichever pass disagreed with the wall clock had to fail, at every hour; it was BizHawk-only, so CI could not see it. The suite now winds `SaveBlock2.localTimeOffset` and asserts the flags as an **outcome**, which is strictly stronger and is what #52's acceptance actually asked for. It asserts the player still lands on `MAP_TIN_TOWER_ROOF_DAY`, the map that owns the Ho-Oh scripts. It then proves the roof still *works*: the layout swaps to the now **map-less** `LAYOUT_TIN_TOWER_ROOF_NIGHT` (which is why its `layouts.json` entry had to stay), `ON_TRANSITION` clears `FLAG_HIDE_HO_OH`, the kimono coord event fires, and Ho-Oh descends to (10,6) on both layouts — the descent being pure Day-map script, i.e. exactly what the deleted twin could never have run. Also pins the D3 weather fix (`WEATHER_SUNNY` by day, `WEATHER_NONE` by night), which `setmaplayoutindex` cannot do on its own. The Ho-Oh **battle** is deliberately not driven: a fresh save has an empty party and `BattleSetup_StartLegendaryBattle` has no 0-party guard. **★ Three traps this suite paid for:** `warpTo` checks group+map only, so calling it while already on the target map returns true having warped nobody *and* leaves the debug menu open, silently eating every later step; TinTower_8F **has wild encounters**, so a step along the only westward corridor is intermittently eaten (the stationary `MOVEMENT_TYPE_TOWER_BEAM` Rayquaza is a red herring — that constant is `#define`d to `MOVEMENT_TYPE_NONE`); and Ho-Oh reaching (10,6) is the *middle* of the cutscene, not the end, so asserting there catches the player still under `lockall` — with kimono girls on three sides, `ensureFree()` can never report free, so an actual northward step is the release test.

### `OlivineHarborBoard.lua`

Issue #79's credential on the OLIVINE harbour board's BATTLE FRONTIER row. `OlivinePort_EventScript_ChoseBattleFrontier` was the one row of the six with no gate at all — the three island rows each do `checkitem` + `goto_if_unset FLAG_ENABLE_SHIP_*` and this one went straight to `call OlivinePort_EventScript_EnterShip` — so anyone who could open the board (`VAR_SSAQUA_STATE >= 7`) sailed to the Frontier for free. It now checks `ITEM_SS_TICKET` in the siblings' exact shape (`checkitem`, then `bufferitemname` because `OlivinePort_EventScript_Sailor_NoCredentials` prints `{STR_VAR_1}` three times, then the branch). One fresh new game, one seeding of the board state (`VAR_SSAQUA_STATE = 7`, `VAR_NEWBARKTOWN_LABSTATE = 11`, `FLAG_HIDE_OLIVINE_PORT_OAK` because PROF. OAK stands on the *exact* tile the player must occupy), two passes: **with** the ticket — put in the bag through the debug give-item spinner before anything moves — the row still boards and still lands on `MAP_BATTLE_FRONTIER_OUTSIDE_WEST`, which is the no-regression half a refuse-everybody gate would fail; **without** it the same row refuses, the player is still standing in `MAP_OLIVINE_CITY_PORT_INSIDE`, a box opened, and the box *names the ticket* — `bufferitemname`'s effect is asserted, not assumed, by seeding `EOS` into `gStringVar1[0]` beforehand so the check cannot pass on a stale buffer (which branch ran and what it printed are two different claims, and `OlivinePort_Text_NoPass` prints `{STR_VAR_1}` three times) — and control comes back. Segment A also carries the two guards this file's own header comment demands of anything near its `warpsilent`s: `gMain.vblankCounter1` still ticking (the only reliable assert-screen detector — `AssertfCrashScreen` busy-loops *inside* `CB2_Overworld`, so `F.ow()` reads green with the crash screen up), and the persisted region **unchanged**, which is issue #69's "this row makes no region claim" decision made assertable. Stash-verified: with the `scripts.inc` hunk removed and the ROM rebuilt the suite scores **18/20**, both failures in segment B and both naming the defect — `gStringVar1[0]=0xFF` (the seeded EOS survived, so `bufferitemname` never ran) and `grp=26 map=4 pos=(20,67)` (the ticketless player standing on the Frontier dock). **★ The gate deliberately omits `FLAG_HOENN_CHAMPION`**, which the Hoenn-side `BattleFrontier_OutsideWest_EventScript_FerryAttendant` demands on top of the ticket: that is Hoenn's champion bit (`FLAG_SYS_GAME_CLEAR` is the any-region first-HOF bit; GameClear sets it from Johto too), and a Johto champion is given `FLAG_IS_CHAMPION` / `FLAG_JOHTO_CHAMPION` instead (`JohtoPokemonLeague_HallOfFame/scripts.inc:61-62`), so a literal mirror would shut the row for precisely the players the board exists for — which is why this suite sets no Hoenn champion flag and still expects the first pass to sail. **★ Four traps it paid for.** The one that mattered: **`F.step()` is a coordinate-CHANGE detector, and `OlivinePort_EventScript_EnterShip` walks the player two tiles onto the boat with `applymovement`** — so a "press B until a step lands, then read the map" loop breaks out mid-cutscene, samples the map hundreds of frames before the `warpsilent`, and reports OLIVINE. The first version of this suite scored a full 17/17 against the *pre-fix* ROM for exactly that reason (the tell was `pos=(8,18)`, the boat tile, in its own detail string); the refusal is now settled on a fixed B-press budget that only stops early if the player really leaves the map. Then: `sMenu` is a **static that keeps the last menu's fields**, and this suite opens the same six-row board twice with only debug-menu (ListMenu) traffic in between, so the second wait returns true on its first probe against the *first* pass's `maxCursorPos` unless both it and `cursorPos` are zeroed first — the same trap `VioletMart.lua` pays for with `sMartInfo`; `lib`'s `menuLive()`/`pick()` are unusable on this board at all, because it is `message` + `waitmessage` + `multichoice` and their Down-probe lands mid-typewriter, letting the A press behind it select row 0 = VERMILION; and the berth corridor is one tile wide, so `ensureFree()`'s Left/Right always reports stuck and a vertical step is the freedom probe. The ticket is taken back by a direct write of `0` over the key-item slot's **id** (`{u16 id, u16 quantity}`, only the quantity is XORed against the encryption key, `src/item.c:66`), there being no debug remove-item action.

### `OlivineSeaBorder.lua`

Olivine City (52x72) connects to Route 40 on the left (covering x < 0), Olivine Port Outside below at offset 5 (x 5..36) and Route 39 above, so nothing covers x 0..4 or x >= 37 below the city or x >= 52 beside it, and the camera draws Olivine's own border there. That border was four tree metatiles (inherited unchanged from pokemonHnS), so surfing into either sea corner showed a hard-edged block of forest in open water. Route 40, the port and Route 41 all use deep-sea metatile 0x051 as their border, and Olivine now does too. The suite gives a level-100 Lapras, holds `VAR_REPEL_STEP_COUNT`, and reaches each corner with a debug warp to a coordinate (`sWarpDestination` held at `WARP_ID_NONE` so `SetPlayerCoordsFromWarp` takes its x,y; arriving on water starts Surf), then takes the last steps with real input so the camera draws the corner as it scrolls. **Oracle:** for every uncovered cell on screen (`gBackupMapLayout` holds `MAPGRID_UNDEFINED`), the eight tile entries `DrawMetatile` wrote to `gOverworldTilemapBuffer_Bg1/2/3` (at the slot `MapPosToBgTilemapOffset` derives from `sFieldCameraOffset`) must equal those of an open sea cell on the same screen, meaning a covered cell whose metatile behaviour is `MB_OCEAN_WATER` and whose collision is clear. It also requires the uncovered cells to lie only in the expected corner, which pins the premise that the port connection covers x >= 5. **Three segments.** South-west warp-in at (8,69), walked to (4,71): 30 gap cells. The crossing: from Route 40 (31,39), swim east across the connection to (4,71), then a Bag round trip to force `DrawWholeMapView`. This is how the worldB2 campaign saw a block seven tiles wide: `CameraMove`'s `MoveMapViewToBackup` copies Route 40's view into Olivine's grid, `MAPGRID_UNDEFINED` cells included, so x 5..6 lose the port connection and also draw the border (42 cells). South-east warp-in at (46,68), walked to (46,71): 100 cells. **Discrimination:** unfixed 12/15 (all three draw checks; trees signature `0013.018A.0001.019A...`), fixed 15/15. `ValidateBorderTerrain.py` (`make validate`) is the host-side scan for the same class across every map.

### `JohtoSealedSea.lua`

Cherrygrove City, Route 26 and Route 34 (pokemonHnS layouts) each have sea that runs off an edge no connection covers, so the camera would draw the map's tree or rock border there. Screenshots of forest or rock squares in open sea came from debug warps into that water, which no player can reach: Cherrygrove's west channel sits behind rocks at x 2..7 and its outer bay behind the rock line at y 25; Route 26's south-east bay and bottom rows sit behind two diagonal rock staircases and the rock line at y 74..76, and Route 27's rock line at y 33 seals the sea that leads into them; Route 34's strip at y 0..1 sits behind the fence at x 24 and Goldenrod's harbour wall. `ValidateBorderTerrain.py` floods every map from its warps and reaches the same verdict on the data; this suite checks it on the engine. It gives a level-100 Lapras, holds `VAR_REPEL_STEP_COUNT`, warps to a reachable coordinate and walks or surfs to the reachable cell nearest each corner with real input. **Oracle:** each step past the seal is refused (position unchanged), and no cell on screen (15 columns, 4.5 rows either side, half rows included) holds `MAPGRID_UNDEFINED` before or after the probes, so the border is never drawn where the player can look. Six segments: Cherrygrove west (7,10) and south (8,24), Route 26 bay seam (28,60) and beach seam (15,73), Route 27 rock line (100,32), Route 34 fence (25,0). **Discrimination:** no game data changed, so the suite passes on both sides (27/27). A tamper run that clears the collision of the one rock at Route 26 (29,60) at runtime lets the player through: the seal check fails, and at (38,80) the screen holds 117 undefined cells that draw the rock border (1/3).

### `OlivineShockWave.lua`

Olivine City's TM Shock Wave ball (object 21) stood at (48,69), open sea in a pocket (x 31..48, y 67..71) that rock walls seal: x 29..30 on the west, row 66 on the north and the port's rocks below. pokemonHnS gives Shock Wave from the Olivine Lighthouse ball and parks this second ball, on the same flag, at (53,47), off the east edge of the 52-wide map; #177 rewired the lighthouse ball to TM Bulk Up, and 74416d2c4d moved this one into the pocket to make Shock Wave obtainable. `ValidateReachability.py` found the pocket unreached: only a Sky Charm landing on the pocket's one mis-tagged sea tile (36,70), metatile 0x050 tagged `MB_NORMAL`, gets in, and the player then walks on the water. The ball now stands at (43,50), the reachable cell nearest the HnS position, at the east end of the lighthouse yard. The suite gives a level-100 Lapras, holds `VAR_REPEL_STEP_COUNT`, and starts each segment with a debug warp to a coordinate (arriving on water starts Surf). **West seam:** surf down the channel beside the pier to (28,69); three presses east into the pocket leave the player at (28,69). **North seam:** surf to (35,65); three presses south leave the player at (35,65). **Collect:** walk from (39,52) up and east to (42,50), face east, press A. **Oracle:** the TM Shock Wave slot count goes from 0 to 1. **Discrimination:** unfixed 9/10 (`tm_shock_wave_picked_up`, slots 0 -> 0), fixed 10/10.

### `SSAquaKantoCrossing.lua`

Issue #65's S.S. Aqua Kanto disembark, both directions, on one fresh new game. **It boards for real first** (issue #70): from a pre-voyage save — `VAR_NEWBARKTOWN_LABSTATE = 11` for the A1 gate (below it the sailor takes the `NotSailingYet` branch and nothing is tested), `VAR_SSAQUA_STATE = 0`, and `FLAG_HIDE_OLIVINE_PORT_OAK` set because PROF. OAK stands on the *exact* tile the player must occupy — it puts `ITEM_SS_TICKET` in the bag through the debug give-item spinner and walks `OlivinePort_EventScript_Sailor` → `..._Sailor_MaidenVoyage` aboard the S.S.AQUA. That is the site #67's `warpsilent`-without-`waitstate` assert actually shipped on: five of that file's six warps were unreachable dead code and this is the one on the live post-League path every new Johto champion is sent down, and until now the fix was proved only **by shape** — the repeat crossing below runs the identical `call`/`warpsilent`/`waitstate` sequence — never by executing the site. Then, from a state 6 restart: seeds `VAR_SSAQUA_STATE = 6` (a finished maiden voyage), boards at the cabin door and walks the corridor to the 1F door sailor; he lands the player in `MAP_VERMILION_CITY_PORT_INSIDE` — a map this issue created — whose `ON_FRAME` arrival scene advances the var to 7. The terminal exit lands at (34,32) on the eastern ferry pier. The player walks into the city, visits the pier sailor for directions, and follows the south arrow back into the terminal. The berth sailor takes them to Olivine, and finally through the `>= 7` harbour menu (asserted as six rows via `sMenu.maxCursorPos`, which was unreachable dead code before) picking VERMILION for a second crossing that must NOT re-run the arrival scene. Three more legs cover what the crossing dragged in: `MAP_LILYCOVE_CITY_HARBOR`'s new `ON_TRANSITION` region claim, entered with `gCurrentRegion` **and** `SaveBlock2.currentRegion` both forged to JOHTO (both, or the warp restores the one you did not write); the terminal's own boarding cutscene driven with a **follower** out, which is a fresh copy of Olivine's and had never run in a shipped ROM in either place, while the cutscene does `removeobject OBJ_EVENT_ID_PLAYER` + `SpawnCameraObject` with a second object tethered to the player; and the event islands' new two-homes return, driven from Birth Island's harbor in **both** directions — Johto-booked sails home to Olivine, Hoenn-booked still sails to Lilycove, which is the no-regression half. The flagheap decision — the riskiest judgement in the change — is asserted rather than argued: the whole SaveBlock1 flag array and the whole SaveBlock3 region-var array are snapshotted across the disembark (with Kanto's badge bytes pre-seeded so a mis-based write cannot land on zeroes and hide) and diffed byte for byte; the flag array must not move at all and the only region-var bytes allowed to move are `VAR_SSAQUA_STATE`'s. **The load-bearing assertion is `SaveBlock2.currentRegion` on every leg**: `src/region_switch.c`'s INVARIANT requires each cross-region entry to pass through `SetCurrentRegion`, `ResyncCurrentRegionFromMap` prefers the PERSISTED region so nothing would ever repair it, and the symptom — a Johto champion's HARD `VAR_DIFFICULTY` tier applied to first-run Kanto gyms — is invisible on screen. **★ Four traps this suite paid for:** warping to SSAqua_1F **warp 0** materialises the player on the ship's exit arrow-warp at (29,1), sharing the tile with the door sailor who is the only thing keeping players off it — the first Up press then rides it back to Olivine and the test proves nothing; use warp 1 (the cabin door) and walk. `lib`'s `dismiss()`/`ensureFree()` prove control with a Left/Right step and **both** port berths are one tile wide, so they always report stuck — step vertically instead. Every boarding cutscene contains a blocking `MSGBOX_DEFAULT`, so a poll loop that presses nothing waits forever in front of "We're departing soon" — and PROF. OAK stands in Olivine's berth corridor until his National-Dex scene runs, so a fresh save must set `FLAG_HIDE_OLIVINE_PORT_OAK` *before* the warp that rebuilds the object set. The suite is also what caught the `warpsilent`-without-`waitstate` assert (`src/script.c`'s "leaving script while a warp is in progress") on all six Olivine harbour warps — including the live maiden voyage — which blue-screens in the **shipped** ROM, not just a debug build. **★ Three more traps, all paid for by the maiden-voyage leg:** `F.spin(h, t, o)` does **not** mean `100h + 10t + o` on the item-id field. It floors the digit with six Downs before building the value back up and `Debug_HandleInput_Numeric` clamps at `min`; the warp spinners pass `min = 0`, but the item-id field passes `min = 1` and starts at 1 (`src/debug.c:2698`, `:2667`), so it yields `1 + 100h + 10t + o` — `ITEM_SS_TICKET` (727) needs `spin(7, 2, 6)`, and `spin(7, 2, 7)` silently hands over item 728 and gets `OlivinePort_Text_NoTicket` instead of a voyage. **`gMain.callback2` is not an assert-screen detector**, which is the trap that would have made the whole leg vacuous: `AssertfCrashScreen` (`src/assertf.c:436`) sets `REG_IME = 0` and busy-loops on `REG_VCOUNT` waiting for START *inside* `CB2_Overworld`'s own call stack, so `F.ow()` still reads `CB2_Overworld` with the crash screen up and would **pass** against exactly the build the leg exists to fail. What stops is the main loop — interrupts off means `VBlankIntr` never runs and `gMain.vblankCounter1` freezes — so that is what the suite samples, and nothing in the leg may press Start until its final park-ashore warp, because the screen is resumable and Start dismisses it. One precondition worth stating outright, since the leg's whole discriminating power rests on it: `assertf` compiles to `(void)0` under `#if RELEASE` (`include/assertf.h`) and `RELEASE` is set only by `make release`/`tidyrelease`, so this catches the regression against the `make modern` builds `_pwtest` actually drives — against a true `RELEASE` build the assert is absent and the leg would go green. And the voyage leaves the player **on** `MAP_SSAQUA_1F`, where `warpTo`'s group+map-only success test (`lib.lua:245`) would report a no-op warp as a success *and* leave the debug menu open to eat the next segment's input — so the leg parks back at Olivine (whose map-script table is empty, so parking there runs nothing) before handing over. The item *id* needs no decryption either: only `quantity` is XORed against `SaveBlock2.encryptionKey` (`src/item.c:66`), so `F.keyItemSlot` reads the same plaintext id `checkitem` compares. **★ Issue #80 — the persisted departure record, and what it did to segment H.** `Common_EventScript_FerrySailHomeFromIsland` now prefers `VAR_FERRY_DEPARTURE` (the reclaimed `VAR_UNUSED_0x40FA`) over the active-region probe, because a save whose `SaveBlock2.currentRegion` is still `REGION_NONE` cannot be read: `ResyncCurrentRegionFromMap` derives `REGION_HOENN` from the island's own mapsec on the warp in, so by the time the script runs a legacy Johto player is byte-identical to a genuine Hoenn one. Segment 0 asserts the record is `FERRY_DEPART_UNSET` on a fresh save (the only untouched one the suite ever sees — that is the state *every* pre-#80 save is in, and the reason the change needs no migration) and that the real `OlivinePort_EventScript_EnterShip` writes `OLIVINE`. Segment I proves the read side **by contradiction**: each leg sets the record to one harbour and the active region to a *different* one, so the two decision paths give different answers and the landing map says which ran — a leg whose record merely agreed with its region would pass on the pre-#80 ROM and prove nothing. It also drives the LILYCOVE write site *for real* (`FLAG_HOENN_CHAMPION` + `FLAG_ENABLE_SHIP_BIRTH_ISLAND` + an AURORA TICKET, with `FLAG_SHOWN_AURORA_TICKET` clear so the attendant takes the **first-time** branch, which is the only island path with no multichoice to steer) and sails the resulting trip home, so write and read are proved as one journey. That leg deliberately targets `LilycoveCity_Harbor_EventScript_BoardFerryWithSailor`, a *separate* helper from `BoardFerry` rather than a wrapper — a fix that patched only the obvious one would leave every first-time event ticket recordless. A second Lilycove leg drives the **Old Sea Map** row, the fourth and last write site, which calls *neither* named helper and boards inline with Briney's cutscene: every other assertion in the suite would still pass if that one `setvar` were dropped, which makes it precisely the line a refactor deletes unnoticed. It is not a rare alternative either — the attendant tests `VAR_TEMP_C == 2` at `scripts.inc:44` *before* the `VAR_TEMP_B == 4` at `:47`, so `:47` is unreachable and this is the only route a first Faraway Island trip ever takes (pre-existing, left alone). Note `ITEM_OLD_SEA_MAP` (731) needs `spin(7, 3, 0)`, not `(7, 3, 1)` — the `1 + 100h + 10t + o` rule again. Each arm also **consumes** the record on arrival, asserted after the round trip: nothing today depends on it (every route to the reader passes a writer), but it means a future island route added without a boarding write degrades to the region probe rather than reading a stale harbour — which would be *worse* than the pre-#80 answer, since a stale non-zero record suppresses the probe entirely. **The trap it paid for:** `new_game.inc:188` SETS `FLAG_HIDE_LILYCOVE_HARBOR_SSTIDAL` and only `hall_of_fame.inc:17` clears it, so on a fresh save the ferry object `Common_EventScript_FerryDepart` applymovements (via `VAR_0x8004`) is not spawned — it has to be cleared alongside `FLAG_HOENN_CHAMPION`, which is the same Hoenn post-game state anyway. **And segment H changed meaning:** it is now the *fallback* proof and each of its legs explicitly clears the record first, because segment 0's real boarding has already written `OLIVINE` into it — without the clear all eight of its legs would sail to Olivine on the record and the region argument would never be consulted, quietly collapsing eight assertions into one. Segment I also asserts the LANDING COORDINATE, not just the map: the Olivine arm moved from `(8,9)`, the terminal's north **door**, to `(8,16)`, its **berth**, matching Vermilion's arm and both S.S.AQUA arrivals — both port-inside maps are the same 18×28 layout with a one-tile corridor at x=8 running y=15..17, verified in the blockdata. **Discrimination measured, not assumed:** against a build with only the three `goto_if_eq VAR_FERRY_DEPARTURE` lines and the `(8,16)` coordinate reverted, this suite drops 94/94 → 86/94, and all eight failures are #80 read-side assertions.

### `BnetTerminal1F.lua`

The Battle Net wall terminal (issue #59), on one map per distinct row of the issue's placement table — all six 1F layouts, both League lobbies, One Island and the hub. Per map: standing on the pedestal facing the screen opens the combined menu (cursor read from menu.c's `sMenu`, never counted blind), EXIT closes it, and control returns with no orphaned lock — the `lock`/`release` pairing the sign form depends on. Once, on the hub: holding Up into the screen for 60 frames opens nothing, because the terminal's metatile behaviour is 0, not signpost-family — only the bg_event answers. The payout invariants carry forward from the retired `BnetCounter2F.lua` (whose 2F counter slots lost their staircase): a real Scaling win pays 1 BP through `ScalingRun`'s call-across-a-battle, and a Leader Sim win pays 2 BP and NOTHING else — whole-bag snapshot either side, quantities decrypted against the roaming encryption key. New here: the 0x24 bytes at `gObjectEvents[16]` are snapshotted around the whole Leader Sim launch and must come back identical — the sign form runs with `VAR_LAST_TALKED = LOCALID_NONE`, which is exactly the out-of-bounds recipe the no-reveal battle entry (D3) exists to prevent, so any regression writes precisely there.

### `LevelUpSummary.lua`

The post-battle level-up box. Level-ups are silent during a fight now — `Cmd_getexp` calls `BattleScript_LevelUpQuiet`, which drops the `MUS_LEVEL_UP` fanfare, `STRINGID_PKMNGREWTOLV` and `drawlvlupbox` (three button presses and an ~80-frame unskippable stall per mon per level, because `STRINGID_PKMNGREWTOLV` ends in `{WAIT_SE}` and `sound.c:42` gives that fanfare 80 frames) — so this box is the *only* thing that now reports what happened. If it fails to appear, every level-up in the game becomes invisible. **`make check` cannot cover this, by construction:** `ShouldShowLevelUpSummary()` returns FALSE when `gTestRunnerEnabled`, because the box waits on `gMain.newKeys` and would otherwise hang every one of the ~5500 battle tests forever. An emulator is the only thing that can execute this path. **What discriminates:** `sLevelUpSummaryState` (exported for this suite) only reaches `WAIT_PRESS` if the gate passed *and* the window drew *and* the DMA copy finished *and* BG1 scrolled into view, so asserting it fails against a build where the hook never runs rather than passing vacuously — and the run then fights the **same battle again with nothing levelled** and requires the box does NOT appear, which a stubbed-TRUE implementation would fail. Levels are **seeded** into `gLevelUpStartLevels[]` rather than earned: that array is written by `Cmd_getexp` when a slot first levels and read only at the end of the battle, so poking it mid-battle exercises the identical path without having to out-level a debug trainer — that the EXP maths fills it is `test/battle/exp.c`'s job, not this one. The suite also **clones party slot 0 across all six slots** with differing `Pokemon.level` bytes before the first battle, because the debug trainer's player party is a single Pokémon and a one-row box cannot show a column drifting, a row running off the bottom, or a nickname colliding with the numbers. **★ Three traps it paid for:** the box was first placed at rows 8–17 and B_WIN_MSG lives at rows 15–18 — BG1 sits above BG0 while the box is up, so the frame silently covered the "Your team grew stronger!" line; it now stops at row 14. And screenshotting the frame `WAIT_PRESS` is first observed catches the message window mid-typewriter and makes a correct box look truncated, so the shot idles 90 frames first. And the third is what the suite's last three assertions now guard: `AddTextPrinter` bakes the printer's colours into one **global** table, `sFontHalfRowLookupTable` (`src/text.c:496`), and `RenderText` regenerates it only for an in-string colour code — never when it resumes a printer. `B_WIN_MSG` types a character per frame out of `RunTextPrinters`, so drawing the box *after* starting the message repainted every glyph but the first in the box's colours: background `TEXT_DYNAMIC_COLOR_5` = 14, which is the box's own dark fill in palette 5 but a **red** in `B_WIN_MSG`'s palette 0. The box is therefore drawn first and the message printed last. The assertions read the message window's tiles **straight out of VRAM** — bg, width, height and `baseBlock` off `gWindows[0].window`, char base off that BG's own `BGxCNT`, nothing assumed. **The vacuity hole this had to be shaped around, found in review and then measured:** `B_WIN_MSG` is never blank at that moment, because the battle-end script has just printed into it — so a build with `BattlePutTextOnWindow` **deleted outright** still shows foreground glyphs and legal colours, and an earlier version of this check (index 14 absent, index 15 present) passed against exactly that ROM. Presence of text proves nothing here. The fix is a **baseline**: the window is digested at the frame the state machine leaves `INIT` — box up, summary not yet printed, which the new ordering guarantees — and again once the line has typed out, and the two must differ. That is why the watch loop polls every frame instead of every sixteenth: `DRAW` is one frame wide. The colour half then rejects **every** index outside 1/6/15 rather than 14 alone, because the pre-fix build stained the glyphs themselves with 13 as well. **Discrimination measured against two deliberately broken ROMs, each caught by a different assertion:** with the ordering reverted → `illegal idx13=269 idx14=1184` fails while the other two pass; with the `BattlePutTextOnWindow` call removed → `baseline=0xB7E524D1 final=0xB7E524D1` fails while the other two pass. The box borrows the VRAM (`baseBlock 0x100` on BG1) that `B_WIN_LEVEL_UP_BOX` and `B_WIN_LEVEL_UP_BANNER` used to hold — 146 tiles that are provably free precisely *because* `drawlvlupbox` is no longer called.

### `CatchSummaryStress.lua`

Stress pass 11 on `5fac7e7f4d`'s catch changes: `Cmd_givecaughtmon` recording a boxed levelled Pokemon in `gBattleStruct->boxedLevelUp` and clearing its `gLeveledUpInBattle` bit, `DrawLevelUpSummaryWindow` printing that record, `Cmd_trygivecaughtmonnick` rebuilding the screen when the party is full or anything levelled, the naming screen returning to its own callback, and `Pokedex_CreateCaughtMonSprite` repointing `gBattlerSpriteIds[GetCatchingBattler()]` at the registration sprite whose priority `RunLevelUpSummary` lowers. Every case starts a real wild battle from an EWRAM script and throws with the R last-ball shortcut; setup only builds the party, the PC, the bag and option bits, and the catch EXP, prompts, naming screen and party screen are all real input. The prompts are told apart by the battle-script command under `gBattlescriptCurrInstr` (found through `gBattleScriptingCommandsTable`), so the nickname and swap answers are independent. Each case checks: the summary's row count from the window buffer (a row prints when its 13-pixel band holds ink, and only palette indices 1 to 3 may appear); for swaps, each row byte for byte against a control case with the same party that answered No (so a boxed Pokemon prints its own name and levels and the catch never appears with the wrong level); the caught battler's sprite slot at the summary is free or still a `gMultiuseSpriteTemplate` picture, and after a Pokedex page or a rebuilt screen it is the one visible sprite at the centre with priority at least 1; evolutions run (Magikarp 19 to 20 with a non-levelled member swapped) and do not run for a catch dropped into a boxed evolver's slot (a level-60 Pidgey stays Pidgey); field control returns; every party slot decodes with a valid checksum; and a census of every party and PC personality grows by exactly the catch, with no duplicate and no lost member. Cases cover a party below six and full, one, two and six members levelled (`FLAG_QOL_SHARED_EXP`), new and owned species, nickname yes and no, swapping the lead, a middle slot, the last slot, a levelled and a non-levelled member, No, a PC with one free slot both ways, the lead switched out first so battle order differs from party order at the swap (party menu slot 0 is party slot 3), a move-learn prompt during the catch EXP, wild doubles (left knocked out, right caught, including a full-party swap), 22 other ball types on owned species with no Pokedex page and no rebuilt screen (the path where the sprite slot is stale), Instant text, several window frames, and six seeded mashes with free outcomes. Measured against the parent `5fac7e7f4d^`, it fails the boxed rows (rows 0, 2 and 5 differ), the boxed evolver (`species=17`, the caught Pidgey evolved), the missing window after naming with a party below six, and a sprite slot reused by a leftover naming-screen sprite; it passes 410/410 on `5fac7e7f4d` in about 141,000 frames. Safari Zone and Bug-Catching Contest catches grant no EXP, so the summary never runs there and their naming callback is unchanged; `BATTLE_TYPE_RECORDED` skips the catch commands. `PW_CATCH_ONLY=<text>` runs a subset, `PW_CATCH_SEED=<n>` reseeds the mashes and `PW_CATCH_TRACE=<n>` logs the driver every n frames.
### `BattleYesNoFrames.lua`

The battle Yes/No box that 5fac7e7f4d rebuilt as a framed window (`B_WIN_YESNO` on BG0 at tile
0x3C9 in palette 14, the selected Options frame at 0x3C0 in palette 15; `BattleShowYesNoMenu`,
`BattleSetYesNoCursor`, `BattleHideYesNoMenu`). Every prompt is reached through the game's own flow
from a fresh game: a Bulbasaur levelled by a real Swift KO of a wild Lv. 30 Chansey (Poison Powder,
Sleep Powder and Seed Bomb in battle, then Seed Bomb again in the after-battle evolution scene),
Master Ball catches of the same Chansey (catch EXP prompts, then the nickname prompt, then with a
full party the add-to-party prompt and the party screen, answered both ways), a scripted wild
double with two learners, the hub leader simulation in Shift style (each "Will you switch?" prompt,
including Yes into the party screen and back) and forfeited from Run with A and B on the same frame
on Yes (`PlayerHandleYesNoBox`), and Rare Candies from the bag that evolve an Ivysaur into a Venusaur
asking for Petal Blizzard. Whenever the box is on screen the suite reads it out of VRAM: the 6x6
tilemap block (frame tiles and palette 15, window tiles and palette 14, no flips), the nine frame
tiles and palette 15 against the selected frame's art, palette 14 against `gMessageBox_Pal`, the
window pixels (only colours 1 to 3, both answers inked, exactly one cursor on the row the game's
state holds, and the same pixels every time a row is shown again), no other BG0 cell on tiles
0x3C0-0x3D8, no BG1 or BG2 cell on the same VRAM through char block 1, nothing else on screen in
palettes 14 or 15, and `B_WIN_MSG` holding only its own colours. The frame art must be in VRAM on
the first frame the tilemap shows the box, and after the answer the block must go blank on some
frame before anything else is drawn there (every frame is sampled, since with Instant text the next
prompt is up a few frames later). Up and Down are mashed on every box, one press possibly on the
frame it first shows. **Two harness traps:** a blind A that pages text answers a box drawn that
frame, before its tilemap reaches VRAM, so the driver also checks the window's pixel buffer (filled
when drawn, zeroed when hidden) before pressing A; and a box that reopens within a few frames of
closing has to be told apart by the blank frame between them. `P_ASK_MOVE_CONFIRMATION` is FALSE,
so `Cmd_yesnoboxstoplearningmove` and the evolution scene's "stop learning?" are never reached; the
Frontier Pass record prompt (`AskRecordBattle`) ends a link battle only and the Kanto tutorial
window set differs from the standard one only by `B_WIN_OAK_OLD_MAN`, so neither is played here.
`PW_YN_FRAME=<0..19>` picks the Options frame, `PW_YN_SEED=<n>` the mash (and, unless
`PW_YN_TEXT=<0..3>` is given, the text speed), `PW_YN_ONLY=<text>` the scenarios, `PW_YN_TRACE=1`
logs the drive, and `PW_YN_TAMPER=1` is the control: it plants a stray BG0 cell on a box tile, a
wrong frame colour and a foreign colour in `B_WIN_MSG` before each inspection, and every inspection
fails (measured: `frame pal color 3 BG0 (0,0) uses box tile 3C5 B_WIN_MSG recoloured idx2=8`).
All twenty frames pass on 5fac7e7f4d, 239 to 264 checks each.

### `EvolutionMashStress.lua`

Adversarial mashing through the evolution flow. Each scenario arms a real evolution and drives the scene with a seeded pseudo-random mash of A, B, Start, Select, L, R and the D-pad, then requires that the scene ran (one `sEvoStructPtr` lifetime per evolution), no crash screen came up, the field came back walkable, every party slot still decrypts with a valid checksum, the count covers exactly the occupied slots, and the follower shows the lead's current species. **Arming:** the debug Give menu builds each mon at its level with matching EXP (the end-of-battle `CalculateMonStats` re-derives level from EXP, so a poked level byte would be undone); the suite keeps those raw bytes and writes them into the party once a debug battle is running, mirrors slot 0 into the player's battler (the battle writes the battler's moves and PP back into slot 0, so a mismatch would graft the debug Wobbuffet's moveset onto the evolving mon), then sets the slot's bit in `gLeveledUpInBattle` and forces `gBattleOutcome`. **Scenarios:** Bulbasaur 16 mashed (must become Ivysaur, never cancelling) and the same evolution held on B (must stay Bulbasaur, through the CANCEL branch); Ivysaur 32 into Venusaur with a full moveset, mashed and B-declined (forget-move prompt reached, moveset unique, PP sane, the learned Petal Blizzard at base PP with its slot's PP bonus cleared); Nincada with a full party, with five and a Poke Ball, and with five and none (never a seventh slot, Shedinja only when a ball was there to spend); three evolutions back to back behind the level-up summary box, and again with B allowed alone; an evolution followed by a whiteout; a Thunder Stone from the bag with an Egg Pikachu in front of a real one (the Egg is refused and never evolves, one stone spent); three Rare Candies across a move prompt into an evolution, one candy into Venusaur's evolution-move prompt from a bag-started scene, and one candy that adds Shedinja under the bag; and the A+B+Start+Select soft reset during the sprite cycle, then Continue (the saved party loads byte for byte). **Why B is never alone in the evolving mashes:** `Task_EvolutionScene` cancels when `gMain.heldKeys == B_BUTTON` exactly, so a lone B would make "the species changed" a coin toss; the B-held scenario is the control. `PW_EVO_SEED=<n>` reseeds the mash and `PW_EVO_ONLY=<text>` runs only matching scenarios.

### `EconomyStress.lua`

Money and items at their edges, every amount read from RAM. **Mart (hub front desk):** one short of a Great Ball is refused before the quantity window and changes nothing; exactly 600 buys one with a spinner capped at 1 (Up, Down and Right stay put); 999,999 caps the spinner at 999, Down from 1 wraps to 999 and Up wraps back, 999 cost 599,400 with 99 bonus Premier Balls, and a 1,000th ball spills into a new slot; a Balls pocket full of 999-stacks refuses the purchase without taking money. **Selling (the shop's SwSh bag):** every Nugget that leaves the bag must be paid in full and the sale is limited to what the wallet can absorb, from 0, 990,000, 997,000 and 999,999. **Mashing:** a seeded mash of the shop at Instant text (Start included, so it can leave and come back) with an empty bag and 0, 19 and 50,000 must not crash, must hand control back, and a wallet under the cheapest price (the 20 Premier Ball) buys nothing. **Prizes:** a debug trainer win at 999,999, 999,990 and 0 must add the prize up to the cap, and the "You got" line must print the prize (`gBattleTextBuff1`). **Whiteouts:** a debug-battle defeat at every Money Loss rate with wallets 0, 1, 2, 3 and 50,000 must take `min(wallet, 8 x top level x rate)` and print exactly that amount. **Coins:** the Mauville desk with 9,998, 9,990 and 9,999 coins and with exactly or one short of 100,000. **Discrimination measured:** with the sell clamp reverted the three over-the-cap sell scenarios fail (ten Nuggets for 9,999, three Nuggets for nothing at the cap); with `BuyGameCornerCoins` reverted, a near-full case pays 100,000 for one coin. `PW_ECON_ONLY=<text>` runs matching scenarios, `PW_ECON_SEED=<n>` reseeds the mash and `PW_ECON_TRACE=1` logs the battle text.

### `DoorAnimsRegistered.lua`

Issue #92. `GetDoorGraphics` (`src/field_door.c`) matches a door on the metatile id **and** the
tileset *pointer*, so a tileset that reuses another tileset's door metatile needs its own row in
`sDoorAnimGraphicsTable`. With no row the lookup returns NULL, `FieldAnimateDoorOpen` returns `-1`,
and `Task_DoDoorWarp` reads `-1` as "the animation already finished" — the player warps through a
door that never opened, with no crash, no build warning, and *still with a door sound*, because
`GetDoorSoundEffect` falls through to `SE_DOOR` when the lookup fails. **How it is asserted:** not by
timing the warp — frame parity is exactly the thing this project has been burned by. The suite
evaluates `GetDoorGraphics`' own condition on the live ROM: it warps to the map, reads
`gMapHeader.mapLayout->primaryTileset` / `->secondaryTileset` (the two pointers the game itself
compares), reads the metatile id actually present at the door's *(x,y)* out of the live map grid
`gBackupMapLayout`, then walks `sDoorAnimGraphicsTable` to its terminator applying the identical
rule. Comparing pointer values means no per-tileset symbol is needed and nothing is assumed about
which tileset *ought* to match. **The decode is proved before it is trusted:** `struct DoorGraphics`
hand-sums to 18 bytes but its real stride is 20 (alignment padding after the `u16`), and a wrong
stride fails *silently* — it reads garbage that happens not to match, i.e. it reports the bug as
present or absent at random. So row 0 must reproduce the source table's first entry exactly,
`METATILE_General_Door` `0x021` paired with `&gTileset_General` (address from the ELF), and the walk
terminates on `tiles == NULL` like the game does, not on an all-zero row — one live row (the cut
Battle Frontier door `0x3B0`) has a NULL *tileset* and must still be walked past. Each door
coordinate is also required to read `MB_ANIMATED_DOOR`, computed the way
`GetAttributeByMetatileIdAndMapLayout` computes it (640/512 primary split by `isFrlg || isJohto`,
attribute width from the *tileset's* `hasFrlgAttributes` — issue #53's trap), so the suite is
anchored to real doors and not to bare numbers. **What discriminates:** the eighteen positives are
every dead warp in #92's census, spanning eleven repaired maps — Battle Frontier Outside East's six
doors (`0x396` at (5,8) (4,44) (14,51),
`0x3FC` at (10,28) (22,51) (65,31) — the West tileset's ids, registered for the West tileset only);
Bellchime Trail's Tin Tower door (`0x333` at (35,41), registered for Ecruteak City's tileset only);
Dragon's Den's shrine entrance (`0x2FF` at (31,46), which is the *only* warp into
`MAP_DRAGONS_DEN_SHRINE`); the Johto Safari Zone gate (its physical `0x2D2` door plus a check that the Safari
tileset has its own registration for the hut id `0x2BF` shared with Fuchsia City); the four Mahogany-tileset doors that one row
repairs across two maps (`0x2A2` at Mahogany Town (15,10) (27,10) and Lake of Rage (15,4) (39,41),
an id registered for Lavender Town's tileset only); and the five S.S. Aqua doors that a second row
repairs across five maps (`0x281` at SSAqua 1F (29,1) and at (2,1) in each of the Player's Room,
Room NW, Room NE and Room NNE — an id registered for S.S. Anne's tileset only). **The
negative controls** are what stop it being "a door exists": `bf_battle_tower_door` is `0x329` on the
*same* East map and already had its own row; Ecruteak City's four `0x333` warps are the *same
metatile id* as Bellchime's broken door behind a different tileset pointer; a plain walkable
metatile beside each door must match no row; and `*_foreign_tileset_door_id_has_no_row` looks up an
id that **is** in the table but only for tilesets this map does not use (`0x021` on Bellchime,
`0x333` on Battle Frontier East and the Safari Zone gate, `0x32B` on Dragon's Den, `0x2D2` on Mahogany
Town) — if the id half alone decided the match, those would resolve. Three more shapes were added
with the later groups. **Cross-map twins**, the Ecruteak pattern repeated: Violet City's two `0x32B`
dojo doors carry the artwork Dragon's Den's row borrows, and Lavender Town's three doors carry the
very *same* id as Mahogany's, `0x2A2`, behind a different tileset pointer — each paired with an
assertion that the two maps share **no** tileset, so the comparison cannot be vacuous.
The Safari Zone gate now exercises its own physical `0x2D2` animated door and looks up the
retired hut's `0x2BF` registration against the same live tileset. **`*_door_id_also_has_a_foreign_row`**, the form `checkNoDoorRow` cannot express:
on Mahogany Town `0x2A2` *does* resolve after the fix, correctly, so "must not match" is the wrong
assertion — what must hold is that a row carrying that id is bound to a tileset this map does not
use (`&gTileset_LavenderTown`). That is what makes the positive read "the `&gTileset_MahoganyTown`
row is present" rather than "`0x2A2` is a known door metatile": on the pre-fix ROM the id was in the
table and the doors still never opened. The Safari Zone gate checks the same condition against Fuchsia's `0x2BF` row.
**Supplementary, clearly labelled:** `*_live_door_animation_runs` walks into one repaired door per
map and watches `gTasks` for `Task_AnimateDoor`, whose only creator (`StartDoorAnimationTask`) is
reached only after `GetDoorGraphics` returns non-NULL; it screenshots the door twelve frames in, on
the last and widest of the four `DoorAnimFrame`s. It deliberately does *not* call `F.face("Up")`
first: the door tile is impassable, so that press is itself what fires `TryDoorWarp`, and the
animation could start and finish inside `face()`'s trailing idle before the poll ever looked.
**The S.S. Aqua group, and the claim it overturns.** `ssaqua` `0x281` is byte-equal to
`METATILE_SSAnne_Door`, and issue #92 read that as a trap rather than a gift: it reported
`ss_anne_frlg`'s art as "a solid door with a frame" against `ssaqua`'s "sparse alternating lattice
(every other pixel column transparent), with **no** top metatile layer at all", and concluded the
metatile had been copied from S.S. Anne without its art — that the fix was to *un*-animate it. There
is no lattice. `ssaqua`'s `tiles.png` is **8bpp**; decoding it as packed 4bpp splits each byte into
two nibbles and blanks alternate pixel columns, which manufactures exactly that pattern. The frames
are genuinely shared, so the row is S.S. Anne's own tiles and palettes at S.S. Anne's `size` of
**2** — `size 1` would draw the frames' upper half over the door itself. The suite covers all five
warps (1F's gangway plus the four northern cabins), and
`DoorAnimsRegistered_19_ssaqua_room_nne_door_door_animation.png` is the visual half of the
retraction: a solid panelled door, mid-open. That screenshot is also what caught the group's one
real defect. `size 2` means the animation redraws the metatile **above** the door too, and while
every S.S. Anne placement and SSAqua 1F carry `0x3BF` there (wall + ledge + door-top), the four
cabins carried `0x28C`, flat panelling — so opening the door conjured a lintel out of blank wall
and shutting it wiped the lintel away. Diffing the arrival frame against the animating frame showed
it immediately: rows 48–63, a whole tile above the door, changing. Four words of map data now match
every other placement, and the same diff shows only the door leaf moving. The cabins carry the group's sharpest control —
`0x03D` (`METATILE_Johto_General_Door`) **resolves** on SSAqua 1F, whose primary is
`gTileset_Johto_General`, and **must not** in a cabin, whose primary is `gTileset_Johto_Building`
and carries no door row at all. Same secondary, same matcher, same walk; only the primary pointer
differs. `MAP_SSANNE_1F_ROOM1` is the cross-map twin, the same `0x281` behind
`&gTileset_SSAnne` on a map sharing no tileset with any S.S. Aqua map — and the map whose art the
new row borrows.

**Discrimination run (2026-08-18):** the first two groups scored **38/38** on the fixed tree and
**29/38** against a ROM built with their rows removed, with exactly the nine fix-specific assertions
flipping (the six `bf_*_has_a_door_anim_row`, `bellchime_tin_tower_door_has_a_door_anim_row`, and
both live-animation checks). Re-run after the Dragon's Den, Johto Safari Zone and Mahogany rows were
added and covered: **86/86** on the fixed tree, **79/86** against a ROM built from the same tree with
*only* those three rows deleted — the seven that flipped being
`dragons_den_shrine_door_has_a_door_anim_row`, `safari_johto_town_door_has_a_door_anim_row`,
`mahogany_door_{1,2}_has_a_door_anim_row`, `lake_of_rage_door_{1,2}_has_a_door_anim_row` and the
supplementary `mahogany_door_live_door_animation_runs`. **Re-run once more (2026-08-19)** with the
S.S. Aqua group added and *every* row the fix introduced reverted — the strongest control of the
three, because it removes all seven rows at once rather than a subset: **114/114** on the fixed
tree, **92/114** on the unfixed one. The 22 that flipped are exactly **one
`*_has_a_door_anim_row` per repaired warp — all eighteen — plus the four supplementary
`*_live_door_animation_runs`**, which is the whole of #92's census expressed as a runtime failure
list. Every negative control stayed green on the unfixed ROM, including all eighteen
`*_is_an_animated_door` halves of the flipped pairs (the tiles are doors on both builds; only the
table lookup changes), the same-tileset `0x2D2` control, all three
`*_door_id_also_has_a_foreign_row` controls, the SSAqua-1F-vs-cabin `0x03D` pair, and Violet City's,
Lavender Town's and S.S. Anne's cross-map twins.

### `JohtoVictoryRoadTiles.lua`

`JohtoVictoryRoad_1F` / `_B1F` / `_B2F` were tagged `layout_version: "johto"` while their primary
tileset is the 512-metatile `gTileset_General`. `GetNumMetatilesInPrimary` returns **640** for a
layout whose `isFrlg` or `isJohto` byte is set, so the id space was split at 640 over a 512-entry
primary and every id in 512..639 indexed 128 entries past the end of `gMetatiles_General` — into
`gMetatiles_SecretBaseSecondary`. Nothing bounds-checks that, in either
`GetAttributeByMetatileIdAndMapLayout` or `DrawMetatileAt`, so it corrupted what was **drawn** as
well as the behaviour byte: 1989 of 1F's 2070 tiles sit in that band, and `_1F` and `_B1F` use no id
below 512 at all — about 96% of the first floor was rendering someone's secret base. The fix retags
all three to `"emerald"`, moving the split back to 512. **What needs a running ROM** (the host-side
validators can only re-derive the same spreadsheet the fix was reasoned from): that the retag
reached the binary (`MapLayout.isJohto` is 0), that the split the game will use fits the tileset it
splits (512 <= 512, both read live), and that the floor **draws** as a cave — the suite
reconstructs *both* candidate resolutions for the 16x16 metatile window the camera is showing from
live ROM pointers, reads the three overworld BG tilemaps straight out of VRAM, and asks which model
explains them. On the pre-fix ROM the answer flips and both halves fail, which is what keeps it from
degenerating into "the screen has tiles on it". **The control** is the Hoenn twin: `VictoryRoad_1F`
/`_B1F` pair the identical `gTileset_General` + `gTileset_Cave` at identical dimensions and were
always `"emerald"`, and the Johto floors are copies of them down to the warp coordinates — so the
Hoenn floor is read first and the Johto floors must report the same pointers and the same split.
No trainer suppression: one step per floor, onto a tile picked to sit outside every sight cone, so
the suite carries no hard-coded defeat flags to go stale.

### `JohtoBerrySlots.lua`

Issue #163: nine Johto berry trees shared save slots with nine other Johto berry trees, because
`johto_compat.h` aliased `BERRY_TREE_<berry>_<n>` onto `BERRY_TREE_JOHTO_<berry>_<n>`. The suite
reads `SaveBlock1.berryTrees[]` after a new game: slots 113-121 hold the right berry at
`BERRY_STAGE_BERRIES` (those indices were never written on the pre-fix ROM), and the total number
of seeded slots equals the number of `setberrytree` lines — so a future collision anywhere, not
just these nine, drops the count.

### `KantoBerryOldSaves.lua`

Commit 5fac7e7f4d moved ten Kanto berry trees, retired the Route 1 and Route 5 plots and added a
second plot on Routes 6 and 25. A Continue replays the saved object templates and live objects, so
a save made on one of those routes before the revision still carries the old tiles until the map
reloads. For each moved route the suite warps to the tile a player of the parent ROM most likely
saved on (the one they picked the old tree from, which is the new tree's own tile on Routes 6, 7,
8 and 24), writes the parent ROM's layout with the game's own `setobjectxyperm`/`setobjectxy`
(old tile in the template and the live object; no template, object, slot or init flag for an
added plot), saves from the Start menu, soft resets and continues. After the Continue the template
and live object must sit on the revised tile with nothing on the old one, A from each approach tile
must talk to the tree, harvesting must change only that tree's slot, and the same must hold after a
second save and Continue and after leaving and re-entering the map. Before the Route 4, 7, 8, 16 and
24 hooks the tree stayed in the tree wall on its old tile and A at the new plot did nothing until
the player changed maps (issue #737). `PW_CASE=<map>` runs one route; `PW_MAP=<map>` with a save
argument resumes a real parent-ROM save instead (`PW_PATHS`, `PW_HARVEST` as in the case table).

### `ContinueGainedObjects.lua`

A Continue re-points the saved object templates at their scripts but keeps the saved table, and the
camera spawns objects by walking the map's object count over that table. A save made before a map
gained an object event has a zeroed slot there, so the new object never appeared and the zeroed slot
spawned as a stray player-shaped object with local id 0 at map (0, 0) as soon as that corner came
into spawn range. The two fixtures are real saves made from the Start menu on the ROM built from
8024639d41 (save format 14): the Goldenrod Game Corner at (0,4), whose Voltorb Flip table (local
id 12) is new, and Professor Cozmo's house at (1,2), whose Meteorite (local id 3) is new and must
stay hidden until it is delivered. The suite continues the fixture and reads its oracle from the
map's own object table in ROM: every saved slot holds the same local id, every live object has a
template, the game corner table stands on its tile and answers A, Cozmo's Meteorite has its hide
flag set and is not drawn, and a save on the current ROM and a second Continue agree. Before the
template check in `CB2_ContinueSavedGame` both cases failed on the stale slot and the stray object.

The third fixture covers a map that kept its object count but changed sprites: Mirage Tower 4F at
(1,4), saved on the same parent ROM, where PR #931 turned two generic fossils into the Root and Claw
Fossils. Every live object whose template names a fixed sprite must wear that sprite, on Continue,
after walking, and after a save on the current ROM and a second Continue. Variable, Pokemon and
clone sprites are skipped because they resolve at spawn. Before the sprite check joined the
template check, Continue kept the old fossil sprite on both until the player changed maps. The walk
for this case leaves the stairs tile without stepping back onto it, and overworld wild encounter
ids (249 to 252) count as part of the map.

### `LabHealerStress.lua`

Stress pass 12 on the laboratory healers of PR #874. At both interaction tiles of Oak's, Elm's,
Birch's and the Ruins of Alph machine the whole party is fainted and poisoned by setup, A starts the
heal and a seeded mash of A, B, Start, Select, L, R and the D-pad runs through the fade, the fanfare
and the fade back. Control must return, every member must be at full HP with no status, the player
must still be in the lab and the follower must be out again. In Oak's lab and the Ruins of Alph lab
the suite then heals with plain input, saves from the Start menu, soft resets and continues: same
tile, party still healed, display still lit, and the machine heals again. `PW_SEED` picks the mash.

### `JohtoContactFullBag.lua`

The two Johto contact gifts of PR #989 with no room for them. Wade (Route 31), beaten and registered
on an earlier day, faces a Berries pocket whose 46 slots hold other Berries: two talks leave the
day's Berry with him (no daily flag, nothing added), and after one slot is freed the next talk hands
over exactly one Berry and uses the day up. Liz (Route 32) faces a full Items pocket: the real
rematch is won, the Lemonade waits behind `FLAG_CONTACT_LIZ_PRIZE_WAITING` with the day's battle
used up, a second talk starts no battle and adds nothing, and with one slot free the next talk hands
over exactly one Lemonade and a further talk none. The pockets are filled by setup writes; every
talk, answer and battle is real input.

Stress pass 13 added the day's Berry: the Berries pocket is full and only one of Wade's four Berries
has room, in its own stack, each of the four in turn. He says "I'll hold on to it until you make
room" for a Berry with no room, so further talks that day must not hand over another one, and
exactly one of the four rounds finds room for the day's Berry. He used to roll a new Berry on every
talk, so talking again until the roll hit the Berry with room got one without making room:
**75/78** on the parent ROM, **102/102** with the fix (Refs #1061).

### `AzaleaGymRide.lua`

Issue #89: Azalea Gym Ariados ride carriers. Templates must be `OBJ_EVENT_GFX_SPECIES(ARIADOS)`,
not a generic Lass. Warps into the gym, checks spawned graphicsIds, then walks onto trigger 2 and
requires the ride to finish at trigger 6.

### `DayCareFlowers.lua`

Issue #165: Route 34 Day Care and Goldenrod Flower Shop have no flower object events — animation
is a tileset callback (`TilesetAnim_JohtoDayCare`) copying red/yellow flower sheets into VRAM.
The suite asserts that callback is hooked and that the flower tiles' VRAM signatures change over
an idle, rather than staying stuck on frame 0.

### `DaycareFullPartyEgg.lua`

A Route 34 daycare egg with a full party of 6 must not overwrite party slot 5: the overworld
"no room" branch has to actually run. Fresh new game, Debug Set Party, clone slot 0 across six
slots, RAM-stuff two compatible parents into the daycare, then talk to the Route 34 man. Slot 5's
pid/species stay put, the egg stays pending, and a message box opens.

### `EncountersIncenseLink.lua`

v1.5 wild-encounter / incense / link compile-outs on a fresh game: `gWildMonHeaders` is a flat
table (no time-of-day pointer fan-out), Route 123's land table can roll Roselia, Goldenrod 4F
stocks Rose Incense, the start-menu QUEST row is compiled out, and Oldale Pokémon Center 2F is
sealed. Title-screen Mystery Gift absence is the sibling suite.

### `EncountersIncenseLink_MainMenu.lua`

Issue #59: Mystery Gift compiled out of the title/main menu. Boots a fresh game, sets
`FLAG_SYS_MYSTERY_GIFT_ENABLE`, saves from the Start wheel, reboots, and waits for
`CB2_InitMainMenu` without `F.boot()` mash (that would Continue). `tMenuType` stays
`HAS_SAVED_GAME` with 3 rows; a compile-in would promote to 4. Never presses A on a menu item.

### `FollowerOutdoors.lua`

Issue #167: Grass/Bug followers comment on the outdoors. `COND_MSG_OUTDOORS` is
`MATCH_OUTDOORS + MATCH_TYPES(GRASS, BUG)` with `sOutdoorsTexts` { sniffing, breeze, deep breath }.
The suite puts an Oddish out on Route 29 and talks repeatedly until those three `sCondMsg51/52/53`
strings appear; the "happy to see what's outdoors" day-pool line is a negative control.

### `FrontierMidSave.lua`

A paused Battle Tower challenge saves through `SaveGameFrontier` → `TrySavingData(SAVE_LINK)`.
Unique SaveBlock3 bytes past the old 5-sector window (SB3[0..579]) must survive a core reboot
and Continue. Discriminates a save that only flushed the first five sectors.

### `HubNurseMonitor.lua`

World Transit hub nurse heal must spawn the FRLG 32×16 monitor, not Hoenn's 24×16. Fresh new
game, Debug Set Party, stand on (13,12) facing the desk (not Chansey's column), mash A through
the heal, and classify the sprite by OAM shape/size plus the live secondary tileset pointer.

### `JohtoFlyTeleport.lua`

v1.5 Fly and Teleport land on Johto heal **aprons**, not Center doors. Teleport copies
`lastHealLocation`; Fly uses the town-map picker / `HEAL_LOCATION_AZALEA_TOWN`. Both must be
Azalea (31,16), one tile south of the door (31,15).

### `JohtoHofUnchosenBirdReach.lua`

The Johto Hall of Fame's first clear offers the bird the player did not pick, and must clear what
blocks it: the Whirl Islands Tentacruel on a GOLD save and the Tin Tower sage on a SILVER save. The
suite seeds the branch the campaign doesn't play and runs the real ceremony script.

### `JohtoHofLegendaries.lua`

Johto HOF rematch must not re-arm already-caught Mew/Deoxys.
`JohtoPokemonLeague_HallOfFame_EventScript_SetGameClearFlags` clears `FLAG_DEFEATED_MEW` /
`FLAG_DEFEATED_DEOXYS` (unresolved retries) and must leave `FLAG_CAUGHT_MEW` and
`FLAG_BATTLED_DEOXYS` (the caught markers) and the hide flags set.

### `SouthernIslandLatiHofRespawn.lua`

The Eon Ticket is a championship reward (the World Transit harbor desk hands it over once any one
region's league is cleared), so Southern Island's Latios/Latias is postgame content. Knocking it
out sets `FLAG_DEFEATED_LATIAS_OR_LATIOS` and the pedestal prints only its sign afterwards. Both
Hall of Fame scripts mean to undo that for a player who never caught it: Hoenn's
`EverGrandeCity_HallOfFame_EventScript_ResetDefeatedEventLegendaries` clears the flag, and Johto's
`SetGameClearFlags` calls `JohtoHoF_RespawnLatis` under `call_if_unset FLAG_CAUGHT_LATIAS_OR_LATIOS`.

Nothing is hand-set: a Lv100 Rayquaza knocks the Lati out through the pedestal's own script, the
Hall of Fame room's own `ON_FRAME` ceremony runs, the file is continued from the title with real
input, and the pedestal is pressed again to see whether the encounter is live. The registered case
plays Johto. A `PW_CASE_NAME` ending in `Hoenn` plays the same round in Hoenn as a control: it
proves the knockout, the refusal and the respawn all work, so a Johto failure is the Johto script
and not the harness. The two are separate runs because `cases.tsv` allows one row per suite file,
and because chaining them re-enters the island before the player object is back in
`gObjectEvents`.

### `JohtoMusicPass.lua`

Issue #173: Johto outdoor maps, cycling, and Radio Tower occupation play `MUS_HG_*` rather
than Hoenn/Kanto themes. Reads `gMPlayInfo_BGM` against `gSongTable` after each warp / bike /
occupation flag.

### `JohtoWhirlpool.lua`

Issue #160: Whirlpool / Glacier Badge. Without `FLAG_JOHTO_BADGE_7` the tile refuses with the
swirling-water message; with it, `applymovement` slides three tiles in the facing direction and
walks over the 2×2 invisible Archer blockers. Dragon's Den Cavern, from the dock, is the bed.

### `JohtoWhiteoutHeal.lua`

Johto whiteout / heal-tile landings plus Center monitor sprite. Fresh new game: Debug Set Party,
write `lastHealLocation` to the Violet apron (39,46), force a debug-battle whiteout, and require
the landing is that apron rather than the old Sprout Tower door (30,18). Azalea / Goldenrod /
Safari Gate heals store the apron, not the door; Johto Center heal animation is the FRLG 32×16
monitor keyed off tileset, including the hub (`MAPSEC_DYNAMIC`).

### `KenyaMail.lua`

Issue #66: Randy's Kenya gift carries RetroMail, the Route 31 sleeper actually removes her, and
TM41 bag-full is checked before the take. Talks Randy in the Goldenrod/Route 35 gate, then the
sleeper on Route 31, with a full TM pocket as the bag-full discriminator.

### `PromptSafetyEvIv.lua`

The introduction completes without a permanent difficulty prompt. Outfit B stays on the picker,
Hub Pass confirmation rests on NO, and EV/IV Changer START flips pages. The driver reads tasks
and windows before advancing the introduction. After checking the Mid default, it selects Instant
for the field confirmation and EV/IV controls. The picker opens with no message before it, so the
driver watches for it on every frame while it advances text, and the run fails if the intro never
offered it. Before that guard an A pressed blind confirmed Original Red two frames after the picker
opened, and the seven outfit checks never ran while the suite still scored 25/25; it now scores
33/33.

### `IcePathDoor.lua`

The Ice Path door on Route 44, warp 0 at (68,12), is entered only from (68,13). A scenery Pidgeotto
(object 24, flag 0) sat on that tile after the July re-pointing of static overworld Pokemon (its upstream
tile, (68,9), is inside the cliff), sealing the only land route to Blackthorn. Arrives by debug warp,
steps back and walks into the door. Found by `test/overworld/johto-playthrough/`.

### `AmbientWanderBlockers.lua`

Ecruteak's Pidgey (object 13) and Vulpix (object 14) wandered a 9x9 box that took in the one-tile
stair corridor to the Burned Tower, (22,15) to (22,18), and the door warp at (22,14); a world campaign
sat below the stairs for 17 plans while the Pidgey stood on the door. `ValidateAmbientBlockers.py`
lists every scriptless moving object that can stand where it cuts the player off from an exit. This
suite watches the four daylight cases with a warp nearby (Ecruteak's pair, Blackthorn's Dratini at
the Ice Path entrance, Mt. Silver's Venusaur at the cave, Route 26's Charmander at house 1) for 15,000
frames each after parking the player with real input, and fails if one stands on a cell the audit
names. Ecruteak then walks up the stairs into the Burned Tower. 14/19 on the unfixed ROM, 19/19 fixed.

### `WalkerPocketTraps.lua`

A night world campaign gave up on Route 39 at (29,40), the pocket at the end of Derek's lane (object 4,
WALK_LEFT_AND_RIGHT, range 6), with Derek walking in place on (28,40). Its path finder treats the
night Magnemite on the ledge landing (29,42) as a wall; the game does not, since `ShouldJumpLedge`
never looks at objects (as in pokeemerald). Riding the Acro Bike so no follower takes the bump, the
suite enters the pocket at 22:30 while Derek is away, waits for him to come home beaten (he walks in
place against the player) and unbeaten (he battles them, the battle is won, and he stands on (28,40)
for good), then hops the ledge onto the Magnemite's cell and walks off it. Eugene's home (22,42) is
played the same way. The Bug Contest Pinsir (object 15, WALK_UP_AND_DOWN, range 5) parks for good in
the one-cell pocket (35,42) four steps after it spawns: the suite enters a real contest at the gate,
finds the pocket held, walks out of view so the Pinsir despawns, comes back and finds it held again.
`ValidatePinTraps.py` checks every back-and-forth walker from the map data. No defect found:
**35/35** on `80d128869c`.

### `RedGyarados.lua`

Issue #66: "The Red Gyarados is red". Lake of Rage template + spawned `graphicsId` is
`MON|SHINY|GYARADOS`; then Set Party, start the scripted fight, and read opponent shininess.
Dragon's Den elder Dratini (perfect-quiz shiny) is attempted only if a cheap warp works.

### `Route41SeaReturn.lua`

Route 40's water-arrow row is the way to Cianwood, and Route 41 row 11 / Route 40 row 61 used to be
ocean tiles with the collision bit set, so nothing led back: a Cianwood softlock until Jasmine's badge
unlocked Fly, which itself needs the Secret Potion from Cianwood. Warps to a sea arrival (41,12) and
surfs north through both former walls to Route 40 y<=59. Found by `test/overworld/johto-playthrough/`.

### `Route41SurfArrival.lua`

Issue #289. Warps to Route 41 sea arrivals 4, 8 and 9 through real field initialization, checks the
player starts surfing on the arrival tile, then surfs one tile south. Passed 15/15 at three RTC
values, about 7 s each.

### `LanceMultiBattle.lua`

Starts `MahoganyHideout_B2F_EventScript_DoLanceMultiBattle` from the seam after party selection,
with three seeded party slots and no fake trainer data, then checks the four opening battlers and that
the trainer intro does not assert. `ValidateLanceMultiBattle.py` checks the script host-side. Passed
7/7 at three RTC values, under 11 s each.

### `LanceMultiOutcome.lua`

Reaches Lance's Rocket HQ multi battle the way a player does: B2F at `VAR_MAHOGANY_TOWN_STATE` 12
with the Murkrow gate open, a walk from warp 0 onto Ariana's trigger at (14,18), her and Lance's
lines, and three Pokemon picked on the half-party screen (A, A per slot, Start to confirm). The
battle is driven with real input. A forfeit (RUN, Yes) must white the player out of B2F with the
state still 12 and Ariana hidden again; a second visit does the same at Hard (set after the warp,
since the field load re-syncs `VAR_DIFFICULTY`); a third is fought to a win (opponents assisted to
1 HP) and must run the generator cutscene to state 13 with the player free at (12,17).
`AreMultiPartiesFullTeams` read the Hard trainer entry with no Normal fallback, so at Hard it called
Ariana's half-team battle full-team, and on that path `HandleSpecialTrainerBattleEnd` called it
again after the battle and overwrote the outcome in `VAR_RESULT` with TRUE: the forfeit ran
Ariana's retreat and the generator cutscene. Normal play does not reach Hard before Johto's title
(the hub gate syncs the tier); a debug warp from a Hoenn champion save does. **Discrimination:**
unfixed 11/14 (Hard forfeit at state 13 beside Lance), fixed 18/18.

### `Route41SurfBgm.lua`

`FldEff_UseSurf` on Route 41 itself must play `MUS_HG_SURF` (670), not Hoenn `MUS_SURF` (365).
Does not surf across the Route 40 y=60 `warp_def` row — that `LoadMapFromWarp` drops SURFING
and never re-runs `FldEff`. Warps to Route 41 land, stands on an elev-3 beach, A → Surf Yes.

### `SlowpokeWellRescue.lua`

Issue #89: Slowpoke Well Jessie/James corridor gate, Kurt no longer seals Proton's chamber,
and beating Rocket walks you to Kurt's house. Coords from `SlowpokeWell_B1F/map.json`.

### `TohjoCelebi.lua`

Tohjo Falls Celebi gate. Arriving with a full-HP Celebi follower arms
`VAR_TOHJO_FALLS_GIOVANNI_STATE`. `CheckCelebi` requires lead SPECIES_CELEBI, HP==maxHP, and a
visible follower; `ON_TRANSITION` runs before `ResetObjectEvents`, so it sees the leftover
follower from the previous map. The suite then watches `sGlobalScriptContext` enter the
Giovanni scene.

### `ExpansionHealthboxes.lua`

Issue #120 playtest A, which `make check` cannot see: `FillSpriteRect` healthbox text. Safari leftover-ball text is the only `FillSpriteRectColor(..., left=55, ...)` caller (`src/battle_interface.c:1963`, `55%8=7`, the unaligned case). The suite warps to Safari Zone South, sets `FLAG_SYS_SAFARI_MODE` and `gNumSafariBalls=30`, walks grass until `gBattleTypeFlags` has `BATTLE_TYPE_SAFARI`, screenshots the "Safari Balls / Left: $N" box at 30, throws, and requires `gNumSafariBalls` 30→29 with a second screenshot. Singles is Start Debug Battle: trainer flag, in-battle, an HP word in `gBattleMons` actually changed (so a clean HP *bar* from `MoveBattleBar` cannot pass it), player and foe healthbox sprites live. Doubles cannot use the debug trainer (`Battle Type: Singles`); the Trainers debug menu's Try Battle with trainer 1 + trainer 2 sets `BATTLE_TYPE_DOUBLE | BATTLE_TYPE_TWO_OPPONENTS`. If that battle is not reached, `doubles_healthbox_reached` FAILs rather than skipping. **★ Set Party before any battle.** Safari step counter must be written too: 0 fires the times-up script on the first step.

### `CatchTutorial.lua`

Issue #120 playtest B. `GetCurrentRegion()==REGION_KANTO` chooses "The old man" / `SetControllerToOakOrOldMan`; otherwise "WALLY" / `SetControllerToWally`. The pre-fix `IS_FRLG` arm was hard-0 in ALL_REGIONS, so every catch tutorial printed WALLY — including Viridian. **The load-bearing assert is `kanto_text_has_no_WALLY`:** pokeStr of `gDisplayedStringBattle` during `StartOldManTutorialBattle` (WEEDLE) must contain OLD MAN / WEEDLE and must not contain WALLY. The Petalburg control (`StartWallyTutorialBattle`, region Hoenn via a warp first) must contain WALLY / RALTS and must not contain OLD MAN, so a suite that never printed anything cannot go green. Do not use debug Cheat start: `IS_FRLG` is hard-0 and it always runs Hoenn CheatStart.

### `DayNightTint.lua`

Issue #120 playtest C. This is palette tint, **not** Johto object swap — `JohtoDayNightLive.lua` already crosses 19:59→20:00 on Route 37 and asserts flags/objects. Standing still, no warp during the tick: outdoor Hoenn Route 101, Kanto Route 1, Johto Route 37, plus Granite Cave 1F as the indoor control (`MapHasNaturalLight` is false for `MAP_TYPE_UNDERGROUND`, so `ApplyWeatherColorMapIfIdle` is skipped). Clock lever is `SaveBlock2.localTimeOffset` (survives a warp); `gTimeUpdateCounter=0` forces the tick. Outdoors: after 20:00, `gTimeOfDay` is night AND (`gTimeBlend` words changed). Cave: `gTimeOfDay` may still advance but map pals in `gPlttBufferFaded` must not take the night tint. Fade-in at night warps into Route 101 with a night clock (the `field_weather.c` TRUE path).


### `RainPaletteSlots.lua`

Recomputes every in-use, non-blend-immune object palette from `gPlttBufferUnfaded` and the ROM colour maps (`sDarkenedContrastColorMaps`, `sContrastColorMaps` for the weather palette slot, indexed `colorMapIndex - 1`, exactly as `ApplyColorMap` picks them) and compares to `gPlttBufferFaded`. The clock is pinned to 14:30 and a clear Route 101 audit proves the day blend is the identity first. Then Olivine City (`WEATHER_RAIN`): slots loaded during the warp fade-in, the follower, and Tentacool / Tentacruel / NPC palettes loaded by camera spawns into previously free slots after the fade-in. Then rain stops in place (the three fields `SetNextWeather` writes) and every slot, mid-rain loads included, must equal its unfaded colours, then rain restarts. **Discrimination:** with `LoadDynamicFollowerPalette`'s weather call disabled the suite fails on the follower and both spawned Pokémon slots (18/20).

### `DroughtNightTint.lua`

Drought ignored the clock. `ApplyColorMap`'s negative-index branch and `ApplyDroughtColorMapWithBlend` (`src/field_weather.c`) looked drought colours up straight from `gPlttBufferUnfaded`, so at night the drought half of `WEATHER_ABNORMAL` drew Sootopolis at full daylight while the downpour half and every neighbouring route were tinted. State is seeded as the game leaves it after Seafloor Cavern and the legendaries scene (`FLAG_SYS_WEATHER_CTRL`, `FLAG_KYOGRE_ESCAPED_SEAFLOOR_CAVERN`, `VAR_SOOTOPOLIS_CITY_STATE` 2), so Sootopolis's own `ON_TRANSITION` picks the abnormal weather and `Task_DoAbnormalWeather` flips it to drought. Clock lever is `SaveBlock2.localTimeOffset`, as in `DayNightTint.lua`. Within one drought phase it samples map palettes 1..12 and the in-use, non-blend-immune object slots at every drought stage (`gWeather.colorMapIndex` -2..-6) at 22:30 and at 14:30: night must be below 80% of day at every stage (unfixed they are identical). It then confirms a debug warp to Route 126 only once drought is current, samples every frame of `FadeInScreen_Drought`, and requires no fade-in frame to be brighter than the settled night drought. **Discrimination:** unfixed 9/11 (both day/night comparisons); with only `ApplyColorMap` fixed 10/11 (the fade-in check, `fadeMax` 9334 against a settled 5370).
### `UnderfootHiddenItem.lua`

FRLG marks six hidden items underfoot: the Leftovers on both Snorlax spots (Routes 12 and 16), Mr. Fuji's Soothe Bell (Pokemon Tower 7F), Giovanni's Macho Brace (Viridian Gym), the Navel Rock summit's Sacred Ash and Cape Brink's PP Max. Facing one does nothing (`GetInteractedBackgroundEventScript` returns NULL for them); pokefirered's Itemfinder digs one up when the player stands on it (`itemfinder.c` `SetUnderfootHiddenItem`, `EventScript_ItemfinderDigUpUnderfootItem`). This tree runs Emerald's Itemfinder, which spun the player on the spot, printed "The ITEMFINDER's shaking wildly!" and gave nothing, so all six were lost. `Task_StandingOnHiddenItem` now hands an unflagged underfoot item under the player to `EventScript_HiddenItemScript`, the same script facing a normal hidden item runs. The suite warps onto Cape Brink's PP Max cell (16,28), the one with no object standing on it, gives the Itemfinder with an injected `additem`, registers it on Select and presses Select, then advances the messages until control returns. **Oracle:** PP Max (72) is in the bag, the hidden-item flag 0x1011 is set, the player is still on (16,28) and has control. **Discrimination:** unfixed 5/7 (`pp_max_dug_up` slots 0, `hidden_item_flag_set` false), fixed 7/7.

### `HubPassReCross.lua`

Issue #195's five scenarios on one fresh new game, driven end to end through the real scripts —
no `warpTo` anywhere in the journey. `hoennIntroDone` (`SaveBlock2 +0x92` bit 2) is written by
**one** site, `region_intro_done_hook` on Littleroot Town's `ON_FRAME`, so a player who takes the
HUB PASS back out of the bedroom before ever stepping outside still reads as a first visit, and
`RegionHub_EventScript_AttendantHoennBoard` re-ran its whole seed on the next cross. **S2** — a
genuine first visit still seeds (intro state 5, because 2F's `ON_TRANSITION` turns the seeded 4
into 5 before anything can read it; houses state 1; the six hide flags; `setrespawn` overriding the
arrival respawn). **S1** — reach state 6 through the clock-already-set branch, stage a houses state
of 2 and an OLDALE POKéMON CENTER respawn, SELECT the HUB PASS out of the bedroom, re-cross, and
assert nothing rewound. **S3** — walk 2F → 1F → outdoors, catch `VAR_REGION_ARRIVAL` at 1 while the
arrival box is still up, then assert the hook latched the bit and cleared the var. **S3b** proves
that latch is not the travel unlock: with `hoennIntroDone` set but the Stone Badge clear, the same
attendant returns the player to Brendan's 2F. **S3c** changes only `FLAG_BADGE01_GET`, crosses
again, and requires SLATEPORT HARBOR (`RegionHub_EventScript_ReturnHoenn`).

**S4/S5 are the same fix on the FEMALE branch,** added as a second segment rather than a sibling
suite. S1–S3 pin `playerGender == MALE`, so every one of their assertions walks straight past
`goto_if_eq VAR_RESULT, FEMALE` and `RegionHub_EventScript_FirstVisitHoennFemale` — which got the
identical `call_if_eq VAR_LITTLEROOT_INTRO_STATE, 0` guard — had **no coverage at all**. It is not a
copy of the male script either: it writes `VAR_LITTLEROOT_HOUSES_STATE_MAY` (`0x4082`, *not*
`..._BRENDAN + 1`), a different six hide flags, `HEAL_LOCATION_LITTLEROOT_TOWN_MAYS_HOUSE_2F` and a
warp to May's 2F, so a regression there is invisible to S1/S2/S3. **S4** rewrites the persisted
facts that define a Hoenn first-timer (`playerGender`, the intro state, the houses state,
`hoennIntroDone`, and the Stone Badge) and clears the six female seed flags, then HUB PASSes
back to the hub and crosses for real — landing in `MAP_LITTLEROOT_TOWN_MAYS_HOUSE_2F` `(1,3)` is by
itself proof the gender branch was taken, since only `goto_if_eq VAR_RESULT, FEMALE` reaches that
map. **S5** repeats S1 on that branch: clock → 6, stage houses(MAY) = 2 and an OLDALE respawn, HUB
PASS out, re-cross, assert nothing rewound. Nothing about the *journey* is forged — the pass is used
from the field and the gate's own scripts pick the branch, seed the state and place the warp.

**Discrimination measured, not assumed.** Against a ROM built at `549ff1400f` without the guard the
suite drops **67/67 → 52/57**, and every failure names the defect: `intro=5 houses=1` after the male
re-cross and the downstream mom-bounce that puts the player back on 2F, then `intro=5 housesMay=1`
after the female one. Three fixed and three unfixed runs were byte-identical, ~10 s each.

**★ Two traps the May segment paid for.** May's house is the horizontal **mirror** of Brendan's
(`x → 8−x` on the 9-wide 2F layout), so the male coordinates do **not** carry over — except the two
that sit on the mirror axis, which is why the gate warps both genders to `4, 4` and both heal
locations are `(4,2)`. The wall clock sign is at `(3,1)` — stand on `(3,2)` facing Up, against the
male `(5,1)`/`(5,2)` — and the stairs are at `(1,1)`, not `(7,1)`. And the route to the clock needs an explicit waypoint up the `x=4` column:
`leg()` walks x before y, so a bare route from the arrival tile `(4,4)` hops through `(3,4)`, which
is where May's 2F parks its PICHU DOLL (Brendan's has an ITEM BALL there, which is why the male
segment never met it). Separately, **both `FLAG_HIDE_..._TRUCK` flags are in both seed lists** — the
hub hides both trucks whichever gender crosses — so S4 clears all six female seed flags before its
cross, or two of its six flag assertions would pass on S2's leftovers no matter what the female
script did.

**★ The respawn is a CONTRACT check, not a discriminator, and the suite says so in its own
assertion name.** `setrespawn` deliberately stays *outside* the guard — the gate warps the player to
2F on every PRE-BADGE visit, so 2F is the right respawn on those visits — so it reads `(1,1)@(4,2)` on both
ROMs — and `(1,3)@(4,2)` for the female twin. An earlier draft asserted "the respawn was not
stomped back to the bedroom" and failed on the **fixed** ROM; the bytecode at `RegionHub_EventScript_AttendantHoennBoard` (`setrespawn` at
`0x083AFEC4`, *before* the `compare`/`call_if`) is what settled it. Assert the fix's scope, not the
issue title's.

**★ Four more traps this suite paid for.** `lib`'s `pick()` cannot drive a YES/NO: both
`ScriptMenu_YesNo` and the field item confirm run `Menu_ProcessInputNoWrapClearOnChoose`, so Down at
the bottom row does **not** wrap and `pick()`'s Down-only walk burns its whole budget — and the HUB
PASS confirm rests on **NO** by design (`item_use.c`), so a suite that only presses Down/A declines
the warp. The local `yesNo()` probes with Down *then* Up and then drives the cursor by reading
`sMenu`. The HUB PASS item id is **derived**, not hardcoded: `ITEM_HUB_RETURN` is the one key item
that appears across the first cross, so an `ITEMS_COUNT` shift cannot make the suite drive the wrong
item. `"downstairs is 1F"` must be re-read **after** the arrival scene, not on the frame the warp
lands: at the rewound state 5, 1F's `ON_TRANSITION` parks Mom on the stairs and
`GoUpstairsToSetClock` warps you straight back to 2F, so the on-arrival sample reports 1F for a run
that got bounced — that is the single assertion that turned S3 from a cascade into a diagnosis. And
1F's `PetalburgGymReport` cutscene applymovements the player to the TV at (4,5), where both Right
*and* Down are furniture: walk back out the way the cutscene walked you in (east to (8,5)), then
south onto the door mat.

**Symbols added for it:** `SaveBlock2.introDoneBits = 0x92` (the table used to jump `0x91 → 0x93`,
so #195's only persisted observable was unreadable) and `SaveBlock1.registeredItem = 0x496`, both in
`test/overworld/GenLuaSymbols.py`. Regenerating `symbols.lua` from the same ELF is otherwise byte-identical.

### `RefuseOldSave.lua`

The sweep runs this suite against two raw 128 KiB flash images. Each must reach New Game with the TOO_OLD reason, the current version stamp and clean region banks.

- `v3.srm` exercises the historical incompatible layout.
- `v13.srm` exercises the exact boundary. A fresh game on the outgoing v13 ROM (MD5 `dc182bb9fe4a366175c701234d440c20`) saved once from the Start menu at the World Transit hub. The fixture contains its flash bytes without mGBA's RTC trailer. The smoke profile includes this case.

When a release requires a clean save, raise the layout floor and capture a refusal fixture on the outgoing build before changing it. Preserve the historical fixture hashes in NativeRunner.

### `SaveGateStress.lua`

Save format v14's load gate, played through the main menu. A fresh game saves twice in the hub and
its own flash bytes are forged into images, which the suite swaps into the cartridge with
`client.loadsave` (a `mgba_shim.lua` wrapper for mGBA's `loadSaveFile`) before a reset. Each
image must get its own load status, version refusal, error window and menu rows: intact (OK), the
newest slot with a bad checksum, a cleared signature, the wrong counter parity, a duplicated sector
or a damaged PC sector (the previous save loads), both slots damaged (erased), all 0x00 and all
0xFF (blank), a damaged Hall of Fame (OK), the version byte above `SAVE_FORMAT_VERSION` (newer), a
v13 slot newer than the v14 one (older) or older than it (OK), and the tracked v3 and v13 images
(older). Alternate cases page the error window with screenshots; the rest mash it with A, B,
Start and Select. Surviving slots Continue onto their own tile. Then NEW GAME over refused carts:
text speed set on the title Options of a refused v13 cart reaches the new game, whose first save
loads cleanly; a v3 cart saved twice; a v3 cart saved once with its first save cut between each
pair of sectors; and a power cut in a normal v14 save, which must load the save before it.

Two bugs. A v3 cart saved twice kept its other slot through the new game's first save, and that
old layout fails today's chunk checksums, so the next boot said "The save file is corrupted. The
previous save file will be loaded." A v3 cart saved once has counter 1 at rotation 1, and a cart
refused through `IsIntactOlderSlot` restarts at counter 0, so the new game's first save used the
same counter and rotation: a cut after sector 4 left a slot that validated with the old PC
sectors, loaded as OK, and Continue showed the old cartridge's box wallpaper. The first save of a
new game now erases both slots when the cartridge was refused. A reset at a frame edge reaches the
gap between two sectors only when the sector timing lines up (a probe reproduced it at frames 90,
91, 109, 127, ..., 235 of a 253-frame write), so the suite rebuilds each such cut from the
cartridge's own flash: the image at the write's first frame plus the sectors written before the
cut. Measured **52/52** fixed and **49/52** on the unfixed ROM (the twice-saved reboot, and cuts
after sectors 4 to 12 loading with the old wallpaper).

The refusal messages also lost their warning. "will erase this save file." was a third row in the
two-row window, so it never drew; `ValidateTextWidth.py` now checks the main menu's save-error
strings and caught both.

## Host-side validators

`python3 test/validate-host.py` directly runs the current Python/content validators and the
native Story resolver checks. The [script](../../validate-host.py) owns that command inventory.
It needs no ROM, ARM compiler, or emulator and does not evaluate the game Makefile.

[Check.yml](../../../.github/workflows/Check.yml) invokes this command for every PR and master
push, including documentation-only changes. Its stable result is `Content validation (host-side)`.
The optional local [pre-push hook](../hooks/pre-push) also runs direct content checks.
Do not use `make validate` for automatic host-only validation because Makefile parsing can
start game build setup.

[`ScanInputChords.py`](../ScanInputChords.py) `--check` is one of those checks. It lists input
handlers where one button's branch changes state (task func, main callback, fade, destroyed menu or
window, state variable) and a later, non-`else` button read can still run on the same frame, the
shape behind `DexMenuChord.lua`, `EvoMoveLearnChord.lua` and `BagSortChord.lua`. It fails on a
conflict that [`input_chord_allowlist.tsv`](../reference/input_chord_allowlist.tsv) does not name; each row
there records why that site is safe or which PR fixes it. A fixed site's row is reported as stale
rather than failing, so the row can be removed after the fix lands. Reproduce a new site with the
two buttons in one `joypad.set` before allowlisting it.

[`ValidateTextWidth.py`](../ValidateTextWidth.py) is another. Since stress pass 16 it measures field
messages written in `src/*.c` as well as in `data/`: a `_()` string that reaches `ShowFieldMessage`,
`ShowFieldAutoScrollMessage` or `DisplayItemMessageOnField`, directly, through `gStringVar4`, or
through a wrapper that forwards one of its own string arguments (`DisplayCannotUseItemMessage` is
one), prints in the same window a script's `msgbox` does. 53 such messages are measured today, the
count is in the PASS line, and a line already cut in the initial commit's `src/` goes in the same
upstream baseline the `data/` lines use. What C buffers into `{STR_VAR_n}` at a print site is
recorded nowhere, so a decimal number and an item name are read out of the enclosing function and
every other buffer is measured empty; a line that only overflows once C drops a long value in is
not caught. `python3 test/overworld/ValidateTextWidth.py --self-test` is the tamper control: it
widens one real `src/item_use.c` field message on disk to 551 px, requires the check to report it,
and restores the file. On master that tamper passed unnoticed, which is what the src coverage fixes.

[`ValidateItemNameText.py`](../ValidateItemNameText.py), added in the same pass, is the check for
the other half of that lane: text that spells an item's name differently from `src/data/items.h`.
The expansion kept every pre-Gen name as an alias in `include/constants/items.h`, and only the
table's `.name` reaches the player, so script text spelling an alias names something the game does
not have; the two names meet whenever one conversation prints both. It fails on an alias that is a
different name (DEVON GOODS for Devon Parts) and on a spelling that differs by spaces or
punctuation where other text already spells it the table's way (EXP.SHARE against ten EXP. SHARE).
Letter case is not one of its classes: the Emerald and FireRed text shouts every noun, so POTION
and TINYMUSHROOM are a house style, listed by `--report` and never failed.
[`item_name_text_allowlist.tsv`](../reference/item_name_text_allowlist.tsv) excuses a pair with a
reason, and a row whose pair is gone is reported as stale rather than failed, the same way
`ScanInputChords.py` handles a fixed site.

[`ValidateMapEvents.py`](../ValidateMapEvents.py)'s `CROSS-REGION-STATE` check lists every flag or var
id that scripts of two regions touch with at least one of them writing it: the pattern behind the
shared starter var (#577), Goldenrod clearing Rydel's bike flag (#602), the PokeGear setting Hoenn's
PokeNav flag (#604) and the shared lottery counters (#611). Region comes from each map's
`region_map_section`; a shared script belongs to every region whose maps reach it; names resolve to
ids through the real headers (a host `cc -E`, `HOSTCC` overrides), so aliases count as one id.
Temporary flags and vars, EWRAM special flags and 0x8000 script vars are skipped. Every deliberate
world-wide id is named in `SHARED_STATE_OK` with its reason (one legendary per world, one Bag, the
wall clock, the event-island ferries, and so on), and an entry that stops firing fails as stale. Ids
an open PR fixes sit in `SHARED_STATE_PENDING`, printed as notes and never failed; delete each once
its fix is on master.

[`AuditLegends.py`](../AuditLegends.py) `--check` lists every map script that starts a scripted wild
battle: species, level, the object and its hide flag, the flags written before the battle and on each
outcome, and every other script, map or C file that touches them, by region (run it without `--check`
for that census). It fails on three shapes: running or a player's Roar setting a fought/caught flag or
an unrestored hide flag; a Pokemon whose default moves (Gen 9 learnsets at its encounter level) include
Teleport, Roar, Whirlwind, Dragon Tail or Circle Throw while `B_OUTCOME_MON_TELEPORTED` falls through to
the catch path; and a twin site in another region (sharing the object's hide flag) that reads nothing a
catch here sets, directly or through the script that writes what its entry script reads. Leads read
against pokeemerald, pokefirered or pokemonHnS and kept as designed sit in `TRIAGED` with the reason
(fleeing an Electrode counts as beating it, the Route 12 Snorlax leaves before its battle, and so on); a
stale entry fails. Before `LegendWorldGuards.lua`'s fixes it printed the seven leads behind them.

[`ValidateTilesetAnimBounds.py`](../ValidateTilesetAnimBounds.py) checks every
`AppendTilesetAnimToBuffer` call in `src/tileset_anims.c` against the frames its table can select:
the copy's offset plus size must fit in each frame, whose size comes from its PNG header (or the PNGs
behind an `INCBIN_U16` of `.4bpp` files). Until #636 a 15.6 KB zero fill sat after the Battle Pyramid
statue-shadow frames, so an over-read there drew blank tiles; without it an over-read draws the next
frame set. A call it cannot parse fails rather than passing unchecked.

[`ValidateConfigRules.py`](../ValidateConfigRules.py) pairs each `include/config` toggle that
diverges from a source game with the script and text shapes that assume the old rule: TMs called
single-use or a "learned only once" prompt with its flag compiled out (`I_REUSABLE_TMS`), a sellable
fossil taken without `checkitem` (`I_KEY_FOSSILS`), badge stat boosts (`B_BADGE_BOOST`), obedience
levels against `GetAttackerObedienceForAction`, field-poison damage (`OW_POISON_DAMAGE`), unforgettable
HM moves (`P_CAN_FORGET_HIDDEN_MOVE`), a field move that must be known (`QOL_FIELD_MOVES_NO_TEACH`),
Gen 1-3 evolutions with no route that works without a link cable, and NPC claims about evolution
levels and held items against the species table. A rule runs only while its toggle still diverges.
`--list` prints the audited toggles and the ones checked and cleared.

[`AuditEngineRegionText.py`](../AuditEngineRegionText.py) `--check` reads every string literal under
`src/` that names one region's character, place or device (DAD, BIRCH, OAK, ELM, LANETTE, POKéNAV, a
town, a region) and every use of it, following tables up to the code that reads them. A use picks by
region when its function calls `GetCurrentRegion()` or a friend, calls a helper that does
(`GetPcCreator()`), or the string sits in a table indexed by `REGION_*`. It fails on a string with an
unpicked use that `REVIEWED` or a `SCOPED` file does not explain; each entry says why the line is right
in every region that shows it, checked against pokeemerald, pokefirered and pokemonHnS. An entry that
stops matching fails as stale. It found the item refusal's "DAD's advice" (#695) and the Kanto diploma's
"HOENN" (`DiplomaRegionName.lua`). Run it without `--check` for the full report.

Builds, Lua suites, battle checks, and feature-off builds run only through explicit local
commands or [Verify on demand](../../../.github/workflows/Verify.yml). Smoke and Full can run
on Linux CI or local macOS. There are no schedules and no build-output uploads. The
[release checklist](../../../RELEASING.md) still requires deliberate complete candidate checks.

---

## Not promoted

`_pwtest/` is gitignored scratch and, by design, nothing in it is a durable artifact. The v1.5
playtests that had a PASS on a fresh (or freshly-seeded) game now live in this directory. What
remains in `_pwtest/` is run output (logs, screenshots, sentinels) plus one-offs that still
cannot satisfy the "runs on a fresh build" bar — including `Route41Whirlpool.lua`, which has no
PASS. Do not send anyone to a `_pwtest/*.lua` path; the durable techniques all live in `lib.lua`
and [`../README.md`](../README.md), and the suites in this directory are the
reference implementations.

## Instrumentation probes (Route 37 red crash — open, unreproduced)

`Route37CrossingProbe` and `DayNightCrossingProbe` run in the full profile. Each takes about
5 to 17 s and passed at six RTC values (00:00 to 23:00 local) after their follower was raised to
level 100. At level 10 both failed at RTC `1704150000`: a night wild battle on Route 37 knocked
out the follower, and the whiteout warped the player to Petalburg before the crossing.
Two manual leak probes, the owner-save probe and the sustained-walk probe, were removed on
2026-11-16. The first needed one specific save (`bak-prev8.sav`) that is no longer on disk. The
second passed 6/6 in about 130 s, and the hypothesis it was written for is closed. Their
findings stay below because the Route 37 crash is still open. Git history has the scripts.

The report: a red (`fatalf`) crash walking Route 37 shortly after entering from the bottom (from
Route 36), follower out, 2026-08-04, on the v8 save. Still **unreproduced**. Previously eliminated by
measurement: sprite pool, OBJ palettes, heap (all via a *warp* into Route 37 — see the asymmetry
below, which is why those numbers did not cover the crossing).

### `Route37CrossingProbe.lua`
Exercises the Route36 <-> Route37 map **connection** on foot rather than by warp, follower out,
sampling `gObjectEvents`/`gSprites` every step. A host-side collision scan of both `map.bin`s
establishes the connection is walkable at exactly one place — Route37 x=12..19 / Route36 x=34..41 —
so this is complete coverage of the crossing, not a sample. Result: both directions plus a deep walk
into Route 37's object cluster peaked at **8/16 objects, 23/64 sprites**. 41 slots of headroom kills
slot pressure at the crossing, and the crossing itself completes cleanly.
**Why a warp is not a substitute:** `ResumeMap()` calls `ResetSpriteData()` on the warp path, but
`LoadMapFromCameraTransition` deliberately does not (it must preserve on-screen sprites). Every
measurement taken after a warp is therefore measuring a pool that was just wiped.

### Owner-save leak probe (script removed 2026-11-16)
Aimed at H5 — was the pool already elevated by a long real session, with the crossing merely tipping
it over? Loads a real save with `keepScene=true` so nothing moves the player before the first sample.
Measured on the v8 save (`bak-prev8.sav`; player Dave, 6h30m06s, counter 20, `saveVersion 8`,
verified by parsing the flash image rather than trusting mtime): **3/16 objects, 7/64 sprites** before
any movement.

**★ Read this before citing that number: it does NOT disconfirm H5, and the probe as designed
cannot.** Sprite-pool occupancy is RAM, not save data. Loading a save therefore always begins from a
freshly initialised pool, so the accumulated state H5 posits is destroyed by the very act of loading
the save — the 3/16, 7/64 figure describes a fresh boot, not the machine state the owner was in after
hours of play. It is evidence about this save's *resume-position object density* and nothing more.
The intended extended walk was also never achieved: a reproducible movement/input anomaly on this
particular `keepScene=true` boot path reduced the movement evidence to a single confirmed 3-tile
sample, which is far too short to show or exclude accumulation.

**H5 was therefore reopened after this probe, and settled by the sustained-walk probe below** —
which needs no real save at all, because the hypothesis is about accumulation during ordinary
non-warp play. Keep this section as the worked example of a measurement that cannot bear the
conclusion drawn from it.

### Sustained-walk leak probe (script removed 2026-11-16)
The probe H5 actually needed. Fresh save, follower out, **one** warp at the very start and never
again, then 60 laps / **3,820 steps**: cross south over the Route37<->Route36 connection, dip into
Route36 and back, cross north, walk up through Route 37's object-dense stretch (4 `LIGHT_SPRITE`s,
day/night VULPIX/PIDGEY) and back. Sampled every tile.

**The signal is the per-lap FLOOR, not the peak** — a pool oscillating high and low forever is
healthy; a rising *minimum* is the leak. Reading only the peak is what made earlier numbers look
reassuring. Result: the floor sat at 10, blipping to 12 three times in 60 laps, longest
consecutive-rising run **1 lap**. Object floor flat at 2-3. Run-max 9/16 and 27/64, consistent with
every other probe. Warp-free by construction and by assertion.

**★ Methodology hazard this probe hit, worth reusing:** the follower lost a wild battle mid-run and
the whiteout teleported it to Petalburg — a whiteout is a warp-style load, i.e. exactly the
`ResetSpriteData()` this probe exists to avoid, and it would have voided the invariant silently.
Fixed by leveling the follower to 100 and asserting `grp() == 83` after every battle settle. Any
long-walk probe needs that guard, or it can quietly measure nothing.

Why this closes H5 rather than merely failing to reproduce: every warp AND every battle init calls
`ResetSpriteData()` (`src/battle_main.c:609`), so the only window in which sprites can accumulate at
all is a walking stretch between resets. 3,820 steps far exceeds any window real play can produce.

Static audit done alongside it: `TrySetupObjectEventSprite` -> `RemoveObjectEventInternal` ->
`DestroySprite` is paired; `SpawnLightSprite` dedups and self-cleans via `UpdateLightSprite`;
`GetAvailableObjectEventId` dedups by localId+map so repeated walk-bys cannot double-spawn a
template. One genuine asymmetry, **masked today and not an explanation for anything here**:
`DespawnOWEOnBattleStart()` (`src/wild_encounter_ow.c:1551`) calls `ClearObjectEvent()` rather than
`RemoveObjectEvent()`, so it never `DestroySprite()`s — harmless only because battle init resets the
whole pool moments later. A refactor that reorders or skips that reset would turn it into a real
leak.

Also worth knowing, since it sets the failure mode for the whole investigation: the defensive
`>= MAX_SPRITES` bailouts in `TrySetupObjectEventSprite` and `SpawnLightSprite` are dead code,
because `CreateSprite()` (`src/sprite.c:433`) `fatal_assertf`s before it could return that sentinel.
True pool exhaustion red-crashes rather than degrading gracefully — so the crash shape is consistent
with exhaustion, it is just that nothing tested across four rounds got past 27/64.
**★ Harness trap this probe found:** `mgba-headless` autoload chokes on the 16-byte mGBA RTC
trailer. A 131,088-byte `.sav` does not fail loudly — it silently boots to **NEW GAME**, so a probe
that believes it is driving a real save is driving a fresh file. Truncate to the raw 131,072-byte
flash image before using it as a fixture.

### `DayNightCrossingProbe.lua`
Drives the Johto day/night flip across the crossing: 3 alignments (flip before / on / after the
boundary step) x 2 directions x 2 polarities = 12 scenarios, 40 checks, follower out. All passed;
occupancy peaked at 10/16, 27/64 and fluctuated both ways as day/night mons swapped in and out of
view — not a climb. Both clock levers matter here; see the `JohtoDayNightLive` notes above for why
`SaveBlock2.localTimeOffset` and `sHoursOverride` are not interchangeable and why the TOD tick is
180 frames, not a minute.

**Status: all five hypotheses disconfirmed by measurement** — slot pressure at the crossing, loader
divergence, follower teardown, the day/night race, and the accumulated leak. Note the leak took two
attempts: the real-save baseline could never have tested it (see the ★ above), and only the 3,820-step
warp-free walk actually did. If you are tempted to retire a hypothesis on a single number, check
first that the measurement can physically exhibit the thing you are ruling out.

The next move is not another probe. It is the crash screenshot, which names its own assert site:
`F.crashScreen()` decodes `FILE.C:LINE` straight out of VRAM. Never key off the screen's colour;
that palette is broken (see [`../README.md`](../README.md)).


### `RegionalTravel.lua`

Issue #377 controller acceptance, fresh save. Drives the actual hub choices for all six
directed campaign pairs and three same-region returns; both team and arrival choices,
Hub Pass cancellation/departure, three physical Center entries without healing, real
save/Continue after keep-current arrival, Center entry without healing, hub departure,
successful recall, cancellation and partial recall, explicit partial confirmation and
forced whiteout recovery. Drives maiden SS Aqua boarding, disembark, return ferry,
Olivine–Frontier voyage, the reception gate and neutral hub shuttle; checks departure
ownership with a changed onboard/neutral party. Seeds checkpoint/progress prerequisites
for actual safe/fallback menu travel at Cianwood, Sootopolis, Sevii, Kanto League and
Mt Silver; Cianwood distinguishes outgoing versus recalled party and source versus
destination badges. Hoenn League resumes with a non-water/non-flight party and exits
through the actual Hub Pass. Also drives direct Slateport harbor-to-hub capture and
S.S. Tidal Slateport-to-Frontier boarding/capture with its normal (19,67) dock arrival,
then proves a changed neutral party cannot overwrite the Hoenn departure on Hub Pass
return. The ordinary intra-Hoenn Slateport–Lilycove cruise is not a campaign departure.
Expanded standalone measured **221/221**, ROM MD5
`30B28AF582B8B400855381A27E3C79FA`. The complete sweep passed 56/56 suites and
1,589 assertions with the prior 189-assertion version on the same unchanged ROM.
Prerequisite setup is not evidence of natural acquisition, and the forced battle outcome
is not a gameplay balance test. The dock-to-shuttle route must pass through reception:
there is no walkable north path from the dock across the building wall.

### `FamilyOptions.lua`

Exercises every rate, Text Speed and Ride Music selection in both directions, including wraparound.
Verifies staged values, unchanged adjacent settings, real save/Continue, and global settings across
Kanto, Johto, and Hoenn travel. Shared Exp and Foe HP %, which write their flag at once, are toggled
both ways and must leave every staged row alone and survive the save. The cursor wraps between
Cancel and Text Speed. Captures each row for native label review. Target C tests verify the option
layout. Row numbers follow `MENUITEM_` in `src/option_menu.c`: a new row above the rates moves them.

### `FamilyOptionsFieldStress.lua`

Opens Options from the main menu before New Game and checks the choices reach the new game, then
from the Start menu in the hub with a follower, during a Repel, twice in Cianwood's rain, and twice
while surfing in Dragon's Den. Each visit moves every row Right and Left, then leaves Text Speed and
the four rates on a different column, so every value is written from the field. Each return is
compared with a snapshot taken before Start: map, tile, facing, avatar flags, object events and
the follower, the playing song, the Repel count, the map's BG palettes, each OBJ palette by its
tag, and that no sprite draws from a freed palette slot. Ends with a save, reboot, main menu
Options without changes, and Continue. Free OBJ slots and BG 13-15 are excluded on purpose: the
fade into a menu copies weather-tinted colours into them and nothing on the field reads them.
Passed 167/167. It found no field-restore defect; the whiteout badge defect it was written beside
is pinned by the `Family money loss counts the campaign region's badges` C test.

### `InstantTextStress.lua`

Sets Text Speed to Instant, then starts each message-heavy flow the way a player does (warping to
the tile in front of the NPC, sign or obstacle and pressing A, or running the shared script a bg
event runs) and mashes a seeded A/B mix (Start too where a naming screen opens) until the player
has control again. Covers the nurse in a Johto, a Hoenn and a Kanto Center (A and B mashing), the
building PC and Hall of Fame PC, the Pokedex, Trainer Card and PokeNav, the Hoenn, Johto and Kanto
Name Raters, two Move Relearners, the Route 34 Day Care, TV, a scripted wild catch thrown with the
R last-ball shortcut through the Pokedex page, nickname prompt and naming screen, Cut and Rock
Smash in each region, Flash in Dark Cave, Strength twice (the Mt Mortar boulder must then move),
both Safari Zones' last step (pay to continue, and decline back to the gate), and the
Bug-Catching Contest's time limit through judging and the prize. Each case fails on a crash screen,
a stopped vblank counter, no control inside its budget, the wrong map afterwards, or a field
message-box pixel in palette indices 10-15 (the shared half-row colour table leaking from another
window). The log lists the screens (CB2) each case passed through. `PW_ITS_ONLY=<text>` runs the
matching cases. Passed **199/199**. Against a build from before `eed10e7a7d` the contest case
stopped on the `overworld.c` "no object event template for localId 255" assert screen (**8/11** for
that case alone); that defect was fixed on master while this suite was written. No Instant-specific
defect was found.

### `StartOptionsStateStress.lua`

FamilyOptionsFieldStress's field-restore comparison applied to states whose data lives outside the
map header: a DexNav search on Route 29 (the Start menu ends it by design; afterwards no search
window, sprite or palette may remain, and R must start a new search), a fishing chain streak, the
Mach and Acro Bikes (cycling music, avatar flags, riding afterwards), Dark Cave before and after
Flash (the lit width on the middle scanline from `gScanlineEffectRegBuffers`), the Hoenn and Kanto
Safari Zones entered through `EnterSafariMode` (balls, steps, mode, then one step costs one step),
the Bug-Catching Contest entered through the attendant (timer start, timer running, mode) and the
Battle Tower lobby. Each visit moves every Options row and leaves Text Speed and the rates on a new
column. A 400-frame control snapshot with no visit names what changes on its own (the map name
popup, the bike music fading in), and those keys are logged and skipped; BG colours with bit 15 set
are night lights the day/night blend rewrites, and OBJ palettes are compared only for tags loaded
both before and after. `PW_SOS_ONLY=<text>` runs the matching states. Passed **178/178**; it found
no restore defect.

### `FamilyBattleOptions.lua`

Native controller coverage for issue #383. On an old-Hard-bit save with Instant text, opens
the trainer-battle Bag and uses a Potion, defeats an opponent to compare the actual Shift
and Set flows, and checks free leader-simulation defeat and unchanged simulation-win money
at 2x Money Loss. Confirms the existing leader-simulation forfeit deducts and displays
1,600 instead of the baseline 800. Uses disposable debug-created parties and controlled HP for deterministic
battle transitions. Passed 27/27; this is targeted acceptance, not a natural campaign run.

### `DoubleBattleStress.lua`

Wild and trainer doubles played adversarially from a fresh game. No encounter table in this build
rolls a wild double (`WE_DOUBLE_WILD_CHANCE` 0, no force flag, NPC followers compiled out), so the
suite calls the shipped entry `BattleSetup_StartDoubleWildBattle` through a three-command EWRAM
script (`setwildbattle` with two species, `callnative`, `end`), and the scripted entry through
`dowildbattle`. Trainer doubles come from the debug Trainers menu. Covers seeded every-button
mashing (wild, trainer, with balls, with an Egg), one usable Pokemon with Eggs or fainted members,
an Egg-only party refusing both wild-double entries, catching with both targets up, with one down
on either side, by the right-hand Pokemon, with one ball, with a Master Ball, with a full party and
full PC, into the PC, and with the swap-into-party prompt, the R shortcut after its display fell
back, the Bag from both battlers (with and without items), a Potion refunded by cancel-partner,
both player Pokemon fainting in one turn, running (the right-hand Pokemon is
refused and B cancels back), the instant B run shortcut, whiting out, and a trainer double that
faints down to one with voluntary and forced switches (B refused on the forced menu), then levels
up (summary box) and evolves while the end is mashed; the same level-up and evolution on the
right-hand Pokemon with the left slot empty, and a benched four-move Pokemon learning a move
through SHARED EXP. Party, PC and Bag are checked by decoding every slot (checksum, species,
HP, count) and counting personality values. `PW_DBL_ONLY=<text>` runs a subset,
`PW_DBL_SEED=<n>` reseeds the mash cases and `PW_DBL_TRACE=1` logs every input decision. Two checks discriminate against fixes made with the
suite: the Egg-only scripted refusal failed (script left waiting, controls locked) before the
deferred release in `RefuseScriptedWildBattleIfPartyless`, and "R shortcut after the display fell
back" failed (no throw, display stuck on a ball the Bag no longer held) before
`TryAddLastUsedBallItemSprites` re-pointed the display at the last thrown ball.

Forced switch from the fainted Pokemon's box (stress pass 9). The suite's forced-switch key steered
`gPartyMenu.slotId` with Down alone, the strand `SinglesBattleMashStress` hit at seed 65537. The
scenario faints the left Magikarp of a wild double and presses A on the slot the party menu opens
on, which opens the Send Out / Summary / Cancel box over the fainted Magikarp (screenshot checked),
then hands the menu to the key. With Down alone the box's cursor moved and the slot stayed 0 for
the 6,000-frame limit, **8/12**. Both suites now use `lib.lua`'s `forcedSwitchKeys`, which steers
the slot to the first live non-Egg member off the field, then A and A, and presses B only while the
box (`Task_HandleSelectionMenuInput`) is open: the bench Pokemon went out 118 frames after the box
opened, **12/12** for the scenario. Alternating B with Down, as the Singles finisher did, cancelled
the voluntary switch in "trainer double down to one" (B is refused only on a forced switch) and
failed its 13 checks on every seed.

Mash finisher (stress pass 9). `PW_DBL_SEED` 1, 48879 and 65537 left "mash debug" and "mash past
intro" at their 40,000-frame budget, four of five in the Bag (`CB2_BagMenuRun`), which ignores B
while a pocket switch animates. An exhausted mash now hands over to steered keys (B in the Bag,
the forced-switch key on the party screen, RUN where running is an allowed outcome, else the fight
keys) and logs how long they took: 167 to 240 frames to the field each time. A first try with fight
keys alone left a level 50 debug party pressing A on whatever move the mash had selected, never
damaging the 1 HP foe. Measured **331/331** at `PW_DBL_SEED` 0, 1, 777, 48879 and 65537.

Potion foes (stress pass 10). At `PW_DBL_SEED` 2718281 "potion then cancel partner" scored 326/331.
The refund had passed (Bag at 3 after the partner's B). The left Zigzagoon is held at 5 HP through
the FIGHT turn after the cancel, and the wild Wurmple and Zigzagoon fainted it there, so it never
got the menu to pick the Potion again. The trace shows the battle still turning: Magikarp Splashed
until its 40 PP ran out, then Struggled, until the 20,000-frame budget ended. The wild pair are now
level 3 Magikarp, which know only Splash, so no damage roll decides the scenario, and the heal is
asserted exact (5 to 25 HP). Two game mutations in the partner-cancel refund
(`HandleInputChooseAction`) each fail two potion checks, 329/331 at seed 2718281: refunding two
Potions (Bag 4 after the cancel, 3 at the end) and refunding none (2, then 1). Measured **331/331** at `PW_DBL_SEED`
2718281, 7919, 104729, 4242, 65537 and 1618033.

Fixed-turn faints (stress pass 10). At `PW_DBL_SEED` 8675309 on the integrated build "both faint in
one turn" scored 327/331. A per-turn HP trace showed a suite fault. In the first turn the wild
Zigzagoon used Growl, so only one Magikarp fell. The game asked for its replacement, as it did after
each later faint while a bench Pokemon remained. HP top-ups do not undo Howl and Tail Whip, so after eight turns a
Tackle knocked out a full-HP bench Pokemon and the battle was lost. Both Magikarp now faint
themselves with Final Gambit in the first turn against Magikarp that only Splash, and the refill
check wants two different bench slots. The same audit took four more scenarios off a wild Pokemon's
move choice: the left Pokemon faints itself with Final Gambit in "forced switch from the fainted
Pokemon's box" and "right-hand Pokemon levels and evolves alone" (both against Splash-only
Magikarp), "catch by the right-hand Pokemon" and the second half of "instant run shortcut in a
double". In scenario-only runs each fails under a game mutation of what it guards: no replacement
when both player battlers are down (`HasNoMonsToSwitch`), 7/12; Cancel on the forced-switch box
leaving input on the closed box (`CursorCb_Cancel1`), 8/12; the R ball shortcut throwing only from
the left battler, 6/11; B on the right-hand menu always cancelling to the absent left battler, 14/17;
the EXP update dropped while battler 0 is absent (`Cmd_getexp`), 10/13. Unmutated they score 12/12,
12/12, 11/11, 17/17 and 13/13. Left as they were: the mashes (seeded on purpose, every outcome
allowed), the Poke Ball catches (each shake result is an allowed outcome), "white out in a double"
(Beldum knows only Tackle, so both 1 HP Magikarp fall within two turns), the one-usable, Bag and run
scenarios (a wild Sand Attack only delays a win the held HP guarantees, and the runner always
outspeeds the foe it runs from) and "trainer double down to one" (with Geodude forced onto Rollout,
Caterpie still survived, 21/21). Measured **331/331** at `PW_DBL_SEED` 8675309, 2718281, 104729,
31415, 7919, 4242, 65537, 1618033 and the default.

### `BugContestFullPC.lua`

The Bug-Catching Contest's judging with every PC box full, which no earlier suite reached: the
other contest suites retire without a catch and take the "didn't catch" branch. Setup fills the
party and the boxes through the debug menu, frees one slot for the attendant's storage check, gives
a Pokemon inside the contest as the catch and refills the freed slot in RAM as a later catch that
landed in the PC. The attendant, retiring at the exit, choosing the kept Pokemon, judging, the
make-room PC (Withdraw, then Move Pokemon and Release) and the walk back to the gate are real
input. Every Pokemon is fingerprinted by its first 30 bytes before entry and after the contest, so
a lost or cloned Pokemon shows up by identity, not only by count. Two checks discriminate against
fixes made with the suite: the judging scene raised `overworld.c` "no object event template for
localId 255" (its `setobjectmovementtype OBJ_EVENT_ID_PLAYER` targets the player, who has no
template) before that line was removed, and a Pokemon withdrawn in the make-room PC was deleted by
the closing `LoadPlayerParty` before `BugContest_EventScript_NeedBoxSpace` restored the parked
party around the PC.

### `BugContestPodium.lua`

The player's kept Pokémon on the judging podium at (20,29). Two contests run back to back, one
with a Weedle and one with a Growlithe (a non-bug, as a DexNav catch would be), each given through
the debug menu inside the contest; the attendant, retiring, choosing the kept Pokémon, judging and
the return to the gate are real input. Each contest checks that the podium object (appended local
id 44, drawn through `VAR_OBJ_GFX_ID_0`) is absent while the contest runs, stands visible at
(20,29) during judging with `OBJ_EVENT_MON` set and the chosen species in its graphics id, is gone
back at the gate, and that no assert screen came up. Measured **20/20** fixed and **16/20**
without the change, where the four failures read "no podium object" for both species: the old
`ShowBugContestChosenMon` returned local ids 22-31 of stand-ins deleted in c85504af39.

### `RegionalSequenceBreaks.lua`

Sequence breaks through the World Transit gate's Center resume. Before Surf, Mr. Briney's boat is
the only way back to Dewford, and a Hub Pass used on Dewford leaves him docked there. The standard
Hoenn arrival already moved him to Route 109, but resuming at a remembered mainland Center
(Slateport, Mauville) skipped that, so a player who had not beaten Brawly could not reach Dewford.
From a fresh game the suite seeds the Stone Badge, Briney's Dewford dock and the remembered Center,
then drives the Hoenn gate's team, arrival and confirm choices and the Hub Pass with real input.
It checks the standard arrival, Slateport and Mauville resumes (Briney moved to Route 109),
Dewford's own Center (Briney stays) and a post-Norman resume (Briney stays, Surf reaches Dewford).
Briney's position is read from the same hide flags and `VAR_BRINEY_LOCATION` the gate writes; the
suite does not walk to Route 109. Measured **16/16** fixed and **14/16** without the
`RegionalTravel_Commit` change, where both failures read `dewford=true/true route109=false/false var=2`.

### `BugContestPrizeBagFull.lua`

The Bug-Catching Contest prize with a full bag. `giveitem` prints nothing when `additem` fails, so
a full Items or Berries pocket dropped the stone or berry without a word. Setup gives a party
through the debug menu, fills both pockets in RAM with non-prize items and gives a Pokemon inside
the contest as the catch. The attendant, retiring, choosing the kept Pokemon, judging and the walk
back to the gate are real input. It checks that a reward-table item reached the item PC, that
`gStringVar4` carried the "sent to your PC" line, and that the full pockets were left alone.
Measured **10/10** fixed and **8/10** without the `bug_contest.inc` change, where the prize is in
neither the bag nor the PC and the PC line never prints. `--env PW_PRIZE_PC_FULL=1` also fills the item PC
as a control: the prize is then forfeited and the suite requires the "Too bad! The BAG is full"
line instead (**9/9** fixed).

### `StorageItemToBagFull.lua`

PC storage, Move Items, "Bag" on a boxed Pokemon's held item while the Items pocket is full. Setup
gives a party and fills the boxes through the debug menu, writes a held Potion onto box 1 slot 1 and
fills the Items pocket in RAM. Opening the PC (debug Access PC), Move Items, the item menu and the
key press are real input. The message window's sprites (`sMessageWindowSpriteIds`, the storage
screen's 6-byte array, picked by size in `GenLuaSymbols.py`) must exist while the message is up and
be gone after a key press. Measured **12/12** fixed and **11/12** without the `Task_ItemToBag`
change, where the sprite is still allocated after the key and the key moved the cursor instead.

### `FollowerPartyReorder.lua`

The Pokemon chosen with the party menu's Follow must keep following when the party reorders.
`followerSlot` is a party index, and a Switch or a PC deposit used to hand the follow to whichever
Pokemon landed in that slot. Setup gives a three-Pokemon party through the debug menu; Follow,
Switch (L), debug Access PC, Deposit and Withdraw are real input, and a warp to the hub respawns
the follower before each read of its graphics id. It checks a Switch of the chosen Pokemon, a
deposit of a Pokemon ahead of it, and that once the chosen Pokemon is boxed the lead follows and a
later withdrawal does not take over. Measured **15/15** fixed and **12/15** without the
`GetFollowerSlot` change; each failure names the Pokemon that followed instead.

### `GateRecallStress.lua`

World Transit gate recall after the remembered team changed, plus input abuse. Every Pokémon has a
distinct personality, and the party, all PC boxes and the Day Care are counted before and after each
step. A Hoenn team leaves with one Egg; in the hub one member evolves, the Egg hatches, one goes to
the Day Care and one is released. The partial recall must carry the four reachable members in
remembered order, the evolved species and the hatched Pokémon, and leave the Day Care member where
it is. A remembered team of only Eggs must be refused in the hub while keep-current still travels.
It then mashes six A/B/Start/Select/D-pad patterns through each of the three gates at Instant text,
holds Select (the registered Hub Pass) through the gate's warp and the Hub Pass's own warp, and
soft resets on 13 frame offsets between the final Yes and the arrival, each of which must Continue
in the hub with the saved party, PC and memories. The reset helper holds the buttons until the game
resets, because the commit's PC scan stalls the main loop for about eight frames. Measured
**121/121**; no defect found.

### `HubPassVesselBreaks.lua`

A Hub Pass used aboard a ship whose story scene finishes on the way off it. On the S.S. Anne after
the captain's Cut, the departure scene must still play, and release the player in Vermilion, when
they return through the gate and walk back down the pier from the town side. Mid maiden voyage on
the S.S. Aqua, the Olivine sailor must offer the voyage again from state 1 and the restarted voyage
must reach Vermilion. Measured **28/28**; no defect found.

### `NortheastHoennResume.lua`

Fortree and Lilycove sit north and east of Route 118's river, and every land route off that block
crosses it, so leaving needs Surf or Fly. The gate offered both Centers as resume points to a party
that could do neither. The suite drives the real gate with a carried Caterpie, Squirtle with Surf
and Charizard with Fly, before and after the Feather Badge. Measured **17/17** fixed and **13/17**
on the unfixed ROM, where the four failures land the Caterpie or the badgeless Charizard in the
Fortree (`12/2`) or Lilycove (`13/6`) Center instead of Slateport Harbor.
The champion case adds a Caterpie after all eight badges. Lilycove Harbor sails a Hoenn champion to
Slateport, which the suite proves by boarding the S.S. Tidal, so the gate must resume a champion at
Lilycove. Measured **22/22** fixed and **21/22** without the `LILYCOVE` rule, where the champion
lands at Slateport Harbor (`9/9`).

### `BrineyRespawnShore.lua`

Before Surf, Mr. Briney's boat is the only link between the west mainland, Dewford and Route 109. A
whiteout or Teleport moves him to `VAR_BRINEY_LOCATION`, which each Center visit records, but the
gate sets the respawn without one. The suite drives the standard Hoenn arrival, a Teleport from
Dewford with Abra and a Petalburg Center resume, each with Briney docked at Dewford, and reads his
hide flags and the variable. Measured **12/12** fixed and **8/12** unfixed: the Teleport lands in
Littleroot with Briney at Route 109 (`docked=route109 var=3`), and the Petalburg resume docks him at
Route 109 across the uncut Rusturf Tunnel.

### `RegionalRecallMail.lua`

Gate recall with held Mail and a chosen follower. A kept member and a deposited stranger both hold
Mail; the suite chooses Follow on the kept member and moves it with a party-menu Switch right before
the gate, then checks the recalled party, both messages byte for byte, the mailbox, the follower
index and a save and Continue. It also refuses a full-PC and a full-mailbox recall and checks no
Mail record changed. Measured **24/24** before and after the travel fixes. A tamper build that drops
the mailbox copy and the follower remap scores **21/24**, so the checks bite.

### `BrineyEastArrival.lua`

Before Surf, Slateport is cut off from the west mainland until Rusturf Tunnel opens, which takes Rock
Smash and Wattson's badge. Mr. Briney's boat is the only other way. The suite crosses the Hoenn gate
four times with Roxanne's badge: the standard arrival before his first voyage, the standard arrival
and a Slateport Center resume after Slateport is reached with Briney at his house, and the standard
arrival after a Dewford visit but before Slateport. It reads the landing map, his hide flags and
`VAR_BRINEY_LOCATION`. Measured **18/18** fixed and **12/18** unfixed: the first arrival lands at
Slateport Harbor with Briney at his house, both later east arrivals leave him there
(`docked=house var=1`), and the Dewford case lands at the harbor too.

### `JohtoGoldenrodArrival.lua`

Goldenrod station sits north of Ilex Forest's Cut tree and east of Route 36's Sudowoodo. The
standard Johto arrival used to land there after Falkner alone, before the player could walk back
to Azalea: Cut needs the Hive Badge and the Ilex gift, Sudowoodo needs the Plain Badge. The suite
drives the real gate after Falkner only, after Bugsy with Ilex unfinished, with Farfetch'd home
but no Cut gift, after the Cut gift, and with Whitney's badge. Measured **11/11** fixed and
**8/11** on the unfixed ROM, where the first three land at Goldenrod station (`84/23`) instead
of New Bark (`76/4`). A sixth case holds the Cut gift without the Hive Badge (the charcoal
master can give it before Bugsy, and Cut needs Bugsy's badge): it must land at New Bark too.

### `SSAnnePierHeal.lua`

A party at 1 HP walks the Vermilion ticket check and pier, boards the S.S. Anne, Hub Passes off
the ship, returns through the Kanto gate and walks the pier into the departure scene. HP stays
at 1 through departure. After the ship leaves, holding Down reaches the tip of the empty pier
and holding Up returns to Vermilion. The original healing interaction is in 1F Room 6.
### `HubPassEliteFour.lua`

The Hub Pass used mid Elite Four run. Each region's rooms reopen their exits on load when the
previous member is already beaten, and Hoenn and Kanto clear that progress only on whiteout or the
Hall of Fame (Johto's reset in the Indigo Plateau Center is bypassed by the outdoor E4 door). The
suite debug-warps into Phoebe's, Kanto Bruno's and Koga's rooms with the previous member beaten and
presses Select with the Hub Pass registered. Each room must refuse it and keep the player there;
the League lobby must still allow it. Measured **12/12** fixed and **6/12** on the unfixed ROM,
where all three rooms warped to the hub with the beaten flag or League state intact. The same check runs in
Hoenn's four corridors between rooms (Hall 1 to Hall 4), entered with the members before each one
beaten: they are indoor maps with no escape either. Leaving from a corridor kept the beaten flags
and `VAR_ELITE_4_STATE`, and on the way back in Sidney's room `ON_LOAD` shuts the entry door on
the arrival tile, so the player stood boxed in at (6,13) with no move in any direction and the
Hub Pass refused in that room (measured with a debug warp in with all four beaten and state 4). Measured **24/24** fixed and
**16/24** before the corridors joined the refusal list, where all four halls warped to the hub.

### `PayDayMoneyText.lua`

Pay Day's "picked up" line against the wallet delta. A level 100 Meowth holding an Amulet Coin uses
Pay Day on a level 2 wild Pidgey with the u16 pot seeded to 40000 after battle start, so the
doubled payout is 81000. Measured **7/7** fixed and **6/7** on the unfixed ROM, which printed
15464 (81000 truncated to 16 bits) while paying 81000.

### `HiddenCoinsCase.lua`

Hidden coins on the Celadon Game Corner floor against a nearly full Coin Case. The Coin Case comes
from the real restaurant NPC, whose `giveitem` leaves `VAR_0x8006` at 718; only the coin balance is
seeded. Ten coins into 9,300 must land (9,310), twenty into 9,979 must fill the case exactly, ten
into 9,995 are refused with nothing lost, the refused spot still pays out once the case has room,
and a collected spot stays empty. Measured **20/20** fixed and **18/20** on the unfixed ROM, where
`CheckAddCoins` added `VAR_0x8006` instead of the found amount in `VAR_0x8009` and refused both
pickups as a full case.
### `ElmLabFullParty.lua`

Elm's starter when the party already holds Pokemon. The first Johto crossing boxes the team, but
the Hub Pass and the same-region Johto gate keep a team withdrawn at the hub PC, so the player can
reach Elm's balls with a full party. The suite crosses, Hub Passes back, restores the team in
memory as the hub PC would, crosses again and plays Elm's introduction and the ball picks. The
starter must go to the PC exactly once, count as the Johto starter, and leave no second ball to
take. Measured **17/17** fixed and **15/17** on the unfixed ROM, where Chikorita went to the PC
behind a "no more room" line with the starter flag unset, and Cyndaquil could then be taken too.
`--env PW_ELM_PARTY=5` runs a partial party and types one letter at the nickname prompt: **19/19**
fixed, **18/19** unfixed, where the name went to the party's lead instead of the starter.
With the full party the suite then fills every box through the debug menu and picks Chikorita: with
nowhere to put a Pokemon the pick must be refused, nothing given, no starter recorded and the ball
left on the table (`FLAG_HIDE_CHIKORITABALL` clear and the object drawn). One boxed Pokemon is then
released in memory and the rest of the run picks the same ball. Measured **15/16** on the unfixed
ROM, where `removeobject VAR_LAST_TALKED` ran before `givemon` failed and the ball was gone for good.

### `OaksLabFullParty.lua`

Oak's starter when a Johto champion sails the S.S. Aqua to Vermilion with a full party, then keeps it
through the Hub Pass and the same-region Kanto gate. Before the first pick the suite fills every box
through the debug menu: the Bulbasaur pick must be refused, nothing given, the choice left open
(`VAR_MAP_SCENE_PALLET_TOWN_PROFESSOR_OAKS_LAB` still 2) and the ball left on the table
(`FLAG_HIDE_BULBASAUR_BALL` clear and the object drawn). One boxed Pokemon is then released in memory
and the same ball must give exactly one starter, to the PC. Measured **24/25** on the unfixed ROM,
where the ball was hidden before `givemon` reported `MON_CANT_GIVE`.
### `PikeRoomSave.lua`

A Start-menu save inside a Battle Pike room. The challenge carries the three chosen Pokémon while
the other three wait in SaveBlock1's party copy, which a normal save overwrites. The suite gives six
Pokémon, takes the real Lv. 50 challenge (party screen, save before entering), tries Save in the
three-path room, then cuts the power and continues. Measured **10/10** fixed and **8/10** on the
unfixed ROM, where Save is offered and Continue resumes in the room (`26/36`) with three Pokémon
and the other three gone from the party and the PC.

It also holds the Pike menu to the vanilla one's missing Bag. The lead enters holding Leftovers
with one Potion in the bag, the suite tries Bag > Give of the Potion to the lead in the room, then
ends the challenge the way a lost battle does (challenge status `LOST`, warp to the lobby, whose
script reloads the saved party and restores held items). Measured **15/15** fixed and **12/15**
with Save hidden but the Bag still offered: the lead comes back holding Leftovers while the
swapped-out Leftovers stays in the bag (two) and the Potion is gone.

### `TowerMultiRoomMenu.lua`

The Battle Tower multi partner room's Start menu against the vanilla one (no Save, no Bag). The
challenge carries the two chosen Pokémon while the other four wait in SaveBlock1's party copy. The
suite gives six Pokémon, takes the real Lv. 50 multi challenge, rides to the partner room, tries
Save and looks for the Bag, quits at the room attendant, then cuts the power and continues.
Measured **13/13** fixed. An earlier cut of the suite (same flow, plus a Bag > Give) scored
**12/16** on the unfixed ROM: Save and Bag offered, the lobby handed back two Pokémon, and four
were gone from the party and the PC after Continue. The Give itself did no harm there, because
the room's `pyramid_resetparty` on resume writes the live challenge Pokémon back into the copy.
### `LedgeSelectStress.lua`

Start, and Select with each field item registered, pressed once on every frame offset of a ledge
jump (Route 102, 25 offsets) and of walking into a door (Petalburg's west house, 24 offsets from
before the door opens through the fade). Items: Mach Bike, Acro Bike, Hub Pass (prompt declined
with B) and Sky Charm. Every run must return control with no script running, leave the player
object on the saved tile, and end on the north tile, the south tile, outside on the approach or
inside on the house entry. A run that ends on the ledge row on foot fails; a flight may hover over
the ledge or the door only when it took off before the move began. When the key stopped the jump,
a second jump must still land. Measured **864/864** on the build of
`061127921d`; no defect found.
### `SkyCharmLanding.lua`

`StartOverworldFlight` sets the player to `ELEVATION_TRANSITION` so `CanLandOverworldFlight` accepts ground at any height, and landing left it there. That elevation matches every tile, so the first step off a shore went onto the water on foot, the water's elevation then stuck, and the player walked across the sea without Surf. Landing now takes the tile's elevation, and `CanLandOverworldFlight` refuses transition (0), surf-level (1) and bridge (15) tiles, which give no ground level; Olivine's (36,70) is metatile 0x050, a sea tile tagged `MB_NORMAL` at elevation 1. The suite works in Olivine City with the Storm Badge (Johto badge 5) set and the Sky Charm given by an injected `additem` and registered on Select. **Shore:** take off on the pier at (19,66), fly north one tile, land on (19,65), step west. **Sea tile:** fly to (36,70) and press Select. **Yard (control):** fly to the lighthouse yard (39,52), land, step north. **Oracle:** the step west leaves the player on (19,65); at (36,70) the player is still flying; the yard landing and the step north on land both work. **Discrimination:** unfixed 8/10 (the player walks onto the sea at (18,65), and lands on (36,70)), fixed 10/10. `LedgeSelectStress` (864/864), `AutosaveStress` (220/220) and `RegionalTravelBoundaries` (103/103) pass on the fixed build.

### `SafariStress.lua`

Every way out of the Kanto, Johto and Hoenn Safari Zones, through the real attendants and exits.
Setup gives one Pokemon, a Pokeblock case and the wallet; the step that ends the clock, the
pay-to-continue prompt, a real wild battle down to the last ball, the walk back through the
entrance and the start menu's RETIRE are real input. The clock and ball count are lowered in RAM
to one left. Each zone checks paying 500 (30 balls and the region's 600 or 500 steps again),
declining, 499 in the wallet, leaving early and staying, RETIRE declined then accepted, and (Kanto
and Hoenn) the last ball thrown in battle, which misses in Kanto and catches in Hoenn on the pinned
clock. Every exit must land in the entrance with Safari mode and the Kanto exit scene cleared and
the field free. Declining RETIRE reopens the start menu from inside the prompt script, and the
script's end then unlocked the field under it: the player could walk with the menu drawn, Start
stacked a second menu, and the next RETIRE hung with no message box. Measured **130/130** fixed
and **37/52** on the unfixed ROM, which hangs at the Kanto RETIRE and fails every later warp.
`--env PW_SAFARI_ONLY=<zone_scenario>` runs matching scenarios (`kanto_retire`, `hoenn_balls`).

### `BugContestEggOnly.lua`

The Bug-Catching Contest with an Egg as the only party member, the state a Hub gate leaves when a
gift Egg follows the boxed party. The Egg comes from the debug Give Egg (`ScriptGiveEgg`, the call
gift scripts use); talking to the Route 35 and Route 36 gate attendants is real input. Each must
refuse with "can't battle", hand out no contest balls and leave the Egg and the field alone. The
one-Pokemon branch skipped the `remove5mons` lead check, so the Egg went in with 30 balls to a
contest where every wild battle is refused. Measured **12/12** fixed and **4/7** on the unfixed
ROM, which entered the contest at the Route 35 attendant. `--env PW_EGG_GATE=east` runs only the
Route 36 attendant: **7/7** fixed, **5/7** unfixed.

### `StartMenuSpriteLoad.lua`

The Start menu wheel opened on a crowded rainy route. Rain keeps 24 sprites alive, every object
event carries a shadow sprite, and visible wild Pokemon, the follower, footprints and reflections
add more; the wheel then needs six icons and two arrows. A level 100 Lapras follower runs along
Route 40's beach with the encounter spawn countdown zeroed until the field holds 58 sprites, then
Start is pressed, five times. Each opening must show no crash screen, put the menu up and hand
control back on B, and at least one opening must meet the menu with 57 or more sprites already in
use. Found by `OweSurfLedgeFuzz` (seed 777). Measured **33/33** fixed and **17/18** on the
unfixed ROM, which stopped on the `sprite.c` "Out of sprite slots" assert screen at 58 sprites.

### `OweSurfLedgeFuzz.lua`

`OweStressFuzz` taken onto water, ledges and trainer routes, with one usable Pokemon. The party is
a level 100 Lapras (Surf, Ice Beam) in front of two Eggs. Route 41 is surfed from its Route 40
arrival (water encounters spawn only while surfing), Route 40 is entered on the beach and surfed
from the shallows, and Route 45's ledges are walked; all three have trainers who battle on sight,
so an encounter's approach can overlap a ledge jump, a Surf mount or dismount and a trainer's
approach. The spawn countdown is zeroed before each of 250 seeded actions per map (walk, run,
A presses that accept a Surf prompt, Start, wait). Every action must return to a free field with
no crash screen, and the party must come out as Lapras and the two Togepi (a long run hatches them). The run must also see water
encounters while surfing and at least one Surf mount or dismount. Battles pin the action cursor to
FIGHT (a wrapped Pokemon that keeps choosing RUN is refused forever) and the lead's met level is
lowered to 5 (at met level 100 it disobeys and naps through every battle). `PW_FUZZ_SEED` and
`PW_FUZZ_ACTIONS` reseed and lengthen it (pass them with `--env`). Seed 777 found the Start menu
sprite exhaustion pinned by `StartMenuSpriteLoad`.

Seed 31337 (stress pass 8) failed all six Route 40 warps, a harness fault. The last Route 41 action
handed back control while the player was still finishing a step, so R+Start opened nothing, and
`F.warpTo` typed its spinner keys into the field: the player surfed onto the beach, walked, and
accepted a Surf prompt, and each later attempt's R+Start landed inside that Surf mount. Each mount
and dismount handed control back, so a player is never stranded there. `F.warpTo` now waits for a
standing player and types only into an open debug menu. Seeds 31337, 9101, 271828 and the default
measured 18/18 each on ROM 755E3B58, where seed 31337 was 13/15 before.

### `DoubleKoWhiteout.lua`

Battles that end with both sides down, with one Pokemon in front of two Eggs, at Instant text and
2x Money Loss. A level 50 Electrode's Explosion and a level 50 Misdreavus's Perish Song each knock
out a wild Magikarp and themselves on the same turn through a real `setwildbattle`/`dowildbattle`.
Each must end as a draw (`gBattleOutcome` 3), white out to the field with control back, charge
exactly 800 (8 x level 50, doubled), and leave the party as the same Pokemon, healed, and two Eggs.
A Struggle case empties a Mewtwo's PP mid-battle against a foe left with only Splash and requires
a win with recoil damage. Measured **23/23**; no defect found.

### `DomeRegistrarWalk.lua`

The World Championship registrar must send the player through the singles door the way the singles
attendant does. A party of three level 50 Pokemon is built, the three champion flags are set, and
the singles attendant flow is driven once through Lv50, three entries and the save to record the
reference walk: (5,11) to the door at (5,4), facing north. The registrar is then talked to from
below, left, right and above (it wanders around (8,14)), the offer is accepted, and the same menus
and save are driven. Every tile the player occupies from the save to the warp must match the
reference, end on the door facing north, and never be a tile with collision (other than the door)
or another object's tile. Accepting and then pressing B at the challenge menu must leave the player
on a free tile with control and the championship mode clear. On the unfixed ROM the player walked
five tiles north from beside the registrar, through the counter, and warped from (6..9,6..8).

### `SafariFullStorage.lua`

The Kanto and Hoenn Safari Zones' pay-to-continue prompt with the party and every PC box full.
The entrances refuse a player with no room, since no Safari Ball can be thrown then, but a catch
into the last free box slot fills the storage mid-game. Setup fills the party and the boxes through
the debug menu and frees one slot so the real attendant lets the player in; inside, the slot is
refilled (the storage that catch leaves), the clock is lowered to one step and the times-up prompt
is answered Yes with 5000 in the wallet. The wallet must be untouched and the player must land in
the entrance with Safari mode off and the field free. The unfixed ROM took 500 and refilled 30
balls the player could not throw. Measured **18/18** fixed and **14/18** on the unfixed ROM.
### `RegionMapAnywhereStress.lua`

Opens the Story destination map, the Fly map and the PokeNav map from places the regional maps
were never drawn for: World Transit, Pallet, Cerulean Cave, the Safari Zone, One Island, New Bark,
Ice Path, Littleroot, Granite Cave, the Battle Frontier, Faraway Island and Navel Rock. Each Story
visit first opens the map cleanly for a screenshot of the marker and its details page, then reopens
it with every button mashed through the fades in and out. Each map must return to a settled field
(script idle, Start menu closed) with no crash screen and the heap as it was. Repel stays on so
cave encounters do not interrupt. Measured **48/48**; no defect found. The S.S. Tidal is left out:
a debug warp onto its corridor outside a voyage loops the arrival dialogue, a state play never reaches.

### `OutfitTransitionMash.lua`

Mashes every button at the World Transit wardrobe for eight rounds of 1200 frames with a follower
out, so presses land on the wardrobe message, the picker's first frame, Apply, Cancel and the field
reload after it. After each round the field must settle with the picker closed, the committed
outfit must be a valid selection, the follower must still be out and the task and sprite counts
must match the field before the mash. The mash also walks the player, so each round first walks
back to the wardrobe and counts from the tile the baseline was taken on. Measured **60/60**; no
defect found.

### `FlowerCrownQuestStorage.lua`

Drives the Celadon florist's real quest (florist, both residents, florist) with a full party. The
Flower Crown Eevee must land in the first free PC slot and set its collection mark, a repeat gift
must take the next slot without touching the first, and both must survive a save and Continue
byte for byte with the party and flags intact. Measured **13/13**; no defect found.
### `ContinueOddMoments.lua`

Each case saves from the Start menu, then soft resets (A+B+Start+Select) or cuts the power, continues
the file, and compares the map, tile, party bytes, saved region, whiteout point and Surf/Dive avatar
bits against the snapshot taken before the save, then waits for control. Cases: surfing on Route 41
with a Lapras follower (soft and power), underwater on Route 124, next to a visible wild Pokemon on
Route 29 (after Continue the player walks into it, and the battle must start and return to the
field), aboard the S.S. Anne and the S.S. Aqua, and the Hub Pass fired from Select while surfing
(the hub arrival must be on foot) followed by a hub save. The debug warp lands underwater on a
walled tile, so that case checks state and control, not a step. `PW_CONT_ONLY=<text>` runs the
matching cases. Measured clean on its first runs; no defect found.

Stress pass 14 adds five saves made on this ROM, the control for the pass 13 reload work: a save
whose object table already matches the ROM must take none of it, so Continue keeps the tile and
every object keeps the position the save holds. Each case warps in, steps off the door tile, lets
the map's wanderers leave their templates, reads `SavedMapPredatesAppendedObjects()`'s own two
conditions out of the saved templates (an empty slot inside the ROM's object count, or a saved
sprite that differs from the ROM template's) and asserts neither holds, saves and continues. After
Continue nothing may stand on the player's tile and the avatar's low five bits must be what they
were. The maps are the ones pass 13 touched or that write templates at run time: the Goldenrod Game
Corner, the Radio Tower lobby, the Battle Tower lobby, Mossdeep Gym, and Route 31 with the Mach Bike
registered to Select and ridden (warp 0 there is the Dark Cave door, so the step off goes along the
route, and the step is checked to have stayed on the map). The whole suite runs **140/140**; no
defect found.

### `InputSpamStress.lua` transition scenarios

Added to the mash battery: the real Fly map with every Hoenn town visited (no B, so the mash
must pick a town and fly), an Escape Rope used from the Bag in Granite Cave, Dig and Teleport from
a lead Abra's party menu (Dig in Granite Cave, Teleport in Petalburg), the Hub Pass registered to
Select and mashed through its Yes/No, and a lost trainer battle mashed through the whiteout and the
respawn. Fly and Dig assert the mash actually left the map. Measured clean; no defect found.

Persona and clock knobs (stress pass 5): `PW_SPAM_GENDER=1` plays as the girl, `PW_SPAM_OUTFIT=<n>`
sets `VAR_PLAYER_PALETTE`, and `PW_SPAM_TEXT=<0..3>` mashes at that text speed (backing out stays
at Instant); each takes effect from the first warp. Ten runs with new seeds crossed them with the
runner's `--rtc` at 23:58:30 (the midnight rollover), 02:30, 12:00 and 19:59: the girl with
outfits 4, 13 and 19, outfits 10 and 22, and Slow, Mid and Fast text. No run crashed or stranded
the field. Six scored 88/88. Four missed goal checks that depend on the seed (the Fly map, Dig or
Hub Pass mash closed the screen before using it); one of them, a Mid-text run at midnight, also
left the Tate and Liza double battle running past the recovery budget: the recovery's Run cannot
forfeit a battle the mash failed to win, and the state cycled through the party menu and action
menu without hanging (replayed from the kept savestate).

Tag battle and whiteout (stress pass 6). With per-scenario seeds two scenarios failed on chance,
not on the game. The tag battle started Lance's Rocket HQ battle script straight after a debug warp,
so the player stood at warp 0 instead of where Ariana's trigger leaves them; a won battle's cutscene
then walked the player by fixed steps to (-1,17), off the map, where no direction is walkable. The
debug warp also kept the Hoenn champion's Hard tier. The scenario now sets B2F as the Murkrow gate
scene leaves it, restores Johto's Normal tier, walks onto Ariana's trigger, advances the lines,
picks the first three Pokemon that can battle on the half-party screen, and mashes from there
through the battle and whichever ending follows. The whiteout scenario's lead could still win when
a mash committed a move, or the mash spent all 15,000 frames in the Bag, party and summary screens;
the lead's attacking stats are now held at 1, and after 8,000 frames without a defeat the battle
keys back out and forfeit. Both scenarios now pass on the integ2 and integ3 builds at the default
base and at `PW_SPAM_BASE` 1 to 4.

Hub Pass at Mid text (stress pass 8). "The mash reached the hub" failed at Mid text with either
gender, alone or in the battery, and passed at Slow, Fast and Instant. The arming pressed Select,
A, A and Up on fixed frame counts, and at Mid text all of them landed while the confirm was still
printing, so the Yes/No came up on its default NO. Over 3,000 frames the mash fired the pass 12
times and answered every Yes/No with A or B within five frames, always NO, and control came back
each time. The pass was never refused, used up or unregistered, and a NO default is the intended
guard against a mashed one-way warp. The arming now presses A until the Yes/No task is live,
checks that Up put the cursor on YES, and confirms; the mash rides the announcement, the warp and
the arrival. The suite also refuses a `PW_SPAM_*` number that does not parse, `PW_SPAM_SEED`
without `PW_SPAM_LOAD`, and a `PW_SPAM_SAVE` directory it cannot write. The reseed that found this
passed `PW_SPAM_SEED`, which only the replay path reads, so its three seeds were one run. Its
"alone" runs passed `PW_SPAM_GENDER=1 PW_SPAM_TEXT=1` as one value, so they ran as the boy at
Instant.

A real reseed (the girl at Mid text, `PW_SPAM_BASE` 9101, 31337 and 271828) then missed two more
goal checks, both harness. At base 271828 the Dig arming left the cursor on Dig, but the mash's
first key was Down, and its A picked Flash ("Can't use that here.") and then Ivysaur's Cut; the
arming now checks the cursor and confirms Dig itself. At base 9101 the whiteout's forfeit keys ran
an identical 360-frame loop 13 times: A on POKéMON, the party screen, back out, A on POKéMON again.
Each trip took 15 keys, and the action menu's key was picked by count, so it came round to A every
time. The battle keys now steer the action menu and the Yes/No by their cursors, as
`LanceMultiOutcome` does.

Tate and Liza at Fast text (stress pass 9). `PW_SPAM_BASE=1618033 PW_SPAM_TEXT=3` stranded the trainer
double in the in-battle Bag (`CB2_BagMenuRun`, `Task_BagMenu_HandleInput`), 90/91, on every replay.
From the kept savestate one B closes the Bag, so the game was fine. The battle keys read only battler
0's controller, and battler 0 had already chosen, so they pressed A on battler 2's action menu,
whose cursor sat on BAG; the Bag's back-out keys closed it and the next A opened it again, a
120-frame loop for the whole recovery budget. The pass 5 Mid-text strand of the same battle was
this loop. The keys now steer whichever player battler holds the menu, and on battler 2's menu
press B to hand the choice back to battler 0, which can forfeit (battler 2 steers to RUN only when
battler 0 is gone). Measured **91/91** at base 1618033 Fast text, **90/91** before.

New surfaces (stress pass 12). Four scenarios cover screens added by PRs #870 to #1008: the Battle
Status screen in a single and in a double trainer battle (L at weight 24 on the action menu; the
scenario counts entries into `BattleInfoMainCB` and fails if the mash never opened the screen), the
summary's Move Relearner with L and R switching the move category, and the summary of a lead whose
earned Champion title is equipped, where A opens the Title prompt (the record must end with no title
or the Champion title). The relearner and title scenarios open their screen from the Start menu and
skip, failing the "reached its subject" check, when it does not come up. **108/108** at the default
base and at base 1414213 with Fast text, inside the default frame budget.

The pass 12 reseed ran fourteen seeded suites at five new bases (314159, 577215, 1414213, 6022141,
2997924): this battery at Fast text and as the girl at Mid text, `ChaosWalk`, `DoubleBattleStress`
and eleven more. Three runs failed on the bot, none on the game. `ChaosWalk` at 6022141 landed in a
trainer battle whose Poliwhirl has Water Absorb, and its Lapras leads with Surf. `EconomyStress` at
2997924 mashed Start in an empty sell pocket ("There's nothing to sort!"), a bag error message that
only A dismisses, as in Emerald, while the suite leaves a shop with B; the parent ROM scores the
same 225/237. `DoubleBattleStress` at 2997924 ran out its mash with the second battler trapped, and
its closing keys steer both battlers to RUN, so "Can't escape!" repeated for the whole budget.

Battle Status under L=A (stress pass 13). `PW_SPAM_BASE=20261203`, at Fast text or as the girl, failed
"the mash opened Battle Status" in both battles (opened 0). The earlier options screen mash had set
Button Mode to L=A, where L is A on the command menu (the opener's L picked FIGHT) and
`HandleInputChooseAction` deliberately never opens Battle Status. Both Battle Status scenarios now
set Button Mode to Normal before the battle and put the player's mode back after it, and the
opener's A presses skip a frame where the command menu is already up. **108/108** at base 20261203
with Fast text and as the girl, and at the default base (opened 4 and 6, 12 and 6, 9 and 8).

Two transitions the battery had never mashed (stress pass 14, scenario names prefixed `p14_`).
`p14_sky charm flight mash` registers the Sky Charm to Select in Petalburg, waits for
`sFlightActive`, then mashes every button including Select for 2,400 frames in overworld free
flight and forces a landing, checking `sFlightActive` is back to zero with control on the field: a
mashed Select mid-flight must not leave the player airborne or on an unlandable tile.
`p14_world transit departure mash` walks the real Hub departure tile and mashes A, B, Start, Select
and the D-pad through the crossing, checking the party survives and control returns. Run them alone
with `PW_SPAM_ONLY=p14_`. No defect found: **9/9** on `fee167dd`.

### `OakPokeBallsFullPocket.lua`

Oak's five POKé BALLS when the 16-slot POKé BALLS pocket is full. A player who starts Kanto after
Johto and Hoenn can already hold 16 other ball types (12 from the Hub clerk, 7 from Kurt), and the
POKéDEX scene used `giveitem_msg`, which has no space check. It printed "received five POKé BALLS"
and the bag stayed unchanged. Setup boots a new game, crosses the Kanto gate and plays Oak's
starter scene with real input, writes what `EndRivalBattle` writes instead of fighting the rival,
and lets the Viridian clerk's real scene hand over the PARCEL. The pocket is then filled in RAM
with 16 real ball ids, none a POKé BALL. Delivering the PARCEL and three more talks to Oak use real
input. It checks that the scene still ends (lab scene 6, POKéDEX received), that `gStringVar4`
carried Oak's "no room for these" line instead of "received five", that Oak keeps them while the
pocket is full, gives exactly five once a slot is free, and gives them only once. Measured
**24/24** fixed and **18/24** without the `PalletTown_ProfessorOaksLab_Frlg` change, where the
scene prints "received five POKé BALLS" with no POKé BALL in the bag and no later talk gives any.
### `BagRareCandyMoves.lua`

A Rare Candy used from the Bag must offer every move the new level teaches. Bulbasaur learns
Poison Powder and Sleep Powder at level 15, and the Bag runs its own candy flow
(`BagMenu_RareCandyDoLearnMoveStep`, `src/swsh_item_menu.c`). Four cases give a real Bulbasaur
through the debug Give menu and use candies from the Bag with real input while recording every
`gMoveToLearn` the game offers: one candy with two free move slots (both powders learned), one
candy with four moves and every prompt accepted (both offered, in order), one candy with every
prompt cancelled with B (both offered, old moveset untouched), and three candies from level 13
that cross 15 and evolve into Ivysaur at 16 (both learned, three candies spent). Before the fix
the step moved to the next level after any learned move, so Sleep Powder was never offered:
**16/22** on the unfixed ROM, **22/22** with the fix. A fifth case uses eight candies at once on a
level 40 Cradily with four moves and accepts every prompt: the jump crosses level 43, which teaches
three moves, and level 48, so Stockpile, Spit Up, Swallow and Energy Ball must be offered in that
order, Energy Ball must end in the first slot and the other three moves must be untouched (5/5, no
defect found).
### `BagGiveOverMail.lua`

Giving an item from the Bag to a Pokemon that holds Mail must be refused, as the party menu's
Give refuses it. A Bulbasaur is handed Orange Mail the way `GiveMailToMonByItemId` leaves it
(letter in mailbox slot 0, held item, mail index), then the Bag, Give, the party select and the
switch prompt run with real input: a Potion onto the Mail holder must leave the Mail, the letter
and its link in place and the Potion in the Bag; a Potion onto an Oran Berry holder (control)
must switch the items. Before the fix `BagMenu_GiveItem` switched the Mail into the Bag without
`TakeMailFromMon`, orphaning the letter and its mailbox slot: **5/8** on the unfixed ROM,
**8/8** with the fix.
### `BagCheckMail.lua`

Checking a Mail item from the Bag must open the blank letter and come back without a crash. Each
case puts one Mail (Orange, Harbor, Bead, Dream, Retro) in the Items pocket, opens the Bag with
real input, picks Check, holds the letter open, closes it with B, and requires no crash screen
throughout, the Bag back with the Mail still in it, and the field back. Before the fix
`CB2_CheckMail` handed `ReadMail` a pointer to a stack `struct Mail` that the screen read on later
frames, and the icon step asserted on a garbage species (`pokemon.c:6551: disabled species: 768`)
for every Mail: **10/20** on the unfixed ROM, **15/15** with the fix (the recovery checks only run
after a failure).
### `BagFluteReusable.lua`

A Blue Flute used from the Bag on a sleeping Pokemon must wake it and stay in the Bag, as the
vanilla and SwSh party menus keep the reusable flutes (`IsItemFlute`). A Bulbasaur from the debug
Give menu is put to sleep, then the Bag, Use, the party select and the message run with real
input: the Blue Flute must clear the sleep and leave one flute in the Bag; an Awakening (control)
must clear the sleep and be used up. Before the fix `BagMenu_UseMedicine` removed every medicine it
used, flutes included: **5/6** on the unfixed ROM, **6/6** with the fix.
### `PartyGiveSwitchDecline.lua`

Declining the party menu's "switch the two items?" prompt must leave the Bag and the held item
alone. A Bulbasaur from the debug Give menu holds an Oran Berry and the Items pocket holds one
Potion; then the party menu, Item, Give, the Bag pick and the prompt run with real input. Answering
No must leave one Potion in the Bag and the Oran Berry held; answering Yes (control) must switch
them. Before the fix the SwSh No branch called `AddBagItem` for an item the prompt had never
removed, so every decline added a copy: **7/8** on the unfixed ROM, **8/8** with the fix.
### `PartyMoveItemOntoMail.lua`

The party menu's Item, Move must refuse a target that holds Mail, as Give does. Two Bulbasaur come
from the debug Give menu; the first holds a Potion, then the party menu, Item, Move and the target
pick run with real input. Onto a Mail holder (letter in mailbox slot 0, linked the way
`GiveMailToMonByItemId` leaves it) nothing may move and the letter must stay linked; onto an Oran
Berry holder (control) the items must switch. Before the fix `CursorCb_MoveItemCallback` swapped
the held items alone, so the first Bulbasaur held the Mail with no mail index (Read showed a blank
letter from `mail[255]`) and the second kept the letter's link while holding the Potion:
**3/5** on the unfixed ROM, **5/5** with the fix.
### `SelectWheelStaleSlot.lua`

SELECT with one usable registered key item must use it, even when an earlier key item wheel slot
names a key item that has left the Bag. At Petalburg City a Mach Bike is added with `additem` and
the wheel slots are written the way `ItemMenu_Register` leaves them; SELECT runs with real input.
With only the Mach Bike registered (control) SELECT must mount it; with Devon Parts (not in the
Bag) in slot 0 and the Mach Bike in slot 1 SELECT must mount it too. Before the fix
`UseRegisteredKeyItemOnField` took the first registered slot, found it missing, cleared it and
showed "An item in the BAG can be registered..." instead: **7/8** on the unfixed ROM, **8/8** with
the fix.
### `BagRepelFlow.lua`

Repels from the Bag and the Repel expiry prompt (`EventScript_SprayWoreOff`, with
`I_REPEL_LURE_MENU`) behave as the item rules say. From a free hub, with real input: a Repel from
the Bag with none active sets 100 steps and uses one; a Repel while one is active lingers and uses
nothing; at expiry with only Repels, Yes uses one and restarts the count; with a Repel and a Max
Repel the menu's second row uses the Max Repel (250 steps); cancelling the menu uses nothing; with
none left only the message shows. Coverage for a flow the third stress pass found clean:
**22/22**.
### `RepelExpiryEdges.lua`

Stress pass 19, lane `headbutt`. `BagRepelFlow` plays the expiry prompt on a plain hub step; this
suite plays it on the steps that are not plain walking. `ProcessPlayerFieldInput` checks trainers
before any step script. `TryStartStepBasedScript` runs `UpdateRepelCounter` after the coord, warp
and step-count scripts, as pokeemerald does (`src/field_control_avatar.c:483-496`). The count is set
to 1 before each step, and the step is played by real input with the lead Lapras following.

- **warp:** Up onto Rusturf Tunnel's entrance from Route 116 (47,9). The warp runs with no prompt,
  and the count is still 1 inside. The first step in the tunnel offers the last Repel, and Yes
  leaves none and 100 steps.
- **ledge:** Down over Route 102's ledge with one Max Repel left. The prompt comes after the landing
  on (21,7), and Yes sets 250 steps.
- **surf:** A on New Bark's sea. The mount leaves the count alone, and the first step on the water
  asks while surfing. The jump back onto the shore leaves the count alone too, because
  `CreateStopSurfingTask` moves the player with controls locked, as in pokeemerald
  (`src/field_player_avatar.c:1647-1694`). The first step on land then shows only the message.
- **trainer:** Right into Calvin's line on Route 102. His battle starts with the count still 1, and
  after it the next step shows only the message.

Every case checks:
- the prompt shows on the tile the player landed on;
- it does not come back after it is answered;
- the count, the Repels and the surfing state are right;
- control returns and a step lands.

Measured **60/60** at 07:01 and 23:01; no defect found. Calling `UpdateRepelCounter` before
`TryStartWarpEventScript` fails it: the prompt then eats the warp, and the player stays on the
entrance. About 22,000 frames.

**`RepelExpiryEdgesSuper`** (stress pass 19, lane `headbutt2`) plays the four cases with one Super
Repel left. The prompt reads "Use a Super Repel?", and Yes sets 200 steps. Two more cases on the
hub's 2F, where there are no wild Pokemon, answer no:
- One Super Repel left: NO on the Yes/No box (Down, then A).
- A Repel and a Super Repel: B on the spray menu ("Use another?").
In both, the count stays 0, the Bag keeps the sprays, and three more steps bring no prompt.
Measured **80/80**, about 23,000 frames.

**`RepelForcedMoves`** sets the count to 1 and plays a forced move by real input, logging every
tile entered:
- Shoal Cave's ice room, up the ice and back down;
- a Rocket Hideout B2F spin tile;
- Sootopolis Gym 1F's slide;
- Route 119's muddy slope, down it and pushed back up it;
- Route 134's westward current while surfing;
- three Jagged Pass ledges in a row, with the count at 2;
- the hub's up escalator.

`TryStartStepBasedScript` skips `UpdateRepelCounter` while a forced move runs. That is
pokefirered's guard (`src/field_control_avatar.c`), and it applies in every region. So the prompt
never shows on a forced tile or mid-move. Every forced move runs its course, and the first ordinary
step afterwards shows the prompt on its own tile. The step that ends a slide does not count.
Measured **90/90** with no defect found, about 21,000 frames.

### `ArtisanCaveDeparture.lua`

Artisan Cave is part of the Battle Frontier island: both entrances open off the Frontier and no
route reaches it from mainland Hoenn. A Hoenn team leaves through the Hub Pass, another team
boards the hub's Frontier attendant, and the suite debug-warps onto the beach below the cave's
west entrance (reached by Surf), walks in and uses the Hub Pass from the cave. The Frontier
outdoors (control) and the cave must both leave Hoenn's remembered team alone, and the Hoenn
gate's recall must bring that team back, with the party and every PC box counted. Before the fix
`RegionalTravel_PhysicalRegion` read the cave's Hoenn map section as mainland Hoenn, so the Hub
Pass replaced the remembered team with the carried one (`count=3`) and the recall brought the
carried team (`party=B0,B1,B2`): **14/16** on the unfixed ROM, **16/16** with the fix.
### `BnetMenuOverlap.lua`

Battle Net lists taller than six rows open with the message box closed. A static multichoice at
(0,0) with seven or more rows reaches the message band (tile rows 14 to 19), so the list hid the
start of each text line and its border cut through the first one. From a free hub, with real
input: the hub terminal's three Type Trainer pages (eight rows), the 2F director's starter-stone
offer on two visits (eight rows) and the stone vendor's two pages (seven rows). With each list
open the BG0 screen map must hold nothing in that band outside the list's own frame, and control
must return afterwards. The unfixed ROM left the terminal, director and vendor text on screen
behind every one of the seven lists.
### `SpecialWellHelperApproach.lua`

The Firefighter Squirtle quest's well helper must answer from the tile she faces. The kiln helper
starts the quest with real input; the suite then walks to the tile the well helper faces (read from
her live object and facing), presses A, and returns to the kiln for the reward. She stood on the
elevation-2 platform beside Slowpoke Well facing down onto an elevation-3 tile, and an object only
answers a player on its own elevation, so A in front of her did nothing and the quest could only be
finished by finding the side approach from the stairs: **5/8** on the unfixed ROM, **8/8** with the
fix.
### `SpecialDexFormsNav.lua`

The Pokédex Forms page must keep its button hint on screen on every page. With every Pokédex flag
set, real input opens Pikachu's Forms page (18 forms, two pages) and the suite reads BG2's tilemap
where the navigation window lives: on arrival, in form mode, after paging to page 2, after leaving
form mode there, and after a trip to Evos and back. `Task_HandleFormsScreenInput` (exported for
this suite) proves the page is open before each read. #394's paged `PrintForms` put the full-screen
info window's tilemap after the navigation window was drawn, so the "Form Mode / Evos" hint was
blank on arrival and vanished on every page change: **6/9** on the unfixed ROM, **9/9** with the fix.
### `AzaleaGsBallExit.lua`

Kurt's GS Ball scene waits outside his door: once he has taken the ball the player walks out, is
walked three tiles south, and Kurt runs out after them. A Hub Pass out of Kurt's house leaves without
that door. Kurt's own script takes the ball with real input and the Hub Pass is real; the suite then
debug-warps into the Ilex Forest gate and into a house so the player walks into Azalea from
elsewhere. The player must be free with the scene still waiting, and walking in and out of Kurt's
door must play it, return the ball and leave the player at (19,15). Before the fix the scene ran on
any arrival and walked the player into the trees below the Ilex gate (`80/0 (8,19) dirs=`) and onto
the ledge below the house (`(38,27)`), with no step possible in any direction: **11/18** on the
unfixed ROM, **18/18** with the fix.
### `DexMenuChord.lua`

A Pokedex START-menu row that changes screens must not be undone by B or START pressed on the same
frame. Both START menus handled A and then, on the same frame, START/B as "close the menu", so a
chord on Special Pokemon, Close Pokedex or (in search results) Back to Pokedex let the fade finish
on a black screen while the invisible list kept taking input. From the field, with real input
(and a real search for the search-results cases), the cursor is put on the row and A is pressed
with B or START for the same two frames. Each case must reach its own destination (the Special
Pokemon checklist, the full list, or the field), must not leave every palette colour black, and
must hand control back. Unfixed ROM **15/28** (all six cases on a black screen), fixed **28/28**.
### `StoryOverviewLine.lua`

The Story overview row shows only the first line of a region's next action, so that line must read
as a whole instruction. A fresh game is taken into Pallet, New Bark and Littleroot, Story is opened
from the Start menu with real input, and the action each of the three rows prints is read from the
live resolver results: its first line must end in `.`, `!` or `?`. The unfixed ROM printed
"Meet Prof. Oak and choose" for Kanto on every visit. `test/overworld/story-progress/run.py`
applies the same rule to all 164 authored objectives. Unfixed ROM **22/25** (the Kanto row on all
three visits), fixed **25/25**.
### `HubPassContexts.lua`

The Hub Pass in each self-contained session it must refuse and in the facilities where it must
work. Each context is entered the way its entry script leaves it (session flag or var, then a debug
warp) and the Hub Pass is SELECT with real input. Refused, with the player left in place and in
control: Safari Zone, Bug-Catching Contest, a live Trainer Hill challenge, a Battle Pike room, the
Battle Pyramid, a live Frontier challenge, underwater. Allowed: the Slateport Battle Tent lobby, the
Trainer Hill lobby, the S.S. Tidal mid-cruise (the corridor's own script starts the cruise, and the
cruise flag and `VAR_SS_TIDAL_STATE` must not outlive the warp) and the Lilycove contest lobby. Only
the contest lobby, which is mainland Hoenn, may rewrite Hoenn's remembered team. Coverage for a
predicate set the fourth stress pass found clean: **37/37**. A tamper build without the Bug Contest
and underwater refusals scores **31/37**, naming both.
### `SpecialPokemonCatchRecovery.lua`

Every recovery path of the two visible special catches, Surfboard Pikachu on Route 19 and Pirate
Totodile at Olivine, with real input. A level 100 Mewtwo from the debug Give menu leads (met level
set to 1 so it obeys without badges). For each source: the target offers no battle before its intro
NPC speaks, the offer can be declined, running and knocking the target out leave it uncollected and
available, a battle with no Poké Balls hides the ball shortcut and R throws nothing, and Poké Balls
are thrown until one holds (break-outs included, one ball spent per throw); the catch must set the
collection mark and deliver the catalog level, the themed move, no held item and a non-shiny
Pokémon. On Pirate Totodile the suite also loses on purpose (whiteout keeps the source unlocked and
the next talk starts a battle again) and fights with a full party and a full PC (the ball is refused
and not spent). Coverage the capture evidence for #394 listed as missing: **42/42**.
### `SpecialPokemonRules.lua`

The special Pokémon rules with real input. From the Bag, a Thunder Stone on each special Pikachu
and every Eevee stone (Fire, Water, Thunder, Leaf, Ice, Sun, Moon, Shiny) on Flower Crown Eevee do
nothing and keep the stone; Rare Candies take Squad and Firefighter Squirtle to 16 and Pirate
Totodile to 18 with no evolution scene. A won Pirate Totodile battle with shared EXP levels Squad
Squirtle and Pirate Totodile past their evolution levels without evolving them. Each path has an
ordinary control that evolves (Pikachu with a Thunder Stone, Squirtle with a candy, Squirtle in the
battle). The Move Reminder offers Classic Cap Pikachu its forgotten Thunderbolt and teaches it. At
the Route 34 Day Care, Classic Cap Pikachu with a traded Ditto gets the "prefer to play with other
POKéMON" verdict and no Egg in 1600 steps, while ordinary Pikachu with the same Ditto gets an Egg.
`PW_RULES_ONLY=<text>` runs matching scenarios. Coverage; no defect found: **33/33**.
### `MoneySinkEdges.lua`

Script money sinks at the wallet's edges, driven with real input: walking, talking, Yes/No, menus
and the Day Care deposit picker. Each sink runs with 0, one short of the price and exactly the
price (plus a comfortable wallet where it is cheap). A short wallet must be refused with the money
unchanged and nothing handed over; the exact wallet must end at 0 with one delivery; the field
must come back. Money, items, Pokemon, flags, vars and Safari state are read from RAM. Sinks: the
Day Care withdrawal at Route 117, Route 5, Four Island and Route 34, after a real deposit and a
walk until the fee reaches 400 (`VAR_0x8005` and the printed fee must both equal 100 plus 100 per
level, modelled from the Rattata's Exp and step count), and the Route 117 level menu's second slot
with two Pokemon in care, where that slot asks 100 and the first asks 300; the Route 4 Magikarp
salesman (500); Safari Zone entry in Kanto, Hoenn and Johto (500 for Safari mode, 30 balls and the
zone); every drink in the Lilycove and Celadon vending machines (200, 300, 350); the Route 109
Seashore House Soda Pop (300); the Mt. Chimney Lava Cookie (200); the Slateport and Pewter museum
fees (50); the Mahogany RageCandyBar merchant when talked to and when he stops the player (300);
Route 39 Moomoo Milk (500, where a second bottle meets the emptied wallet); all three Celadon coin
desk rows (1,000, 10,000, 100,000), with the COIN CASE in the Bag; and the Goldenrod haircut
brothers by day and by night (500, 300). The Route 43 toll, the Hub mart and the Mauville coin desk
are covered by `Route43Toll` and `EconomyStress`. The Celadon photo printer is out of order
(`KantoTrainerCardExtras`). Measured **389/389** (405/405 while the printer still charged); no defect found. With the
Magikarp salesman's `checkmoney` lowered to 499 the suite failed on that sink alone, **402/405**:
499 bought a Magikarp and left 0, and that extra Magikarp filled the party so the comfortable
purchase went to the PC. `--env PW_SINK_ONLY=<text>` runs matching sinks (`daycare`, `safari`).

### `BirchBagFullParty.lua`

Birch's bag on Route 101 when a Johto champion arrives with a full party (Frontier ferry, then the
same-region gate). The starter goes to the PC, and the lab scene must name the starter, say it went
to the PC and nickname it rather than the party's lead. Before the bag, the full-party run fills
every box through the debug menu: the starter is given inside `CB2_GiveStarter`, where nothing can
refuse it, so the bag itself must stay shut, the rescue unfinished (`VAR_ROUTE101_STATE` 2,
`FLAG_RESCUED_BIRCH` clear) and the party and boxes unchanged. One boxed Pokemon is then released in
memory and the rest of the run uses the bag. Measured **4/6** on the unfixed ROM, where the picker
opened with no room anywhere; played on from there, the first battle and the lab scene ran, Birch
said "I'd like you to have the POKéMON you used earlier" with `STR_VAR_1` naming it, and the chosen
starter was in neither the party nor a box. `--env PW_BIRCH_PARTY=0` runs the empty-party control.

### `NamedGiftFullParty.lua`

Johto's named gift Pokemon with six in the party and empty boxes. `givenamedmon` (Randy's Kenya,
Kirk's Shuckie, Bill's Eevee, the Dragon's Den Dratini) places its Pokemon in the party only, so a
full party makes it report `MON_CANT_GIVE` however much room the PC has. For Randy, Kirk and Bill
(seeded present the way the Ecruteak Pokemon Center scene leaves him) the suite talks, answers Yes
and reads every message from `gStringVar4`: the refusal must say the party is full and must not
claim the boxes are, and nothing may be given or recorded. With one party slot freed in memory the
same talk must give the Pokemon. Measured **20/26** on the unfixed ROM, where all three refusals
printed "There's no more room for POKéMON! The POKéMON BOXES are full and can't accept any more!"
with every box empty.
### `JohtoNightLights.lua`

The Johto maps came from pokemonHnS, which has six light types; this engine had three and
`SpawnLightSprite` clamped every larger type to the Poke Mart sign. Goldenrod, Route 34, both
National Park maps and Olivine use type 3 (street lamp) and every Whirl Islands floor plus the
Olivine lighthouse use type 4 (glow), so 120 lamps drew a teal "MART" sign beside the post at night.
At 22:30 the suite walks Goldenrod from the Game Corner door to the campaign's (32,43) viewpoint,
crosses into Route 34 (playing through the first-visit Elm call at y=5), and visits the National
Park east gate, Olivine (walking east until the lighthouse beacon is in view) and two Whirl Islands
floors. For every lamp in view it finds the `UpdateLightSprite` sprite at the lamp's coordinates
and asserts the picture table of its template (street lamp: `SmallLight`; glow: `BallLight`) and
that it is lit. A day pass at 14:30 asserts that Whirl Islands glow lichen stays lit (HnS keeps
type 4 on by day) and that Goldenrod's street lamps go dark, the control that a day light switches
off. `make validate` also gained `LIGHT-TYPE` in `ValidateMapEvents.py`: every light sprite's type
must index `gFieldEffectLightTemplates` (120 violations on the unfixed tree, 0 now).
**47/81** on the unfixed ROM, **81/81** with the fix.
### `EvoMoveLearnChord.lua`

A and B pressed on the same frame at the evolution scene's "forget a move?" prompt must act once.
A Rare Candy from the Bag levels a debug-given Ivysaur 31 with four moves to 32, it evolves into
Venusaur, and Venusaur tries to learn Petal Blizzard; with the cursor on YES, A and B go down
together for one frame with real input. The move-select summary must open, the screen must not be
left black, and choosing the first move there must teach Petal Blizzard over it (one candy spent).
Before the fix `Task_EvolutionScene` took YES (state to the move-select screen, fade to black) and
then, in a separate `if`, NO on the same frame, so "did not learn" waited for a press on a black
screen and the move was never learned: **7/10** on the unfixed ROM, **10/10** with the fix.
### `BagSortChord.lua`

START and A pressed on the same frame in a one-item Bag pocket must do one thing. Three Potions are
the only Items stack; the Bag opens from the start menu and START and A go down together for one
frame with real input. The "There's nothing to sort!" message must come up without the item's
context menu, A must dismiss it back to the item list, and the Potions must be untouched. Before
the fix that START path in `Task_BagMenu_HandleInput` (`src/swsh_item_menu.c`) used `break` and
fell into the list input below it, so the same A opened the context menu over the half-started
message and its blank box stayed over the item description until the Bag closed: **3/6** on the
unfixed ROM, **6/6** with the fix.
### `JohtoTilesetArt.lua`

The five Johto League rooms, the Johto Hall of Fame and Cianwood's shop were ported from pokemonHnS
with layouts naming `gTileset_PokemonLeague`, `gTileset_HallOfFame` and `gTileset_BikeShop`, which
here are the FRLG and Emerald tilesets of those names. The Champion's room drew black void squares
beside its stairs (the 15 blank references `ValidateMetatileBounds.py` had pinned as legitimate),
Koga's and Karen's rooms drew FRLG ice pillars and fangs, and the Hall of Fame entrance was a void
square. For each sampled cell the suite builds the picture the running game draws: the metatile id
from `gBackupMapLayout`, its eight tile entries from the live layout's tilesets, and each tile's
pixels from BG VRAM, hashed as palette-slot and colour indices. The expected ids and hashes are
pokemonHnS's, produced by `test/overworld/JohtoTilesetArtExpect.py <HnS clone>` (it prints the
suite's table). Every room has a control cell the port always drew right, which passes on both
ROMs. With `VAR_LEAGUE_STATE` seeded to 2, as Will's defeat script leaves it, the suite also walks
Will's opened north exit into Koga's room. **15/30** on the unfixed ROM, **30/30** with the fix.
### `MtSilverEscape.lua`

Escape Rope and Dig on Mt. Silver's outdoor map. `MtSilver_Outside` was the only city or town map
that allowed escaping, and nothing there sets the escape warp: the player walks out of the
Mt. Silver Pokemon Center or in from Route 28, so the warp still names the last building or cave
entered from outdoors, in any region. The World Transit gate resumes a Johto trip at that Center.
The suite visits the Center for real, walks into Diglett's Cave from Route 11 in Kanto, resumes
Johto at Mt. Silver through the gate, walks out, and uses an Escape Rope from the Bag and Dig from
the party menu, then checks both still work in Diglett's Cave. Before the fix both carried the
player to Kanto's Route 11 with Johto still the saved region (`37/29 (6,8) region=2`): **18/21**
on the unfixed ROM, **21/21** with the fix.
### `TravelSaveContinue.lua`

Save and Continue after Dig, Escape Rope, Teleport and Fly in Kanto, Johto and Hoenn, each straight
after a World Transit gate crossing: Teleport or Fly as the first move after the arrival, then a cave
door walked into, a save inside it, an Escape Rope and a Dig out of it, and the other of Teleport and
Fly. Every landing is saved from the Start menu and soft reset or power cut; the Continue must
restore the map, tile, saved region, whiteout point, escape warp, party, PC, money and regional
memory. After a Dig in Johto a power cut on six frames of the 247-frame flash write must load the
cave save or the Dig save whole. From the Battle Frontier, reached from Kanto, Fly to a Hoenn town
must claim Hoenn and re-arm the whiteout point in Littleroot without recording a departure, and a
later Teleport from the Frontier must land there. Select with the Hub Pass registered is held
through each move's warp and landing: the Hub Pass only answers after the landing. Setup seeds
badges, visited towns and a lead with Teleport, Dig and Fly; a debug warp only puts the player on
each cave door's outdoor tile. `PW_TSC_ONLY=<text>` runs the matching cases. Measured **292/292**;
no defect found. A tamper build that stops `UpdateEscapeWarp` refreshing the escape warp scores
**268/292**.

### `GateRecallTrades.lua`

Gate recall after the remembered team changed through the game's own flows. Johto remembers six:
a Caterpie, Squad Squirtle from `SpecialPokemon_Give`, a Spearow, a Pidgey, an Egg and an Abra. In
Kanto, with real input, the Abra is traded for Mr. Mime in the Route 2 house, the Pidgey goes to the
Route 5 Day Care, the Egg hatches through the hatch scene and a Rare Candy evolves the Caterpie. The
Johto recall must name the Day Care and the missing Abra in its preview, carry the four reachable
members in remembered order as Metapod and Togepi, keep Squad Squirtle's form, box Mr. Mime and
leave the Pidgey in the Day Care. The Kanto recall must bring the Kanto-traded Mr. Mime back out of
the PC. Every Pokemon is counted by personality across the party, the PC and both Day Cares, then a
save and Continue closes the run. Measured **34/34**; no defect found. A tamper build that drops
the regional identity in `CreateHatchedMon` scores **32/34**: the hatched Togepi is left behind,
which `GateRecallStress` (it clears the Egg bit in memory) cannot see.
### `StorageItemMailMenu.lua`

PC storage, Move Items, A on a party Pokemon that holds Mail. The PC cannot take, bag or switch
Mail, so the item menu has no row for it and must not open. Three Bulbasaur come from the debug
Give menu; the first holds a Potion and the second Orange Mail (letter in mailbox slot 0, linked
the way `GiveMailToMonByItemId` leaves it). Opening the PC, Move Items, the cursor and every menu
choice are real input. Case one takes the Potion, gives it to the third Bulbasaur and presses A, A
on the Mail holder; case two, in a fresh PC session, opens and closes the first Bulbasaur's Give
menu and presses A, A on the Mail holder. The Mail and its letter must stay linked, no Potion may
be copied and the Bag must not open. Before the fix `SetMenuTexts_Item` built a menu with zero
rows and A ran the row left over from the previous menu: a stale Give copied the Potion over the
Mail, and a stale Give from the Bag opened the Bag.
### `StorageMailIntoBox.lua`

PC storage, Move Pokemon: a party Pokemon that holds Mail must never reach a box, where its letter
would be orphaned in the mailbox. Three Bulbasaur come from the debug Give menu; the second holds
Orange Mail (letter in mailbox slot 0, linked the way `GiveMailToMonByItemId` leaves it). Opening
the PC, Move Pokemon, the cursor and every menu choice are real input. A control Bulbasaur without
Mail moves Right into the box and goes down with B; the Mail holder, picked up with Move and again
by a Shift with the boxed Bulbasaur, is pushed Right each time. Right must keep the cursor in the
party with "Please remove the mail." up, and the Mail holder must end in the party with its letter
linked. The SwSh PC keeps the party on screen, so nothing produced the vanilla `INPUT_HIDE_PARTY`
refusal and the Mail holder walked into the box: **13/21** on the unfixed ROM (it landed in box 1
slot 1 both times), **23/23** with the fix.
### `CatchSwapMailHolder.lua`

A catch with a full party, answering Yes to "add it to your party?": the party Pokemon sent to the
PC in its place must not hold Mail, or its letter is orphaned in the mailbox. Six Bulbasaur come
from the debug Give menu, the third holding Orange Mail (letter in mailbox slot 0, linked the way
`GiveMailToMonByItemId` leaves it); one Master Ball comes from `additem` and a wild Pidgey from
`setwildbattle` + `dowildbattle`. The throw (R shortcut), the nickname prompt and naming screen,
"add to party?", the party pick and "send to the PC?" are real input. Picking the Mail holder must
be refused with the party menu still choosing; picking the fourth Bulbasaur (control) must box it.
The Mail holder must end in the party with its letter linked, Pidgey in the party and exactly one
Pokemon boxed. The SwSh party menu's `PARTY_ACTION_SEND_MON_TO_BOX` refused only partner Pokemon
and HM users: **7/10** on the unfixed ROM (the Mail holder went to box 1 slot 1), **12/12** with
the fix.
### `StorageReleaseHeldItem.lua`

PC storage, Move Pokemon, Release on a Pokemon that holds an item. `OW_PC_RELEASE_ITEM` sends a
released Pokemon's held item to the Bag. Five Bulbasaur come from the debug Give menu, three of
them holding a Potion (a release needs three Pokemon left over). Opening the PC, Move Pokemon, the
cursor, the menus, the release prompt and its messages are real input. One Bulbasaur is picked up
with Move and released from the hand, and one is released from its party slot (control): each
Potion must reach the Bag. Then, in a fresh PC session with the Items pocket filled with other
items in RAM, a third release must be refused with "The bag is full." and leave the Pokemon and
its Potion alone. Before the fix `ReleaseMon` skipped the item of the Pokemon in hand, and a Bag
with no room let the release go ahead and dropped the item: **17/20** on the unfixed ROM,
**20/20** with the fix.
### `NormaTangelaTrade.lua`

Norma's in-game trade in the Cinnabar Pokemon Lab lounge (a Venonat for her Tangela, TANGENY). The
trade specials read the trade id from `VAR_0x8005` and the party slot from `VAR_0x8004`, and every
other in-game trade goes through the shared `EventScript_*InGameTrade*` wrappers; Norma's script kept
FRLG's order. One Venonat comes from the debug Give menu and the suite warps into the lounge.
Declining Clifton's trade (which leaves his trade id in `VAR_0x8005`, as in normal play), talking to
Norma, Yes, the party pick and the trade scene are real input. The party's only Pokemon must become
Tangela and `FLAG_DID_TANGENY_TRADE` must be set. On the unfixed ROM Norma asked for Clifton's
Raichu: **6/9**, where the Venonat was refused; a probe that offered a Raichu instead kept it, got
nothing and still used up the trade. **9/9** with the fix.
### `DefaultBoxCatchMessages.lua`

The box names in the "sent to the PC" lines when a default deposit box is set (the PC box menu's
"Make Default", `VAR_DEFAULT_PC_BOX`). Six Bulbasaur come from the debug Give menu, and BOX3 is made
the default with real input (box title, R, Make Default, back to BOX1, out). With BOX3 filled in RAM,
the Celadon Condominiums Eevee is taken (nickname declined): the box-full line must name BOX3, then
BOX4. With BOX4 filled too (the line shows once per landing box), a wild Pidgey from
`setwildbattle` + `dowildbattle` is caught with a Master Ball, answering No to "add it to your
party?": BOX3, then BOX5. With BOX3 emptied, a second Pidgey is caught answering Yes and sending
the sixth Bulbasaur: the line must name BOX3, where it lands. Names are read from the battle text
and `gStringVar4`. Before the fix the box-full lines named the box of the previous transfer and the
swap line the box from before the transfer: **12/15** on the unfixed ROM (BOX1, BOX4 and BOX5),
**15/15** with the fix.
### `PCStorageMashStress.lua`

The PC storage screen under seeded random input. Four Bulbasaur come from the debug Give menu (two
holding a Potion), debug Fill PC Boxes Fast fills every box, part of BOX1 and BOX2 is emptied, five
boxed Pokemon get a Potion and the Bag gets five more. Sixteen sessions each open the PC (debug Access
PC), take Move Pokemon, Deposit, Withdraw and Move Items in turn and mash A, B, the D-pad, L/R paging,
Select (cursor modes, multi-select moves) and Start for 3,000 frames, going back in whenever the mash
leaves; a session ends by putting down whatever is in hand and leaving the PC. On the field the suite
counts every Pokemon by personality and every Potion held or in the Bag: only a release (each counted
from `Task_ReleaseMon` as it runs) may remove a Pokemon, nothing may be copied, and no Potion may be
lost. In the summary screen L, R and Select are skipped, because they open the move relearner and the
debug sprite visualizer. `--env PW_SEED=<n>` picks another input stream. Coverage for the area the
fourth stress pass fixed by hand: **4/4** on seeds 4242, 1, 2, 3, 5, 7, 8, 9 and 10 with the pass's
fixes, and on 4242, 1 and 2 on the earlier tree.
### `LakeOfRageMagikarpSale.lua`

The Lake of Rage fisherman's Magikarp sale (`removegenericmon`, after the Rocket event) must follow
the rules every other removal follows. The party comes from the debug Give menu and `giveegg`,
`VAR_MAHOGANY_TOWN_STATE` is set to 14 and the suite warps into the house; talking, Yes, the party
pick and every message are real input. Selling the Magikarp of a Magikarp-and-Egg party must be
refused ("don't let me take your last POKéMON"); a Magikarp Egg must be refused as not a Magikarp;
a Magikarp next to a healthy Bulbasaur (control) sells for 2,000; and a second Magikarp holding
Orange Mail (letter in mailbox slot 0, linked) sells and frees its letter. Before the fix the script
refused only a party of one, the species check read through Eggs and the slot was zeroed with the
letter still allocated: **18/23** on the unfixed ROM, **23/23** with the fix.

Stress pass 12 added the follower: in the control and in the level 100 (100,000) sale the Magikarp
sold is the party lead, the Pokemon walking behind the player. Right after the sale, and again after
three steps that bring the follower out onto the floor, the follower object must draw the new lead
(Bulbasaur). `removegenericmon` never refreshed the follower, so the sold Magikarp kept trailing the
player: **35/41** on the parent ROM, **41/41** with the fix.

Stress pass 12 added the wallet limit: with 999,000 and with 999,999 in the wallet the fisherman
says how much fits and asks again; declining keeps the Magikarp and the money, accepting sells it
and leaves the wallet at 999,999.

Stress pass 13 added the party menu's Follow choice and a fainted party, all by real input: with
Pikachu chosen to follow, selling the Magikarp in slot 1 keeps Pikachu following (the choice moves to
its new slot 2); selling the Magikarp that was chosen to follow from slot 2 hands the follower back to
the lead; a Magikarp beside a fainted Bulbasaur is refused as the last Pokemon standing and keeps
following; a fainted Magikarp lead sells and the healthy Bulbasaur follows. After each sale the party
decodes with valid checksums and the follower is checked at once and after three steps. **93/93**, no
defect.
### `ResortGorgeousRequest.lua`

Selphy's wish at Resort Gorgeous must name a Pokemon the player can show. With every Gen 1 to 3
species seen (written to the Pokedex) and Selphy at home, the suite talks to her five times with
real input: each request must be a seen, enabled base species, and showing that species (from the
debug Give menu) must earn the butler's reward; leaving and re-entering the house clears her
"just fulfilled" flag between rounds.

### `SpecialChecklistPaging.lua`

Right on the Special Pokémon checklist's first page must turn to page 2 from every row. Real input
opens the checklist from the Pokédex START menu, then presses Right from each first-page row,
Right again on page 2, and Left back, reading the selected row (`sSpecialPokemonMenu`, exported for
this suite) and the icons drawn. #394 wrote the jump for a ten-entry catalog and it only moved when
an entry sat exactly five rows down, so on the five-row list Right did nothing from rows 3 to 5:
**17/23** on the unfixed ROM, **23/23** with the fix. The list now shows four rows a page so the
32-pixel icons have room (Balloon Pikachu's balloons covered Surfboard Pikachu's board on 23-pixel
rows); page 2 holds three of the seven entries and row 4 lands on the last one, as the Pokédex
list clamps.
### `SpecialQuestRegionSwitch.lua`

The Vermilion Fan Club's Squad Squirtle task must survive a Hub Pass and two region switches in the
middle. With real input the suite crosses to Kanto, starts the task with the organizer, finds the
first Squirtle (chasing its live position), Hub Passes to the hub, crosses to Johto, Hub Passes
back and crosses to Kanto again, checking `gCurrentRegion` and the task flags after each switch.
It then finds the second Squirtle, accepts the organizer's gift and declines the repeat offer:
exactly one Squad Squirtle must arrive. Setup writes travel flags only; every task flag comes from
the NPC scripts. Coverage, no defect found: **17/17**. A tamper build that clears the first
Squirtle's flag on entering Johto scores **12/17**.
### `FrlgStepCounters.lua`

Two FRLG timers that count the player's steps, walked with real input. Selphy at Resort Gorgeous
makes a wish (every Pokédex flag set from the debug menu); after 200 steps the wish must stand,
after 260 it must have expired, and talking to her then must give a new wish ("tired of waiting").
Daisy in Pallet Town, with the game cleared, grooms the debug party's Pokémon, and after 500 steps
she must offer grooming again instead of only rating friendship. Crash screens are dismissed so the
timers are tested even where Selphy's sampler trips an assert. The port never called
`IncrementResortGorgeousStepCounter` or `RunMassageCooldownStepCounter` on a step, so the wish
never expired and Daisy groomed once per save: **15/19** on the unfixed ROM, **19/19** with the fix.
### `RegisteredItemDecline.lua`

Answering NO to a key item's YES/NO on the field must give the field back with every object free.
At Petalburg City a lead Pokemon follows the player; the item use, its message, the NO and a talk
to the follower all run with real input. Four cases from one savestate: the Hub Pass from SELECT
with the follower already out walking, the Hub Pass from SELECT straight off a warp (the follower
still hidden on the player's tile, so one step must bring it out), the Pokevial from SELECT, and
the Hub Pass from the Bag followed by one step. `UseRegisteredKeyItemOnField` and the Start menu
freeze every object first, and both NO handlers released only the field controls
(`ScriptContext_Enable`). The follower stayed frozen where the player left it. Frozen mid-animation
(the SELECT cases), talking to it started `EventScript_Follower`, whose `lock` waited forever in
`Task_FreezeSelectedObjectAndPlayer` with nothing on screen. This is the lock `InputSpamStress`'s
registered Hub Pass mash reached on the stress pass 4 integration build: **20/26** on the unfixed
ROM, **26/26** with the fix.
### `RenewableHiddenItems.lua`

FRLG's renewable hidden items on the Sevii Islands, walked and picked up with real input. Every step
counts toward `VAR_RENEWABLE_ITEM_STEP_COUNTER`, which stops at 1500; entering a map from FRLG's
table at the cap restarts the count, hides every renewable item and shows one sampled tier on every
table map. The suite uses Treasure Beach's Ultra Ball, which is in all three tiers, and Trainer
Tower's Nanab Berry, which is not in the table. A new game finds no Ultra Ball; the Nanab Berry is
picked up; 1500 steps cap the count; walking back into the Trainer Tower area from Seven Island
restarts it, the Nanab Berry stays gone and the Ultra Ball is then on the beach; after 1000 more
steps a warp back in finds nothing; after 500 more the warp in restarts the count and the Ultra Ball
is back. The port defined the counter (on a raw id that is Hoenn's `VAR_STARTER_MON`) and never
counted a step or regenerated anything, so a renewable item taken once was gone for good:
**27/32** on the unfixed ROM, **32/32** with the fix.

### `JohtoHeadbuttTutor.lua`

The Ilex Forest Headbutt tutor offered `TUTOR_MOVE_HEADBUTT`, an HnS alias of `MOVE_HEADBUTT` that
`tools/learnset_helpers/make_tutors.py` does not recognise (it reads `setvar VAR_0x8005, MOVE_*`),
so Headbutt was never a tutor move, no teachable learnset held it, and his party menu showed every
Pokemon NOT ABLE. With real input from the Route 34 entrance the suite walks 94 tiles to the tutor
at (42,26), says YES and picks a level 5 Pidgey (a level 100 Lapras leads so the Repel holds), then
checks Pidgey knows Headbutt and that the script set `FLAG_GET_HEADBUTT`. **7/9** on the unfixed
ROM, **9/9** with the fix.

### `JohtoHeadbuttTrees.lua`

The Johto tilesets came from pokemonHnS with HnS's metatile behaviour numbers, and HnS numbers 45
behaviours differently. Its 0xA1, `MB_HEADBUTT_TREE`, read here as `MB_INDIGO_PLATEAU_SIGN_1`,
which only answers in Kanto, so the 1,317 Headbutt-tree cells on Johto maps did nothing, while the
Ilex Forest tutor and the Route 39 sign tell the player to Headbutt trees and 35 maps keep HnS's
Headbutt table as `rock_smash_mons` with no rock to smash. Azalea Town is the bed: its only wild
table is that one (rate 60) and it has no grass. With real input the suite walks to (28,13) under
the small tree at (28,12). A at the wall beside it runs no script (control). A Magikarp, which can
never learn Headbutt, gets "It's a small tree..." and no battle, without and then with
`FLAG_GET_HEADBUTT` (Bugsy's win and the Ilex tutor set it). A Pidgey that does not know Headbutt
but can be taught it is refused without the flag; with it the tree says "Pidgey used Headbutt!"
and a wild battle against a species from Azalea's table starts within 30 tries (HnS accepts a
Pokemon the tutor could teach). `HnsMetatileBehaviors.py` (host check) keeps HnS numbers out of
the Johto tilesets. **11/18** on the unfixed ROM, **18/18** with the fix.

### `JohtoHeadbuttTreeStress.lua`

Stress pass 19, lane `headbutt`. `JohtoHeadbuttTrees` proves a tree answers A; this suite plays it
adversarially with a level-20 Pidgey that knows Headbutt. **solo:** Azalea Town's tree at (28,12)
from (28,13) with a party of one. Every miss shows only "Pidgey used Headbutt!" and gives control
back; pokemonHnS also says nothing on a miss (`data/scripts/field_move_scripts.inc:131-133`). The
foe is from Azalea's table, and a MASTER BALL puts it in party slot 2. **topc:** with six in the
party the catch goes to the first empty box slot, and the battle text names the PC. **fullbox:** with
six in the party and all 420 box slots taken, the ball is refused and not spent. **mash:** ten seeds
mash A, B, Start, Select, L, R and the D-pad from the A press until the script lets go. Control comes
back, and the party, money and Bag are unchanged. Two traps for the comparison: a battle re-rolls
`encryptionKey`, so Bag quantities are compared decoded, and a battle recomputes stats in empty party
slots, so only live members are digested. **sides:** Mahogany's (22,5) from the west, south and east,
and Olivine's (16,26) from the north. **edges:** trees on a map edge beside a connection, at Azalea
(61,22), Route 36 (14,29) and Lake of Rage (17,46); each battle uses the standing map's table.
`OW_TIME_OF_DAY_ENCOUNTERS` is off, so every time of day shares one table. The suite logs the clock.
Measured **82/82** at 07:01 (the row's default), 08:01, 14:01 and 23:01 (`--rtc` 1704114000,
1704135600, 1704168000); no defect found. A `RockSmashWildEncounter` that never starts a battle
fails it. About 55,000 frames.

**`JohtoHeadbuttNoTable`** (stress pass 19, lane `headbutt2`) shakes trees on maps with no Headbutt
table. Five are the Johto Safari Zone's reachable trees: Top Mid from the north, east and west, Top
Left from the south, and Top Right's tree at the map's west edge. The sixth is the Goldenrod
Department Store rooftop tree (7F). pokemonHnS has no Headbutt table for these maps either. Its
`EventScript_Headbutt` ends with no text when `RockSmashWildEncounter` starts nothing, so silence
after the line is correct.

The party is full, with the Headbutt user, a Spearow, in slot 6. Inside the park, Safari mode runs
(`callnative EnterSafariMode`, then `ExitSafariMode`). The clock is set to 07:30, 13:30, 19:30 and
23:30, which `gTimeOfDay` reads as morning, day, evening and night. An indoor map does not
recompute the local time on its own, so on the rooftop the suite walks back in through a warp after
each clock change. Each shake must:
- say only "Spearow used Headbutt!";
- start no battle;
- give the field back on the stand tile;
- leave the party, the Bag and the Safari balls and steps unchanged.

Measured **16/16** with no defect found, about 20,000 frames.

### `JohtoViridianIndigoTiles.lua`

Route 28, Route 26 North and the Johto Indigo Plateau came from pokemonHnS with layouts naming
`gTileset_ViridianCity` and `gTileset_IndigoPlateau`, which here are FRLG's tilesets: the Route 28
house roof and door, the reception gates' tree bases and the Indigo statues and doorway drew
speckled garbage (two blockdata patches had papered over the worst of it). Four camera views (the
Route 28 house, both reception gates, the Indigo building) are checked at 14:30 and 22:30. By day
each sampled cell must hash to HnS's picture (`test/overworld/JohtoTilesetArtExpect.py <HnS>
JohtoViridianIndigoTiles` prints the table, and the last cell of each view is a control the port
always drew right), and the window glass must be blue. At night the same glass colours must be warm
in `gPlttBufferFaded`: the amber treatment `night-lighting/johto_glass.py` authors for HnS's masked
glass. **9/22** on the unfixed ROM; **19/22** on a build without the amber alternates (HnS's own
mask glows pale grey-green); **22/22** with the fix.
### `SummaryMoveCancelRace.lua`

Up pressed while the SwSh summary's move panel is still sliding in must not show a move past the
list. On the moves page A starts move select, and `Task_ShowEffectTilemap` slides the details
panel in over six frames before it prints the move under the cursor. Move select takes input
during the slide, and Up from the first move lands on the Cancel row (index `MAX_MON_MOVES`). The
panel's last step read `summary.moves[4]`, one past the array: the first two PP bytes as a move id
(2580 for this Abra's Teleport and Dig). The debug build stops on `INCLUDE/MOVE.H:232: INVALID
MOVE: 2580`; Start resumes into placeholder text, a category icon and a garbage accuracy on Cancel,
or, where the entry past `gMovesInfo` has a NULL description, a CPU crash (InputSpamStress's dig
mash found it that way). A debug-made Abra leads and the summary opens from the party menu with
real input. Controls: after a finished slide Teleport shows its Status icon and Up to Cancel
clears it. Then Up one, three and five frames after A: the game must keep running, Cancel must
show no category icon, Down must wrap to Teleport, B must leave move select, and B must close the
summary to the party menu and the field. **6/20** on the unfixed ROM, **20/20** with the fix.
### `OweContactCoordEvent.lua`

A visible wild Pokemon that walks into the player mid-step must not swallow the coord event on the
tile the player arrives on. Victory Road 1F's Wally battle is the coord event pair at (2,23) and
(3,23), the only corridor to the B1F ladder. The player stands at (2,22) facing the trigger with a
generated encounter moved beside the corridor (west of the trigger, or west of the tile the player
leaves), and each trial loads that state, waits 0 to 127 frames and steps down with real input. The
encounter's wandering, contact and battle are the game's own; battles are won by pressing A with a
debug-given Mewtwo. A contact before the step ends the trial untested. Sweep A has the trigger live:
every trial that takes the step must start Wally's scene (the script pointer inside
`VictoryRoad_1F_EventScript_WallyBattleTrigger1` to `WallyEntranceBattle`) before the player leaves
(2,23). Sweep B sets `VAR_VICTORY_ROAD_1F_STATE` to 1, the value Wally's scene leaves, so the same
step lands on a plain tile, and requires contacts made during the step to still start their battle by
the frame after it. The encounter's step is checked from its sprite callback and started its script
there, so on 16 consecutive offsets per placement the script held the field controls through the next
`ProcessPlayerFieldInput`, the one that runs the arrival's coord event; after the battle the player
stood on the trigger and walked past Wally, as a world campaign did on the stress pass 4 integration
ROM. Measured **8/8** fixed and **6/8** on the unfixed ROM (32 of 256 sweep A trials walked past,
and sweep B shows the same 32 contacts locking before the walk ended); on the fixed ROM those
contacts start their battle on the frame after the walk on a plain tile and yield to Wally on the
trigger. `PW_OWE_OFFSETS` (pass with `--env`) changes the offsets per sweep.

### `OweApproachLatency.lua`

A visible wild Pokemon that touches the player must start its battle promptly. From its first
command, `InteractWithOverworldWildEncounter` holds the field lock through `lock`, the approach
(`Task_OWEApproachForBattle`), the exclamation mark and the cry, so every frame of it is a frame the
player cannot move. The suite times each contact from the frame the script takes the lock to the
frame the battle transition takes the overworld callback, and fails any over 600 frames.
`OweStressFuzz` would only notice a field still locked after its 3600-frame settle budget. The
player is driven with real input on Pokemon Tower 3F and 5F (channelers, ghost battles, the stairs
between floors), Hoenn Victory Road 1F (raised walkways on another elevation, trainers) and Granite
Cave 1F (narrow corridors), with a debug-given level 100 Mewtwo leading so its follower is out and
the spawn countdown zeroed before every action. A seeded sequence walks, runs, walks at the nearest
encounter, stands still for encounters to come, presses A and opens the Start menu. Wild battles are
run from and trainer battles won. It also asserts that the player walks after each wild battle. The
script ends in `waitstate` and the battle returns to the field without resuming it, so the context is
left WAITING at the script's `end` (the byte before `InteractWithOverworldWildEncounter_NoParty`)
with the controls unlocked. That is a free field, not a lock. A suite that waits for
`CONTEXT_SHUTDOWN` there waits for the next script, which is how the stress pass 7 fog suite read a
47-second "lock" in Pokemon Tower. **Measured:** 54 contacts, contact to battle p50 25, max 45
frames, 79 walks after wild battles. **Tamper control:** with the adjacent case of the approach
walking in place for 60 stalled steps instead of ending, the latency check fails (p50 980 frames)
while every free-field check still passes. `--env PW_LATENCY_ACTIONS=<n>` and
`--env PW_LATENCY_SEED=<n>` lengthen and reseed it (raise `PW_MAX_FRAMES` above about 600 actions).
### `TowerMultiRoomBoxes.lua`

The SwSh party menu's R (Boxes, `SWSH_PARTY_MENU_PC_ACCESS`) must not open the PC in the Battle
Tower multi partner room. The lobby parks the full party in SaveBlock1 and the challenge's end
reloads it, so a Pokémon moved through the PC from the two-member stand-in party is cloned
(deposited) or deleted (withdrawn). The suite gives six Pokémon, takes the real Lv. 50 multi
challenge, rides to the partner room, opens the party from the Start menu and presses R; if the PC
opens it moves the second Pokémon into Box 1 with real input. It quits at the room attendant and
counts each Pokémon's copies across the party and the boxes. Control: in the lobby afterwards the
same R opens the PC. Measured **14/14** fixed and **12/14** on the unfixed ROM (the PC opened and
the deposited Charmeleon existed twice after the challenge).
### `UsmOrderSpecialContext.lua`

Closing the graphical Start menu in a context that hides icons must not drop them from the
player's saved icon order (`SaveBlock3.usmSaved`). The suite moves Save to the front of the wheel
with real SELECT and D-pad input, enters the Bug-Catching Contest at the National Park gate
(which hides Save), moves the Bag ahead of the Party in the contest menu, retires at the exit and
opens the menu again. Save must still lead and the contest's Bag move must be kept. Before the fix
`Usm_SaveItems` wrote back only the icons the contest showed, so Save fell out of the order and
returned at its default slot. Measured **9/9** fixed and **6/9** on the unfixed ROM.

### `HoldBStaticEncounter.lua`

Holding B at the start of a wild battle auto-runs, and B is also the overworld run button, so a
player who runs up to a placed encounter and presses A is still holding B when its battle starts.
Auto-run is for ordinary random and visible encounters; a scripted static battle treats RAN as
resolved (the Power Plant's Electrode is removed, Snorlax returns to the mountains), so fleeing it
on a held B lost the encounter for good. A debug party enters the Power Plant and walks to
Electrode 1 with real input (random encounters on the way are fled by holding B, which must still
work: the last check counts them). Holding B, A is pressed on the Electrode "item ball" and then
tapped only to page the battle intro. The fixed game reaches the action menu and stays there with
B held; the suite then picks RUN. **7/8** on the unfixed ROM (the battle ends on its own),
**8/8** with the fix.
### `BagTMCancelMessage.lua`

Cancelling a TM's in-bag party select must take its "Teach ... to a POKéMON?" prompt down. The
prompt stays up over the party select (`SWSH_ITEM_MENU_ACTION_IN_BAG`), and `BagMenu_ClosePartySelect`
returned to the list without removing it, so the message box covered the TM description, followed
the player into the Items pocket and was cut through by the next Give's description. A debug-made
Pokémon leads; with real input the suite Uses TM01, answers Yes, presses B, switches to Items and
starts a Give of a Revive. It counts windows with the item message template in `gWindows` (the main
list keeps an identical always-allocated `WIN_MESSAGE`, so two means the prompt is up). Control: the
prompt is up during the select on both ROMs. Measured **7/7** fixed and **4/7** on the unfixed ROM.

### `SkyCharmBikeAloft.lua`

The Mach Bike and the Acro Bike pressed on Select while the Sky Charm flight is airborne. The Sky
Charm only takes off on foot, but the bike accepted the reverse order: in mid-air it set the bike
avatar flag, swapped the rider's sprite and started the region's cycling theme as the saved music.
Landing put the player on foot with the cycling theme still playing, and the saved music brought it
back after battles and menus until the next map change. `IsBikingDisallowedByPlayer` now refuses
while flying. In Olivine City with the Storm Badge (Johto badge 5) and the Sky Charm and both bikes given by an
injected `additem`, each bike case takes off on the pier, flies over the sea at (18,65), presses
Select with the bike (refused: still flying, on foot, the same sprite, the map music and no saved
music), lands on the pier and checks the music on foot, then mounts and dismounts the bike on the
pier as a control. Measured **19/19** fixed and **11/19** on the unfixed ROM, where both bikes
mounted aloft and `MUS_HG_CYCLING` (669) kept playing on foot after landing.
### `BagCallbackGiveStress.lua`

The Bag's in-place party select serves Use and Give, with Use's callback left in `gItemUseCB` and
Give's mode in the static `sPartyGiveMode`. For each party-callback item (Potion, Revive, Max
Revive, Rare Candy, Fire Stone, Ether, PP Up, Sacred Ash with and without an effect, TM01) the
suite Uses it with real input, backs out (B at the select; A then B B for the PP items; No-effect
or real Sacred Ash; Yes then B for the TM), then Gives a Revive to the lead: exactly one Revive
must move, no Pokémon's HP may change and the backed-out item must stay. Then Orange Mail onto a
holder (refused) and onto a non-holder (letter opened, quit with Yes), then Use Potion on the hurt
lead in the reopened Bag must heal it, not give it. Measured **64/64** on master and **58/64** with
`0829014ec0`'s `swsh_item_menu.c` hunks reverted (one Revive revived the fainted Charmander through
the stale Sacred Ash callback, and the Potion after the Mail give was given instead of used).
`PW_ONLY=<plan name>` (pass with `--env`) runs one plan.
### `IconRowStacking.lua`

A Pokemon icon must draw in front of the icon in the row below it in the party menu, the PC's party
column and the PC's box grid. Icons are 32 pixels tall on 24-pixel rows in all three, and sprites
with equal subpriority sort the lower one in front; the party menu and the PC's party column gave
every icon one subpriority and box icons differed only by column, so Balloon Pikachu's balloons hid
Surfboard Pikachu's board whenever Balloon sat below it (the overlap #529 fixed on the Special
Pokemon checklist). Classic Cap, Surfboard and Balloon Pikachu come from the debug Give menu. With
real input the party menu opens and switches its first and third Pokemon, then the PC (Move Pokemon)
moves Surfboard to box row 1 and Balloon to the slot below it. The suite compares the OAM sort keys
`BuildOamBuffer` builds for each upper and lower icon: in the party menu before and after the switch,
the PC's party column, the box after the moves, after reopening the PC, after Surfboard is picked up
and put back (a re-created box icon took OAM priority 2 while the box's first icons have 1, so the
lower icon won on priority alone) and after scrolling to the next box and back. **20/30** on the
unfixed ROM (all ten pairs), **30/30** with the fix.
### `UsmOpenCloseStress.lua`

The graphical Start menu opened and closed 125 times with real input while the icon set changes
between opens (Pokédex, PokéNav and DexNav flags toggled as setup). Cycles vary the D-pad walk,
hold past the auto-repeat delay and reorder with SELECT. After every close the in-use sprites,
sprite-VRAM tiles (`sSpriteTileAllocBitmap`) and OAM matrices (`gOamMatrixAllocBitmap`) must equal
the field baseline, and every open must put the cursor on a real icon. Every 12th cycle opens
Options from the last icon, removes three icons while Options is up and returns: the restored
cursor must be in range and A must open the icon it shows. Options returns through a field reload
that can respawn the follower, so the baseline is re-taken there and every reload must settle on
the same counts. Measured **7/7** on master and **4/7** with `0829014ec0`'s
`unbound_start_menu.c` hunks reverted (16 tiles leaked per close, the restored offset 3 exceeded
the 6-icon list and A on it opened nothing). `PW_USM_CYCLES` (pass with `--env`) sets the count.
### `SpecialChecklistStress.lua`

The Special Pokémon checklist under real input with 0, 1 and all 7 collected (the collection marks
come from `SpecialPokemon_ReconcileOwned` finding debug-given Pokémon). On each list page the suite
reads every in-use sprite: page 1 must draw four icons and page 2 exactly three, each on its row's y
(36 plus 32 a row, so neighbouring 32-pixel icons never overlap; on #529's 29-pixel rows Balloon
Pikachu's balloons covered the bottom of Surfboard Pikachu's board) with nothing on page 2's fourth
row, and each icon at a lower subpriority than the one below it (#529's draw order). Up on the first entry, Left on page 1, Down on the last entry
and Right on page 2 must clamp; Up from entry 5 crosses back to page 1. Held Down, Up, Right and
Left (key repeat) must run to the ends and stop. B pressed during the opening fade is ignored and a
second B closes; three fast open and close rounds; every detail page with one icon, Right clamped on
the last, B back to the right page, held Left through the details; an A/B mash. Unfixed (29-pixel
rows) **39/51**, fixed **51/51**.
### `SpecialFormsIdentity.lua`

The seven special forms keep their themed types (#528) wherever the game uses them. Six come from
the debug Give menu (the seventh goes to the PC). Each leads a wild battle (`setwildbattle`) against
the next form, and `gBattleMons` must hold the lead's and the wild Pokémon's themed types; Fight
shows the move menu's effectiveness marks (screenshots: Take Down on Pirate Totodile reads immune,
Discharge on Squad Squirtle super effective). Each summary's three pages, each form's Pokédex form
info page (national dex on) and the PC with Pirate Totodile boxed are opened with real input and
screenshotted. `--env PW_ID_ONLY=dex` skips to the Pokédex and PC part. Coverage, no defect found:
**58/58**.

### `RoamerParkRelease.lua`

`ROAMER_COUNT` is 2 and the regions run in either order, so a Hoenn Lati can already roam when
Burned Tower releases Entei and Raikou. 0829014ec0 keeps the Lati and parks the beast that finds
no slot (always Raikou: Entei goes first) until a slot frees. Its release re-ran the League
respawn for both beasts into the first free slot, so defeating Entei brought Entei straight back
with a fresh personality and shiny roll (outside this case a defeated beast returns only at the
Johto Hall of Fame) and Raikou never left. Setup gives a level 100 Arena Trap Dugtrio (a roamer
flees on its first turn and running beats any move), runs the Lati TV special as the Littleroot
scene does, and arms the Burned Tower scene, which then plays on real input. After the Hub and back
only Latias and Entei roam. Entei's EWRAM map is moved onto Route 31 (a roamer's map is re-rolled
on every map change), the Dugtrio walks the grass by the Dark Cave until Entei appears and
defeats it with Earthquake. On the next map load Raikou must roam, Entei must not, the Latias must
be the same Pokemon, and nothing may be duplicated after more loads and the Hub. **12/14** on the
unfixed ROM (Entei back with a new personality, Raikou still parked), **14/14** with the fix.
`test/roamer.c` covers the same release and the League respawn parking a beast with no free slot.

### `EggOnlyStaticRefusal.lua`

0829014ec0 refuses scripted wild battles for an empty or Egg-only party with "You don't have a
single POKéMON" and replaces the encounter script, so the encounter must be left exactly as it
was. Scripts that change state before reaching the battle undo that promise: Ilex Forest's GS
Ball shrine cleared Celebi's hide flag and walked Celebi in, so after the refusal a scriptless
Celebi stood by the shrine and, at Azalea state 9 where nothing re-hides it, came back on every
visit. An Egg is given with `giveegg` and the walks are real input (visible wild Pokemon spawns
are held off in Ilex Forest's one-tile passages). The Power Plant's Electrode 1, refused inside
the battle starter, is the control: no battle, control back, Electrode still there, its flags
clear. At the shrine, answered YES with A and Start mashed: no battle, control back,
`FLAG_HIDE_CELEBI` still set, the event still armed, and after leaving and returning no Celebi
at (24,33). **13/15** on the unfixed ROM, **15/15** with the fix. The same pre-scene refusal
also guards the Southern Island Lati and both Birth Island Deoxys scripts (untested here; their
state resets on a map reload, but the refused scene left the Pokemon standing for the visit).

### `GoldenrodSceneStress.lua`

Coverage for three Goldenrod changes in 0829014ec0, each driven on real input with A, B and Start
mashed through it. The Hub's Johto gate (Zephyr and Hive Badges, Ilex Forest done) lands the
player in the Train Station at `VAR_GOLDENROD_CITY_STATE` 0; walking out of the station's door
must run the city's new ON_FRAME first-visit setup (Elm's PokeNav call, state 1, visited flag,
Rockets and Bill hidden, nobody beside the door) and hand control back, and going back in and
out must play nothing. The Name Rater's TV news, which used to end in a `waitstate` NameRival
never resumed, must hand control back, and its text (read from `gStringVar4`) must name the boy
("His name is GARY") instead of ending on HnS's "Do YOU know his name?" for the removed naming
screen. The Radio Tower quiz won at state 5 (after the Plain Badge) must enable the radio and leave
the state at 5 instead of rewinding it to 2. Unfixed TV text **16/17**, fixed **17/17**.

### `HubPassLeagueRooms.lua`

Coverage for dcd1570afe's Hub Pass refusal in the champion rooms. The Johto Champion's Room is the
one that hands the player control before the champion (Hoenn's and Kanto's walk straight into the
battle on entry), so it is the room where the refusal matters. The pass is given with `additem`,
registered, and fired from Select in the Johto Champion's Room, Karen's Room and Ever Grande's
Hall 4 after each room's entry scene, with A, B and Start pressed through the message: refused,
the player stays on the same tile, and control returns. In the Johto Indigo Plateau Pokemon
Center the same Select reaches the hub (control). **12/12** on the master ROM it was written
against.

### `FrontierSavePowerCut.lua`

A power cut during a Battle Frontier save (`SaveGameFrontier`, `TrySavingData(SAVE_LINK)`). The
link save rewrote the current slot in place, so a cut anywhere in its write tore the newest save
and the next boot fell back to the save before it; near the end of the write no sector of the torn
slot carried a valid signature yet, so the slot read as empty and the main menu did not even say a
save was lost. `SAVE_LINK` now writes the other slot, as `SAVE_NORMAL` does. Each trial saves twice
from the Start menu in the hub with distinct markers (the seventh player-name byte in SaveBlock2,
the registered-item word and the tile in SaveBlock1, the last Johto flag byte in the SaveBlock3
chunk and the last box's wallpaper in the PC), writes a third marking, seeds a paused Battle Tower
challenge the way `tower_save` leaves it and warps into the lobby, where the attendant's
ResumeChallenge script saves. The first trial completes the Frontier save and must load it; the
others cut the power at eight offsets spread over the measured write plus its last frame and must
load the second Start-menu save or the Frontier save, whole. Measured **23/23** fixed and **14/23**
on the unfixed ROM, where all nine cuts (frames 0 to 336 of a 337-frame write) loaded the first
save. `PW_FSP_OFFSETS=<n>` changes the number of spread offsets.

### `SaveWritePowerCut.lua`

A power cut on every frame of a Start-menu save's flash write. Each trial marks four places in
different sectors (the seventh player-name byte in SaveBlock2, the registered-item word and the
tile in SaveBlock1, the last Johto flag byte in the SaveBlock3 chunk and the last box's wallpaper
in the PC), saves, writes the other marking on a neighbouring tile, saves again and cuts the power
when that write has run `off` frames, then boots and Continues. Every marker must come back from
the same save, a new save must load with a clean status, and every eighth trial saves once more
after the recovery and must reboot into that save with a clean status. Coverage: with
`PW_CUT_STEP=1` (and `PW_MAX_FRAMES=1500000`) all 254 offsets of a 252-frame write ran **576/576**:
the cut on frame 0 loads the previous save with status OK, every cut from frame 1 to the last write
frame loads it with the "previous save loaded" status, and only the completed write loads the new
save. The registered default samples every third frame plus the frame after the write and scores
**198/198**. No defect found.

### `SaveResetStress.lua`

A save interrupted by a reset must load as the old save or the new one. Each round marks the money
and the lead's nickname, saves from the Start menu and resets at a chosen moment: a power cut on
frames spread over the measured flash write (253 frames), the soft reset at the save prompt, during
the write, in the hub after a save, during a warp's fade, mid gate crossing (the party already
boxed) and after a battle. The reboot continues the file and compares money, party bytes and
location against the two snapshots the round straddles.

The soft reset during the write used to press A+B+Start+Select for 20 frames from the write's
first frame. The Start-menu save writes every sector inside one pass of the main loop, which reads
the keys only after the write returns, so that chord was released before it could be seen: a probe
on the eighth pass measured no reset at all (`vblankCounter1` never fell, the game went on to
"saved the game"), and the check passed because the session that made the save was still running.
The round now presses the chord on ten frames spread over the write and holds it until
`vblankCounter1` falls, and requires that the reset landed, that it landed after the write's last
frame and that the new file loads. Every reset landed 264 or 265 frames after the write began.
Measured **149/149**; no defect found.
### `HubWardrobeSprite.lua`

The World Transit wardrobe (`OBJ_EVENT_GFX_WARDROBE`, local id 15 at (7,7)) drew only its shadow.
The graphics info has no tile tag, so the frame reaches VRAM only when an animation command sets a
frame, and it used `gDummySpriteAnimTable`, which has none: the object's OBJ tiles stayed blank,
the hub showed bare floor with a stray medium shadow, and a player standing at the wardrobe hid the
shadow, so the wardrobe suites' screens looked right. It now uses `sAnimTable_Inanimate`, like every
other inanimate object. From a fresh hub boot the player walks to (8,8), beside the wardrobe; its
sprite must be active with non-blank tiles that match the start of `gObjectEventPic_Wardrobe`
(added to `GenLuaSymbols.py`). As a control, A at (7,8) facing up opens the outfit picker and B
closes it. Measured **9/9** fixed and **7/9** on the unfixed ROM (both tile checks fail on blank
tiles). `OutfitPickerStress` 18/18, `OutfitTransitionMash` 52/52 and `SmokeBoot` 10/10 pass on the
fixed build.
### `PokeRiderFlyFrees.lua` (manual)

Manual: it needs a ROM built with `OW_FLAG_POKE_RIDER` (include/config/overworld.h) set to a spare
flag, for example `FLAG_UNUSED_0x030`, run with `--env PW_RIDER_FLAG=0x30`. The shipped value is 0,
so the R-to-Fly shortcut on the TOWN MAP and the PokeNav map never runs. Both paths used to jump to
`ReturnToFieldFromFlyMapSelect` with no fade and no frees. The Fly's map load resets the heap
(`MoveSaveBlocks_ResetHeap`), so nothing stayed allocated, but `sFieldRegionMapHandler` and
`gPokenavResources` were left pointing into the old heap. With real input the suite opens each map,
moves the cursor to the other town and presses R, then checks the landing, the pointer and the heap
against that town's field at rest; B-closed controls must free everything too. Measured **23/25** on
master built with the flag (both pointers dangling, `020185D4` and `02015884`) and **25/25** fixed.
### `SummaryDexNumberNoDex.lua`

Before the National Pokédex, the summary's info page must print a dex number only for a species in
the current region's dex. Johto first borrowed the Hoenn order, whose lookup returns 0 outside that
dex, and 0 passed `<= REGIONAL_DEX_COUNT`: a Johto starter showed "000" and a Zubat its Hoenn number
until Elm's Pokédex; Johto then printed no number at all. Since #1068 Johto has its own order
(National Chikorita to Celebi), so the summary prints a Johto number for a species in it. The suite
gives each Pokémon with the debug Give menu, warps to a map of the region (the region is
map-derived), opens the summary from the Start menu with real input and counts lit pixels where the
number prints in the species window (12 with no number, over 100 with three digits). Johto (National
Park gate): Chikorita prints #001, its digit columns pixel-identical to Kanto Bulbasaur's #001, and
Zubat (outside the Johto dex) prints none. Control: Kanto (Viridian City) Bulbasaur shows its Kanto
number. Measured **10/10** fixed and **8/10** on the ROM before Johto numbers.
### `PokedexAreaAfterBattle.lua`

The Pokédex area page must mark the same places before and after a battle, in Johto as well as
Kanto. The wild-header region index used to be cached on the heap across visits, and battles and
field returns re-init the heap; Johto maps sit in their own map groups, which the old group switch
dropped. With every dex flag set and the Pokédex held, the suite opens the Pokédex from the Start
menu with real input on a Johto map (National Park gate) and reads the area page's species, glow
count and marker count for Pidgey (routes) and Zubat (caves). It wins a wild battle
(`setwildbattle`/`dowildbattle`, Psychic from a level 100 lead) and reads both again, then repeats
for Pidgey in Viridian City. Counts must be non-zero and unchanged. Measured **13/13** on master and
**10/13** with `0829014ec0`'s `pokedex_area_screen.c` hunks reverted (no Johto glow or markers, and
Kanto Pidgey's 13 routes read 0 through the stale index).
### `MultiHalfTeamSummary.lua`

In a half-team multi battle, Summary from the party menu must open the Pokémon under the cursor and
B must return the cursor to it. The party menu draws the player's three in rows 0-2 and the
partner's in rows 3-5, while the summary uses the interleaved order `[P0, Partner0, P1, P2,
Partner1, Partner2]`. The real Rocket HQ multi with Lance runs from its post-selection seam with
three distinct debug-made Pokémon; real input opens POKéMON, then Summary and B on each of the
player's rows. Rows 0, 1, 2 must leave summary indices 0, 2, 3 in `gLastViewedMonIndex` (the
screenshots show Bulbasaur, Charmander, Squirtle) and the party cursor back on the row. Measured
**10/10** on master and **8/10** with the two `0829014ec0` call-site translations reverted (rows 1
and 2 opened indices 1 and 2: Lance's Dragonite and the wrong own Pokémon).
### `SummaryEggPages.lua`

An Egg's summary must not leak what hatching reveals. A shiny Bulbasaur leads (control: star and
friendship heart show) and a shiny Togepi Egg from the debug Give Egg menu follows (shininess set
through the unencrypted `shinyModifier` bit). With real input the suite opens Bulbasaur's summary
from the Start menu's party, scrolls onto the Egg, tries Left and Right, and reads the shiny star
and friendship heart sprites by their fixed positions in `gSprites`; then from each of Bulbasaur's
other pages Down must skip the Egg (the party cursor returns to the lead on close). Measured
**15/15** on master and **11/15** with `0829014ec0`'s Egg checks in `SetShinySprite` and
`SetFriendshipSprite` reverted (star and heart shown on the Egg).
### `LastBallBounceHide.lua`

The BW battle UI's last-used-ball icon must not be recreated after its window hides mid-bounce.
A wild Pidgey battle starts by `setwildbattle`/`dowildbattle` with three ball types in the Bag. At
the action menu, with real input, the suite holds R, taps Right (the cycle bounce starts), releases
R and presses A on FIGHT 0 to 12 frames later, then B back. The in-use sprite count in move
selection must equal a plain A's, and the action menu's count must return to its baseline each
round. Measured **7/7** on master and **6/7** with `0829014ec0`'s `bw_battle_ui.c` hunk reverted
(at 0 and 1 frames an extra ball icon stayed up in move selection).
### `UsmDarkPopupIcons.lua`

The graphical Start menu opened in a dark place while the map-name pop-up is still up must show its
icons. In Flash caves and the Battle Pyramid the icons draw through the OBJ window
(`DISPCNT_OBJWIN_ON` plus `WINOUT_WINOBJ_OBJ`), and `Usm_InitStartMenu` called
`HideMapNamePopUpWindow` after setting them; hiding a GEN_8 pop-up rewrites WINOUT to the field
default, so only the banner and label showed. The suite warps into Dark Cave, presses Start with
real input while the arrival pop-up task runs, reads `REG_WINOUT` and screenshots the menu.
Control: the same after the pop-up has gone. Measured **7/7** fixed and **6/7** on the unfixed ROM.
The Pyramid shows the same on its first floor (its "Floor" pop-up is up when control returns).
Since `DarkPopupDarkness.lua` dark places start no pop-up, so the suite now requires none on arrival
and the menu opened right after the arrival must still show its icons.

### `DarkPopupDarkness.lua`

A GEN_8 map-name pop-up clips its slide with WIN0 and sets WINOUT to show BG1-3 and sprites outside
it. In a dark place the light circle owns WIN0 through a per-scanline effect, so the banner never
showed and the whole dark map was lit (WINOUT `0x001E` instead of `0x0101`) for the three seconds the
pop-up ran. `ShowMapNamePopup` now starts no GEN_8 pop-up when the flash level is above 0 or on a
Battle Pyramid floor. With real input the player climbs down Granite Cave B1F's ladder into dark
B2F (stepping off the ladder to the side a wandering Pokémon leaves free); for 200 frames no pop-up
task may run and WINOUT must keep BG1-3 out. Control: a debug warp onto lit Route 106 still starts
the pop-up. Unfixed **5/7** (186 of 200 frames lit), fixed **7/7**.
### `PyramidRestUsm.lua`

Rest in the Battle Pyramid from the graphical Start menu must quit to the title like the classic
menu's Rest. The suite gives six Pokémon, takes the real Lv. 50 Pyramid challenge at the lobby
attendant with real input, waits for control on floor 1 (field locks, not a step probe: the floor
is dark and walled), picks Rest and answers Yes. The game must not hand control back on the floor,
and Continue must load the Rest save and resume on the floor with the three chosen Pokémon.
Measured **13/13** on master and **11/13** with `0829014ec0`'s `save_dialog.c` hunk reverted (after
Rest the player walked on the floor holding all six Pokémon).
### `BugContestPartyLock.lua`

While the Bug-Catching Contest parks the team, the party menu must not open the PC (R, Boxes) or
offer the lead's held-item, Follow and Nickname rows, which the contest's end would undo or double.
The suite gives a team, enters the contest through the real attendant, opens the party from the
Start menu, presses R, and counts the lead's action rows through `sMenu` (Summary and Cancel only).
Control: after retiring at the exit, the same R opens the PC. Measured **8/8** on master and **6/8**
with `0829014ec0`'s contest gates reverted (the PC opened and the lead had five rows).

### `BugContestLeadKeeps.lua`

The Bug-Catching Contest's lead is the player's own Pokemon, so what the Bag does to it during the
contest must survive the contest's end. The attendant parks the team with `SavePlayerParty` and every
end restores it with `LoadPlayerParty`, while the contest start menu keeps the Bag: a Rare Candy or an
evolution stone used on the lead was spent and its level or evolution undone (HGSS keeps both). Each
scenario gives a lead and a Pidgey with the debug Give menu and one item, enters through the real
attendant, opens the Bag, picks Use and the lead, drives the evolution with A, then retires at the
exit. **Oracle:** back at the gate the team has its old size, the lead is the evolved species at its
new level (Bulbasaur 15 with a Rare Candy into Ivysaur 16, Growlithe 20 with a Fire Stone into
Arcanine), the Pidgey is byte-identical in species, personality and level, the item is spent and
contest mode is off. **Fix:** `KeepBugContestLead` writes the contest lead over the parked slot 0
before every restore (the end and the full-box PC detour). **Discrimination:** unfixed **20/23** (both
leads came back unevolved), fixed **23/23**.
Three more scenarios level a Nincada 19 lead into Ninjask with a Bag Rare Candy and one Poke Ball,
stand a debug-given Caterpie in for the catch and pick it in the judging party menu. **Oracle:** the
Shedinja the evolution makes is owned exactly once after the end, in the team when it has room (team
of 2 becomes 3) and in the PC when the team is full; with a full team and full boxes no Shedinja is
made and the Poke Ball stays; the judged Caterpie reaches the PC once and the team is otherwise
untouched. **Fix:** `CreateShedinja` hands a contest-born Shedinja to `KeepBugContestNewMon`, which
puts it in the parked team or the PC, and skips it when neither has room. **Discrimination:** unfixed
**59/67** (the Shedinja vanished with its Poke Ball spent; full boxes stalled the judging in the PC
detour), fixed **67/67**.
`--env PW_LEAD_ONLY=<text>` runs matching scenarios.

### `EggSummaryPageTabs.lua`

An Egg's summary cannot turn pages (`ChangePage` returns for an Egg), but its header still drew the
four page tabs and both page arrows. The suite gives a debug party and a debug Egg, opens the Egg's
summary from the party menu with real input and reads BG2's screen block in VRAM: header rows 1 and 2,
columns 0 to 9, must all be the plain header tile 0x33. Right and Left must leave the Egg on its page
with the header still plain; Up to the Pokémon above must bring the tabs back (tile 0x01 at column 1,
the control) and Down to the Egg must clear them again. Unfixed **3/7**, fixed **7/7**.

### `NewGameOverSave.lua`

New Game over a played save, without a power cycle. A fresh new game is dumped twice (the second
after a soft reset and 173 extra title frames, so the RNG-drawn bytes differ). The second file is
then played: two Pokemon, money, items, three badges, Shared Exp, a non-default outfit, every
Pokedex flag, the opening flags of all three regions and a real World Transit gate crossing into
Johto, saved from the Start menu. After a soft reset the title menu's NEW GAME (read from the main
menu task's cursor) starts over that loaded save. SaveBlock1, SaveBlock2, SaveBlock3 and the PC are
compared bit by bit, with money, coins, game stats, Berry Powder and bag quantities decrypted first
(the key rerolls on every map load; `gameStats` and `berryPowder` were added to
`GenLuaSymbols.py`, with a `load_save.c` pin for the first). A bit leaks when both fresh games agree
on it, the played file changed it and the new game still holds the played value. Kept by design
and masked: the name and gender, the title-menu options, the RTC offset and berry clock, the region
checksum (restamped by every save) and the Shared Exp flag. The new game must also have an empty
party, 3000 money, no region, the intro's outfit and a free field. Measured **19/19**; no defect
found. A tamper build that skips the `johtoIntroDone` reset in `NewGameInitData` scores **18/19**.

### `EggOnlyIslandLegends.lua`

The Southern Island Lati and both Birth Island Deoxys scenes (Hoenn's, and Kanto's reached by the
Seagallop) with an Egg as the whole party, on real input. Each Birth Island puzzle is solved rock by
rock with real steps inside every rock's step limit; Southern Island is the sign under the Eon
stone. The refusal must print "You don't have a single POKéMON", start no battle, leave no
legendary object, keep the map's music (Birth Island is MUS_NONE) and free the field. A level 100
Mewtwo then joins on the same visit, as when the Egg hatches there, and the scene must play: the
Lati battle and the Deoxys battle start, and RUN leaves each. `DoDeoxysRockInteraction` marks the
puzzle complete before the script's party check, so the refused stone answered nothing for the rest
of the visit. Measured **35/35** fixed and **31/33** on the unfixed ROM (both Deoxys replays fail with
`FLAG_DEOXYS_ROCK_COMPLETE` still set).

### `BirthIslandRockReset.lua`

Leaving Birth Island mid-puzzle must start the Deoxys puzzle over on the next visit. With a real
Pokemon in the party the player walks in from the harbor, touches the stone once (level 1), walks
out to the harbor and back in. `VAR_DEOXYS_ROCK_LEVEL` and `VAR_DEOXYS_ROCK_STEP_COUNT` must read 0
and the first touch of the new visit must climb to level 1. Kanto's Birth Island script reset FRLG's
rebased `VAR_DEOXYS_INTERACTION_*` copies, which nothing reads, so the stone kept its old level and
the first touch failed on the steps walked since. Hoenn's island is the control. Measured **23/23**
fixed and **20/23** on the unfixed ROM.

### `LegendWorldGuards.lua`

The legendaries with a twin in another region, and two battle endings the scripts did not route,
played with real input. Deoxys knows Teleport at level 30 under the Gen 9 learnsets, so it often
teleports away (`B_OUTCOME_MON_TELEPORTED`), which both Birth Islands treated as a catch: Deoxys stayed
on screen, the caught marker was set and the puzzle never came back. Faraway Island already routes
that outcome for Mew. A Roar from the player ends a wild battle with `B_OUTCOME_PLAYER_TELEPORTED`,
which Mt. Silver's Moltres treated as a catch and set `FLAG_FOUGHT_MOLTRES`, so Moltres was gone from
both Mt. Silver and Mt. Ember with no Hall of Fame return; Mt. Ember treats it as running. And the
one-legendary-per-world guards ran one way: a Kanto Navel Rock catch set only Kanto's
`FLAG_FOUGHT_HO_OH`/`FLAG_FOUGHT_LUGIA`, which neither Hoenn's Navel Rock nor the Johto Hall of Fame
respawn reads, and the two Birth Islands read only their own caught flag, so one Mystic or Aurora
Ticket gave two of each. The suite roars a level 50 Moltres away and walks out and back; on each
Birth Island it solves the puzzle rock by rock, celebrates until Deoxys teleports (2 to 8 turns
measured), walks out and back, solves it again, catches Deoxys with the R-button Master Ball and
visits the other region's island; it catches Kanto's Ho-Oh and Lugia with a full party (the catch
goes to the PC) and visits Hoenn's Navel Rock summit and bottom, walking onto the Ho-Oh trigger.
**Oracle:** after the Roar or the teleport the Pokemon is unmarked and offered again on the next visit,
and after a catch the twin offers nothing. **Discrimination:** unfixed 49/65 (all 16 failures are the
four defects or follow from them), fixed 65/65, and 65/65 again with `--rtc 1795000000`.
[`AuditLegends.py`](../AuditLegends.py) is the static side.

### `BirthIslandRockPalette.lua`

The Deoxys puzzle stone's colours on both Birth Islands. With a real Pokemon in the party the
player touches the stone, follows it to its second tile and touches it again, then opens and
closes the party menu (the map's return-to-field reload). The stone sprite's unfaded palette, read
through its OAM slot, must hold each level's colours: Kanto's from `meteorite.pal` and
`graphics/field_specials/deoxys_rock_N.pal`, Hoenn's from `field_effects/palettes`. The 32 bytes that
palette slot 0xFF addresses past each palette buffer are set to a sentinel around every action and
must survive. With `FLAG_BATTLED_DEOXYS` or `FLAG_FOUGHT_DEOXYS` set the stone is hidden, and a party
menu round trip there must stay in bounds too. The rock code looked up Hoenn's palette tag on Kanto's
island (it uses the meteorite tag), got 0xFF, never recoloured the stone and wrote each palette into
`sSpeciesPreEvolution`; the hidden stone did the same on both islands. Measured **35/35** fixed and
**28/35** on the unfixed ROM.
### `CyclingRoadSaveContinue.lua`

Kanto's Cycling Road on real input. With a Bicycle registered and every Kanto trainer already
beaten (the road's bikers would otherwise cut the ride short), the player walks across the Route 16
gate on foot, and the gate's warp puts them on the bike with `MUS_RG_CYCLING`. Select must answer
"You can't dismount your BIKE here." and leave the player on the bike, as on Route 110 and in FRLG:
the Bicycle's use checked only Route 110's `FLAG_SYS_CYCLING_ROAD`, never Kanto's
`FLAG_SYS_ON_CYCLING_ROAD`. The bike then rides onto Route 17, the slope carries it down (Start is
ignored while it does), the game is saved at the foot, soft reset and continued: same tile, still on
the bike, the same music, control back. The Hub Pass then leaves the road, and Fly's reset must clear
`FLAG_SYS_ON_CYCLING_ROAD` so the player can get off the bike elsewhere (also cleared now after
Teleport, Dig, Escape Rope and a whiteout). Measured **16/16** fixed and **14/16** on the unfixed ROM.
### `PokenavRegionNames.lua`

The PokéNav's map option, its help line and the region map's left header said HOENN MAP in every
region. They now name the region the map shows (`GetCurrentRegion()`, as `region_map.c` picks the
map): JOHTO MAP and KANTO MAP labels are drawn from the Hoenn art by
`tools/graphics/generate-pokenav-region-labels.py` and appended to the options sheet. With the PokéNav flag set,
the suite opens the PokéNav from the Start menu with real input on Route 106, in Goldenrod City and
in Pallet Town and reads the map option's sprite tile relative to the Condition option's (Hoenn
0x000, Johto 0x1A0, Kanto 0x1C0); it screenshots the menu with its help line and the full and zoomed
maps with their headers. Unfixed **10/12** (Johto and Kanto read 0x000), fixed **12/12**.
### `LittleCupRules.lua`

The Battle Net Little Cup room at the Hub 2F streak attendant, with real input. Each case builds a
party (script `createmon` at a level, or the debug Give Egg), talks to the attendant and picks
LITTLE CUP. A refusal must print the Little Cup rule (read from `gStringVar4`) and return to the
menu with the party and BP untouched; an accepted party must start a sim battle against three level
5 opponents, and a win (forced through `gBattleOutcome`) must print the award line and pay 2 BP.
Accepted: Bulbasaur, Pichu, Azurill and Eevee at level 5, and an Egg with a level 5 Bulbasaur.
Refused: Bulbasaur at 4 and 6, Ivysaur, Pikachu, Chansey, Roselia, Marill and Ditto at 5, a
Flower Crown Eevee (a special form that cannot evolve), Bulbasaur with Ivysaur, and an Egg alone.
Measured **82/82**, and **74/82** with `0829014ec0`'s `BnetMarkPreEvos` bound reverted to #386,
where Chansey (Happiny) and Roselia (Budew) were let in and won BP. `--env PW_LC_ONLY=<text>` runs
matching cases.
### `BugContestDayChange.lua`

The Bug-Catching Contest's once-a-day limit and clock across day changes, on the emulator's running
RTC. The suite sets the clock the way New Bark's wall clock does (`FLAG_SYS_CLOCK_SET`, `VAR_DAYS`
and a local time of 23:38 through `localTimeOffset`), then plays three contests through the real
attendant: one retired with a catch before midnight; one after saving in the gate, waiting there
until the RTC passes midnight and continuing the pre-midnight save; and one started at 23:57 on a
clock wound two days on, so midnight rolls over while it runs. The last two walk until "Time's up",
which must ring at 8 minutes of frames. Each contest must return the parked party (the same members
by personality, OT id and nickname; the lead keeps the friendship its contest walk earned), put
one prize in the bag, take the Safari Balls, set the day's flag and leave the attendant refusing a
second contest; Continue on the new day must clear the flag and record the day. Measured **37/37**,
and **9/13** with `0829014ec0`'s `setflag FLAG_DAILY_BUG_CONTEST_COMPLETED` removed (a second
contest started the same day). The catch is a debug-given Weedle inside the contest.
### `FrontierLobbyContinue.lua`

Save and Continue inside the seven Battle Frontier lobbies, the Fallarbor, Verdanturf and Slateport
Battle Tents and the Trainer Tower lobby, plus a soft reset inside the Hoenn Safari Zone. Each lobby
case walks in from the door with a debug Set Party follower out, saves from the Start menu, soft
resets and continues; the map, tile and facing, the playing song (`gMPlayInfo_BGM` against
`gSongTable`), the follower (shown beside the player) and control must come back as they were, and
the player must walk. The Safari case saves in the entrance, enters through the attendant (a
Pokeblock case is put in the bag), walks until the step counter moves, requires that the Safari
Start menu offers no SAVE, then soft resets: Continue must land on the entrance save with Safari mode
off and no Safari Balls. Measured **111/111**; no defect found. `--env PW_LOBBY_ONLY=<text>` runs
matching cases.
### `MoneyCapPayouts.lua`

Money payouts at the 999,999 cap that `EconomyStress` and `MoneySinkEdges` do not reach. The Lake
of Rage fisherman (after the Rocket event; talk, Yes and the party pick are real input) pays 100,000
for a level 100 Magikarp and 2,000 for a smaller one: from 950,000 the big payout must stop at
999,999, and at 999,999 both must leave it there, with the money box drawing all six digits
(screenshots). Pay Day with an Amulet Coin, the pot seeded to 40,000 after the battle starts, from
999,000 and from 999,999: the wallet must end at 999,999 and the line must print the doubled
81,000, as trainer prize lines print the prize at the cap. Measured **28/28**; no defect found.
### `JohtoGiftReceipts.lua`

The pokemonHnS port replaced HnS's `Common_EventScript_GiftMon` / `GiftMonNamed` calls with only the
full-party branch at six Johto gifts, so Bill's Eevee, Kirk's Shuckie, Randy's Kenya and the Dragon's
Den elder's Dratini joined the party with no fanfare and no "received" line, and the Karate King's
Tyrogue and the elder's basic Dratini went to a PC box without a word when the party was full. With
real input the suite talks to each giver (YES to the offer, NO to the nickname question) and records
every line the game prints into `gStringVar4`: the four party-room gifts must print "received" and
grow the party; then, with a full party of six, Kiyo (after `FLAG_BEAT_KIYO`) and the elder (after a
quiz with a wrong answer) must print "received" and the "transferred to" PC notice, and the Pokemon
must be in box 1. **23/30** on the unfixed ROM, **30/30** with the fix. `AuditCapacity.py` now also
flags a `givemon` whose box outcome reaches no PC notice (it named exactly Tyrogue and the basic
Dratini before the fix).

### `BattleXItemBenchLead.lua`

X items and Dire Hit from the in-battle Bag in a single battle must work on the Pokemon on the field
whichever party slot it came from. Each case builds a party with createmon, starts a wild Magikarp
battle (`setwildbattle` + `dowildbattle`) and uses the item with real input: BAG, A on the item, A on
USE. The field Pokemon's stat stage must rise (Dire Hit: the Bag must accept and spend it) and one
item must leave the Bag. Cases: the lead in slot 0 (control); slots 0 and 1 fainted so slot 2 leads,
as a lost fight leaves the party (X Attack, X Speed, Dire Hit); and a real in-battle switch to slot 4
(POKEMON, Shift) before the item. Before the fix `ItemUseInBattle_BagMenu` set `gPartyMenu.slotId` to
the party index, which `CannotUseItemsInBattle` reads as the field slot, so every stat item was
refused with "It won't have any effect." for a Pokemon from slot 2 or later: **35/46** on the
unfixed ROM, **46/46** with the fix.

### `TrainerDoubleBallRefund.lua`

Cancelling the left Pokemon's Bag choice with B on the right Pokemon's action menu must give back
only what the Bag took. A trainer double comes from the debug Trainers menu (Trainer 1 + Trainer 2,
one Pokemon each) with two createmon Mewtwo. Turn 1 is real input (Psychic and Splash) so one foe
faints and a ball may be thrown. Then three rounds of BAG, Balls pocket, Poke Ball, USE, and B on the
right Pokemon's menu: the ball count must not change. Controls: a Potion on the hurt left Pokemon is
taken and the cancel gives it back, and a ball thrown for real is blocked by the trainer and stays in
the Bag. Before the fix the refund in `HandleInputChooseAction` added any consumable item back, but a
ball aimed at a trainer's Pokemon is never taken (`B_TRY_CATCH_TRAINER_BALL`), so each round made a
ball (Master Balls too): **26/27** on the unfixed ROM (10 balls became 11, 12, 13), **27/27** with
the fix. `IsBattleItemTakenFromBag` (`src/item_use.c`) is now the one rule for taking and refunding.
### `AlphFossilLab.lua`

The Ruins of Alph lab came from pokemonHnS reading and writing Hoenn's `VAR_FOSSIL_RESURRECTION_STATE`
and `VAR_WHICH_FOSSIL_REVIVED`, so the two regions shared one regenerator. A Helix Fossil handed in at
Alph left Devon's fossil scientist mute (his script knows only Lileep and Anorith and fell through to
`end`), and a Root Fossil handed in at Devon came back as a Lileep from the Johto researcher. With
real input the suite hands a Helix Fossil in at Alph, talks to Devon's scientist (greeting, nothing
handed out), collects the Omanyte at Alph, hands a Root Fossil in at Devon, checks the Alph researcher
greets and hands out nothing, and collects the Lileep at Devon.

### `JohtoPortedMenus.lua`

Two Johto menus whose scripts came from pokemonHnS resolved `MULTI_*` to this tree's list. The weekday
siblings ("Can you guess my favorite day?") branch on HnS's `MULTI_DAYS_OF_WEEK` rows, which start on
SUNDAY; this tree's list started on MONDAY, so the right day was refused ("WESLEY: Not exactly...")
and the day after won. The Ruins of Alph researcher, offered two fossils, branches Claw, Root, Helix,
Dome, Old Amber, Exit over `MULTI_FOSSIL`, which here is Devon's CLAW / ROOT / Exit list: Helix, Dome
and Old Amber could not be chosen and Exit handed the Helix Fossil over. The suite reads the open
menu's labels from `sMultichoiceLists` and steers the cursor to the row by label: WEDNESDAY to Wesley
(Black Belt), SATURDAY to Santos (Spell Tag), then with a Helix Fossil and Old Amber in the bag, EXIT
(both kept) and OLD AMBER (the Amber handed in, the Helix kept). Setup is a warp and the two items;
talks, the Yes/No and the menus are real input. Found by `AuditHnsPortSymbols.py`. **Discrimination:**
unfixed 11/16, fixed 16/16.

### `KantoPortedScenes.lua`

Kanto scenes whose pokefirered scripts name a list or song that means something else here. The Viridian
school whiteboard branches Sleep, Poison, Paralysis, Burn, Freeze on FRLG's rows (SLP first) but showed
this tree's `MULTI_STATUS_INFO` (Rustboro's PSN, PAR, SLP list), so the PSN cell explained sleep, SLP
explained paralysis and PAR explained poison. `MUS_FOLLOW_ME` and `MUS_POKE_CENTER` are Emerald's songs
here, so the Pewter gym guide led the way to Hoenn's guide theme and Jigglypuff's song in the Pewter
Pokemon Center handed back to Hoenn's Center theme. The Route 12 fishing guru's brother branches
not-a-Magikarp, smaller, new record and tie (1 to 4) on FRLG's `CompareMagikarpSize`, which here
returned Emerald's three results, so the record Magikarp shown again "doesn't measure up to the 2'00"
one you brought before". The suite picks whiteboard cells by the label the grid shows (the list id read
from the script, the labels from `sMultichoiceLists`) and checks the line the board prints; it talks
to the guide and Jigglypuff and records every song on the BGM and SE2 players until control returns;
with a lone Magikarp in the party it takes the Super Rod, sets the record and shows the same Magikarp
again, reading every line the message box prints. Setup is warps and the Magikarp; the grid, the
talks, the Yes/No and the party menu are real input. Found by `AuditHnsPortSymbols.py --source frlg`
and its special triage. **Discrimination:** unfixed 30/39, fixed 39/39.

### `LabHealingStations.lua`

Checks both front tiles at Oak, Elm, Birch and the Ruins of Alph. On a fresh game it stages one damaged, paralyzed companion and walks up to each station with the first-Pokémon flag clear and set. It checks the display tile and its collision, HP, status and returned control. Each run captures the idle and lit states in all four labs.

### `StarterIndexPerRegion.lua`

Oak's lab, Elm's lab and Birch's bag all wrote one shared `VAR_STARTER_MON`, and each region's rival
scripts read it, so a starter chosen in a second region changed the first region's rival team. The
suite takes Charmander in Oak's lab (Blue takes the Squirtle ball in front of the player), leaves by
Hub Pass before Blue's lab battle, plays Elm's intro and takes Cyndaquil, then crosses back: the
Kanto gate returns to the lab and Blue's trigger starts the battle. **Oracle:** the lead of Blue's
battle party (`gParties[B_TRAINER_OPPONENT_A][0]`, decrypted) is Squirtle (7). Setup is two debug
warps (Pallet Town, Elm's lab); the gate crossings, Oak's trigger, Elm's intro, both ball picks, the
Hub Pass and Blue's trigger are real input. **Discrimination:** unfixed 21/22 (Blue leads with
Bulbasaur, the team for a Squirtle player, because the Cyndaquil pick wrote 1), fixed 22/22.
### `TrainerCardRegionPages.lua`

Open the Trainer Card from the Start menu in the Hub, Viridian, Cherrygrove and Slateport.
Flip between Hoenn, Kanto and Johto with L, R and Down, including rapid input. Flip the card
over and back, then close it. The suite stages badge flags, regional League wins and Hall of
Fame entry counts. It checks the rendered badge tiles, the Champion stamp in the text layer,
and the global card stars on each page. The two-win case has all eight badges in each region.
Only Hoenn and Kanto have earned the stamp.

### `BagSortTwoItems.lua`

A Bag pocket with two stacks must offer to sort them. Super Potion and Potion (out of name order) are
the Items pocket; the real Bag opens from the start menu and START is pressed. The sort menu must
come up, A on "name" must put Potion first, and both quantities must be kept. A one-stack pocket must
still print "There's nothing to sort!". Before the fix the START handler in `Task_BagMenu_HandleInput`
refused when `numItemStacks - 1 <= 1`, counting a Close Bag row this Bag never shows
(`hideCloseBagText` is set at every open), so two stacks were refused like one: **6/8** on the
unfixed ROM, **8/8** with the fix. `BagSortChord` stays 6/6.
### `RelearnerDeclineHeartScale.lua`

Declining a move at the Move Relearner's "Teach X?" prompt took the Heart Scale anyway. Every
relearner script runs `Special_HasMoveToRelearn` first, which leaves `VAR_RESULT` TRUE, and
`LearnMove`'s No/B branch at the confirmation prompt (`src/chooseboxmon.c`) returned without
clearing it, so the relearner closed as if a move was learned and the script printed "handed over
one HEART SCALE" and removed it. With real input in the Fallarbor relearner's house the suite says
YES, picks the debug Wobbuffet in the storage chooser, answers NO (cursor-verified) and then B at the
prompt for Safeguard, and gives up from the list. The list must stay open after each decline, the
Heart Scale must stay in the bag and the Wobbuffet's bytes must not change. Measured **9/13** on the
unfixed ROM, **13/13** with the fix.

### `SinglesBattleMashStress.lua`

Single battles, and a trainer double, mashed with a Bag that has something in every pocket
(X Attack, Dire Hit, Potion, Revive, Ether, Full Heal, Poke Doll, Poke and Great Balls, Oran Berry, a
TM). The party is three createmon Machop (Guts, so no Pickup items), an Egg and a fainted Machop.
Battles: wild Magikarp at Instant and at Slow text, wild Magikarp with the party and all PC boxes
full, the debug single trainer and the debug trainer double, twice each with fresh seeds. A seeded
mash of A, B, Start, L, R and the D-pad (never Select) runs, then a finisher wins or runs (it backs
out of the Bag, answers Bag messages, and confirms the nickname screen). After each battle: no crash
screen, the field and control are back, every party slot decrypts with a valid checksum, no Egg was
ever on the field, the PC/party census gained no duplicate personality, nothing was caught with the
party and boxes full, and no item quantity grew. Measured **82/82** with the default seed and with
`PW_SMASH_SEED=0xA11CE` and `0xBEEF7`; the mash found the two-stack sort refusal fixed in
`BagSortTwoItems`. `PW_SMASH_SEED=<n>` reseeds, `PW_SMASH_ONLY=<text>` runs matching scenarios and
`PW_SMASH_SAVE=<dir>` keeps a savestate of a battle that does not end.

Forced switch in the double (stress pass 9). `PW_SMASH_SEED=65537` left `trainer_double_2` on the
in-battle party screen (`CB2_UpdatePartyMenu`, battler 0 in `WaitForMonSelection`) after the left
Machop fainted: **80/82**. The menu had opened on the fainted Machop with its Send Out / Summary /
Cancel box up, and the finisher's B, B, Start, A cycle never moves the cursor, while the forced
switch rightly refuses B. From the kept savestate, B, Down, Down, A, A sends out the healthy Machop
and the battle resumes. The finisher now steers `gPartyMenu.slotId` to the first live non-Egg member
off the field, alternating B (closes the box) with Down, then A and A. From that savestate the old
finisher was still on the party screen after 12,000 frames and the new one won the battle in 5,514.
Measured **82/82** at seed 65537. The key now lives in `lib.lua` as `forcedSwitchKeys`, shared with
`DoubleBattleStress`.

Reseed (stress pass 13). `PW_SMASH_SEED=20261203` stranded `wild_full_pc_1` on Battle Status
(`BattleInfoMainCB`, a Machop's page) and then failed `trainer_single_1` with a TM01 and a Pokemon
gained, **79/82**, identically on master. All harness. Each Battle Status page change lags about
five frames and drops a press inside it, so the finisher's B, B, Start, A lost its second B and its
A reopened the page, for the rest of the budget; from the kept savestate two B presses 30 frames
apart close the screen and the battle flees. The next scenario then ran its setup on top of that
battle: the party was cleared, the queued createmon and additem waited in the script context, the
debug menu presses only closed Battle Status, the wild Magikarp was caught into the empty party,
and the last queued additem (TM01) ran on the field. The finisher now presses only B on Battle
Status, and a scenario that does not start on a free field fails "starts on a free field" instead
of setting up. The trace also showed `trainer_single` had never been a trainer battle: the debug
Trainers menu has no rematch rows here, so the single path's fourth Down toggled Double Battle,
no battle started, and `opts.trainer and startTrainer() or startWild()` fell through to a wild
Magikarp (the default seed caught one in `trainer_single_2`). The single path now stops on Try
Battle, the start requires `BATTLE_TYPE_TRAINER`, and the fallthrough is gone. Machop napping in
these battles is the obedience check (`BattleScript_IgnoresAndFallsAsleep`): createmon Machop are
level 60 on a save with few badges. Measured **82/82** at the default seed and at 20261203.
### `JohtoPlaceNames.lua`

Three Johto lines named Hoenn places. Goldenrod Game Corner's coin clerk runs Mauville's script and
greeted "This is MAUVILLE GAME CORNER.", the Johto Safari Zone gate's welcome attendant runs Route
121's and promised Pokemon "rarely seen in HOENN.", and Johto Victory Road's Owen said the tough kid
"is from PETALBURG CITY." pokemonHnS had reworded the first two in its copies; the merge kept
Emerald's. With real input (a Lapras in the party, Owen's defeat flag set as the battle leaves it) the
suite talks to all three and reads the printed line: no Hoenn name, and the Johto one in its place.
**6/12** on the unfixed ROM, **12/12** with the fix. `ValidateRegionText.py` (in `make validate`) now
reads every string a Johto map can reach and failed on exactly these three.
### `SecretBaseMoveStress.lua`

Secret Power on all three Hoenn entrance types and moving the base twice, which no suite touched.
With every decoration given (an `adddecoration` script per id) and Secret Power written into the
debug Wobbuffet's last slot, the suite makes a base in the Route 116 blue cave, opens its PC and the
Decorate category list, then moves to the Route 110 tree and the Route 119 shrub. Each move must
name the route of the base being left ("near ROUTE 116", then "near ROUTE 110"), land in the right
base map in front of its PC (25/2, 25/16, 25/17), and the live map grid must show the Route 116
indent open while the base is there and closed after the move, and the Route 110 vines gone. Talks,
YES answers and the PC menus are real input; the warps are debug warps. Coverage, no defect found:
**23/23**.
### `SeafoamCurrents.lua`

Seafoam Islands' falls and currents (FRLG), which no campaign beat or suite reached before. The
player passes Route 20 (whose map script resets the boulder puzzle), then each case writes only the
boulder hide flags the falls leave and warps next to a hole; the step into the hole and everything
after it are real input and the maps' own scripts, with a seeded mash of every button but the
soft-reset chord through each fall and ride (`PW_SEAFOAM_SEED=<n>`). **B2F hole, current running:**
the fall lands on B3F water and the current carries the player into B4F on Surf, where control
returns in the east pool. **B2F hole, both B3F boulders in:** B3F records the stopped current and
the player stays afloat with control. **B3F hole, current running:** the B4F current carries the
player to the stairs and puts them ashore. **B3F hole, both B4F boulders in:** B4F records the
stopped current and the player stays afloat. Measured **19/19** with seeds 7 and 99; no defect found.
### `WorldChampionshipFinal.lua`

The World Championship must end with RED in the final. `InitDomeTrainers` swaps RED into the bracket
slot opposite the player, but the NPC matches between the player's battles scored RED like any
other trainer, so he could fall in round 2 or the semifinal and the player won the championship
without meeting him. A three-region champion takes the championship from the registrar with real
input three times (each run starts a different number of frames after one savestate, so the match
rolls differ), wins each Dome battle (opponents held at 1 HP), and reads the bracket
(`frontier.domeTrainers`, 4-byte entries) at every battle start: RED must never be knocked out and
the fourth battle must leave RED as the only other trainer standing. The win must set
`FLAG_WORLD_CHAMPION` and clear `VAR_WORLD_CHAMPIONSHIP_MODE`. Measured **26/26** fixed and
**20/26** on the unfixed ROM (RED out in round 2, 2 and 3 of the three runs).
### `StoryMapIslandTitles.lua`

The Kanto islands were renamed the ORANGE ISLANDS in every player-facing string (b1af7bc9a3), but
the Story destination map still titled their three regional maps "Sevii 1-3", "Sevii 4-5" and
"Sevii 6-7". The suite writes Celio's quest state the way his scripts leave it (scene 4, scene 5,
and scene 5 with Icefall Cave's back room done), so the optional Kanto objective pins Kindle Road,
Four Island and Ruin Valley, and opens Story, its optional page and the map with real input.
**Oracle:** with the map on screen, the title for that island map (`sTitles` indexed by its
`enum RegionMapType`) names the Orange Islands and the island range, and never "Sevii"; each map is
screenshot. **Discrimination:** unfixed 6/9 (`title=Sevii 1-3`, `Sevii 4-5`, `Sevii 6-7`), fixed 9/9.
### `FrontierIneligibleText.lua`

The Battle Frontier lobby refusal must spell "ineligible". `CheckPartyIneligibility` builds the end
of every lobby attendant's "not enough eligible Pokemon" message in `gStringVar1` from two strings
that read "inelegible". Two parties are refused at the Battle Arena attendant with real input
(Challenge, Lv. 50), each from the same post-boot savestate: Mewtwo, Lugia and a duplicate pair
(the "species you caught are ineligible" sentence) and two duplicate pairs (the short "are
ineligible" ending). `gStringVar1` is poisoned before the level choice and decoded while the refusal
is on screen. Measured **13/13** fixed and **9/13** on the unfixed ROM.
### `GoldenrodPrizeClerk.lua`

Goldenrod Game Corner's Pokemon prize clerk, which no suite drove. Without a Coin Case she ran
Mauville's coin-desk refusal ("Okay, you wanted some COINS for the games?..."), while her own
"Oh? You don't have a COIN CASE." sat unused. With real input the suite asks her with no Coin Case,
then with one: 0 and 119 coins must refuse Abra and keep the coins, exactly 120 must buy it, a NO at
"is what you want?" must charge nothing, and with a full party a Dratini must cost 5,500 and go to
box 1 with the PC notice. **28/30** on the unfixed ROM, **30/30** with the fix.
### `GoldenrodNameRaterShelves.lua`

The two bookshelves in Goldenrod's Name Rater house asked "Would you like to toggle the Unique Shiny
Colors setting?" and on YES said "Shiny Colors Toggled! View your setting at the CHALLENGE VIEWER at
any PC." pokemonHnS wired them to its randomizer's `ToggleShinyColors`; this game has neither the
setting nor a Challenge Viewer, the special was a no-op stub, and the legacy-content removal deleted
the call but kept the offer. With real input the suite reads each shelf from the floor below it,
answers YES to any Yes/No box, reads the right shelf again at Instant text, and requires every line
to be the shared bookshelf text with control returned. Measured **5/14** on the unfixed ROM (and on
the pre-removal ROM), **14/14** with the fix.
### `GoldenrodElevatorRides.lua`

The Goldenrod Department Store elevator, which no suite rode. Every floor's (9,5) trigger and the
basement's (10,7) run one shared script, and each floor's ON_FRAME table walks the player out while
`VAR_ELEVATOR` is 1. With real input the suite rides from 1F to 6F, the basement and back up, picks
the floor it is on, cancels from the list and with B, and mashes seeded keys (`PW_SEED`) through the
doors and the warp fade. Each ride must open the floor list, land on the chosen floor below its door
(the basement's is at (10,8)) and return control with no crash screen. A plain warp onto 4F
afterwards must leave the player where it put them. No defect found: **62/62** on the current ROM
for seeds 1 to 3 and on the pre-removal ROM. **Discrimination:** with the exit script's
`setvar VAR_ELEVATOR, 0` deleted, the exit walk re-runs every time it ends, the first ride stops 66
tiles below the 6F door, and the suite scores **6/18**.
### `HofSharedCap.lua`

The Hall of Fame records are one save buffer that two induction screens and two PC viewers share:
Hoenn and Johto champions go through `hall_of_fame.c`, Kanto champions through
`hall_of_fame_frlg.c`, and the PC viewer is the Kanto one in Kanto and the Emerald one elsewhere.
The files capped the buffer at 30 and 50 teams, so past 30 records a Hoenn induction dropped the
oldest team and wrote at index 29, ahead of the later Kanto teams, and the two viewers opened on
different "latest" teams. Every record is made by a real induction: the suite warps onto each Hall
of Fame room's arrival tile, the room's script runs the induction, the screen saves and soft
resets, and Continue returns to the field; the lead's level is set to the induction number first so
each record names its place in the order. After 32 Kanto inductions and one Hoenn induction it
opens HALL OF FAME at the Viridian and Oldale Center PCs with real input, then inducts in Kanto
once more and opens the Oldale viewer again. Each viewer must open on the latest induction and the
loaded records must be every induction, oldest first (screenshots of each first page). Unfixed
**48/53** (the Kanto viewer opens on Lv32 under "No. 33", the records read `2..30,33,31,32`, and
after the next Kanto induction the Hoenn viewer still opens on Lv33), fixed **53/53**.
### `CeladonSlotsPrizes.lua`

The Celadon Game Corner's slot machines and Pokemon prize counter at their coin edges; no suite had
played a slot machine. The Coin Case comes from the real restaurant NPC and only the coin balance
(and, for the last prize case, the party and boxes) is seeded; machines, prompts and counters are
real input. **Slots:** no coins (betting refused, "run out of COINS"), exactly 3 (one max bet and
three stops), 9,998 (a one-coin bet), a full case (the machine refuses to start) and a seeded mash of
every button but the soft-reset chord (`PW_SLOTS_SEED=<n>`); each must hand control back with a
balance from 0 to 9,999, unchanged where no spin happened. **Prizes:** Abra one coin short (refused,
coins kept), exactly 180 (Abra joins, 0 coins), a full party (Abra goes to a box, coins paid) and a
full party with every box full (refused, coins kept). Measured **36/36** with seeds 11 and 4242; no
defect found.
### `AlphSlidingPuzzles.lua`

The Ruins of Alph's four sliding puzzles and the Kabuto reward chamber, which no suite drove. Setup
sets the four B1F item hide flags as Violet City's first-visit heap does. For each chamber the suite
reads the sign and, on the puzzle screen, moves the cursor, picks up, rotates (R) and places tiles
with real input until `sSlidingPuzzle` reads solved, then presses A. The completion flag must be set,
the floor must drop the player to B1F on the same tile, and the reward (Dome Fossil, Helix Fossil, Old
Amber, GS Ball) must stand one tile north and go into the bag on A. Before the Kabuto solve, B with a
tile in hand must return control with the flag clear and a fresh board on the next visit, and the
Kabuto drop must show B1F's "strange presence" line. Last, the Kabuto chamber's sensor must refuse a
Lapras lead and react to a Kabuto lead (swapped to the front in RAM), and its door must lead into the
reward room. Measured **40/40**; no defect found.
### `CapeBrinkUltimateMoves.lua`

The Cape Brink tutor offers a fully friendly Venusaur, Charizard or Blastoise its ultimate move. The
move is chosen in C (`CapeBrinkGetMoveToTeachLeadPokemon`), and `tools/learnset_helpers/make_tutors.py`
only reads `setvar VAR_0x8005, MOVE_*` from scripts, so Frenzy Plant, Blast Burn and Hydro Cannon were
never tutor moves, no teachable learnset held them, and the party menu showed the starter NOT ABLE
("Buffie and Frenzy Plant are not compatible"). They are now listed in `extraTutors`
(`src/data/pokemon/special_movesets.json`), the helper's input for tutors defined outside scripts.
The suite turns the debug party's lead into each starter at 255 friendship with three moves, then
the talk, both Yes answers and the party pick are real input. **Oracle:** the lead knows the
ultimate move afterwards and the tutor's flag is set. **Discrimination:** unfixed 3/12 (all three
refused as not compatible), fixed 12/12. Every tutor later became reusable, so a fourth case talks to
him again after all three moves and expects Frenzy Plant on a Venusaur again: one-time tutor 15/16
(he said he felt rejuvenated and taught nothing), reusable 16/16.
### `OddSaveSpots.lua`

Save and Continue on spots `ContinueOddMoments`, `TravelSaveContinue` and `CyclingRoadSaveContinue`
do not stand on: the middle of Route 119's bridge over the river, on foot (soft reset) and riding
the Mach Bike with the cycling music playing (power cut); Cianwood City in the rain; and the
Sootopolis Gym's first ice field with three tiles cracked. Each case walks there with real input
from a debug warp onto a door (the Route 119 Aqua grunts and rival are hidden, as after the
Weather Institute), saves from the Start menu, and continues. The map, tile, facing, the player's
elevation (4 on the bridge) and avatar flags, the playing song, the weather, the follower, the
cracked ice metatiles and the `VAR_TEMP_8`..`A` ice rows must come back, and the player must move
on: off the bridge both ways but not down into the river, riding across and dismounting, and onto
the next ice tile. Measured **57/57**; no defect found. `--env PW_OSS_ONLY=<text>` runs matching
cases.

The eighth stress pass added the region (`gCurrentRegion`) to every comparison and nine more
cases, each reached the same way. **Ledge landing** (Route 2, soft reset): Start is pressed from
the frame the player lands below the ledge, so the save holds the Lapras follower still on the
ledge top two tiles back; after Continue the ledge stays one-way and two steps on the follower has
jumped down and walks right behind. **Ash** (Route 113, power cut): three walked ash tiles stay
cleared, the ash keeps falling, and the next step still clears ash (the ON_RESUME step callback
came back). **Desert** (Route 111, soft reset): in through the Go-Goggles trigger and the sandstorm
trigger, with the sandstorm and `MUS_DESERT` restored. **Sevii fog** (Five Island's Lost Cave Room
2), the **Trainer Hill lobby** (power cut) and **Mahogany Gym ice**: saved at rest against the wall
after a slide, the next step north still slides to the far wall. **Two saves in a row** move
`gSaveCounter` by two and Continue loads the second; then eight seeded mashes of A (weighted),
B, Up, Down and nothing through the save prompt, the overwrite prompt and the saved message end in
a save (3) or a cancel (5), leave the field free, and every second one resets and must Continue
into the last completed save. **Bug-Catching Contest**: saved beside the attendant, in through her,
the park's Start menu has no SAVE, and a soft reset inside continues in the gate on the saved tile
with the whole team, contest mode off, the gate's contest state and no Safari Balls, after which
the attendant runs the contest again. Measured **201/201**; no defect found.
### `TrickHouseRewards.lua`

The Trick House loop for all eight levels. Each level walks in from Route 110, finds the Trick
Master at that level's hiding spot (desk, tree, dresser, window, planter, cupboard, window,
cushion) with real input, watches him leave, opens the scroll door and enters that level's puzzle
room. The puzzle itself is skipped by warping onto the end room's arrival tile; the Trick Master is
talked to for the reward, and the player walks out through the corridor and the front door, so
every entrance state comes from the game's own scripts. Level 1 is taken with a full Items pocket:
the Rare Candy must wait (`VAR_TRICK_HOUSE_PRIZE_PICKUP`) and the Trick Master must hand it over at
the entrance once there is room. Level 8 takes the RED TENT. Measured **89/89**; no defect found.
### `MirageTowerCollapse.lua`

Mirage Tower's collapse with a follower out. The player talks to the Root Fossil on 4F, answers
YES and mashes A/B through the ceiling crumble, the warp to Route 111, the fall, the tower's
disintegration and the fossil message. The fossil must be in the bag, the fossil flags and
`VAR_MIRAGE_TOWER_STATE` must advance, the player must land on (19,59) with control, the follower
must never stand visible while the player is hidden and must come back beside them after a step,
and re-entering Route 111 must leave the tower gone (state 3). Measured **14/14**; no defect found.
### `HoennRegiPuzzles.lua`

The Regi chain with real input. The Sealed Chamber's back wall is read with the wrong party order
(nothing opens) and then with Wailord first and Relicanth last (the tombs open). In the Desert
Ruins Rock Smash, and in the Ancient Tomb Flash, is picked from the field party menu, first one
tile off the braille spot (nothing opens) and then on it (the inner wall opens). The player walks
through, talks to the Regi and runs from the battle by reading the action cursor: the Regi must fly
away with its defeated flag clear and be back when the tomb is entered again. Measured **28/28**;
no defect found.
### `AbandonedShipScanner.lua`

The Abandoned Ship's Storage Key and Capt. Stern's Scanner trade. The storage door is tried
without the key and then with it: the key is used up, the door stays unlocked after the map
reloads, and the player walks into the storage room. At the Slateport harbor Stern is offered the
Scanner with a full Items pocket (refused, Scanner kept), then with room (DEEP SEA TOOTH received,
Scanner gone), then talked to again (nothing traded twice). Measured **13/13**; no defect found.
### `AlteringCaveResidents.lua`

Stages each Mystery Gift encounter index and the fallback, examines the rock at each cave entrance, and uses Sweet Scent to identify the resident in battle.

### `CinnabarFerryMooring.lua`

After Bill’s first trip, the suite walks across the dock in both directions with neither pass, the Tri-Pass alone, and the Rainbow Pass alone. It counts every active and visible Seagallop and checks the original Cinnabar object identity at the berth on each map. A constructed pre-dock save places the hidden ferry template at its original (23,7) coordinates with the Tri-Pass in the bag. The suite saves in-game, reboots, and checks the restored mooring immediately after Continue.

### `CinnabarFossilNeedsFossil.lua`

The Cinnabar Lab scientist must revive only a fossil the player still carries. `I_KEY_FOSSILS` is
`GEN_LATEST`, so the Helix Fossil, Dome Fossil and Old Amber are Items-pocket goods a mart buys, and
the Ruins of Alph lab revives them from the bag. The Cinnabar script came from pokefirered and chose
what to offer from Mt. Moon's and the Pewter Museum's "got it" flags, so a sold fossil (or one
already revived at Alph) was still offered, `removeitem` failed silently and the Pokemon came back
anyway. The suite seeds Mt. Moon's result (an injected `setflag FLAG_GOT_HELIX_FOSSIL` and `additem`),
sells the fossil at the Cinnabar Mart with real input, then asks the scientist, leaves the room and
asks again. **Oracle:** no revival starts (revive state 0), `FLAG_REVIVED_HELIX` stays clear and the
party stays empty. Control: an Old Amber in the bag is still taken, and after the leave-and-return
Aerodactyl joins. The scientist wanders, so the suite talks to him only when he stands next to the
player (his object, local id 2, not the follower). **Discrimination:** unfixed 18/20 (revive state 1;
party 0 -> 1 with `FLAG_REVIVED_HELIX` set), fixed 20/20.
### `PcOwnerName.lua`

The storage PC's owner name in all three regions. Each region keeps its source game's owner and
unlock: Lanette in Hoenn (`FLAG_SYS_PC_LANETTE`), Bill in Johto (`FLAG_SYS_PC_BILL`, set when he
leaves the Ecruteak Pokemon Center) and Bill in Kanto (FireRed names his PC in the script that hands
over the S.S. Ticket, so `FLAG_GOT_SS_TICKET`). Every unlock is the region's own script with real
input: Ecruteak Bill, Sea Cottage Bill (with the flags the cell separator cutscene leaves) and
Lanette in her house. At Pokemon Center PCs in all three regions, before and after each unlock, the
menu is opened with real input, "Accessed ...'s PC." is read from `gStringVar4`, and the menu's first
row is fingerprinted from the window tile data; each name must keep one fingerprint. With a full
party, the Celadon Eevee gift line (`gStringVar4`) and a Master Ball catch of a wild Pidgey (battle
text) must name Bill's PC. Measured **28/28**, and **21/28** before the fix: Johto said SOMEONE'S
PC after Bill, Kanto's Bill set Lanette's flag so Hoenn said LANETTE'S PC, the Kanto gift said
LANETTE'S PC, and the Johto access line said LANETTE's while its menu row said BILL'S.
### `FrontierFacilityStress.lua`

Full Lv. 50 singles challenges at the Battle Arena, Palace and Dome with real input, on the shared
driver `frontier_facility.lua`. Each case starts from one post-boot savestate with four Pokemon
(Charizard leads and follows), walks to the singles attendant and takes the challenge through the
real menus, party pick and save; battles are won on the real move menu with the opponents held at
1 HP. The Dome picks two Pokemon before each round and opens the tourney tree once. A Rest after the
first win must save and return to the title, and Continue must land in the lobby with the challenge
paused; the challenge then runs to the end. The player must end in the lobby with control, the
party byte-identical to the one that entered, the frontier status cleared, the win streak at 7 (1
for the Dome), the first Battle Point award (Arena 1, Palace 4, Dome 1) added and the follower
walking behind again. A soft reset on the Dome tourney tree with no save must come back to the
"didn't save" ending: streak 0, status cleared, party unchanged, no BP. Measured **45/45**; no
defect found. `--env PW_CASE=<text>` runs matching cases.
### `FactoryRentalStress.lua`

The Battle Factory on the `FrontierFacilityStress` driver (split out for the 300,000-frame cap).
The rental screen rents the first three Pokemon, the first win is followed by a Rest, Continue and
a swap of the first rental for the opponent's first Pokemon, and all seven battles are won. Three
rentals must replace the party, the swap must change the first party slot by the next battle, and
the challenge must end with the party byte-identical, streak 7, 3 BP and the follower back. A soft
reset on the swap screen with no save must end the streak with the party restored and no BP.
Measured **26/26**; no defect found.
### `FactoryModesStress.lua`

The Battle Factory's other modes on the `FrontierFacilityStress` driver: a Lv. 50 doubles challenge
that answers NO to every swap offer until the one before the seventh battle, and an Open Level
singles challenge with a Rest and Continue after the first win. Both rent three Pokemon and win all
seven battles with real input (the driver now steers both of the player's battlers in a double).
Each must end in the lobby with the party byte-identical, the frontier status cleared, the mode's
own streak at 7 (doubles `factoryWinStreaks[1][0]`, Open `[0][1]`), its first Battle Point award
(doubles 4, singles 3) and the follower back; the doubles swap must land after battle 6 and change
the first party slot by battle 7. Measured **27/27**; no defect found.

### `ArenaJudgeStress.lua`

Battle Arena Lv. 50 challenges on the `FrontierFacilityStress` driver where matchups run their
three turns to the referee. In judge mode every battler is held at full HP instead of putting the
foes at 1 HP, so Mind, Skill and Body decide; the judgments fall where the AI and the referee put
them, and the challenge ends at the first lost battle or the seventh win. The second case runs at
Instant text speed. The third (`judge = "weak"`) holds only the foes, so the player's Pokemon take
damage, lose judgments, faint and are replaced through the in-battle party screen. Judgments are
counted from `gBattlescriptCurrInstr` inside `BattleScript_ArenaDoJudgment` and its two losing
branches, and the judgment window and the text box after `erasearenareftextbox` are screenshotted.
Each case must end in the lobby with the party byte-identical, the status cleared, the streak equal
to the battles won, Battle Points only for a won challenge, the follower back, and at least one
judgment per battle on average. Measured **29/29** (one run: 7 wins with 12 judgments and 4 draws;
7 wins at Instant text; a weak run of 3 wins, one lost judgment, then a lost battle); no defect
found, and the screenshots show the SwSh referee box and the restored battle box intact.
`PW_FRAME=<0..19>` (read by `frontier_facility.lua`) sets the Options frame before the challenge and
compares the referee's judgment frame with that frame's art; frames 0 and 7 at Instant text, 12/12
each.

### `FrontierFollowerChoice.lua`

The Pokemon the player chose with the party menu's Follow must still follow after a Battle Arena or
Battle Factory challenge. `SaveBlock2.followerSlot` names a party slot and `GetFollowerSlot` tracks
the chosen Pokemon's identity, but it treated the Frontier's stand-in party (the three entered
Pokemon, or the rentals) as the real one: the chosen Pokemon was missing from it, so the choice was
cleared, and the lobby's restored party then followed its lead. Setup writes `followerSlot = 4`
(Pikachu, as after a Continue) on the shared driver's base party; the challenge enters Charizard,
Blastoise and Venusaur (or rents three), wins one battle and retires through the real menus.
After the lobby restores the party, Pikachu must walk behind the player and `followerSlot` must
still be 4. Measured **15/19** unfixed (both cases: Charizard follows, `followerSlot=0`) and
**19/19** fixed.

### `PikeFollowerChoice.lua`

The same follower choice through Battle Pike challenges, on the shared driver `pike_challenge.lua`
(see `PikeChallengeStress.lua`). `open_follower` does not enter the chosen Pikachu, so it is missing
from the party for the whole Open Level challenge. `pause_resume` picks Pikachu first, so the
stand-in party holds it in slot 1 and `GetFollowerSlot` moved the index there; after the second room
the three-path attendant's save and quit loads the real party and writes it, and the saved index
then named the real party's slot 1. Continue must resume the challenge in the three-path room with
the paused save holding all six Pokemon. Both cases then play all seven rooms and must end with
Pikachu following and `followerSlot` back at 4. Measured **24/28** unfixed (`open_follower`:
`followerSlot=0`; `pause_resume`: `followerSlot=1`, Charizard follows) and **28/28** fixed. A tamper
build without `SyncFollowerSlotForSave` fails only `pause_resume` (26/28).

### `PikeChallengeStress.lua`

Full Battle Pike challenges with real input, on the shared driver `pike_challenge.lua`. Setup gives
six distinct Lv. 50 Pokemon with distinct held items on the entered three (Leftovers, Quick Claw,
Shell Bell, and a Lum Berry on the fourth). Each case takes the challenge at the lobby attendant
(party screen steered by `gPartyMenu.slotId`, save), then walks a seeded door in each three-path
room by a breadth-first path over the layout walls and the live object tiles, and lets each room's
own script run: single, double and hard battles, the full and partial heal rooms (the partial one is
talked to), the status room, the wild grass and the Pike Queen. The entry rows whose coord events
turn the player back are walkable only before the room is entered, and the field counts as free
when the script context is not running (a grass battle leaves it waiting). Battles are won on the
real move menu with the foes at 1 HP. `lv50_doors` plays seven rooms; `queen` starts from the streak
one won challenge leaves (14, streak flag set), so the seventh room is Lucy's; `reset_in_room` soft
resets with no save after the second room, with the chosen follower entered second. A played-out
case must end in the lobby with control, seven rooms played, the party byte-identical (held items
included), the status cleared, the streak up by 14, the record and total updated, the award added
(1 BP, or 11 with the Queen) and the follower back; the Queen must give the silver symbol. The reset
must Continue in the lobby, whose attendant ends the challenge as unsaved: party byte-identical,
streak 0, record, total and Battle Points unchanged, and the chosen follower still chosen.
Measured **38/38**; no defect found. `--env PW_PIKE_SEED=<n>` reseeds the doors and `--env PW_PIKE_TRACE=1` logs the field
state every 2,000 frames.

### `HofDexNumbers.lua`

The "No." line in both Hall of Fame PC viewers. The National Pokedex is switched on by the special
the professors' scripts run. Two records come from real Kanto inductions with a one-Pokemon team,
Wobbuffet (no Kanto dex number) and then Nidoqueen. Each record is viewed at the Viridian PC (Kanto
viewer, `hall_of_fame_frlg.c`) and the Oldale PC (Emerald viewer, `hall_of_fame.c`) with real
input, and the "No." line is read from window 0's tile data as a colour-blind pixel mask at the same
screen position. Both viewers must draw the same pixels for one record, and the records must
differ. Before the fix the Kanto viewer printed three digits ("No. 202") where the Emerald viewer
and the Pokedex print four ("No. 0202"): **17/19** unfixed, **19/19** fixed.
### `KurtBallFullBag.lua`

Kurt's BALL making with a full POKé BALLS pocket. Setup puts Azalea past the Slowpoke Well
(`VAR_AZALEA_TOWN_STATE` 4, the crafting Kurt shown), gives five Pecha Berries and fills the 16-slot
pocket in RAM with 16 ball types that are not a Love Ball. Talking to Kurt and picking LOVE BALL is
real input, and every line he prints is read from `gStringVar4`. With the pocket full he must say
the bag has no room before he starts, never "I'll get started" or "I just finished your BALL", and
keep the berries. With one slot freed the same talk must turn five berries into five Love Balls.
Before the fix he hammered, said he had finished the BALL, and then "The BAG is full": **7/10**
unfixed, **10/10** fixed.
### `KantoTutorRepeatPrompt.lua`

A Kanto move tutor that teaches again must not warn that its move can be learned only once.
`I_REUSABLE_TMS` is `TRUE`, so `move_tutors_frlg.inc` compiled out the fifteen FRLG tutors' "taught"
flags and each tutor offered its move on every visit, yet each still asked "This move can be learned
only once. Is that okay?" before the party menu. The warning was compiled out with the flags, and
later every tutor became reusable by rule: the flag gates and the warning are gone from the source,
and Cape Brink's ultimate-move tutor teaches again as well (see `HoennTutorRepeat.lua`).
The suite gives two level 5 Mew, enters the Pewter Museum by its back door and asks the Seismic
Toss tutor twice with real input, answering YES to every Yes/No box and picking the other Mew the
second time. **Oracle:** each visit raises exactly one Yes/No box (`Task_HandleYesNoInput` going
live) before the party menu, and both Mew learn Seismic Toss. **Discrimination:** unfixed 7/9
(`boxes=2` on both visits; the screenshots show the warning), fixed 9/9.
### `HoennTutorRepeat.lua`

A Hoenn move tutor must teach its move again, with no "learned only once" warning. Emerald's
`move_tutor` macro set a `FLAG_MOVE_TUTOR_TAUGHT_*` flag after the first lesson, asked "This move can
be learned only once. Is that okay?" first, and on every later visit jumped straight to the farewell
line. Every tutor in all three regions is now reusable; `ValidateConfigRules.py` fails on a
one-time tutor line or a flag that a lesson sets and the offer tests. The suite gives two level 5
Mew, sets the region to Hoenn, stands before the Verdanturf Pokemon Center Fury Cutter tutor and
asks him twice with real input, answering YES to every Yes/No box and picking the other Mew in the
storage chooser the second time. **Oracle:** each visit raises exactly one Yes/No box before the
chooser opens, and both Mew learn Fury Cutter. **Discrimination:** unfixed 6/10 (`boxes=2` on the
first visit; on the second no box, no chooser and the second Mew never learns), fixed 10/10.
### `MartEvoStock.lua`

The marts that stocked evolution items must not sell one that evolves nothing obtainable. Gen 4+
families are stripped, so 37 evolution items (Dusk Stone, Electirizer, Oval Stone, the Galarica and
Sweet items and more) evolve no species the player can own, yet Celadon Dept. Store 4F, Lilycove
Dept. Store 2F, the Mahogany shop and the Hub Battle Depot sold them. `ValidateDeadEvoItems.py`
derives the dead list from the species table and fails on a mart that sells one, and since stress
pass 14 also fails when a *live* evolution item cannot be used from the Bag (the Prism Scale, sold in
all three regions, kept `EVO_HELD_ITEM_FIELD_FUNC` and so printed Dad's advice instead of making
Milotic); this suite reads the stock the game shows. For each mart it stands at the clerk's counter, presses A until the shop opens
and reads `sMartInfo`'s item list (Mahogany needs `VAR_MAHOGANY_TOWN_STATE` 14, which the Rocket
hideout leaves). **Oracle:** no dead item is for sale, while the Fire Stone, the Linking Cord and,
where it was sold, the Razor Claw (kept for its held critical-hit boost) still are.
**Discrimination:** unfixed 12/16 (24, 24, 28 and 4 dead items for sale), fixed 16/16.

[`ValidateEvoRoutes.py`](../ValidateEvoRoutes.py) (in `validate-host.py`) requires every evolution
between two obtainable species to have a route this world can satisfy: no link trade, every region a
condition names is Kanto, Johto or Hoenn (the Hub and the Frontier report one of the three), every
named map, map section and weather exists, every named party species is obtainable, and every item the
route needs is sold, hidden, given or held by a wild Pokemon somewhere (item aliases such as
`ITEM_UP_GRADE` resolved). It lists the routes that depend on the clock, a place or the region (today
only five `IF_NOT_REGION` Alola, Galar and Hisui rows, true everywhere here) and tabulates each
evolution item's shops per region. On master it finds 184 evolutions over 205 routes and 15 items, all
satisfiable. Changing Pikachu's Thunder Stone row to `IF_REGION, REGION_ALOLA` makes it fail.
### `TmAdviceReusable.lua`

TM advice must match reusable TMs. `I_REUSABLE_TMS` is `TRUE`, so every TM keeps teaching its move,
yet three explanations still called a TM single-use: Brock's TM39 speech ("A TM is good for only one
use"), Roxanne's Rock Tomb speech ("a TM can be used only once") and the Route 104 boy who gives
the Bullet Seed TM ("good only for one-time use ... Once you use it, it's gone."). All three now say
a TM never wears out. The suite drives the Route 104 boy with real input: the first talk gives the
TM, the second prints his advice. **Oracle:** the advice, decoded from `gStringVar4` (where the field
message is expanded), names the TECHNICAL MACHINE and neither calls it one-time nor says it is gone.
**Discrimination:** unfixed 4/6 (the old line quoted in both failures), fixed 6/6. Brock's and
Roxanne's new lines were rendered with an injected `msgbox` and checked by eye for fit.
### `FrontierRecordedBattle.lua`

A Battle Frontier battle recorded on the Frontier Pass must play back with the Pokemon that fought.
The lobby's "record your last match" prompt comes after the facility has put the player's party back
and cleared the opponent's, and `MoveRecordedBattleToSaveData` copied the live `gParties`, so the
record held the player's own party in its own order and an empty opponent party. The suite takes the
Battle Arena Lv. 50 challenge with real input, picking Venusaur, Blastoise, Charizard (the party
leads with Charizard); six battles are won with the opponents held at 1 HP and the seventh is fought
straight so its record replays faithfully. Both leads and their max HP are noted at the seventh
battle's start and the prompt is answered Yes. The Frontier Pass is opened from the Start menu, the
cursor moved onto Battle Record and the record played: both leads must match, and playback must
return to the pass. Measured **11/11** fixed and **9/11** on the unfixed ROM (playback led with
Charizard against species 0 with 0 HP).

The suite also compares both sides' HP, species and battle outcome throughout playback.
Pass `--env PW_CASE=palace` to compare autonomous move choices and inability-to-move flags.
Pass `--env PW_CASE=factory` to trade the first rental for the first opponent and record the
second battle. The Factory case compares both trainers' chosen moves on every turn.

Stress pass 8 added cases for the turn-seeded recordings (`ce646ce30b`). Every case also leaves the
pass for the field and checks the party bytes against the ones from before playback. On the fixed ROM
the earlier cases still pass: Arena **15/15**, Palace **16/16**, Factory **16/16**.

- `tower`: the first Battle Tower singles battle. The lobby's record prompt is saved as a savestate
  and replayed with a soft reset 0, 1, 2, 4, 8, 16, 40 and 90 frames after Yes and with two seeded
  mashes; each Continue must land in a walkable lobby. Playback is mashed with every button but B,
  then watched again and quit with B after two turns. **26/26** fixed.
- `dome`: the first round of a Battle Dome tourney. **15/15** fixed.
- `encore`: Battle Tower doubles. Clefable Encores its ally Jolteon on turn 1; on turn 2 Clefable's
  action menu is cancelled with B after Jolteon chose. Gen 5+ Encore still sends Jolteon through
  move and target selection, so three bytes were recorded, but the partner cancel cleared one. The
  record shifted by two bytes and playback quit on turn 3. Measured **13/17** on master
  (`turn 2 cancel: Jolteon's record 6 -> 5 bytes`), **17/17** fixed.
- `seminar`: Tower singles led by Snorlax, whose Body Slam is not very effective against the
  default seed's Geodude. The effectiveness message makes Battle TV's seminar estimate four damage
  calcs; `CalculateMoveDamage` rolled a crit for each one (and could roll the endure check), but
  only the live player controller updates TV data, so the recording spent four RNG values playback
  never did. Geodude's damage roll that turn differed (Snorlax at 125 HP recorded, 97 replayed) and
  playback quit. Measured **13/15** on master, **15/15** fixed.
- `batonpass`: the seminar battle with the opponent's lead rewritten during the battle transition
  to know only Baton Pass, so the trainer AI picks a replacement mid-turn after Snorlax moved.
  **15/15** fixed.
- `batonslow`: the same, but Snorlax uses Vital Throw (priority -1), so Geodude's Baton Pass and the
  AI's replacement choice come first. The live opponent controller's `GetMostSuitableMonToSwitchInto`
  and `SetBattlerAiData` draw battle RNG (`AI_DecideKnownAbilityForTurn`, `RandomRollDmg`, found
  with a GDB watchpoint on `gRngValue`), but playback replays the choice from the record without
  the AI, so Vital Throw's damage roll differed (Taillow at 44 HP recorded, 39 replayed). Measured
  **14/15** with the encore and seminar fixes only, **15/15** fixed.
- `overflow`: Tower singles at Instant text with the battle scene off. Battle 1 is recorded from the
  battle room's Record option. Battle 2 is stretched past the 388-byte buffer with both sides' HP
  held, a cancelled move menu every turn, a cancelled switch every sixth turn and a real switch every
  eleventh, then finished with the foes held at 1 HP. Every cancel must remove exactly one byte (stored
  or dropped), the battle room must drop its Record option, the lobby must not offer a record, and
  the pass must still play battle 1 turn for turn. A held foe can still KO a held Pokemon in one hit,
  so battle 2 may be lost; the room check is then skipped and logged. Fixed ROM: **19/19** (record
  full on turn 134, 149 cancels, battle 2 won, room menu Go On/Rest/Retire). On `3557e2bab6`, before
  `ce646ce30b`, the revision before this one's party-menu handling scored **10/19**: the room
  offered Record, the lobby offered it, the overflowed record replaced battle 1's, and its playback
  stopped on `battle_script_commands.c:4995` (`IsValidSwitchIn`).
- `legacy`: continues a save whose Palace record was made by the ROM before turn seeding
  (`fixtures/palace_legacy_record.srm`) and plays it. The fixture was recorded by this suite's
  `palace` case on `3557e2bab6`, whose own playback already drifted from the battle and quit after
  turn 5; the turn trace and Palace choices must match that playback exactly (**5/5** fixed). Run it with
  `mgba-run.sh test/overworld/lua/FrontierRecordedBattle.lua pokemonworld.gba
  test/overworld/lua/fixtures/palace_legacy_record.srm --env PW_CASE=legacy`.
- `multi`: Battle Tower multi beside partner 5 from the partner room, the suite's first recording
  with an AI partner. Playback replays the partner (battler 2) from the record, while the recording
  runs the partner AI live. During the battle transition the partner's lead is rewritten to know
  only Baton Pass and hold a Lum Berry (without it, Duskull's Confuse Ray made the pass fail until
  turn 3), so on turn 1 the partner's AI chooses the Pokemon it passes to in the middle of the turn.
  Snorlax's turn 1 Vital Throw (priority -1) is aimed at the partner's slot; Snorlax then fights the
  foes and takes its next move when one is refused (Disable, no PP). `PlayerPartnerHandleChoosePokemon`
  runs `GetMostSuitableMonToSwitchInto`, whose switch-in damage simulation rolls `RandomRollDmg` on the
  battle RNG, so the rest of turn 1 rolled differently in the battle and in the replay. Measured on
  rec8 without the partner fix **16/19**: at turn 2 the battle had Snorlax at 201 HP and Wooper at 148,
  the replay Snorlax at 227 and Wooper at 89 (Vital Throw's 59), and playback quit after turn 5.
  **19/19** fixed. At `PW_TEXT=3` the challenge draws another battle (Hoothoot passing to Hoppip):
  rec8 **16/19** (Hoppip at 35 HP recorded, 55 replayed), fixed **19/19**. The battle also covers
  the partner's second choice (Spheal back in for Wooper on turn 2) and both opponents' replacements.
  Faint replacements run at `ENDTURN_FAINTED_MON_ACTIONS`, after every end-turn effect, so the
  partner's draws there reach only a replacement's switch-in ability.

### `KantoPropsStress.lua`

Kanto story props with a level 50 Venusaur follower out, real input after the setup warps. **Draw
order:** the follower walks a seeded 60-step path in the Cape Brink house and three Three Island
houses; every frame the engine's OAM sort key (`sprite.c` `BuildOamBuffer`: priority, subpriority,
159 minus the top y, sprite index) is rebuilt for the player and the follower, and the follower may
sort in front only when its feet are not above the player's (12,152 frames). A follower directly
south of the player covers the player's legs, which is correct depth, not a defect. **Celadon
elevator:** every floor in a scrambled order, with A, B, Start, Select, L, R and the D-pad spammed
until the ride hands control back; the dynamic warp must open on the chosen floor. **S.S. Anne
departure:** from `VAR_MAP_SCENE_VERMILION_CITY` 1 (the captain's state) the cutscene runs, the player
lands in Vermilion and walks, and the follower comes back out beside the player. **Silph Co. 5F**
after Giovanni (`FLAG_HIDE_SILPH_ROCKETS`): the Card Key opens door 1, the player saves beyond it,
soft resets and continues, walks back through, opens door 2 and takes the west pad to 3F, where the
follower comes out beside the player. Measured **68/68**; no defect found. Control:
`--env PW_TAMPER_SUBPRIORITY=1` zeroes the follower's subpriority each frame, the follower visibly
draws over the player's shoulder and a resident, and the draw-order check fails (3,352 frames, 67/68).

### `BikeShopsAcrossRegions.lua`

Rydel's Cycles in Mauville and the Goldenrod bike shop share `FLAG_RECEIVED_BIKE`, so one shop bike
across Hoenn and Johto is the rule: Rydel swaps the bike the player holds and the Goldenrod clerk
gives nothing to a player who has one. Goldenrod's first-visit setup cleared that flag with the rest
of its HnS reset list. The suite talks to Rydel for the Mach Bike and again to switch it for the Acro
Bike, walks into Goldenrod for the first time, talks to the Goldenrod clerk, then to Rydel, and reads
the Bag after each talk (quantities decoded with the encryption key). **Oracle:** the flag survives
the Goldenrod visit and the Bag never holds more than one bike. **Discrimination:** unfixed 16/18
(flag cleared; the clerk gives a Mach Bike beside the Acro Bike), fixed 18/18.
### `CyclingRoadAnyBike.lua`

Kanto's Cycling Road gates (Route 16 north entrance and Route 18 east entrance) let only
`FLAG_GOT_BICYCLE` through, so a player carrying a Mach or Acro Bike from Hoenn or Johto in the shared
Bag was stopped as a pedestrian. With only a Mach Bike (Route 16 gate), only an Acro Bike (Route 18
gate) and no bike (Route 16 gate), the suite walks west across each gate on foot. **Oracle:** with a
bike the player reaches the road on that bike (`gPlayerAvatar` Mach or Acro flag); with none the guard
still turns them back. **Discrimination:** unfixed 6/10 (both bike owners stopped at the counter),
fixed 10/10. Screenshots show the Mach and Acro riders on Routes 16 and 18.

### `PokegearKeepsHoennPokenav.lua`

Johto's mother gave the PokeGear by setting `FLAG_RECEIVED_POKENAV`, Hoenn's flag for Devon's PokeNav
scene. Every Hoenn Pokemon Center then ran `Common_EventScript_UpdateBrineyLocation` early, and the
next Hoenn arrival docked Mr. Briney and Peeko at the cottage while Peeko was still missing. The suite
crosses the hub's Johto gate, gets out of bed, sets the wall clock and walks downstairs for the
mother's scene; then, with the first Hoenn badge and a party, enters the Rustboro Pokemon Center,
leaves by Hub Pass and comes back through the Hoenn gate (team prompt: keep the party), and visits the
cottage. **Oracle:** the PokeGear works (`FLAG_SYS_POKENAV_GET`), `FLAG_RECEIVED_POKENAV` stays clear,
`VAR_BRINEY_LOCATION` stays 0, and the cottage holds nobody but the player. **Discrimination:** unfixed
14/18 (Briney's shore recorded as 1, Briney and Peeko home at (2,6) and (6,3)), fixed 18/18.
### `SkyCharmMahoganySetup.lua`

Mahogany Town's first-visit setup (`MahoganyTown_EventScript_TownTrigger`: Lake of Rage Lance, the Rocket
hideout and Dragon's Den actors, Blackthorn's story state) ran only from coord events on Route 42's
east edge. The Sky Charm, unlocked in Johto at the sixth badge with Mahogany the next gym, flies over
coord events. With Johto badges 1 to 6 and the Sky Charm registered, the suite takes off outside Mt.
Mortar's east door on Route 42, flies east into Mahogany, lands at (10,9), then warps to the Lake of
Rage. **Oracle:** `VAR_MAHOGANY_TOWN_STATE` reaches 1, `FLAG_VISITED_MAHOGANY_TOWN`,
`FLAG_HIDE_LAKE_OF_RAGE_LANCE` and `FLAG_HIDE_DRAGONS_DEN_CAVERN_LANCE` are set, `VAR_BLACKTHORN_CITY_STATE`
reaches 1, and no object stands on Lance's tiles (30,37)/(31,37). **Discrimination:** unfixed 6/12
(state 0, Lance and his Dragonite spawned at the lake), fixed 12/12.

### `LotteryTerminalLamp.lua`

The Goldenrod Radio Tower lottery terminal's lamp, checked against the prize variable and the daily
flag after every step at the counter. The clerk and the terminal are driven with real input. A real
draw wins the third prize: once the ticket number is on screen the lead's ID is set to share its last
two digits, and the Items pocket is full, so the clerk keeps the PP Up (gold lamp, the terminal names
it, still gold after leaving and returning, nothing given or taken by reading). With one slot freed
she hands it over once; the same day she refuses a second draw under a red lamp. The clock then
passes midnight with the player still at the counter. The clerk's script ran `dotimebasedevents`,
which reopens the draw, but only the terminal's own script redrew the lamp, so she offered the new
draw under the red "ticket drawn" lamp. The suite reads the lamp while her Yes/No is up, answers NO,
and ends with a seeded mash of the counter and terminal (`PW_LOTTO_SEED`). Measured **30/32** on the
unfixed ROM (the lamp is red at the offer and after NO) and **32/32** fixed.

`idle` (stress pass 13) draws once more, winds the clock past midnight and walks away from the
counter, then stands with control. The field's periodic time check (`Task_RunTimeBasedEvents`, every
8,192 frames) clears the daily flag, and the lamp must turn green with it. Before the fix it stayed
red until the counter or the terminal was used or the room was re-entered: **38/40** unfixed
(`lamp=used prize=0 drawn=false`), **40/40** fixed (Refs #1057).

Stress pass 14 adds the three ways past the #1057 fix, whose `RefreshMapForNewDay` only runs while
the player stands in this lobby. `otherroom` draws, leaves for the hub, lets the clock pass midnight
there and comes back: the map's own `ON_LOAD` script must put the lamp green on entry. `continue`
draws, winds the clock past midnight and saves before the field's periodic check sees it, then soft
resets: `CB2_ContinueSavedGame` runs `DoTimeBasedEvents()` before `InitMapFromSavedGame()`, so the
saved map view's red lamp must be overwritten by `ON_LOAD` on the continued field. `prizeday` wins a
prize into a full Items pocket and then lets the day turn over in the lobby: the held prize outranks
the reopened draw, so the refresh must leave the lamp gold, not green. **67/67**; no defect found.

### `LotteryCountersPerRegion.lua`

The Goldenrod Radio Tower lottery reused Lilycove's `FLAG_DAILY_PICKED_LOTO_TICKET` and its held-prize
vars `VAR_POKELOT_PRIZE_ITEM`/`_PLACE`, so a draw in one region closed the other counter for the day
and a prize held for a full Bag in one was handed out by the other. The suite talks to the Radio Tower
clerk and draws (Yes), then talks to the Lilycove clerk. **Oracle:** the Radio Tower draw leaves
Lilycove's flag clear, and the Lilycove clerk still offers a draw (a Yes/No prompt appears) and records
it. **Discrimination:** unfixed 6/8 (Lilycove answers "come back tomorrow"), fixed 8/8.
### `SkyCharmLockedGymDoors.lua`

Cinnabar's and Viridian's gym doors are locked only by a coord trigger on the tile in front of them
(the Secret Key at Cinnabar, the seventh badge at Viridian). The Sky Charm, unlocked in Kanto at the
third badge, skips coord events while airborne and could land on that tile, so one press of Up walked
into the gym. `CanLandOverworldFlight` now refuses a tile whose coord script would start on a step
there (`IsCoordScriptPendingAt`, which runs nothing). With Kanto's third badge and the Sky Charm
registered, the suite flies to each lock tile and presses Select, then lands beside it (south at
Cinnabar, west at Viridian, whose south tile is a ledge) and walks in. **Oracle:** the landing on the
lock tile is refused (still flying), and walking in never reaches the gym map. **Discrimination:**
unfixed 6/10 (landed on both lock tiles and walked into Cinnabar Gym and Viridian Gym), fixed 12/12.
`SkyCharmLanding` 10/10, `SkyCharmBikeAloft` 19/19 and `SkyCharmMahoganySetup` 12/12 on the fixed ROM.
### `HeldItemTradeEvolution.lua`

The trade evolutions that need a held item must work from the Bag. Link trade is compiled out and
the stores sell the Metal Coat, King's Rock, Dragon Scale, Up-Grade and both Deep Sea items to be
used like stones, but `I_USE_EVO_HELD_ITEMS_FROM_BAG` left them on `ItemUseOutOfBattle_CannotUse`.
Nine cases (Scyther and Onix with a Metal Coat, Seadra, Porygon, Slowpoke and Poliwhirl, Clamperl
with each Deep Sea item, Feebas with a Prism Scale) give the base species through the debug Give
menu and one item, then open the Bag, pick Use and the party slot and drive the evolution with A;
Kadabra with a Linking Cord is the control. Each must arm an evolution-stone use, evolve into its
trade evolution and spend the item. Measured **13/45** on the ROM before the first fix (Use printed
Dad's advice; only the control evolved) and **45/45** after it. The Feebas row was added in stress
pass 14: the Prism Scale alone had kept `EVO_HELD_ITEM_FIELD_FUNC`, so Feebas still could not become
Milotic from the Bag. **47/50** on `2bf503afeb`, **50/50** fixed. `--env PW_EVO_ONLY=<text>` runs
matching cases.
### `SageLiAfterHoennFlash.lua`

HM Flash is one item in the shared Bag, so `FLAG_RECEIVED_HM_FLASH` is one per world (Granite Cave in
Hoenn, Sprout Tower in Johto). Sprout Tower's Sage Li checked that flag before his battle, so a player
who already had Flash from Hoenn got his after-battle line and never fought him. The suite sets the
flag as Granite Cave leaves it, gives a level 50 party member, debug-warps to (11,4) in front of Li,
faces him and presses A. **Oracle:** a trainer battle starts (`gBattlersCount` > 0 with
`BATTLE_TYPE_TRAINER`). **Discrimination:** unfixed 1/2 (no battle), fixed 2/2.
### `BadgeSpeechRules.lua`

Badge speeches must state this build's badge rules: `B_BADGE_BOOST` is `GEN_LATEST`, so no badge
raises a stat, and `GetAttackerObedienceForAction` raises the obedience cap by 10 with every badge of
the active region. The Cerulean badge describer is talked to four times with real input and its
BOULDER, THUNDER, SOUL and VOLCANO rows must quote obedience up to level 20, 40, 60 and 80 and no
stat; Roxanne is talked to and battled (the win is forced once the battle starts, her gym trainers'
flags are set) and her STONE BADGE speech must quote level 20 and no ATTACK boost. Text is read
from `gStringVar4`. Measured **11/21** on the unfixed ROM (every row promised a stat boost) and
**21/21** fixed. `ValidateConfigRules.py` covers the other leaders' lines.
### `DiplomaRegionName.lua`

The Pokedex diploma must name the Pokedex of the region that awards it. Celadon's game designer
(Kanto, after `HasAllKantoMons`) and Lilycove's (Hoenn, after `HasAllHoennMons`) both call
`Special_ShowDiploma`, and `DisplayDiplomaText` printed Emerald's "HOENN" for both; pokefirered prints
"KANTO" there. Each designer is talked to with real input with every species caught but one from
outside the region (Chikorita, Bulbasaur), so the region completes and the National Dex does not; the
diploma text is read from `gStringVar4` and each diploma is shot, then a step proves control. Measured
**9/10** on the unfixed ROM (Celadon certified a HOENN POKéDEX) and **10/10** fixed.
`AuditEngineRegionText.py` lists the other engine strings that name a region.
### `FieldPoisonText.lua`

Field-poison advice must match `OW_POISON_DAMAGE` (`GEN_LATEST`: no damage outside battle). A party
POKéMON is poisoned the way a battle leaves it and walks 40 steps in the Petalburg Mart with real
input: its HP and poison must be unchanged. Then the Petalburg Mart man, the Vermilion Pokemon Center
man (chased along his wander row) and the Cherrygrove Mart boy are talked to with real input; their
lines, read from `gStringVar4`, must name poison and claim no HP loss or fainting while walking.
Measured **13/16** on the unfixed ROM (all three said it) and **16/16** fixed. The Rustboro school
notebook line is covered by `ValidateConfigRules.py`.
### `HmTmRulesText.lua`

The Rustboro Cutter's HM speech must match this build's move rules: TMs are reusable
(`I_REUSABLE_TMS`) and a POKéMON that can learn CUT may use it untaught
(`QOL_FIELD_MOVES_NO_TEACH`). The Cutter is talked to twice with real input (the HM gift, then the
repeat explanation); the explanation, read from `gStringVar4`, must not say "unlike a TM" and must
name "can learn CUT". Measured **4/8** on the unfixed ROM and **8/8** fixed. Route 14's Carter
(HM moves "can't" be forgotten, against `P_CAN_FORGET_HIDDEN_MOVE`) has no warp to reach him;
`ValidateConfigRules.py` covers his line.

### `RibbonTitleAfterDetour.lua`

The Info page's A Title prompt after the summary was left and re-entered from inside itself. The
Move Relearner returns in `SUMMARY_MODE_RELEARNER_BATTLE`, and a boxed Pokemon's START Rename returns
in `SUMMARY_MODE_NORMAL` with the box as the list. `CanChooseRibbonTitle` accepted only the box mode
and the normal mode over the live party, so the same Pokemon on the same page lost A Title (the
footer kept START Rename and A did nothing) until the summary was closed and opened again. With real
input the suite equips and clears a title as a control, opens the relearner from a party Charizard's
battle moves page, leaves with two Bs, walks back to Info and equips again; then does the same in a
Johto Pokemon Center PC around a one-letter rename of the boxed copy. The title must land on the
record shown, the other record must not change, and the rename must stick. Measured **21/23** on the
unfixed ROM and **23/23** fixed.

### `RibbonTitles.lua`

Preview, cancel, equip, and clear an earned ribbon title in the party summary. A wild double battle checks both equipped titles, including a 12-character nickname with the Artist Ribbon.

### `SummaryNoDynamaxRow.lua`

Dynamax and Terastal are off in this Gen 1-3 game (`B_FLAG_DYNAMAX_BATTLE 0`, no Dynamax Band,
Dynamax Candy, Max Soup or Tera Orb anywhere a player can reach), so the SwSh summary must not draw
a "Dmax Lv." row, a Tera type badge or the Gigantamax icon. With real input the suite opens a
Pokemon's summary from the Start menu party, from a PC box (Withdraw mode, Summary) and in the
Rocket HQ multi battle with Lance, where it also scrolls onto his Dragonite. The player's party and
the opened box carry the Gigantamax factor, seeded into their encrypted data. On each info page no
sprite may sit visible at the Tera badge position; on the seeded Pokemon's info and skills pages none
may sit at the Gigantamax icon position (114, 17); on each skills page BG2's tilemap row 11 must start with the
Ability label (tiles `0x7B`-`0x7E` of `page_skills.bin`, not the Dmax label `0x84`-`0x87`) and the
ability window must sit at tilemap row 11, directly under the stats. Measured **17/17**, and
**6/17** with `SWSH_SUMMARY_SHOW_DYNAMAX_LEVEL` and `SWSH_SUMMARY_SHOW_TERA_TYPE` back on. With the
Gigantamax checks: **25/25**, and **19/25** with `SWSH_SUMMARY_SHOW_GIGANTAMAX` back on (the icon on
the party, box and multi info and skills pages).
### `ExchangeCornerPurchases.lua`

The Battle Frontier Exchange Service Corner at the edges, all four clerks with real input (the two
side clerks across their side counters). From one savestate: 1 BP buys a Protein (1 BP) and 0 BP is
refused with the list coming back; 47 BP is refused for Leftovers (48) and 48 BP buys it; a full Items
pocket (debug Fill Pocket Items) refuses Leftovers, keeps the BP and ends the conversation; 16 BP buys
a Kiss Poster and a full poster inventory refuses it the same way; 255 BP is refused for the Blastoise
Doll (256) and 256 buys it. BP, bag counts and `gDecorationInventories` are the verdict. Measured
**42/42**; no defect found.
### `GymPuzzleSaveContinue.lua`

Start-menu save, soft reset and Continue in the middle of gym puzzles. Continue runs ON_LOAD but not
ON_TRANSITION, so state must come back from saved vars, flags and temp vars. Blackthorn: coord
trigger 1 builds bridge 1, save, Continue, walk it, trigger 2 builds bridge 2, save, Continue, walk
it. Vermilion: the first switch's trash can (`VAR_TEMP_0`) half-opens the beam, save, Continue, the
second can (`VAR_TEMP_1`) opens both beams (the walk re-plans around trainers who stepped in).
Cinnabar: quiz 1 answered Yes opens its door. Saffron: after a warp tile. Ecruteak: on the invisible
floor. Goldenrod, Azalea, Olivine, Cianwood: a few steps in. Map, tile and puzzle metatiles must match
across Continue. Trainer battles on the way are won by setting the foe's HP to 1. Measured **53/53**,
and the Vermilion case 10/10 at seven RTC values (seven different switch pairs); no defect found.
`--env PW_GYM=<name>` runs one gym.
### `BoxRenameStress.lua`

The SwSh PC box rename. An empty name (Backspace past the start, then OK) keeps `BOX1`; the Select
page cycle returns to upper case; eight W's fill the name and the ninth A press saves exactly eight
(screenshots of the title bar and the Jump view); four seeded mash sessions across the naming and
storage screens leave all 14 names terminated within nine bytes; the names survive a Start-menu save,
soft reset and Continue byte for byte. Measured **13/13**; no defect found.
### `FrontierPassStress.lua`

The Frontier Pass with five symbol states seeded through `FLAG_SYS_<FACILITY>_SILVER/GOLD` (none, all
silver, all gold, mixed, gold without silver) and 0 to 9,999 BP. Each case opens the pass from the
Start menu, zooms and flips the Trainer Card, zooms the Frontier map and walks its facility list both
ways, points at Battle Record with no record, then mashes 2,500 seeded presses; the pass must return to
the field with no crash. Hover descriptions, symbol placement and colours were checked by eye.
Measured **11/11**; no defect found.
### `MasterRankMuseum.lua`

Manual (about 160 seconds, needs `--timeout 1200 --env PW_MAX_FRAMES=1500000`). A Master Rank win in
all five contest categories through the real contest flow. Setup maxes a Milotic's conditions and
sheen, gives it each category's Hyper ribbon (substructs re-encrypted with a fresh checksum) and leaves
`FLAG_HIDE_LILYCOVE_MUSEUM_CURATOR` and `VAR_LILYCOVE_MUSEUM_2F_STATE` as following the 1F curator does.
Each category: receptionist, Enter, Master Rank, category, Milotic, a different move each turn, accept
the artist. A category is retried until a win scores the artist's 800 points; each must leave the
Master ribbon and the painting flag. The museum 2F must then hang five different paintings and the
curator must give the Glass Ornament. Measured **27/27**; no defect found.

### `RelearnerFanfareMusic.lua`

Teaching a move left the music paused, and the next door to a map with other music held the screen
black forever. `LearnMove` (`src/chooseboxmon.c`) played the level-up fanfare and handed input back
at once. `PlayFanfare` pauses the BGM, and `Task_Fanfare` resumes it 80 frames later. Forgetting a
move for a second one inside those frames goes through the summary and back into the relearner, and
`CB2_InitLearnMoveReturnFromSelectMove` calls `ResetTasks`. That killed `Task_Fanfare` and left the
BGM paused. A door then waits in `FadeOutMapMusic` for a paused song to stop, so `Task_WarpAndLoadMap`
never warps. Same-music doors un-pause it, which is why it hides indoors. `LearnMove` now holds until
the fanfare ends, as Emerald's relearner did. With real input in Fallarbor below the Pokemon Center
door the suite opens Start, POKeMON, the lead Charizard (three moves), Summary, the battle moves page
and the relearner (Start). It teaches the first move, mashes A at Instant text through a second
teach that forgets a move, backs out and walks into the Center. **Discrimination:** unfixed 9/11
(BGM status `0x800001FF`, black screen at the Center door), fixed 11/11. Found by
`InputSpamStress`'s dig mash at `PW_SPAM_BASE=1` on the stress-6 integ3 build.

### `FanfareResetTasksMusic.lua`

A fanfare cut short by a menu left the music paused, and the next door to a map with other music held
the screen black forever. `PlayFanfare` pauses the BGM and `Task_Fanfare` resumes it when the fanfare
ends, but every menu and field return calls `ResetTasks`, which killed the task. `RelearnerFanfareMusic`
covers the one caller that handed control back early (#624); this suite covers the class at the sound
layer. `MapMusicMain` (`src/sound.c`) now finishes the count of a fanfare whose task is gone and
resumes the BGM itself. In Fallarbor below the Pokemon Center door a script plays the 710-frame
`MUS_AWAKEN_LEGEND` fanfare and ends without `waitfanfare`, standing in for such a caller. With real
input the suite opens Start and POKeMON (the party menu's init calls `ResetTasks`), backs out, waits
out the fanfare and walks into the Center. **Discrimination:** unfixed 7/9 (BGM status `0x800001FF`,
black screen at the Center door), fixed 9/9.

### `BattleBgFloors.lua`

Kanto Gym Leaders fought on the plain Gym building floor while Hoenn and Johto Leaders got the
Leader stadium floor from #634. `GetBattleEnvironmentOverride` (`src/battle_bg.c`) picks
`BATTLE_ENVIRONMENT_LEADER` from the opponent's trainer class and listed `TRAINER_CLASS_LEADER` and
`TRAINER_CLASS_LEADER_JOHTO` but not `TRAINER_CLASS_LEADER_FRLG`, so Brock and the other Kanto
Leaders fell through to the Gym map scene. The suite gives one Pokemon, warps beside Roxanne,
Bugsy, Camper Liam and Brock, faces them and presses A, then reads BG palette banks 2-4 against the
authored palette in ROM: the Leader stadium palette for each Leader, the Gym building palette for
Liam as the control. Liam goes before Brock because beating Brock marks him beaten.
**Discrimination:** unfixed 17/18 (Brock's field is `BuildingGym`), fixed 18/18.
### `RelearnerPaymentRegions.lua`

The Johto and Kanto move relearners charged for the wrong lessons. Blackthorn's relearner (one Heart
Scale) and the Two Island Move Maniac (two Tiny Mushrooms or a Big Mushroom) came from decomps whose
relearner zeroed `VAR_0x8004` on a give-up and put the number of relearnable moves in `VAR_0x8005`.
This build's relearner reports the lesson in `VAR_RESULT`, leaves `VAR_0x8004` as the chosen party slot
and sets `VAR_0x8005` nowhere. Giving up on any Pokemon but the first took the payment, a lesson for
the first Pokemon was free and reopened the chooser, and a Pokemon with nothing to relearn opened an
empty list that charged on the way out. Both scripts now set the level-up list, ask
`Special_HasMoveToRelearn` and branch on `VAR_RESULT`, as Fallarbor's does; `ValidateConfigRules.py`
fails on any script that tests `VAR_0x8004` after `TeachMoveRelearnerMove` or `VAR_0x8005` after
`ChooseMonForMoveRelearner`. With real input in each house (two Charizard knowing three moves and a
level 5 Magikarp) the suite gives up from the second Charizard's list, picks the Magikarp, then
teaches the first Charizard a move. **Discrimination:** unfixed 13/25 (the give-up and the Magikarp
each took a payment, the lesson was free in Blackthorn and unaffordable in Two Island), fixed 25/25.
### `FanfareInterruptStress.lua`

Coverage for #627 across the interruptions a player can cause. In Fallarbor below the Pokemon Center
door a script plays the 710-frame `MUS_AWAKEN_LEGEND` fanfare and ends without `waitfanfare`, and the
suite interrupts it with real input: walking straight into the door, the lead's Summary from the party
menu, the Bag, a Save from the Start menu, a three-page message mashed with A and B, a wild battle
started and fled, a debug warp away and back, and (after a save) a soft reset that continues. After
each one the player walks into the Center, whose music differs from the town's. Each case fails on a
crash screen, a door that never loads the Center, a BGM still paused once the fanfare's length has
passed, the town's song still playing, or the fanfare's music player (`gMPlayInfo_SE2`, now exported
by `GenLuaSymbols.py`) still playing. `PW_FANFARE_ONLY=<text>` runs matching cases. Measured
**58/58**. With #627's `src/sound.c` change reverted, the Summary case stuck at the door with BGM
status `0x800001FF` and the run stopped at **11/15**.

### `FrontierTutorPayment.lua`

The Battle Frontier move tutors must take Battle Points exactly when a move is learned. #628 made
every tutor reusable; the Lounge 7 tutors already were, but no suite drove their payment. With real
input at the left tutor (Soft-Boiled, 16 BP) the suite tries one point short (refused before the
chooser), exactly 16 with B in the storage chooser, a Magikarp that cannot learn it, a four-move Mew
that declines to forget a move, a one-move Mew that learns it (16 BP taken, once), and a second visit
at 0 BP. Every way out but the lesson must leave the balance alone. Battle Points are written to
`SaveBlock2` at the `frontier.battlePoints` offset from an `offsetof` probe (3768), which the suite
first checks against the debug menu's Max Battle Points. Measured **17/17**; no defect found.
### `BattleBgMultiIntro.lua`

The Battle Tower multi battle beside an NPC partner opened with garbage: orange and white stripes
over the player half and smeared platform pieces over the opponent half. `BattleIntroSlidePartner`
draws its intro on BG1 and BG2 with char base 2, the Frontier background's tiles, from
`gMultiBattleIntroBg_Opponent/Player_Tilemap`. Those tilemaps are crops of the building background
tilemap (opponent: rows 0-9; player: rows 10-13 lowered six rows, row 2 as filler), and #634
replaced the building art with a 48-tile set, so crops of the old tilemap named tiles up to 98.
`ValidateBattleScenes.py` now derives both intro tilemaps from the Frontier background and fails
when they differ (`--write` regenerates them); the rule reproduces the vanilla files from the old
art exactly. The suite takes the real Lv. 50 multi challenge, accepts partner 5 in the partner
room and rides to the battle room. While BG1 and BG2 use char base 2 it reads VRAM: BG1 rows 0-9
must equal BG3 (screen 26), BG2 rows 16-19 must equal BG3 rows 10-13, and no intro entry may name
a tile past the 48-tile set. **Discrimination:** unfixed 10/13 (635 opponent and 256 player
entries differ, max tile 98), fixed 13/13.
### `BattleBgSpecialScenes.lua`

Coverage for the backgrounds #634 only rendered offline: the Champion stadium and the Groudon,
Kyogre and Rayquaza fields. Each battle starts through its real trigger: the Terra and Marine Cave
coord events (both caves' ON_TRANSITION scripts show the undefeated legendary), a talk to the
resting Rayquaza with Sky Pillar state 2 and the cry done, a walk in from the door and a talk to
Johto's Lance, and the Hoenn and Kanto Champion rooms' entry scenes after a warp through the door.
Each case compares BG palette banks 2-4 with the authored palette in ROM and takes a screenshot;
legendaries are beaten and Champions are lost on purpose, so no Hall of Fame runs between cases.
Measured **26/26** on master. No defect found.
### `HofCreditsMash.lua`

The Hall of Fame and what follows it in all three regions, after #636 deleted the FRLG title screen
and credits. The endgame credits themselves were dropped on purpose in f167155ff9, so every region
soft resets to the title after the induction screen: Hoenn and Johto through `GameClear` and the
Emerald Hall of Fame (`StartCredits`), Kanto through `EnterHallOfFame` and the FRLG Hall of Fame
(`SetWarpsToRollCredits`). Each case enters the room through a debug warp, lets the room's own
ON_FRAME script start the ceremony and mashes a seeded stream of single buttons until the copyright
screen, intro, title or main menu. It then continues from the title with real input and checks the
landing (outside Brendan's or May's door in Littleroot, New Bark at (20,12), Pallet at (6,8)), the
runtime region, the party, that control returns and holds for 30 frames and that the player can walk.
Kanto plays its post-league Oak rating scene on the Continue, about 1,100 frames; the first Hoenn
induction plays Birch's doorstep scene, which ends in his lab. Three Hoenn cases soft reset 2, 40 and 400 frames into the Hall of
Fame screen, holding the chord through the save, which disables the reset. Continue then loads the
hub save made beforehand (the reset beat the save) or the respawn. `SaveBlock2.currentRegion` stays
`REGION_NONE` until the first hub gate-cross, which a debug warp never makes, so the suite reads
`gCurrentRegion`. `PW_HOF_ONLY=<text>` runs matching cases; `PW_HOF_SEED=<n>` reseeds the mash.
Measured **56/56**. Master before the Hoenn landing moved outside scores **52/56** (the four Hoenn
landings are in the bedroom).

### `FrontEndSoftReset.lua`

Soft reset at every stage of the front end after #636 removed the FRLG title, the expansion intro and
the quickstart. With no save it resets on the copyright screen, inside the intro (no mash there,
because Select skips it), on the World title, the main menu, the new-game speech, the gender choice
and the naming screen. Each reset must reach the front end and the title with no crash screen, and
the main menu must still open on NEW GAME afterwards (`gSaveFileStatus` unchanged). A seeded mash of
B, Select, L, R and the D-pad runs on the intro and title before each stage. Then a new game reaches
the hub, Set Party gives a team, the game saves from the Start menu, and the reset is pressed in the
field, on the main menu with a save and 1, 20, 45, 90 and 150 frames after CONTINUE. Every Continue
must land on the saved tile with the saved party hash and give control back. Measured **74/74**; no
defect found.

### `MapPopupStress.lua`

Map-name pop-ups after #636 left `src/map_name_popup.c` Gen 8 only. In each region the player walks
across an outdoor seam and back, then crosses it ten more times one step at a time, so each pop-up
arrives while the last is still sliding: Oldale and Route 103, Lavender and Route 10, New Bark and
Route 29. Route 101 and Pallet are avoided because their own scripts get in the way on a fresh game
(Route 101's ON_FRAME sets `FLAG_HIDE_MAP_NAME_POPUP` until Birch's rescue; Pallet's north exit runs
Oak's lab scene). Then the player leaves Oldale's first house, steps back into its door while OLDALE
TOWN slides in and comes out again, and debug warps land in Olivine (rain), the Lake of Rage
(thunderstorm) and Mt Chimney (ash). After every burst the pop-up task must end by itself and leave
WINOUT `0x0101`, WIN0H `0x00FF` and BG0HOFS 0 as the map loader set them, and each new outdoor map
must start a pop-up (watched from the warp itself, because `F.warpTo` idles past it). Measured
**52/52** at the runner's default 07:00 in-game and at 22:00 in-game (`--rtc 1704164400`; the
game clock runs five hours behind the RTC); no defect found.
### `BattleBgMoveAnims.lua`

Coverage for #634's backgrounds under move animations, weather and terrain. Real battles across the
new art: tall grass by day (20 moves) and night, Ice Path, snowy Mt. Silver at night (snow weather),
Rusturf Tunnel (fog is scenery since #646, so no terrain), a Route 41 thunderstorm while surfing (rain and
Electric Terrain) at night, underwater, the Route 111 desert at night (sandstorm), long grass,
Pokemon Tower's ghost battle, the Kanto, Johto and Hoenn Safari Zones, a plain-ground trainer at
night, the Route 104 twins double, and Roxanne's and Bugsy's stadiums. Wild battles start by walking
encounter tiles, trainer battles by talking. Each turn the suite writes the move into the battler's
four slots and makes both sides sturdy (No Guard, 1 Atk, a Focus Sash on the foe, Splash in the foe's
four slots so it can neither faint nor confuse the player), then picks it with real input. After every turn BG palette banks 2-4 (unfaded and faded), the BG3 tilemap, every tile it
names, the BG3 scroll and BG3CNT must equal the first action menu's; the moves that fade to their own
background (Psychic, Night Shade, Shadow Ball, Crunch, Sky Attack, Cosmic Power, Fissure) must have
drawn it; the battlefield holds one state through the intro unless overworld weather sets a terrain;
and after the battle the field's BG banks 0-12 equal those it left, both read between lightning bolts
(skipped on Route 111, whose sandstorm coord events start a weather fade the battle interrupts).
`BGS_CASE=name,...` runs a subset. Measured **274/274** on master. Before Splash and the bolt wait the
result hung on the RNG's phase: Route 41's return read a lightning flash (`@0 0000->2104`), Pineco's
Bullet Seed fainted Marshtomp in Bugsy's gym, and Tentacool's Supersonic stopped Fissure or Sky Attack. Control: a build whose `LoadDefaultBg` drops the captured
presentation before redrawing scored 228/262 (every night, Ice Path and Mt. Silver restore failed).
No defect found.
### `OverworldFogBattle.lua`

Every battle on a fog map started under Misty Terrain for the whole fight, on the pink Misty Terrain
background. `B_OVERWORLD_FOG` (`include/config/battle.h`) was the expansion default `GEN_LATEST`, so
`FIELD_EFFECT_OVERWORLD_TERRAIN` (`src/battle_util.c`) turned the map's fog into Misty Terrain. Gen 3
fog was scenery, so Flannery's burns failed against grounded Pokemon, and so did status moves at
Groudon, Kyogre, Mt. Pyre, Rusturf Tunnel, Pokemon Tower, Lost Cave, Seafloor Cavern, Cave of Origin
and the Lugia chamber. The toggle is now `GEN_3`, and `ValidateConfigRules.py` lists every fog map
while it diverges. With real input the suite walks into wild battles in Rusturf Tunnel and on
Pokemon Tower 3F (the ghost) and talks to Flannery in the Lavaridge Gym. At the first action menu it
checks the map's fog is up, then that `gFieldStatuses` holds no terrain, `gBattleWeather` no fog,
and BG palette banks 2-4 equal the day palette the battle's captured presentation points at.
**Discrimination:** unfixed 22/31 (`gFieldStatuses=0x80`, the Misty Terrain palette), fixed 31/31.
### `SafariActionMenu.lua`

Kanto's Safari battle menu offered POKeBLOCK and GO NEAR, then threw bait and a rock. The engine
already plays FireRed's Safari in Kanto (`HandleAction_ThrowPokeblock` and `HandleAction_GoNear` in
`src/battle_util.c` throw bait and a rock there, and `gText_SafariZoneMenuFrlg` names them), but the
BW battle UI (#339) drew its action box from one Safari row in every region
(`BattleUI_PopulateActionBox`, `src/bw_battle_ui.c`). Kanto now draws BALL, BAIT, ROCK, RUN. Johto
keeps Emerald's POKeBLOCK and GO NEAR on purpose: pokemonHnS's Safari Zone gate lends a Pokeblock
case and refuses entry without one. The suite gives one Pokemon, the Safari state `EnterSafariMode`
leaves, and the Pokeblock case in Johto and Hoenn only. With real input it starts a wild battle in
each zone, reads the action box's label tiles per choice, and picks the second and third choices.
Kanto's second throws BAIT with no case opened and its third throws a ROCK; Johto's and Hoenn's
second opens the Pokeblock case (B returns to the menu) and their third creeps closer. BALL and RUN
match across regions, Johto's labels match Hoenn's, and Kanto's middle two differ.
**Discrimination:** unfixed 27/29 (Kanto's middle labels are Hoenn's), fixed 29/29.
### `SpinTileFollowerMenu.lua`

A Start menu opened on the frame a spin tile stops the player, with a Pokemon following, froze the
game once the menu closed. `PlayerGoSpin` (the FRLG spin tiles in Rocket Hideout and Viridian Gym)
leaves `COPY_MOVE_WALK_FAST` as the player's copyable movement, and the follower's handler for it
(like those for WALK_FASTER, SLIDE, JUMP and JUMP_IN_PLACE) was a copy-the-player NPC routine that
took its direction from `GetCopyDirection` with the follower's `directionSequenceIndex`, which is 0
for a follower. The direction came back `DIR_NONE` and `GetCollisionAtCoords` called
`gOppositeDirectionBlockedMetatileFuncs[-1]`, the word 7 in front of the table. The follower now
uses its trail-following `Step` handler for those movements (`Idle` for jump in place). The player's
next step normally replaces the copyable movement first, and the follower stays hidden while the
forced-move flag is up, so it takes the menu on the landing frame plus a screen that rebuilds the
field. With a Lapras following, the suite rides from Rocket Hideout B2F (16,6) through six spinners
to the stop tile (1,4), presses Start on alternate frames once on it (both phases) until the menu
opens with the spin's copyable movement still set, then either closes the menu (control) or opens
the Trainer Card, backs out and closes it. The play-time counter must keep advancing, the player
must step off the tile and the follower must come back beside the player. **Discrimination:**
unfixed 11/14 (play time frozen, the frame still showing the menu icons), fixed 14/14. Found by
`ChaosWalk` in the hideout.
### `EggHatchMash.lua`

Egg hatches started by a real step and mashed through. Each scenario gives Eggs with `giveegg`,
sets their remaining cycles to 0 in the encrypted party data (checksum kept) and the Day Care step
counter one short of a cycle, so the next step runs the game's own hatch check. A seeded mash of A,
B, Start, Select, L, R and the D-pad drives the step and the whole scene, nickname prompt and naming
screen included. Scenarios: an Egg leading on foot in Ecruteak with a Lapras behind, two Eggs on
the next two cycles, a hatch while surfing in Sootopolis and one on the Mach Bike on Route 119.
After each: no crash, control returns, the party count is unchanged, every hatched slot decrypts to
the Egg's species with a valid checksum and no Egg bit, surfing stays surfing, and a shown follower
shows the lead. Measured **36/36**; no defect found. `PW_EGG_ONLY=<text>` runs matching scenarios
and `PW_EGG_BASE=<n>` reseeds.

### `HofMash.lua`

Every region's Hall of Fame mashed from the room's arrival script to Continue. Each case warps onto
the room's arrival tile (as the Champion's room leaves the player) with a six-Pokemon party and a
follower and mashes A, B, Start, Select, L, R and the D-pad through the walk in, the speech, the
record machine, the induction screen, its save and the soft reset that replaced the credits. The
mash stops when the intro or title comes up, so it never reaches New Game; the run then boots and
Continues. Checks: no crash, the induction ended in the soft reset, control after Continue at the
region's home (Pallet Town, Littleroot Town outside the player's house, New Bark Town), read before
any input because Hoenn's first induction then plays Birch's doorstep scene, and the same party in
the same order (the first induction adds the Champion Ribbon, so the check compares personality, OT
and level). Measured **16/16**; master before the Hoenn landing moved outside scores **15/16**. `PW_HOF_ONLY=<text>` runs matching regions.

### `ChaosWalk.lua` (manual)

Seeded, goal-directed play through transition-dense places, with button noise on every frame. A Lv100
party (Lapras leads with Surf and Ice Beam) under a long Repel, every badge, the HM tools and a Mach
Bike or the Sky Charm on Select. In each of 27 locations (Johto, Kanto and Hoenn towns, caves, spinner
and warp-pad gyms, Sky Pillar, and nine Sky Charm flights) a walker reads the live map grid and the
header's warps, plans a path to a random warp or open tile and holds each step, while the noise taps
A, B, Start, Select, L and R. After every map change, walk and landing it waits for the field and
checks: the game keeps running (play time advances), the player object sits on the saved tile and a
passable block, and a shown follower stands next to the player on a passable block. It found the
spin-tile follower freeze (`SpinTileFollowerMenu`, #645): master `d3b55bb` scores **26/27** (the
game frozen in Viridian Gym) and the battery stops there; with the fix it scores **82/82**. It also
found a follower left standing in a Mauville Gym barrier that a switch turned on behind the player
(`MauvilleGymFollowerBarrier`); that case now fails like any other walled follower. Each location
ends by waiting up to 30,000 frames for the field with control. It presses B to close what is open
and presses A only after three B presses have changed nothing. The old wait (8,000 frames, A on every
fourth press) failed games that were still running. With `PW_CHAOS_BASE=104729` the walk met Rose and
Deandre's double on Route 118 on its last step, and the battle needed 8,477 frames to hand back the
field. The old wait ran out in Rose's defeat text (**81/82**, the pre-removal ROM too). The longer
wait alone scores **82/82**, and freezing the text printers once that battle is won still fails the
check. Elsewhere the A cadence locked into a 120-frame loop: A opened the Bag from the start menu, B
closed it, and the next B fell in the fade before the start menu came back. The default seed scored
**81/82** (Silph Co) and `PW_CHAOS_BASE=31337` **78/82**. With both changes the default seed, 104729,
7 and 31337 all score **82/82** on master `ab414c43dd`. On the pass-10 integration ROM
`PW_CHAOS_BASE=1618033` scored **81/84**: the walk left Sky Pillar 1F onto the outside door at (14,5)
while the door was still closed (`MB_SKY_PILLAR_CLOSED_DOOR`, a solid block), because the debug warp
into the pillar skipped `FLAG_WALLACE_GOES_TO_SKY_PILLAR`. In the game the Cave of Origin sets that
flag before anyone can enter, and the door opens on load from then on, so the setup now sets it.
Replayed from its savestate with only that flag set, the location walks out through the open door and
passes. `PW_CHAOS_BASE=99991` scored **81/83**: the walk ended on Route 6 just after a ledge jump,
with the follower on the ledge top two tiles back. The follower waits there until the player's next
step and then jumps the ledge, as in pokeemerald-expansion, so the check now accepts a follower two
tiles straight back across a ledge that jumps toward the player. From that frame it still fails a
follower frozen there through the next step, one on the ledge tile, one two tiles along the row and
one three tiles back. With both changes the default seed, 104729, 7, 31337, 1618033, 99991 and
8675309 all score **82/82** on that ROM. Manual because the noise makes the route a function of
every frame count, so any
build change re-rolls it. `PW_CHAOS_ONLY`, `PW_CHAOS_BASE`, `PW_CHAOS_HOPS`, `PW_CHAOS_FRAMES`,
`PW_CHAOS_SAVE` (a savestate before each location) and `PW_CHAOS_LOAD` (replay one location from
one) are documented in the file. The whole battery needs `--env PW_MAX_FRAMES=900000`.
### `JohtoBadgeFieldMoves.lua`

Johto's field moves on Johto's own badge order: Flash and Rock Smash at the Zephyr Badge, Cut at
Hive, Strength at Plain, Surf at Fog and Fly at Storm. Falkner and Sage Li say the ZEPHYRBADGE lets
FLASH work, Bugsy and the Ilex charcoal master say CUT needs Azalea's badge, Whitney's gym guide
says the PLAINBADGE unlocks STRENGTH, and Chuck's wife says FLY needs Cianwood's badge; pokemonHnS
gates the same way and also allows ROCK SMASH from the ZEPHYRBADGE. `sFieldMoveBadges`
(`src/field_move.c`) is now the one table of badge per HM per region, read by the field-move gates
and the regional Center reachability rules (`src/regional_centers.c`). A Mew that knows FLASH, ROCK
SMASH, STRENGTH and FLY is driven with real input: FLASH from the party menu in Dark Cave (refused
with no badge, lights the cave with the Zephyr Badge), A on a Cianwood rock (described with no
badge, smashed with Zephyr), A on Violet's Cut tree (described with Zephyr only, cut with Hive),
FLY from the party menu with five badges (the fly map opens), and A on a Union Cave boulder with
three badges (STRENGTH turns on). Messages are read from `gStringVar4`. **Discrimination:**
unfixed 14/22, fixed 22/22. `JohtoGoldenrodArrival` gained a case: the Cut gift before Bugsy no
longer counts as past Ilex Forest, so that arrival lands at New Bark, not at Goldenrod north of a
tree the player cannot cut (unfixed 12/13, fixed 13/13).
### `RoamerContinue.lua`

A roaming Latias across Save and Continue. Continue moves every roamer to a new location set
(`UpdateMiscOverworldStates`, as in Emerald) but the save also restores the roamer's overworld
object, so the Latias the player saved next to was still on screen while the roamer was elsewhere.
Talking to it ran `StartWildBattleWithOWE`, whose roamer branch needs the roamer on this map, so it fell
through to an ordinary wild battle: a fresh Latias at full HP, unparalysed and catchable, while the real
one kept roaming. Walking into it took the other path, which removed the object. Both paths now call
`MeetRoamerOWE` (`src/wild_encounter_ow.c`): the object the player meets is the roamer, so the roamer is
brought to this map, and an object whose roamer no longer roams (or whose slot holds another species)
leaves. Setup gives a level 100 Jolteon that knows only Nuzzle, runs the Lati TV special and beats
Route 117's trainers by flag. With real input on Route 117 the suite meets the roamer in the grass
(Nuzzle chips and paralyses it, then it flees), then: saves with the roamer pinned to Route 117,
continues after a soft reset and meets it again; and twice (soft reset, power cut) saves with the
overworld Latias in view, continues and talks to the restored Latias. Every meeting must be a roamer
battle on the saved HP and paralysis, and Latias must keep roaming. The roamer's EWRAM map is pinned
to Route 117 while seeking (its map is random and re-rolled on every map change), never after a
Continue that is under test. **Discrimination:** unfixed 23/24 (the power-cut case talks to a fresh
level 40 Latias, `gBattleTypeFlags` 0x4, full HP, no status), fixed 24/24. Whether the soft-reset case
also fails on the unfixed build depends on where Continue sends the roamer. `PW_ROAM_ONLY=<text>` runs
matching scenarios.
### `PokeblockFeedScene.lua`

The Pokeblock feeding scene (`src/pokeblock_feed.c`), which #634 gave a private copy of the old
building tiles and Frontier palette, had not been seen running since. Setup gives a Zigzagoon and a
Torchic, the Pokeblock Case (registered on Select) and seven Pokeblocks written into
`SaveBlock1.pokeblocks` the way `AddPokeblock` leaves them. With real input on Route 117 the suite
opens the case with Select, picks the block, USE, the Pokemon and YES, and watches the scene by its
callbacks: a red block to Zigzagoon at normal pace, a blue block to Torchic and three gold blocks to
Zigzagoon under a seeded mash of A, B and Start. Each feed must run the scene, take exactly one block,
raise the condition by the block's flavour and the sheen by its feel (decrypted from the EV
substruct), show the condition results and return to the case and the field. The third gold block
takes Zigzagoon's sheen to 255, and a fourth must get "It won't eat anymore..." with no scene and the
block kept. Screenshots of the background, the toss, the results and the case are kept; the
background matches the pre-#634 assets byte for byte (`feeding_bg.pal` differs only in line
endings). `PW_PB_SEED=<n>` reseeds the mash. Coverage; no defect found: **30/30**.

### `BlenderFullCase.lua`

The Berry Blender in Lilycove's Contest Lobby against a full or nearly full Pokeblock Case. Setup
gives a Pokemon, the Pokeblock Case and five Cheri and five Pecha Berries, and writes the case's
blocks into `SaveBlock1.pokeblocks`. Talking to the two-person blender, every Yes/No, the Berry from
the Bag, the blending (A taps) and the "blend another?" prompt are real input. With 40 blocks the
script must refuse before the blender starts ("Oh, but wait a second here... Your POKeBLOCK CASE is
full"): no Berry taken, the case unchanged. With 39 one blend must take exactly one Berry and put the
new block in the last slot, and blending again must print "Your POKeBLOCK CASE is full." and return to
the field. With 38 two blends must take two Berries and fill the case. Coverage; no defect found:
**14/14**.

### `DaycareFullWithdraw.lua`

Day Care withdrawal with a full party and a full PC at Route 117, Route 5, Four Island and Route 34.
Each Day Care takes a real deposit through its own script and the storage picker (two Pidgey and a
Rattata, since Hoenn's lady refuses to leave one battler). Then the party is filled to six, debug Fill
PC Boxes Fast fills all 420 box slots and the wallet holds 50,000. Asking for the Rattata back must
give the no-room line with no money taken, the Rattata still in the Day Care, the party and the PC
unchanged and control back. As a control, with the party cleared to one Pokemon the same answers take
the Rattata back for a fee, which also empties the Day Care for the next counter: Route 117, Four
Island and Route 34 share `SaveBlock1.daycare`. The suite reads each message from `gStringVar4`,
line breaks included: Route 117, Four Island and Route 34 run the same script and must print the same
"raise one more?" offer, greeting and "Your POKéMON team is full." refusal; Route 5 must print its
own no-room line. Four Island said "party" and broke three other lines differently, so master scores
**51/54** and the aligned text **54/54**. `PW_DCFULL_ONLY=<text>` runs matching Day Cares.

### `BerryDecorFull.lua`

Full storage at harvest and gift time. Berry trees in all three regions (Hoenn Route 117's Wepear,
Kanto Route 11's Persim, Johto Route 30's Lum, all seeded ripe by the new game) with the Berries pocket
filled by debug Fill Pocket Berries (46 stacks of 999). Each tree is talked to and YES picked three
times: with the tree's Berry as a full stack, with that slot holding a Rowap Berry so the pocket has
no room for it, and (control) with the stack at 990. The first two must print "The BAG's BERRIES
POCKET is full." and leave the pocket and the tree's berry, stage and count unchanged (talking clears
the sparkle bit, as designed); the control must add the tree's count and empty it. Then Lanette's
house on Route 114 with every decoration category full: her Lotad Doll must be refused ("There's no
room left for another LOTAD DOLL") with no doll and `FLAG_RECEIVED_DOLL_LANETTE` clear, and after one
doll slot is freed the next visit gives it and sets the flag. `PW_FULL_ONLY=<text>` runs matching
scenarios. Coverage; no defect found: **41/41**.

### `WhiteoutSaveContinue.lua`

Whiteout, then Save and Continue, in Hoenn, Kanto and Johto. The respawn is set by warping into the
region's Pokemon Center (Oldale, Viridian, Cherrygrove); outside in the town a real scripted wild
battle against a level 50 Raticate knocks out a lone level 5 Magikarp that knows only Splash. After
the whiteout the field must be back at that Center with control, the party healed, 40 taken from the
10,000 wallet, and the map's music playing unpaused. Then a Start-menu save, a soft reset and
Continue must restore the map, tile, money, party HP, follower state and music, the player must be
able to walk, and the follower (hidden while the nurse heals) must come out on the first step.
`PW_WOSC_ONLY=<text>` runs matching regions. Coverage; no defect found: **49/49**.
### `ContinueDarkCave.lua`

Save and Continue in a Flash-dark cave, standing on an arrow warp. Dark Cave's Route 31 mouth
(14,20) is an arrow warp: the player lands on it and leaves by pressing Down on it. A Mew that knows
FLASH leads, with the Zephyr and Hive Badges. **Dark, on the warp tile (soft reset):** the map,
tile, facing, song, follower, saved region and the dark flash level come back, control returns,
and Down on the tile still leaves for Route 31. **Lit (power cut):** FLASH is used from the party
menu with real input, the player steps off the mouth and saves; `FLAG_SYS_USE_FLASH` and the lit
flash level come back, the player walks, and leaving for Route 31 (outdoors) turns Flash off.
Measured **30/30**; no defect found.

### `ItemBallFullPocket.lua`

An item ball walked into with the Items pocket full. Sprout Tower 3F's Potion ball (7,16) is
reached on foot from the 2F stairs; every Items slot is filled in RAM and the Potion slot holds 999.
A on the ball must print the bag-full line, give control back and leave the ball and the
999 Potions alone. With one slot emptied, the same A takes the Potion: the 999 stack stays, a new
stack of 1 appears and the ball goes. The full-bag line is the vanilla pair "Obtained the Potion!"
then "Too bad! The BAG is full".

Stress pass 16, lane `economy`, added Violet City's Pecha Berry ball (34,12), walked to from the
Sprout Tower door warp round the lamp post at (32,14). The Berries pocket is cleared and slot 0 is
set to 999 Pecha Berries, so 45 slots are free but none of them can help: `BagPocket_AddItem` never
spreads one item over two slots in the Berries or TMs pockets. A on the ball has to print the
bag-full pair, leave the ball standing, leave `FLAG_ITEM_VIOLET_CITY_PECHA_BERRY` clear and leave
the stack at 999. Before the `BagPocket_GetFreeSpaceForItem` fix it said "found one Pecha Berry"
and "put away the Pecha Berry in the BERRIES POCKET", took the ball, set the flag and added
nothing. Measured **23/23** on `bb98186946` plus that fix; one defect found and fixed.

### `ItemPcStorageEdges.lua`

Stress pass 16, lane `economy`: the bedroom PC's ITEM STORAGE screen, which #24 grew from 50 to 150
slots without anything ever driving it. The player walks to the PC, opens ITEM STORAGE and works
each row with real input. WITHDRAW: the how-many roller opens at 1, Down wraps to the whole 999
stack, Up at the top wraps back to 1, Right steps by ten and Left steps back; 999 taken out reach
the Bag, the PC slot goes and the list drops to CANCEL. WITHDRAW with every Items slot used and
999 Potions in it is refused with "There is no more room in the BAG.", the PC keeps all five and
the list comes back. TOSS: 989 of 999 thrown away leaves ten, nothing reaches the Bag, the roller
reopens capped at ten and the emptied slot disappears. DEPOSIT: a full 999 stack goes into one PC
slot and leaves the Bag empty; a key item is refused with "Important items can't be stored in the
PC!"; a Potion against 150 used PC slots is refused with "There's no room to store items." and
stays in the Bag. SORT keeps every stack and its own count and closes the holes. PC quantities are
stored in the clear (only the Bag XORs them), so each move is read straight out of the save block.
Measured **60/60** on `bb98186946`; no defect found.

### `BattleBgFrostGrass.lua`

Wild battles in snowy Mt. Silver's frosty grass drew the ordinary green grass background. The map
(`MAP_MT_SILVER_SNOW`) draws its tall grass white and pale blue, but `ResolveBattlePresentation`
(`src/battle_presentation.c`) restyled only its plain ground (rock art, `rock/mt_silver_snow.pal`)
and left `BATTLE_ENVIRONMENT_GRASS` on the green palette. The map-specific looks are now one table,
`sMapBattlePresentations`, and frosty grass draws the same grass art in
`tall_grass/mt_silver_snow.pal`, derived from the five colors the frosty grass metatiles use
(`palette-sources.json`). `ValidateBattleScenes.py` now rebuilds every palette in
`palette-sources.json` from its recipe and fails when a map's grass tiles are drawn frosty without a
grass row, or a grass row restyles green grass; only `MAP_MT_SILVER_SNOW` has frosty grass. With real
input the suite walks into wild battles in the frosty grass at noon and 22:00, in Route 101's grass
at both hours (control) and in Ice Path (the cave look the owner kept). At the first action menu the
palette the presentation names must equal the authored `.pal` file read from the repository, and BG
palette banks 2-4 must equal it after the presentation's own time tint, recomputed with
`TimeMixPalettes`' arithmetic (identity by noon, tinted at night). `FROST_CASE=<text>` runs matching
cases. **Discrimination:** unfixed 41/46 (both frosty grass battles drew `tall_grass/palette.pal`),
fixed 46/46.
### `MauvilleGymFollowerBarrier.lua`

A Mauville Gym switch turns electric barriers on, and stepping onto switch 2 from a tile one of them
covers left the following Pokemon standing on that tile, drawn inside the beam, until the next step.
Any metatile write that makes a tile solid now goes through `ReturnFollowerFromSolidTile`
(`fieldmap.c` setters): if a shown follower stands there in the live field, it plays its Poke Ball
return and comes back out behind the player on the next step. With a Pikachu following and the gym
trainers' flags set, the suite walks in from a fresh Hoenn state and presses switch 2 from (3,12)
(the red vertical beam), then switch 1 to restore the barriers, then switch 2 from (4,11) (the red
horizontal beam). After each press the barrier must be on over the approach tile, the follower must
not be shown on a solid tile, and one step later it must be back next to the player on a passable
tile. Unfixed master `5ff5cf7` scores **20/22** (both "not shown inside the barrier" checks fail);
the fix scores **22/22**.
### `HoennHofHome.lua`

The Hoenn Hall of Fame returns the champion outside their own house, as Kanto (Pallet (6,8)) and Johto
(New Bark (20,12)) do. For each gender, Littleroot is seeded as the intro leaves it (Mom, rival-family
and moving-day hide flags, intro state 7, the player's house state 2), the Hall of Fame room's
ON_FRAME runs the ceremony with plain A presses and the title's Continue must land on that gender's
doorstep (Brendan (5,9), May (14,9)) facing down, with the whiteout point on the same doorstep and
only the player's own house state armed, at 6 (Mom's call pending). Birch's doorstep scene must then end in the lab with the
player able to walk. Walking out of the lab, Mom must call the player home exactly once from their own
door (the camera pans there), the house state must become 3 and the player must keep control; into the
lab and out again must not call twice. A second induction with the ticket still waiting must re-arm the
call: Continue lands on the doorstep and Mom calls from the doorway behind the player, who stays put
facing the door. The rival's house must start no scene and show no Norman. The player's own house,
entered by the front door, must run the S.S. Ticket and Lati TV scene with the player inside the room
on every frame, end below the TV facing Mom, give the ticket and the roamer and return control, and
walking out of the front door afterwards must not call again. The scene is re-armed twice more: down the stairs from the bedroom (a save from before this change, with
both house states at 3) and after a whiteout, which respawns the player beside Mom.
`PW_HOME_ONLY=male|female` runs one gender. Master scored **44/65** on the first version of this suite
(two checks that need an earlier step are skipped): it lands in the bedroom, and entering by the door
walks the player off the bottom of the map. With the doorstep landing alone (`1343e33`) the current
suite scores **77/91**: no call, and the Hall of Fame arms state 3. With Mom's call **91/91**.
### `MomCallFromRoute101.lua`

Mom's call after the Hoenn Hall of Fame (house state 6) fires the first time the champion has
control in Littleroot. Birch's scene takes them from the doorstep straight into the lab, so the call
can wait while they leave another way (the Hub Pass works indoors) and walk back in from Route 101.
`LittlerootTown_EventScript_MomCallsFromAcrossTown` panned the camera along a fixed path written for
the lab's door (seven tiles up, then along to the door). From Route 101's entrance at the top of town
those seven tiles crossed the seam: Route 101 became the current map mid-scene, `addobject` and
`removeobject` acted on Route 101's local id 4, the camera object (spawned in Littleroot) was no longer
found so the pan back never ran, and `RemoveCameraObject` left the camera on Route 101 seven rows above
the player until the next warp. The pan now moves one tile at a time from wherever the player stands,
along their column to the row below the doors and along that row, and back the same way, so it never
leaves Littleroot (it costs two frames per tile over the old single movement).

For each gender the suite seeds Littleroot as the intro leaves it, runs the Hall of Fame room's
ceremony with A presses, continues, lets Birch's scene end in the lab with the call pending, and uses
a debug warp to Route 101 as the stand-in for leaving through the Hub. The player walks down into town
(Brendan at x 10, May at x 11). Through the call the current map must stay Littleroot and the camera
inside it; Mom must appear once at the player's own door; afterwards the house state is 3, the player
has control and the camera is on the player, and still is one step later. `PW_HOME_ONLY=male|female`
runs one gender. **Discrimination:** master **15/23** (both genders: the map became Route 101 on the
21st frame, Mom was never shown, the camera stayed seven rows above the player), fixed **23/23**.
`HoennHofHome.lua` (the lab's door) stays **91/91**.
### `FrostyGrassFieldEffect.lua`

Mt. Silver's snowy map (`MAP_MT_SILVER_SNOW`) draws its tall grass white and pale blue, but the rustle
over a walker's feet, the hop an overworld wild encounter makes when it spawns in grass and DexNav's
shaking grass drew the green `general_1` palette. Grass effects now take `frosty_grass.pal` on grass drawn from a secondary
tileset in `sFrostyGrassTilesets` (`src/field_effect_helpers.c`). Each case sets the clock to 12:00 or
22:00, warps beside the grass and walks one step into it with real input. On the frames after the step
begins, every `TallGrass` sprite must sit in an OBJ palette slot tagged with the expected palette, the
slot must hold the authored `.pal` colours read from the repository, and the drawn colours must equal
them after the overworld time tint, recomputed from `gTimeBlend` with `TimeMixPalettes`' arithmetic.
The player then stands still until an overworld wild encounter spawns in the grass, and its
`JumpTallGrass` hop is checked the same way. Last, R starts a DexNav search for a species of the map
(searching again until one hides in grass) and its shaking grass is checked the same way. Each sprite
is read two frames after it first appears, since a long field frame can end inside `CreateSprite`
before the palette is set. Route 101's green grass at both hours is the control.
`FROST_CASE=<text>` runs matching cases. `ValidateFrostyGrass.py` (host) fails when a map places frosty
grass whose effects stay green, or green grass that would be frosted, and rebuilds the palette from its
recipe. **53/74** on the unfixed ROM (every Mt. Silver sprite drew tag 0x1005), **74/74** with the fix.

The Cut cases give the lead Pokemon CUT (`setmonmove`) and the Cut tool, warp the player into reach of
the grass and use CUT from the Start menu's party screen with real input. The 3x3 around the player
must turn each grass metatile into the tile its case names and leave every other tile, inside and in
the ring around it, unchanged; the clippings (`sSpriteTemplate_CutGrass`) must share one slot holding
the expected palette, checked like the grass effects. Mt. Silver at 12:00 and 22:00 expects
`frosty_cut_grass.pal` and its frosty grass cut to frosty stubble on the snow beside it (642 to 0x2C9,
895 to 0x326; 895 went to the cave snow 646, which has wild encounters, until `CutGrassKantoJohto.lua`'s
change, and to bare snow until `CutGrassStubble.lua`'s); Route 101 and Route 30 expect `cut_grass.pal`
and tall grass cut to its stubble (0x02A in Hoenn's General, 0x27D in Johto_General). Before the fix, `SetCutGrassMetatile`
matched secondary metatile ids without their tileset, so Mt. Silver's 642 (Fortree's secret base long
grass id) became the green and yellow primary metatile 634, and `SetCutGrassMetatiles` ran Fortree's
long grass root repair on every map, so Route 30's flower border under freshly cut grass became sand
(633). `ValidateFrostyGrass.py` also fails when Cut leaves placed frosty grass standing or cuts it to a
tile that is grass, outside its tileset, or not frosty. The whole suite scores **96/105** on the
unfixed ROM (the clippings drew tag 0x1000, Mt. Silver's grass became 634 or stayed, Route 30 lost three
flower tiles) and **105/105** with the fix.

### `CutGrassKantoJohto.lua`

Cut cut only grass that `sCutGrassMetatiles` (`src/fldeff_cut.c`) has a rule for, keyed on the tileset
that holds the metatile. Kanto and Johto had none, so CUT played its animation and left the grass
standing; only their plain tall grass (primary id 0x00D) was cut, because Hoenn's primary rule matched
the same number. The Kanto and Johto rules are now generated into
`src/data/field_effects/cut_grass_metatiles.h` by `test/overworld/ValidateCutGrass.py --write`, which
also adds a plain ground metatile where a tileset had none (Route 38's bare field, two grass tiles under
Route 37's pink apricorn tree). Each case gives the lead Pokemon CUT and the Cut tool, warps beside the
grass and uses CUT from the Start menu's party screen with real input. Every grass metatile in the 3x3
must become the literal tile its case names and nothing else in the 5x5 may change; a second warp to
the same spot must bring the grass back, as in Hoenn. Since `CutGrassStubble.lua` every case expects the
grass's stubble, not bare ground (the ground metatiles this suite's change added are gone again).
Cases: Viridian Forest (ViridianForest tree-top grass 0x284), Route 13 (`General_FrlgNight`
0x00B/0x00C/0x00D), Route 29 (`Johto_General`), Route 33 (`Johto_South`), National Park (long grass and
its south edges), Route 39 (the wheat) and Route 101 (control). `CUT_CASE=<text>` runs matching cases.
`ValidateCutGrass.py` (host) fails when a placed grass metatile has no rule keyed on its tileset, when a
cut tile is still grass, has wild encounters, has the wrong behaviour or changes the layer the grass
does not draw on, and when the generated header differs from what it derives. **51/57** on the unfixed
ROM (every Kanto and Johto case left grass standing; Route 101 passed), **57/57** with the fix.

### `CutGrassStubble.lua`

The owner asked for Cut to leave "a different type of ground clutter ... almost like grass stubble", and
for the grass to come back. `test/overworld/ValidateCutGrass.py --write` now generates every row of
`sCutGrassMetatiles` (Hoenn's included) and the stubble each one names: the ground the grass grows on
with tufts of that grass's own pixels left at its blade bases (straw stubble on Route 38/39's field,
frosty stubble on Mt. Silver), the other layer kept exactly, `MB_NORMAL` (or the cycling road slope).
Stalks go on the bottom layer when one palette holds their colours, else on the empty top layer drawn
under sprites (Lavaridge's grass on lava rock, the wheat). The validator fails when a placed grass (or
Fallarbor's run-time ash-free grass) has no stubble rule, when a stubble tile differs from the recipe or
shows no stubble, and checks behaviour, encounters and the kept layer as before. Fortree's long grass
root repair (`SetCutGrassMetatiles`) now keys on the stubble the table names.

Each case gives the lead Pokemon CUT and uses it from the party screen with real input. Every grass
metatile in the 3x3 must become the literal stubble its case names and nothing else in the 5x5 may
change (Route 120 also expects the roots: uncut long grass above gets its root row back, and the roots
below the cut grass become their stubble). The player then walks between a stubble tile and the uncut
grass beside it: no step onto stubble may start a wild battle (battles an overworld Pokemon starts by
walking up or bumping into the player are counted apart: they start from a script or without a step),
and a step onto the grass must start one. The first such battle, fled with real input, must leave the
stubble in place (the field returns without reloading the map, as in vanilla Hoenn). So must a save and
Continue on the same map (the save's map view snapshot restores the tiles around the player, as in
vanilla). A warp to the hub and back must grow the grass back. The seam case cuts Mt. Silver's outside
grass beside Route 28, steps across the seam and back: the stubble on screen must cross into Route 28's
grid (`MoveMapViewToBackup`) and still be there on return. Cases: Route 101 and Route 120 (Hoenn),
Viridian Forest and Route 13 (Kanto), Route 29, National Park, Route 39's wheat, Route 37's pink apricorn
tree and Mt. Silver (Johto), and the seam. `--env PW_CUT_CASE=<text>` runs matching cases. **118/138** on
the unfixed ROM (#664's head: every case cut to bare ground, so no stubble lay beside grass and the
encounter walk could not run), **183/183** with the change. Tamper control: with Route 101's stubble
0x02A given `MB_TALL_GRASS` in the ROM, the walk fails "no step on the stubble starts a wild battle"
(2 battles).

The view edge case (`route120_view_edge`) cuts Route 120's long grass at (25,86), walks with real input
to (20,81) so the cut's bottom row is the last row of the saved map view, then saves, soft resets and
continues. Continue reloads the row below the view from the layout and `LoadSavedMapView` repairs it
with `FixLongGrassMetatilesWindowBottom` (`src/fldeff_cut.c`). That repair still keyed on
`METATILE_General_Grass`, what Cut left before stubble, so the long grass roots under the cut came back
(0x208 under the stubble 0x05C, long grass tips hanging under cut ground). It now cuts them again
exactly as `SetCutGrassMetatiles` does. Every tile in the view and the row below must be what the
player left. **Discrimination:** the case alone scores 14/15 on master (24..26,88 came back 0x2A9 to
0x208); the whole suite scores **197/197** with the fix.

### `DupKeyGiftScenes.lua`

A key item the player already owns from another region must not break the scene that gives it.
One bag serves all three regions and `IsDuplicateKeyClassItem` refuses a second copy, so
`Std_ObtainItem` printed "But {PLAYER} already has one ..." in the middle of the speaker's lines
(seen in a world campaign: Dad's S.S. TICKET after the Hoenn Hall of Fame, with Bill's ticket held).
Four real scenes, each seeded the way the other region's give leaves the bag: Dad's ticket scene
started on the real stairs from 2F (Lati TV color picked with A), the Mossdeep SUPER ROD fisherman
with Kanto's rod, the Vermilion OLD ROD guru with a Hoenn or Johto rod, and the Rustboro Cutter's HM01
(`givekeyitem`) with the S.S. Anne captain's HM01. Each must never show the refusal, must say the
speaker's own already-have line, must play the rest of the scene, set the give's flags, leave one
copy in the bag and give control back. Text is read from `gStringVar4`. Measured **30/38** on the
unfixed ROM (all four refusals) and **38/38** fixed. `AuditDupKeyGifts.py` (host check) lists every
key-class give with another source and fails on one that is not guarded, `givekeyitem`, an item
ball, or allowlisted with a reason.
### `RadioDirectorCardKey.lua`

The Radio Tower Director's rescue talk in the Goldenrod Underground Storage, with and without
Silph Co.'s Kanto CARD KEY held. `ITEM_CARD_KEY` is one item for both regions, and his script used
`checkitem ITEM_CARD_KEY` to spot a repeat talk, so a Silph key skipped his rescue lines and the
"open the shutters on 3F" hint. Setup writes `VAR_GOLDENROD_CITY_STATE` 9 (as the Underground
Switches leave it), shows the Rockets and marks Eto beaten (his sight covers the only way in); the
Silph key is seeded as the 5F ball leaves it (`FLAG_HIDE_SILPH_CO_5F_CARD_KEY` and one key in the
pocket). The player walks in from the Department Store door and talks with A twice per case. First
talk: the rescue lines, the shutter hint, "Oh, you already have a CARD KEY?" (Silph case) or
"Obtained the Card Key!" (plain case), never the duplicate refusal. Second talk: the repeat plea
only. Both end with one CARD KEY of quantity 1. Between cases the key is removed and
`FLAG_GOT_RADIO_TOWER_CARD_KEY` cleared, back to new-game state. Unfixed **22/26**, fixed **26/26**.

### `CianwoodFlyGate.lua`

Chuck's wife (Cianwood City) must follow her own HM02 state. One bag serves three regions, so HM02 can
already be held from Hoenn or Kanto, and her repeat line was picked with `checkitem ITEM_HM_FLY`: a
player who had not beaten Chuck heard "My husband lost to you". With HM02 seeded the way an HM gift
leaves it (TM/HM pocket, one copy), the player walks up to the wandering NPC and talks with real
input: before Chuck she must say the easier-to-fly and beat-the-leader lines and never the "lost to
you" line; after Chuck's victory state is written in the city (badge 5, the gym flag, the badge count,
`VAR_GETFLY` 1) she must offer the HM, say the `givekeyitem` already-have line and the Fly speech, and
set `VAR_GETFLY` to 2 with one HM02 in the bag; then her repeat line. A control without HM02 runs the
same three talks with a real give. Text is read from `gStringVar4`. Measured **32/40** on the unfixed
ROM and **40/40** fixed.

### `CardKeyDescription.lua`

ITEM_CARD_KEY is one item for Kanto's Silph Co. and Johto's Radio Tower Director, and its description
named Silph Co.'s office in the obtain box over the Director's give. With the Director revealed and the
basement grunts beaten, the player walks to him and talks with real input; the obtain box text
(`gStringVar1`, where `ScriptShowItemDescription` formats it) must name no Silph Co. and read as a door
key. The Bag's Key Items pocket is then opened on the CARD KEY and on a BASEMENT KEY (Wattson in Hoenn,
Petrel in Johto; it named New Mauville) for screenshots; the Bag formats into a stack buffer, so those
two are visual proof only. Measured **12/13** on the unfixed ROM and **13/13** fixed.

### `TextWidthTour.lua`

The lever for text measurement changes (ce646ce30b refactored `GetStringWidth` and `PrintGlyph`). Every input
is a fixed frame count, so two builds that differ only in text code screenshot the same frames under the same
names: title and main menu, both Options screens, the graphical and classic Start menus, every Bag pocket, the
hub mart at 999,999 and at 7 money, the party menu and six summary pages, the Pokedex list and pages, both
Trainer Card sides, Story pages, the PC menus and box, the naming screen, the Move Relearner, a field message
with keypad icons, the BW battle UI (singles with Intimidate, doubles with Intimidate and Drizzle pop-ups,
move grids, Hoenn and Kanto Safari), the Frontier Pass and the Hall of Fame. Compare two runs with
`python3 test/overworld/TextWidthDiff.py <run-a> <run-b> --out <dir>`; it lists each differing pair with
its pixel count and bounding box and writes before, after and change mask side by side.

On its own the suite asserts each scene opens and returns to the field with no crash screen, and that every
BW action-box label is centred in its button: the label's pixels are wherever `B_WIN_ACTION_MENU` differs
from `sBWBattleUI_ActionBox`, and its left and right margins in the 48 px cell must agree within 1 px.
ce646ce30b stopped subtracting the outline pixel from 16 px glyphs, which exposed `CHAR_BLOCK_1` claiming 16 px
for 11 px of art: the Hoenn Safari POKeBLOCK label measured 48 instead of 42 and sat flush left (`left=0
right=5`). Measured **79/80** on master at ce646ce30b, **80/80** with the glyph width fixed, and **80/80**
on master with `src/text.c` reverted to ce646ce30b^. Diffing the reverted build against master over 211
pairs changed only the Hoenn Safari action box and the main menu's version string.


### `AlphSlidingPuzzleMash.lua`

The Ruins of Alph sliding puzzles under seeded input mashes, on all four boards. After every input of
a 700-input mash of the D-pad, A, L, R and same-frame chords (A+R, A+L, L+R, Start, Select), the live
board must hold each of the 16 tile sprites exactly once on the board or in hand, the held tile must
ride the cursor, the immovable tiles (found by trying to lift each tile with A) must not move, the
cursor sprite must never carry a tile id or a rotation, and `sSlidingPuzzle->solved` must agree with
an independent read of the board. A second mash adds B and B+A; when the puzzle closes, the completion
flag must match the board it left. Then B and A on one frame over a tile must quit with nothing lifted.
A seeded solver that turns tiles through either direction (sometimes a full extra turn) and swaps
tiles onto occupied slots brings each board to its last tile; A and B on that frame must quit with
the flag clear. On a fresh board the last tile goes down with A and L on one frame: the board must
read solved with the cursor upright, 70 frames of A+B and chords through the glow must not close it,
and the floor must drop the player to B1F with the flag set. Last, the Kabuto sign shows the solved
picture (no cursor sprite) and closes. `PW_SEED=<n>` reseeds every mash. Measured **100/100** on
seeds 1, 2 and 3; no defect found. Against a ROM with `src/sliding_puzzle.c` reverted to before
ce646ce30b it scores **76/100**: all four boards rotate the cursor sprite on an A+R or A+L placement
(found at inputs 63 to 121 of seed 1), and all four count the last tile placed with A+B as solved.

The solver drops a tile knocked out by a swap on a free edge slot, and on any free slot when the
edges are full. The Ho-Oh board starts with all eight edge slots taken. Before that fallback, a solve
whose first pick was slot (3,2) lifted tile 14 from (0,2), swapped it for tile 5 and had nowhere to
put 5, so the solve and its four follow-on checks failed at 95/100. That hit about one seed in five
(seeds 7, 27 and 104729 among them), on master and on the pre-removal tree `5ac8745870^` alike. A
board dump at seed 104729 showed a consistent game, with 15 tiles placed, tile 5 in hand and nine
middle slots empty. With the fallback, seeds 1, 2, 3, 7, 27, 7919, 104729 and 2718281 score
**100/100**. Against the same reverted ROM, seeds 1 and 104729 still score **76/100**.

### `RevisedHintLines.lua`

The six NPC and sign scripts whose lines ce646ce30b rewrote, each driven through its real trigger
with a seeded A/B mash, Yes/No answers steered by the menu cursor. Elm's first directions after the
starter must promise no phone number and leave `FLAG_ENABLE_PROF_BIRCH_MATCH_CALL` clear (the owner
removed Johto's PROF. BIRCH contact); later visits repeat them, and after Togepi he asks about the
POKeDEX without sending the player to a phone (unfixed 57/62, fixed 62/62). The Goldenrod bike clerk is refused (no bike, flag
clear), accepted with a full Key Items pocket (the debug fill leaves 7 of 99 slots free, so the suite
tops them up and swaps out any Mach Bike stack: the BAG is full line, no bike, flag clear) and accepted
with room (one Mach Bike, flag set); his thanks and the second clerk's line must name the Mach Bike
and SELECT. The 2F clerk's live `sMartInfo` stock must hold `ITEM_LUM_BERRY`, which is what makes YES
the true answer to the quiz's new question 2; NO there must be a wrong answer that enables nothing,
and YES must reach question 3 and a win that sets `FLAG_ENABLE_RADIO`. The Pallet notice and the Six
Island old man repeat twice. Every talk must hand control back, and every line read from
`gStringVar4` must carry the new wording and none of the old. `PW_SEED=<n>` reseeds the mash and
`PW_TEXT=instant|fast|mid` picks the text speed. Measured **53/53** at Instant (seed 1), Fast (seed
31) and Mid (seed 7); no defect found. Against a ROM with the six `scripts.inc` files reverted it
scores **39/53**, every failure a line still carrying the old wording.

### `HatchMetLocation.lua`

Where a Pokemon was met, as hatching, gifts and OT names record it. Met location is a u8, but
Johto's map sections run past 255 and three of them sit on the special met codes: Route 46 is 0xFD
(`METLOC_SPECIAL_EGG`), Ice Path 0xFE (`METLOC_IN_GAME_TRADE`) and Dragon's Den 0xFF
(`METLOC_FATEFUL_ENCOUNTER`). `CreateBoxMon` stores `MAPSEC_SPECIAL_AREA` for any section from 0xFD
up, and the hatch takes its met location from that call. Five hatch cases (Ecruteak, Route 46, Ice
Path, Dragon's Den, Mt. Silver) give a Togepi Egg with the `giveegg` command, leave it no cycles and
the Day Care step counter one short, take one real step on the map and drive the scene with B. The
Togepi must record the section (or `MAPSEC_SPECIAL_AREA`), met level 0 and 120 friendship; its SwSh
summary memo (`gStringVar3` while the memo page is up) must say it hatched there; and a Protein used
from the Bag on the spot must add 3 friendship plus the met-location bonus only where the stored
location is the player's section and neither a special code nor `MAPSEC_SPECIAL_AREA`. A sixth Togepi
hatches in Ice Path and gets its Protein in the Region Hub 2F, whose own section is
`MAPSEC_SPECIAL_AREA`: `CalculateFriendshipBonuses` counted it as met there and added the bonus
(120 -> 124), so the sentinel for every unrepresentable section matched the Hub 2F and the link rooms. Two gift cases (`createmon`, the command
`givemon` runs) on Mt. Silver and in Dragon's Den must record `MAPSEC_SPECIAL_AREA` at the gift's
level, and the memo must read "Met when it was Lv. 15 / Location: SPECIAL AREA". The OT case sets a
seven-letter player name and gives Lapras whose OT name is a four-letter prefix of it with the
player's ID: in a scripted wild battle it must gain 1.5 times an identical own Lapras's EXP; at
level 100 with a met level of 5 the own Lapras must knock its foe out on the first turn three times
while the prefix one must disobey under the no-badge cap (obedience here is the Gen 8+ rule, met level
for one's own Pokemon); and its memo must say it only "seems to have met" there. Measured **65/66** on
ce646ce30b (the Hub 2F bonus) and **66/66** with the fix. Against the parent of ce646ce30b, before the
met-location and `IsOtherTrainer` changes, it scores **51/66**: Route 46, Ice Path and Dragon's Den store their raw sections (0xFD, 0xFE,
0xFF, the special met codes), the memos name those places, the Protein adds the bonus on a special
code, and the prefix Lapras gets no EXP boost and obeys.

Stress pass 15 (lane `hubregion`) adds a hatch on the hub's 1F crest, which must record
`MAPSEC_SPECIAL_AREA` and a SPECIAL AREA memo like 2F. `PW_MET_ONLY=Region` runs it with the 2F case. On the
integration ROM `7020c5be` the 1F hatch recorded 0x57 (FERRY, `MAPSEC_DYNAMIC`), #1091; with the
fix the suite scores **75/75**.

### `RelearnerLongLearnset.lua`

The Move Relearner must list the whole level-up learnset of the longest learnsets.
`MAX_LEVEL_UP_MOVES` caps how far `GetRelearnerLevelUpMoves` walks a learnset; it was 20, which hid
the tail of 33 enabled species' learnsets, and is 33 now (Gallade's, the longest). Each case
gives the Pokemon with its default moveset, warps into the Fallarbor relearner's house with Heart
Scales and drives the real script: talk, YES, pick the lead in the chooser. The list read from
`sMoveRelearnerStruct` must hold exactly the expected moves in learnset order, then Cancel (Gallade
100: 29 ending in Swords Dance and Psycho Cut; Zangoose 50: 24 ending in Switcheroo and Detect). The
cursor is driven to Cancel and back to the top, the list is mashed for 900 frames with a seeded mix of
B, L, R, Select and the D-pad (no A), and then the last move is taught with A into the full moveset:
it must replace the first slot at full PP, leave the other three alone and spend one Heart Scale,
and the field must come back. Measured **24/24**; no defect found. Against the parent of ce646ce30b
it scores **18/24**: both lists stop at 20 moves, so Psycho Cut and Detect are never offered. `PW_RELEARN_ONLY` and `PW_RELEARN_SEED` select cases and reseed the mash.

### `SkyCharmLeagueGate.lua`

The Hoenn League's door guards checked only the Feather Badge. Emerald could rely on the map for the
rest: Ever Grande sits above a waterfall that needs the Rain Badge, and Juan's gym needs Dive, which
needs the Mind Badge. The Sky Charm needs only the Feather Badge in Hoenn and flies over the waterfall,
so a six-badge player could land at the League door and walk in. Once that player is champion, Tate
and Liza hand over Calm Mind and offer only rematches, so the Mind Badge, the Space Center scene,
Steven's Dive and the rest of Hoenn's story are gone for good. With Hoenn badges 1 to 6 and the Sky
Charm registered, the suite takes off in Mossdeep, flies south through Route 127 into Route 128 and
east into Ever Grande below the waterfall, lands at (18,6) in front of the League, walks in and talks
to the left guard from (9,3); then it adds badges 7 and 8 and talks again. **Oracle:** the six-badge
talk leaves `FLAG_ENTERED_ELITE_FOUR` clear and both guards on (9,2)/(10,2); the eight-badge talk sets
the flag and moves them aside. **Discrimination:** unfixed 14/16 (admitted at six badges, guards on
(8,2)/(11,2), so the eight-badge talk finds no guard in front), fixed 16/16.

### `CapacityArrivals.lua`

Pokémon arrivals with six in the party and all 420 box slots full, through each giver's own script:
Castform, Beldum, Devon's Lileep, Birch's Cyndaquil, the Lavaridge Egg, the Silph Lapras, the Route 4
Magikarp sale, the Celadon Eevee, the Dojo Hitmonlee, the Cianwood Tentacool, Kiyo's Tyrogue, the Ruins
of Alph Kabuto, the Goldenrod Abra prize, Elm's aide's Togepi Egg, Devon's Anorith, the Ruins of Alph
Aerodactyl, the Cinnabar Lab's Omanyte, the Dragon's Den elder's plain Dratini (a missed quiz answer)
and the Five Island Water Labyrinth Togepi Egg. The Weather Institute scientist stands in a gap in the
wall, so the Castform is asked for from his right and from his left; the Castform shown at (5,7) must
stay through every refusal and be gone once it is given (**709/709**). `AuditCapacity.py` proves each
script tests its result; this plays the path it cannot see. Setup gives six Pokémon with `createmon`,
fills the boxes with debug Fill PC Boxes Fast, seeds the story state each giver waits on and warps next
to the giver; facing the giver, every press is real input. Each giver is talked to with A answering
every prompt and under a seeded mash (only while the script runs), at Instant and Mid text: the giver
must say there is no room, give nothing, record nothing, leave its ball on the table, take no money or
coins, hand control back with a walkable field, and leave every party and box slot byte for byte. The
Cinnabar scientist wanders, so he is talked to whenever he stands next to the player; the Water
Labyrinth gentleman starts from `FLAG_NO_ROOM_FOR_TOGEPI_EGG`, the state his own refusal leaves, so
the lead's friendship check is skipped. Then
one box slot (a party slot for the Eggs) is freed and the gift taken with YES to the nickname and one
letter typed: it must land in that slot, once, as the right species, with the letter in its nickname
and no other slot changed. Before the Magikarp, the Route 4 Center's PC is switched on and off, which
leaves `VAR_0x8004` at `PC_LOCATION_OTHER`. The Magikarp's PC branch opened the nickname screen without
naming its target, so it renamed party slot `VAR_0x8004` ("Pidgey's nickname?") and the boxed Magikarp
kept its name; with any other leftover above 5 it wrote the name past the party. **492/494** on the
unfixed ROM (both Magikarp naming checks), **494/494** fixed. With the five later givers the suite runs
**663/663** on the v14 ROM (no defect found). A mutant build that drops each new giver's refusal branch
(the `NoMoreRoomForPokemon` jump, or the Water Labyrinth party-size test) fails 33 of their 189 checks:
the gift recorded with storage full and no refusal line, in every accept and mash run. `ValidateConfigRules.py` now fails a
script that opens the nickname screen without setting `VAR_0x8004`. `PW_CAP_ONLY=<text>` runs matching
givers, `PW_CAP_SEED=<n>` reseeds the mashes.

### `BattleNetShardEdges.lua`

The Battle Net floor's currencies at their edges, through the real BP clerk, stone vendor and Director
(`TryBuyBattleNetShard`, `GetBattleNetShardCount` and `DeductBattleNetShards` were only reviewed by hand
in `AuditCapacity.py`). BP and the Items pocket are written in RAM and the counter reached by warp; every
row, Yes/No and mash is real input. The clerk refuses 3 BP, turns exactly 4 into one shard, refuses a
full pocket and a full 999 stack with the BP kept, and tops a 998 stack. The vendor refuses 34 mixed
shards for a 35-shard stone, takes exactly 35 across four colours, sells the second page's 20-shard
Pinsirite, buys nothing through Back then Exit, and refuses a full pocket with the shards kept. The
Director gives the Mega Ring once, keeps the starter stone claimable when the pocket is full, gives it
once with room and never again. Three seeded mashes each of the clerk and the vendor must conserve
value: BP spent is 4 per shard, shards spent are each stone's listed price. Measured **85/85** with the
default seed and `PW_BNET_SEED=777`; no defect found. `PW_BNET_ONLY=<text>` runs matching scenarios.

### `SkyCharmReceptionGate.lua`

Route 27's first-steps trigger at (25,24)/(25,25) was the only writer of `VAR_ROUTE27_STATE` 1. That
value arms the Reception Gate's eight-badge trigger (it matches only 1), and the Indigo Plateau Center
hides the Black Belt standing on (32,3), the one tile in front of Will's door, once the state is at
least 1. Route 27 is open water east of New Bark Town and the Sky Charm (Johto's Storm Badge) flies
over coord events, so a flier reached Route 26 with the state at 0: five badges walked through the gate
to Victory Road, and with all eight the League stayed shut. `SkyCharmGaps.py` lists this trigger as a
gate a flier skips. The Reception Gate now runs the first-steps state on entry while it is 0. With
Johto badges 1-5 and the Sky Charm registered, the suite takes off in New Bark Town, flies across
Route 27 over the trigger, east onto Route 26 and north to (12,7) on Route 26 North, lands, and walks
into the gate and north. Then badges 6-8 and theater state 8 are written, the gate is walked again,
and a debug warp to the Plateau Center is followed by a real walk to Will's door. A control re-arms
the trigger and walks onto it from Tohjo Falls' mouth. **Oracle:** five badges are turned back at
(11,14) and never reach Victory Road; eight pass; nobody stands on Silver's (32,8) and the door at
(32,2) leads into Will's room; the walker still meets the fisherman and the state becomes 1.
**Discrimination:** unfixed 16/20 (five badges reach Johto Victory Road, Silver waits in the Center,
the Black Belt blocks Will's door), fixed 20/20.

### `SkyCharmBlackthornSetup.lua`

Eastern Johto's first-visit setup (`MahoganyTown_EventScript_TownTrigger`) hides Clair, Lance and Silver
in Dragon's Den until their scenes, sets `VAR_BLACKTHORN_CITY_STATE` 1 (which arms the elder's trigger in
front of the Den), and resets Santos's Spell Tag, the Ice Path Kimono scene and other gifts to their
starting state. It ran from Route 42's east edge and Mahogany's transition only. Route 46 meets Route 29
and climbs to Route 45 over one-way ledges, so walkers always reach Mahogany first, but the Sky Charm
(Johto's Storm Badge) flies up them into Blackthorn City. A flier found the Den open, Clair waiting in
it, and anything taken in Blackthorn was handed out again at the first Mahogany visit. Blackthorn's
transition now runs the setup while Mahogany is unvisited, and Mahogany's own transition sets
`FLAG_VISITED_MAHOGANY_TOWN`, so a Blackthorn entry does not unlock flying to it. With Johto badges 1-5
and the Sky Charm registered, the suite takes off on Route 46, flies up it and Route 45 into Blackthorn,
lands at (26,14) and walks north to the Den door; a debug warp then looks inside the Den. It takes
Santos's gift (row 6, Saturday), warps to Mahogany for its first visit, and asks Santos again. **Oracle:**
the elder stops the player before the Den, nobody stands on Clair's (29,14), and the bag holds one Spell
Tag after the second talk. **Discrimination:** unfixed 13/16 (walks into the Den, Clair present, a second
Spell Tag), fixed 16/16.

### `MessageBoxFit.lua`

Message lines must fit the SwSh message box. `SWSH_MESSAGE_BOX` narrowed every 27-tile message window
to 26 tiles (208 px) and draws the "more text" arrow in the window's bottom-right 8x16 corner, filling
that corner with the background first, so a line that waits on `\p` or `\l` from the bottom row loses
whatever it printed past x = 200. `test/overworld/ValidateTextWidth.py` (a host check) measures every
line; this suite plays four lines it caught with real input, a seven-letter player name (every
naming-screen glyph is 6 px, so "MMMMMMM" is the widest name) and Instant text: the Hub's Frontier
attendant (a Hub line), the Route 116 tunneler (Emerald), the Rustboro Gym guide (Emerald) and the
Safari Zone gate Pokemon Center caretaker (a pokemonHnS line). At every prompt it reads the field
text printer's `currentX`/`currentY` (+15/+16 on this build; the suite first asserts the font, x and y
bytes beside them read 1, 0, 1, so a layout change fails instead of passing) and screenshots the box.
Oracle: no bottom-row prompt line inks past 200 px and none past 208 px. On the unfixed ROM the lines
end at 201, 207, 204 and 203 px (the tunneler's "machinery." shows as "machiner" under the arrow).
Measured **16/20** on the unfixed ROM and **20/20** fixed.

### `IndigoVictoryRoadExits.lua`

Johto Victory Road 1F's top exit (39,5) put the player on the Johto Indigo Plateau's south stairs at
(11,18). That cell is `MB_ROCK_STAIRS`, which fires no warp, and the stairs end one row lower at a map
edge with no connection, so no walk led back into the cave. pokemonHnS joins the plateau's south edge
to Route 23, which holds the cave mouth; the Johto League port left Route 23 out. A debug warp sets the
player on Victory Road's top exit and everything after is real input: Down leaves the cave, the player
walks on to the plateau and to the stair foot, then walks down the stairs and on to the cave mouth, Up
enters Victory Road (it must land on the top exit), and Down leaves again (it must land on the first
landing). The landing's sign at (19,21) must be solid, read "INDIGO PLATEAU" and hand control back, and
the walk east goes round it by row 22. The first landing, Route 23's path at (20,12) and the stair foot are shot at 14:30 and 22:30. Kanto (the plateau's stairs
onto Route 23, Victory Road 2F's exit and the cave mouth back) and Hoenn (Victory Road 1F's top exit
into Ever Grande City and back) are controls that pass on both ROMs. Measured **15/20** on the unfixed
ROM, stuck at (11,19), and **20/20** fixed. With the sign: **23/23**, and 20/23 on a ROM without it.

### `SkyCharmSeams.lua`

The Sky Charm crossed two map seams that walkers never reach. Route 28 joins Route 26 North by a seam
behind cliffs, and the Reception Gate's guard (obj 2, shown until the Johto Hall of Fame sets
`FLAG_INDIGOJUNCTION_HIDE_SILVER_GUARD`, the flag the Hub's Mt. Silver arrival also reads) is the only way
in on foot. With Johto's Storm Badge a flier reached Route 28, Mt. Silver, its Center and the summit,
where Red's first win runs `GameClear`: the Hall of Fame save, champion ribbons, `FLAG_SYS_GAME_CLEAR` and
the DexNav detector, with no League beaten. Routes 5 to 8 connect to `SaffronCity_Connection_Frlg`, the
real city's middle without its gatehouse rim, drawn so the routes can see Saffron. It has no people,
doors or warps. A flier entered it, and so did a walker stepping off the sealed pockets those routes keep
beside each seam; every way out on foot ends in a pocket or a wall, and Route 6's seam is offset 0 one way
and 12 the other, so going north and back moved the player 12 tiles west. A player may no longer cross
into the stand-in, or from Route 26 North into Route 28 while the guard stands, flying or on foot
(`IsConnectionClosedAt` in `src/field_player_avatar.c`). With Johto badges 1-5 and the Sky Charm
registered, the suite flies west from Route 26 North, lands below the gate and flies south into Route 26
(an open seam). From Mt. Silver Outside it flies east over Route 28 into Route 26 North, the way home for a
save that flew in before. With Kanto's third badge it flies at the stand-in from Routes 5, 6, 7 and 8,
lands in the Route 5, 7 and 8 pockets and walks at the seam. Last it runs the Hall of Fame's own
first-clear subroutine and flies into Route 28, Mt. Silver and its Center. **Oracle:** each closed flight
stops on the edge row or column it took off toward, in the same column on Route 6; each pocket walk ends
on its route; the Route 26 seam, the flight home and the champion's flight cross. **Discrimination:**
unfixed 24/33 (each of the five closed flights and the three pocket walks entered Route 28 or the
stand-in; Route 6 came back at (0,0)), fixed 33/33.

### `EscapeRopeExits.lua`

Escape Rope and Dig out of Viridian Forest, Ilex Forest and Mt. Silver. `UpdateEscapeWarp` kept
Emerald's rule, the warp cell plus one row south. pokefirered adds the row only when the player is
not facing south, since an arrow warp entered facing south leaves the player on the warp cell with
the wall below, and it skips Viridian Forest, an outdoor map that allows escaping, so walking out of
the forest into a gate never names the forest as the way out. The port dropped both. Entering
Viridian Forest from Route 2 put the rope's landing on the gate roof at (5,14); leaving the forest
north and walking back in made the rope land inside the forest at (5,10); Route 34's gate put Ilex
Forest's rope and Dig in the cliff at (31,68); and Mt. Silver 2F entered from the snowfield's south
arrow landed in the snowfield's rock at (24,18). The rule now follows pokefirered and skips any map
that allows escaping (Ilex Forest and Mt. Silver's slopes have the same shape as Viridian Forest).
Each case debug-warps beside a real entrance, walks through it and uses the Bag or the party menu;
each landing must be the expected cell and the player must be able to step off it and back.
**Discrimination:** unfixed 13/22 (all five landings and four walkability checks), fixed 22/22.
`MtSilverEscape` 21/21, `TravelSaveContinue` 292/292 and `RegionMapAnywhereStress` 48/48 pass on
the fixed build.

### `OneIslandWhiteout.lua`

A whiteout after healing at One Island must land in front of the nurse. One Island's Center is the
one FRLG Center whose nurse stands at x=5, and pokefirered's `SetWhiteoutRespawnWarpAndHealerNpc`
puts the player at (5,4) there. `heal_locations.json` carried pokefirered's Indigo Plateau and Pallet
cells but not One Island's, so the default (7,4) put the player on the Battle Girl standing there,
two cells right of the nurse, and the first step off could not come back. The suite walks into the
Center through its door (its `ON_TRANSITION` sets the respawn point), loses a debug battle on One
Island and follows the whiteout. The player must stand on (5,4), share the cell with no object,
regain control, be healed and walk. **Discrimination:** unfixed 7/10 (`64/0 (7,4)`, sharing
`localId=6`, the step back blocked), fixed 10/10. `JohtoWhiteoutHeal` 56/56 passes on the fixed build.

`test/overworld/ValidateLandings.py` (host check) lists every cell Fly, Teleport, a whiteout, an
Escape Rope or Dig can put the player on: each heal location, each whiteout cell and each escape
point `UpdateEscapeWarp` can record before an escape-allowing map. A cell with collision, a ledge,
no walkable step off it, or an object standing on it fails, and water fails for heal and whiteout
cells only. Escape points follow the fixed `UpdateEscapeWarp` rule. It flagged this whiteout cell;
the one KNOWN entry is a dead Route 26 warp no walk reaches.

### `JohtoTradeOddEgg.lua`

Two Johto gifts ported from pokemonHnS, with real input. **Blackthorn House 2:** Emy's script names
`INGAME_TRADE_MR_MIME`, which is also FRLG's Route 2 trade, so she asked for an Abra and handed over a
second copy of REYLEY's Kanto Mr. Mime. HnS has her trade MIMIEN (OT EMY, Smoke Ball) for a Dodrio, now
`INGAME_TRADE_MR_MIME_EMY`. With an Abra and a Dodrio in the party, talking, Yes and the box chooser pick
the Dodrio: it must become a Mr. Mime with trainer ID 10283, the Abra must stay, her flag must be set and a
second talk must not trade. **Route 34 Day Care:** the couple's son gives the Odd Egg only for one of seven
four-word answers (BABE POKEMON, then a type word and an ability word from the bookshelves), and the answer
picks the baby. HnS's matcher was never ported, so any changed phrase gave a Pichu Egg; the answer now uses
its own Easy Chat type (`EASY_CHAT_TYPE_ODD_EGG`, matched like the Berry Master's wife) and no longer writes
into TV show slot 0. A one-word answer picked on the real word screen (A on the first slot, first group,
first word) must be refused with no Egg; the Elekid answer, written into the open screen's phrase as the
word picker would and confirmed with Start and Yes, must give an Elekid Egg knowing Dizzy Punch; a third
talk gives nothing. **Discrimination:** unfixed 13/19 (Emy asked for an Abra and traded nothing; the one-word
answer got a Pichu Egg, so the Elekid answer never ran), fixed 20/20.
### `IndigoSilverDaily.lua`

Silver's once-a-day rematch in the Johto Indigo Plateau Pokemon Center, which no suite reached. Route 27's
first steps hide him (`FLAG_HIDE_INDIGO_PLATEAU_SILVER`); upstream pokemonHnS shows him again after a
post-League battle in its own Mt. Moon, which this game's FRLG Kanto does not have, so the object, its
`TRAINER_RIVAL_*_7` teams and the rematch were unreachable. His script records the win in
`FLAG_DAILY_BEAT_SILVER`, which lives in the Johto flag bank outside the window `ClearDailyFlags` wipes
(the haircut brothers and the Bug-Catching Contest were added there by hand), so a shown Silver would also
have refused every rematch after the first. From a fresh game the suite leaves Silver hidden as Route 27
does and sets the wall clock as New Bark's does, checks he is absent before the League, then plays the
Johto Hall of Fame from its own ON_FRAME scene to the title and continues at New Bark. In the Center,
looking from (32,12) because (32,8) is outside the spawn window from the door, Silver must stand at (32,8).
Talking to him with real input starts a battle (the foe's HP is zeroed until it ends; the battle is not under
test), the win sets the daily flag, and a second talk the same day starts none. With the clock wound to
23:56 the emulator's RTC runs five minutes past midnight, the player leaves the Center
(`DoTimeBasedEvents` never runs inside one) and returns: `VAR_DAYS` must record the new day, the flag must
be clear and Silver must battle again. The Center's ON_TRANSITION now shows Silver for a Johto champion, so a
save that became champion before the change sees him too. **Discrimination:** unfixed 8/9 (no Silver
object at (32,8), hide flag still set), with only `FLAG_DAILY_BEAT_SILVER` left out of `ClearDailyFlags`
22/25 (the flag stayed set the next day and Silver started no battle), fixed 25/25.

### `PhoneRayquazaCallStory.lua`

May's or Brendan's Rayquaza call rings 250 steps after the Space Center battle (`ShouldDoRivalRayquazaCall`)
and clears `FLAG_DEFEATED_MAGMA_SPACE_CENTER`, which Emerald sets only to arm that call. The Story resolver
read the same flag as proof the Space Center was saved, so after the phone rang Story said "Help Steven
against Magma" again until the Seafloor Cavern crisis. The suite leaves the state the Space Center's
victory script leaves (`VAR_MOSSDEEP_SPACE_CENTER_STATE` 3, the flag, Steven's house 1) over seven Hoenn
badges and Surf, then walks real steps until the call rings: once in Mossdeep with A answering it, once in
Johto's Violet City with a seeded mash of every button under the call (`PW_PHONE_SEED`, default 9101).
**Oracle:** Story reads `hoenn.dive` before the call; the call rings on its step count, clears its flag,
returns control to a walkable field with party and money unchanged; Story still reads `hoenn.dive` after
it, opened from the Start menu. `test/overworld/story-progress/hoenn_cases.inc` checks the same case
natively. **Discrimination:** unfixed 30/32 (Story read `hoenn.space_center` after both calls), fixed 32/32.

### `PhoneMatchCallRegions.lua`

Manual (it walks thousands of steps): `test/overworld/mgba-run.sh test/overworld/lua/PhoneMatchCallRegions.lua
pokemonworld.gba --env PW_MAX_FRAMES=2000000 --timeout 3000`. Random Match Calls from Hoenn trainers
(`TryStartMatchCall`: every tenth step, once per ten RTC minutes, a 30% roll or 60% behind Lightning Rod)
ring in every region, and no suite had let one ring. The suite leaves the state the Rustboro PokeNav scene
and five registrations leave (`FLAG_HAS_MATCH_CALL`, registered-trainer flags 0 to 4) over five Hoenn
badges, leads with a Lightning Rod Rhyhorn, takes the first call in Mossdeep, then paces Violet City and
Viridian City until a timed call rings in each, with a seeded mash of every button under the Violet call
(`PW_PHONE_SEED`, default 9101). **Oracle:** each call rings, returns control to a walkable field on the
same map, and leaves the party (compared from the ring), money and registrations unchanged, with no crash
screen. **Result:** no defect found. 24/24 at the default clock and at a night clock (`--rtc 1704171600`,
seed 31337); the Johto and Kanto calls came after 1,546 to 7,026 steps.

### `FishingAcrossRegions.lua`

Fishing in all three regions through the SELECT key-item path. Each cast warps to a shore cell, faces
the water, registers one rod and presses SELECT; the suite reads `Task_Fishing`'s step and presses A on
"Oh! A bite!" (step 9: `I_FISHING_MINIGAME` is `GEN_2`, so the rod waits for A with no timeout) and on
"A POKéMON's on the hook!", then flees with a level-100 Lapras. **Oracle:** a cast ends in a battle whose
foe (`gBattleMons[1]`) is in that map's `fishing_mons` (Vermilion's is `sVermilionCity_FireRed`: Magikarp, Horsea, Krabby, Shellder, Gyarados,
Psyduck), or in "Not even a nibble"; the rod is put away
(player graphics restored), the field unlocks, a step away from the shore lands and the follower walks
out beside the player. New Bark Town, Vermilion City and Route 104 must start at least one fishing
battle across the three rods; Kanto Route 18, Johto's Bellchime Trail and the Battle
Frontier's west side have fishable water and no fishing table (the same in pokefirered, pokemonHnS and
pokeemerald), so every rod there says "Not even a nibble". Eight seeded mash casts (`PW_FISH_SEED`,
default 9001) press A, B, Start, Select, L, R and the D-pad through each cast, and four Super Rod casts
run while surfing. Last, a rod used facing land must show the region's own line and give control back:
the "time and place" message was Emerald's "DAD's advice…" everywhere, while pokefirered says "OAK:
{PLAYER}! This isn't the time to use that!" and pokemonHnS "ELM's advice…". `DisplayDadsAdviceCannotUseItemMessage`
now picks the line by `GetCurrentRegion()`. **Discrimination:** unfixed 164/166 (New Bark and
Vermilion read `DAD's`), fixed 166/166. Needs `--timeout 1800`.

### `WaterFieldMoves.lua`

Surf, Waterfall and Dive with a follower, by real input after a debug warp to a coordinate. **Surf
cycles:** on Route 32's pier, A and YES ten times, stepping back onto land each time; the follower must
come out beside the player after one step, and the live sprite count, `sSpriteTileAllocBitmap` and
`sSpritePaletteTags` must match the first cycle (the Surf mount is the party mon's own overworld sprite
since #9, loaded through the follower graphics path). **Waterfall:** Johto Route 47, Kanto Cape Brink and
Hoenn Route 119: A and YES below the falls carries the player to the top still surfing, and surfing south
lands back in the pool. Route 47's row under its falls (metatile 0x137) is `MB_NORMAL` at elevation 1 in
pokemonHnS too, so the case starts one row lower. **Dive:** A on Route 41's deep water (no dive connection)
must not dive; on Route 124, A and YES dives and B and YES emerges on the same tile. No defect found:
71/71 on the pass 9 build. `AuditWaterEncounters.py` is the static half: it floods every map with
`ValidateReachability`'s rules and lists maps where the player can surf, fish, smash or headbutt with no
matching table, tables no reachable terrain uses, and (with `--hns DIR`) Johto tables that differ from
pokemonHnS. On the pass 9 tree every missing table matched its source game and every Johto difference was
a deliberate species swap.


### `JohtoPostgameCameos.lua`

Eight Johto objects that pokemonHnS hides at new game (its `data/scripts/new_game.inc`) stood in the world
from turn one, because the port never registered their hide flags and nothing outside each object's own
script sets them. Prof. Oak filled the one-tile corridor to the sailor in Olivine's port hall, and talking
to him handed over the National Pokedex before the League. Seven gym-leader cameos with post-League lines
stood in Goldenrod's Department Store 6F (Whitney), Bellchime Trail (Morty), the Olivine Cafe (Jasmine,
while the story has her at the Lighthouse), Olivine's pier (Sabrina), the Lake of Rage (Pryce), Dragon's
Den (a second Clair) and the Reception Gate (Janine). HnS shows Oak when Elm hands over the S.S. Ticket and
the seven when the S.S. Aqua lands in Vermilion, its only way to Kanto. Here the Region Hub reaches Kanto
too and the boat is optional, so a Johto champion who never boarded never met them: the Johto Hall of Fame
shows them instead. Every line also sent the player to the FIGHTING DOJO, whose gym-leader roster was cut
(#101); they now name each leader's own GYM, where a Johto champion gets a rematch, and Janine (no battle
anywhere) just runs her errand. `test/overworld/AuditHideFlags.py --source ...` found the eight
(UNREGISTERED).

The suite enters Johto through the Hub's JOHTO gate (the HUB PASS), checks the seven cameo flags are set at
new game and that Whitney, Jasmine, Sabrina and Janine (the cameos within a warp's spawn window) are absent,
then walks the port corridor to Oak's tile with real input and asserts no National Pokedex. Oak's flag
stays clear at new game (the port's ON_TRANSITION hides him until `VAR_NEWBARKTOWN_LABSTATE` 11), so this
fresh game is also the state of a save made before the change. It then plays Lance's Hall of Fame ceremony
(`VAR_LEAGUE_STATE` 6) to the title, continues the file in New Bark, takes the HUB PASS to the Hub, crosses
the KANTO gate, comes back with the HUB PASS and the JOHTO gate's defaults (the remembered team), and the
seven flags must be clear. Each of the four cameos in reach must stand on her tile, her line (read from
`gStringVar4`) must name her GYM (Janine: her lunch errand) and never the DOJO, and she must leave. It then
leaves `VAR_NEWBARKTOWN_LABSTATE` 10 as Elm's League call does, talks to Elm for the ticket, and Oak must
stand at (8,16) and give the dex. Last it leaves `VAR_SSAQUA_STATE` 5 as the voyage's Metal Coat scene does
and takes the S.S. Aqua door sailor's YES from (28,2): the landing must leave the three unmet cameos shown
and must not bring back the four already met (Whitney stays out of the 6F).

**Discrimination.** The first version (no Hall of Fame or Hub legs): before the new-game hide 31/45 (the
seven flags clear, all four cameos and Oak visible, Oak blocking (8,15) and his scene setting
`FLAG_SYS_NATIONAL_DEX`), with it 45/45. This version on stress9/hide9 c5902380c9 (cameos shown only by the
boat landing) 61/77: after the Hall of Fame and the Hub round trip all seven flags are still set and all
four cameos absent, then the landing brings the four back (Whitney visible at (20,9)). With the Hall of
Fame reveal and the reworded lines 101/101.

### `BaobaMatchCall.lua`

Warden Baoba's Route 39 scene says "{PLAYER} registered BAOBA in the POKéNAV!" and sets
`FLAG_ENABLE_BAOBA_MATCH_CALL`, but no Match Call contact read that flag, so the number he gave could
not be seen or called. pokemonHnS defines the contact (an NPC header, "SAFARI WARDEN", Safari Zone
Gate, two call lines with the second gated on `FLAG_AMPHAROS_HEALED`), and `MC_HEADER_BAOBA` now
carries it. With the PokeGear, Match Call and MOM's flag set (so the list opens before Baoba), the suite warps to Route 39 and opens the Match Call list from the Start menu with real
input, then walks into the shadow trigger and plays the scene with a seeded mash of A, B and Down
(B at the Gold/Silver choice asks again). It opens the list again and calls every contact, then
calls once more after Ampharos is healed. **Oracle:** the contact list read from the live Match Call
menu and each call's text from `gStringVar4`: no BAOBA before the scene, exactly one after, the list
one longer, his call says the Safari Zone is nearly ready and later that it is open, MOM still
answers, and no PROF. BIRCH is listed (Elm no longer registers him). Every call ends back on the list and the field is walkable after each visit.
**Discrimination:** unfixed 29/33 (the list stays at three contacts and no call answers as BAOBA),
fixed 35/35 (29/29 once Elm stopped registering PROF. BIRCH, one call fewer per visit). Seeds 1, 3, 7 and 11, and seed 5 with Instant text, pass. `PW_SEED=<n>` reseeds the
mash, `PW_INSTANT=1` sets Instant text.

### `PyramidSummaryRelearn.lua`

The Summary's move relearner while a Battle Pyramid challenge or the Battle Tower multi partner room
holds the party. Both keep the real party in SaveBlock1's copy, and every resume of the field (closing
the party screen included) runs `RestorePyramidPlayerParty`, which writes each challenge Pokemon back
over its saved copy after replacing any move the copy did not know with Sketch: vanilla has no way to
change moves there, so a new move is treated as a cheat. The party screen opens the Summary in
`SUMMARY_MODE_NORMAL`, whose moves page offered the relearner (Start). The suite gives six level 50
Pokemon, takes each real Lv. 50 challenge with real input (the Pyramid's first floor, the multi partner
room), opens the lead's Summary from the Start menu's party screen and presses Start on the moves page;
if the relearner opens it teaches the first move over the first slot. **Oracle:** the relearner does not
open, the lead and its saved copy know no Sketch back on the field, and after Retire (Pyramid) or quitting
at the room attendant (multi) the lead has exactly the four moves it entered with. **Discrimination:**
unfixed 17/25 (in both rooms the relearner taught Vine Whip over Synthesis, the field turned it into
Sketch in the challenge party and the saved copy, and the player's Ivysaur left with Sketch), fixed 25/25.
A control opens the relearner the same way in the hub first.
### `MrStoneMatchCallGate.lua`

Johto's PokeGear is Emerald's PokeNav, and Emerald lists MR. STONE with no flag because he hands the
device over. A Johto-first player found Devon's president in the PokeGear the moment their mother gave
it to them, talking about a letter for STEVEN in DEWFORD, and calling him set
`FLAG_ENABLE_MR_STONE_POKENAV`; once Elm registered his number, MR. STONE still headed the list. Gating
MR. STONE alone left a Match Call list with nobody in it, which draws stray tiles and calls whatever
the unwritten first entry holds. The suite crosses the hub's Johto gate and plays the clock and the
mother's PokeGear scene with real input, steps outdoors and opens the PokeNav from the Start menu (and,
if Match Call is offered, the list, mashing A, Up and Down). Then Elm's first directions play out:
he gives no number, so the PokeGear still offers no Match Call while its main menu cursor is mashed.
Then Devon's 3F scene gives the PokeNav, and Birch's Route 110 scene registers PROF. BIRCH. From a fresh-boot savestate,
a Hoenn-first player plays Devon's scene and the Rustboro scientist's tutorial (pick POKeNAV, call MR.
STONE), then calls him from the list and plays Birch's Route 110 scene. **Oracle:** the live main menu type and Match Call list; the
PokeGear lists no MR. STONE and offers Match Call only with a contact; after Elm's directions
`FLAG_ENABLE_PROF_BIRCH_MATCH_CALL` is clear and the cursor never reaches Match Call; Birch's Route 110
scene registers him in both orders and his call answers as PROF. BIRCH; MR. STONE appears once Devon's scene sets `FLAG_RECEIVED_POKENAV`; the Hoenn
tutorial call is his first line and the next is the letter errand. **Discrimination:** unfixed 45/51
(MR. STONE listed and called from New Bark, listed above Elm, and Elm's slot answered as MR. STONE),
MR. STONE gated without the menu change 50/51 (Match Call offered with 0 contacts), fixed 51/51.
### `PalaceLobbyCancel.lua`

Every cancel at the Battle Palace lobby attendants, singles and doubles, with a follower out. The
party-restoring cancel (`LoadPartyAndCancelChallenge`) is reached by backing out of the party pick
with none chosen and with three chosen (B, then YES), and by NO and B at the save prompt; the plain
cancel by CANCEL and B at the first menu and at the level menu. The pick chooses slots 3, 2, 1, so a
party reordered to the pick would put Venusaur ahead of the Charizard follower. The base saves the
game from the Start menu, which also writes the party copy `SavePlayerParty` keeps in
`SaveBlock1.playerParty`; the "stale" cases then gain a fifth Pokemon without saving, so that copy lags
the live party the way it does after any earlier save or challenge, and the suite asserts it is the old
four before cancelling at the save prompt and at the pick. **Oracle:** control returns in the lobby,
the player walks, the party is byte-identical to the one that walked in, the frontier status is 0, and
the follower is the lead on release and walks behind the player. **Discrimination:** this guards the
cancel path's line, which read `callnative LoadPlayerParty` (a typo in the 2022 follower port, still on
upstream expansion) where every other lobby runs `callnative UpdateFollowingPokemon`. No defect was
observable: the second load copies the same buffer again, the Attendant's `SavePlayerParty` refreshes
that buffer before any cancel, and returning from the party screen respawns the follower
(`ReturnToFieldLocal`), so the unfixed ROM passes 172/172 and the fixed ROM 172/172. A tamper control
that drops the Attendant's `SavePlayerParty` and removes the follower on that cancel fails 144/172:
both stale cases in each mode drop the fifth Pokemon, and all 24 follower checks on the
party-restoring cancels fail.
Johto's PROF. BIRCH contact removed: unfixed 65/69 (Elm set the flag, the PokeGear offered Match Call
with the cursor on it, and the Johto player arrived in Hoenn already registered), fixed 69/69.
### `TrimmedJohtoScenes.lua`

The reachable Johto and hub scripts whose bodies 5ac8745870 rewrote and that no other suite plays.
`test/overworld/ScriptRemovalDiff.py 5ac8745870^ 5ac8745870` lists every surviving label whose body
changed, every removed label, macro, flag, special and opcode with its uses in scripts the old tree
could reach, and the map event changes by index; with `--elf` it resolves `gScriptCmdTable` and
`gSpecials` by index on two builds. Each cut branch sat behind a stub that returned FALSE, a flag
nothing sets, or state a new game cannot hold. The suite plays what is left with real input and a
seeded mash (`PW_TRIM_SEED`): the Curator twice after the declined arrival tour (control returns,
one Hub Pass unless the mash replays the tour, the guide is home at (22,7), the tour flag stays set);
walking into Mr. Pokemon's house with `VAR_CHERRYGROVE_CITY_STATE` 1 (one Mystery Egg, the egg and
Pokedex flags, Cherrygrove 2 and lab 4); Olivine's ticket woman for a Kanto champion (one Aurora
Ticket and the Birth Island ship flag, nothing more on a second talk); the S.S. Aqua cabin bed (a
Pokemon at 1 HP is healed); the Safari Zone Gate incense clerk (the BUY list opens, B leaves, money
unchanged). Every scene ends with a walkable field. **Discrimination:** no defect was found, so
there is no unfixed build. The same suite on the pre-removal ROM (run from a worktree at
`5ac8745870^`, whose own `GenLuaSymbols.py` matches its SaveBlock3 layout) and on master scored
32/32, 35/35 and 35/35 for seeds 1, 77 and 31337 on both builds; seed 1 replays the tour on both.
### `LinkEraRemnants.lua`

Link-era features retired by the single-player merge, reached through every entry point the player
still has. The floor tile in front of the Olivine, Cianwood, Mahogany and Blackthorn gym signs is a
pokemonHnS metatile tagged `MB_CABLE_BOX_RESULTS_1`, the Cable Club's results monitor, so pressing A
at it opened the LINK BATTLE RESULTS table on the street. The suite walks up to each tile and presses
A, then steps onto it and reads the sign as the positive control. The Frontier Maniac in Lounge 2
names one Battle Tower mode or facility per day; nine real `UpdatePerDay` runs (VAR_DAYS one behind
the clock at each map load) and nine talks follow his rotation from Battle Tower MULTI. The Route 114
berry man gives his daily berry. The records boards kept for the retired minigames and link modes
(Pokemon Jump and Dodrio Berry Picking at Mossdeep, the Berry Crush rankings at Slateport and
Cerulean, the Lilycove blender speed and link contest boards) each open from their sign; their
viewers were cut down in 5ac8745870 and their specials wait on the window task. **Oracle:** `gStringVar4` across each talk: no WIN/LOSE/DRAW table at
the doorsteps and the sign text behind them; no MULTI-LINK day and every other mode named once in nine
days; a berry and no BERRY CRUSH; each board takes control and gives it back. Every talk hands control back, the field is walkable and no crash
screen appears. PW_SEED reseeds the mash and PW_TEXT picks the text speed. **Discrimination:**
unfixed 109/116 (four link tables, the MULTI-LINK day and its missing rotation slot, the BERRY CRUSH
line), fixed 116/116. The doorstep, maniac and berry man checks also measured 92/92 fixed at seeds 7,
31337 and 99 across mid, fast and instant text and three clocks. The board checks pass on both builds; a
tamper control that empties `ShowPokemonJumpRecords` leaves the Mossdeep board's script waiting and
fails 114/116.

### `TrainerTowerLobby.lua`

The Sevii Trainer Tower lobby, closed for renovations. Its time board ran `ShowTrainerHillRecords`
with `VAR_0x8004` 1, and that special's Trainer Tower branch (`PrintTrainerTowerRecords`) is
compiled out, so reading the board faded to an empty records frame. The board's sign event, its
script and the dead branch are gone; Route 111's Trainer Hill board keeps the records screen. The
suite walks in through the Seven Island door with a fainted lead and 0 money and plays every lobby
event with real input under a seeded mash of A, B, Start, L, R and the D-pad (never Select): the
board must open no blank records screen (window 0's ink after the fade), the entry trigger must
walk the player back below the counter, the nurse must heal across her counter, the clerk's mart
must take nothing from an empty wallet, the floors stay sealed and the door returns to Seven Island.
Control: the Trainer Hill board still prints its TIME BOARD (6,373 inked pixels). Unfixed **27/28**
(the blank board, also on the pre-removal ROM), fixed **28/28**. `PW_TOWER_BASE=<n>` reseeds.

### `HofEggRecord.lua`

A Hall of Fame team with an Egg and a fainted Pokemon, after 5ac8745870 retired the loader that
rewrote an older build's Egg value (Classic Cap Pikachu) and folded both induction screens' record
loading into one condition. The party is a level 70 Mewtwo, a Togepi Egg from `giveegg` and a level
30 Pidgey at 0 HP. Each region's room script inducts it under a seeded mash until the soft reset;
Continue must return the same three members, the Egg still an Egg, and the game clear heals Pidgey
as in Emerald (it is knocked out again before the next induction). HALL OF FAME is then opened at
the Viridian PC (Kanto viewer) and the Oldale PC (Emerald viewer) with real input: three records of
Mewtwo, the Egg and Pidgey, the Egg recorded as `SPECIES_EGG` rather than Togepi, and on every
record's Egg page window 0's "No." line is blank while Mewtwo's and Pidgey's print one. A soft reset
inside the viewer must Continue at the last save (New Bark Town) with the party intact. Coverage; no
defect found: **48/48** on master and on the pre-removal ROM. A tamper build of the pre-removal tree
(its induction code matches master) whose inductions store
`MON_DATA_SPECIES` instead of `MON_DATA_SPECIES_OR_EGG` scores **41/48**: the Egg is recorded as
Togepi and all six Egg pages print a "No." line.
`PW_HOFEGG_BASE=<n>` reseeds.

### `InGameTradeSweep.lua`

Every in-game trade through its own NPC: four in Hoenn, nine in Kanto (the table 5ac8745870 trimmed
to the FireRed rows) and four in Johto. Each case warps beside the trader with Magikarp, an Egg of
the requested species, two Magikarp, the requested species and a Magikarp. With real input it
declines once, offers the Egg, offers a Magikarp, then offers the requested Pokemon and mashes A, B,
Start, L, R and the D-pad through the trade scene. Kanto's traders pick from the party menu; the
`ingame_trade` macro's pick from the storage screen's party column (`OW_CHOOSE_FROM_PC_AND_PARTY`),
steered by `sCursorArea` and `sCursorPosition`. Declining and both wrong offers must leave the party
and the trade flag untouched; the trade must put the promised species in slot 5 with a valid
checksum, keep the other five members (the Egg still an Egg), set the flag and return control; a
second talk must open no picker. Coverage; no defect found: **324/324** on master (the
pre-removal ROM passed all 307 checks the suite had before its per-case control check). A tamper build of the pre-removal tree (its trade code matches master) without
`GetTradeSpecies`'s Egg check scores **8/27**: Seedot's
trader takes the Egg, control does not come back within 600 B presses, and the later cases
cannot start.
`PW_TRADE_ONLY=<text>` runs matching trades; run it with `--env PW_MAX_FRAMES=2000000`.

### `CeladonCoinCaseRegions.lua`

The Celadon Game Corner with a COIN CASE from another region. The player finds the case in the
Goldenrod Underground with real input and never meets the Celadon restaurant man; only the wallet
and the coin balance are seeded. The coin clerk must sell 50 coins for 1,000, refuse an empty wallet,
fill a 9,990-coin case charging only for the 9 coins that fit (180), refuse a full case and a wallet
one short of 5,000 coins' price, and survive a seeded mash (`PW_COIN_SEED`, default 10) in which
every coin gained costs exactly 20. A hidden coin spot must pay 10, the fisher 10, slot machine 5 must
start, and the Pokemon, TM and item prize clerks must open their lists (Abra is bought for 180).
Every talk hands control back with no crash and a walkable field. Every Celadon coin service checked
`FLAG_GOT_COIN_CASE`, which only the restaurant man sets, so a Hoenn or Johto COIN CASE was told
"You don't have a COIN CASE." **Measured:** unfixed **24/32** (clerk, edge fill, hidden coins, fisher,
slots and all three prize clerks refused); fixed **32/32** at seeds 10 and 31337, and at seed 4242
with a night clock (`--rtc 1704171600`).

### `GameCornerOwnedTms.lua`

TM prizes the player already owns at the Mauville, Goldenrod and Celadon TM counters. TMs are
reusable and important here, so a second copy can never be used, sold or tossed, and the Poke Mart
already marks an owned TM SOLD OUT. With the Coin Case seeded (and the restaurant flag set) and real
menu input, each counter's first purchase must take the coins and add the TM, a second request for
the same TM must keep the coins and the count, and a seeded mash with a full case (`PW_TM_SEED`,
default 7) may spend coins only on TMs the bag did not hold, at their prices, one copy each.
**Measured:** unfixed **19/25** (each counter charged 1,500, 3,500 or 4,000 coins for a second copy,
and the mash bought duplicates); fixed **25/25** at seeds 7, 31337 and 99 (seed 99 bought a new
TM35 in Mauville for 4,000).

### `KantoTrainerCardExtras.lua`

The two Kanto NPCs that promised something on the Trainer Card. This game's card is always the
Emerald card, which draws neither FRLG's party photo icons nor its stickers, yet Celadon's POKéMON
PRINTER charged 50 for "a print of your POKéMON on the back of your TRAINER CARD" and Four Island's
sticker man said "The HALL OF FAME STICKER was applied to the TRAINER CARD." Each is played with real
input (one Hall of Fame entry seeded for the brag), then the card is opened from the Start menu and
flipped. **Oracle:** the printer may charge only if the card back draws icon tiles (BG3 224 to 319),
and the sticker man may announce a sticker only if the back draws one (BG3 320 to 331); both talks
must hand control back. **Measured:** unfixed **6/8** (charged 50 with 0 icon cells; the sticker
line printed with 0 sticker cells); fixed **8/8**, also with a night clock.

### `ServiceNpcStress.lua`

The service NPCs that inspect and change a Pokemon, in all three regions, with real input at Instant
text: Hoenn's Fury Cutter and Rollout tutors and Kanto's Seismic Toss tutor, the Lilycove, Fuchsia and
Blackthorn Move Deleters, the Fallarbor, Two Island and Blackthorn Move Relearners, and the Slateport,
Lavender and Goldenrod Name Raters. Mew comes from the debug Give menu with its moves, PP, PP Ups, OT
and nickname written into the party or a PC box; fees come from an additem script. **Tutors** teach
into a full moveset over a Psychic with three PP Ups (16 PP), over a Metronome with no PP left, and
for a boxed Mew picked in the storage chooser; **relearners** over the same Psychic. **Deleters:** NO at
the offer, B in the chooser, an Egg, a one-move Mew, B mashed on the move list, NO at the final
question, deleting the second move, deleting Surf (an HM: all three source games and
`P_CAN_FORGET_HIDDEN_MOVE` allow it), and in Lilycove a boxed Mew. **Name Raters:** the Egg, NO to a
better name, a twelve-letter nickname, an empty one, and a Mew traded in from another OT, which
Slateport and Lavender refuse and Goldenrod offers to rename (pokemonHnS commented that check out).
**Oracle:** the new move has its base PP and that slot's PP Ups are cleared; a deleted move's
followers move up with their own PP and PP Ups; the nickname bytes, all twelve, are the typed ones and
an empty entry keeps them; exactly one fee is taken; every other slot keeps its moves, PP, PP Ups,
nickname, OT and checksum; the NPC printed the expected lines; no crash; control returns.
**Discrimination:** the Hoenn tutors resume their learning task after the summary screen
(`Task_ReturnToFieldWhileLearningMove`, `src/field_specials.c`), and the resumed task lost
`tRecoverPp`, so `LearnMove` kept the forgotten move's PP whenever it was not above the new move's
base PP. Unfixed 411/414 (Fury Cutter 16/20, Rollout 0/20, the boxed Mew's Fury Cutter 16/20), fixed
414/414. The Kanto tutor (party menu, `SetMonMoveSlot`) and the relearners (which set the bit on every
init) are the controls and pass both ways.
### `SecretBaseTerrains.lua`

Secret bases in the red, brown and yellow caves (SecretBaseMoveStress covers the blue cave, the tree
and the shrub), with the debug lead out as a follower throughout. The Route 118 red cave base is made
with SECRET POWER chosen from the SwSh party menu, a path no suite drove; the PC's top menu must hold
three rows (no REGISTRY: other players' bases came only from record mixing, which the removal commit
deleted); a SMALL DESK is placed through PC > Decoration > Decorate, then the game is saved inside, soft
reset and continued. The desk must still be drawn, the player must stand on the saved tile with
control and the follower beside them, and the exit's south arrow warp must use the saved dynamic warp
to put the player back below the entrance. A SELECT-registered HUB PASS then leaves from inside the
base; the open entrance must lead back into the same base with the desk. The base then moves to the
Route 114 brown cave (the party-menu SECRET POWER is refused first, as `SetUpFieldMove_SecretPower`
does once a base exists) and the Route 111 yellow cave, and ends with PACK UP. On every route visited
only the player's own entrance may draw differently from the layout's own block
(`gMapHeader.mapLayout`), so a phantom base would show as an extra open entrance. Setup is the debug
party, `setmonmove`, `additem` and `adddecoration` scripts and debug warps onto the approach tiles;
every talk, YES, menu choice, save and walk is real input. `PW_SB_GENDER=1` plays May,
`PW_SB_TEXT=<0..3>` sets the text speed. Coverage, no defect found: **63/63** (Brendan at the default
clock, and May with instant text at `--rtc 1704157200`).
### `TrickHouseOddPaths.lua`

The Trick House by odd paths, with a Machop follower out. **1:** level 8 with all 30 ORNAMENT slots
full, reaching the end room through puzzle 8's scroll, door and stairs: the end room says there is no
room, the 'mechadoll' waits at the entrance (state 6, kept across a save and Continue), a talk with
the slots still full keeps the tent pending, and once a slot is freed it hands over the tent exactly
once. **2:** puzzle 3 (a rock smashed with real input) and puzzle 4 (a boulder pushed with Strength):
out through the start door, back in, then save, soft reset and Continue in the room. The rock stays
gone (this tree persists cleared obstacles), the boulder is wherever the game restores it, the
follower is clear of every obstacle and the room is walkable; puzzle 3's first button raises a door on
the follower's tile and the follower returns to its ball and comes back out. **3:** Dig and Teleport
from the party menu and an Escape Rope from the Bag in puzzle 8 and the end room are refused with
nothing changed. **4:** puzzle 8's slippery floor and puzzle 6's rotating gates walked with the
follower (it hides while sliding, as upstream's `IsFollowerVisible` does). **5:** a seeded mash of
every button through a hiding-spot discovery, the reward text and the exit spin (`PW_TRICK_SEED`).
**6:** save and Continue with the Trick Master hiding and in the end room before and after the
reward. **7:** the gates between puzzles, walked into without and then with the next gate's flag:
badge 3 before puzzle 2, and the Hoenn championship before puzzle 8 with `FLAG_SYS_GAME_CLEAR` set
(this tree's gate; upstream reads game clear, which another region's Hall of Fame sets).
`PW_TRICK_ONLY=<n>` runs one scenario, `PW_TRICK_TEXT` sets the text speed. Coverage, no defect found:
**207/207** (seed 1109, instant text); scenarios 1 to 6 also measured 187/187 at seed 31337 with slow
text, and a scratch copy that freed a slot before the reward failed 13 checks.
### `MirageOddPaths.lua`

Mirage Island and Mirage Tower by odd paths, with the lead following. **island:**
`VAR_MIRAGE_RND_H` is set to the lead's personality low half, then the player surfs from Route 129
across the connection so ON_TRANSITION picks the layout; the island, its beach and the berry tree must
be there and walkable, a save and Continue on it keeps it, and after the matching Pokemon is deposited
through the PC (another save and Continue) a surf out and back leaves only surfable water where it
stood. The island persisting across Continue until the next map load matches upstream (Continue does
not rerun ON_TRANSITION). **tower_escape:** Dig from 4F (party menu) and an Escape Rope from 2F (Bag)
land on (19,59) with control, the tower still drawn and the follower beside the player; then a save
and Continue on Route 111 and a walk back into the tower. **tower_floor:** the follower smashes the 3F
rock, the player falls through 3F and 2F cracked floors with a save and Continue on each floor.
**fossil:** with a full party, full boxes and a full Items pocket both fossils are refused and the
tower stays; with a slot free the collapse runs. `island_save` then `nextday` (opt-in, see the file
header) measure a day change through `--rtc`: 13/13, and the same save on the same day fails 5.
`PW_MIRAGE_SEED`, `PW_MIRAGE_TEXT`, `PW_MIRAGE_FEMALE=1` and `PW_MIRAGE_ONLY` are knobs. Coverage, no
defect found: **106/106** at seed 0x5EED; 105/105 at seeds 24301, 7, 99991 and 31337 (the last as the
female character with slow text at 22:00) before the final tower check was added.
### `VsSeekerRematch.lua`

Kanto VS Seeker rematches, which no suite had used. The Vermilion Pokemon Center woman gives the
seeker (a second talk gives none). On Route 3, with its trainers beaten and three Kanto badges, SELECT
uses it: uncharged first (no offer, count untouched), charged by 100 Kanto steps, used at the east end
with nobody in range (charge kept), then among Ben, Colton and Janice with a seeded mash of every
button under the animation (`PW_SEED`, default 4207). Ben and Colton are talked into rematches: the
stage-1 parties (`BEN_2`, `COLTON_2`), paid once, only that trainer's offer cleared, the party recorded
beaten, and a second talk starts nothing. 100 steps after the use the charge runs out, control returns
and Janice's untouched offer lapses. The charged seeker then walks three steps in the World Transit hub
and three on Hoenn's Route 104 and must still be charged back on Route 3. With an empty party (what the
Hub Pass leaves) a talk to Janice is refused and keeps her offer; with the party back she battles
`JANICE_2`. Without a Repel the seeker is charged among the wild Pokemon (battles fled) and used under a
mash with an overworld wild Pokemon within three tiles and the follower out. A Hoenn champion stays on
Kanto's Normal tier; as Kanto champion (Hard tier) Ben's next rematch is `BEN_3`. Last, a Start-menu
save with Colton's and Janice's offers pending, a soft reset in the middle of Colton's approach and
Continue: the offers and charging window are cleared (as on any map load), the saved charge is kept,
and 100 steps later both are offered again. `PW_INSTANT=1` sets Instant text.
**Discrimination:** unfixed 53/55 (the hub's steps pushed the shared rematch byte past 100 and the
next map load zeroed it, so the seeker said "The battery isn't charged enough" and found nobody; the
empty-party block needs that offer and is skipped), fixed 60/60, and 60/60 at Instant text, seed
31337 and a night clock (`--rtc 1704171600`).

### `MatchCallRematch.lua`

Hoenn Match Call rematches, which no suite had fought. With five Hoenn badges, the PokeNav and Match
Call, and Calvin beaten and registered, 150 steps on Route 104 and a walk across the connection into
Petalburg must keep Emerald's rematch step count. Petalburg fills it to 255 and each crossing into
Route 102 rolls for Calvin while each crossing back keeps the full count. Once Calvin asks (by the
roll or a Match Call), talking to him fields `CALVIN_2`, pays once, consumes the request and keeps him
registered; a second talk starts nothing. As Hoenn champion, with Roxanne's PokeNav call asking for a
rematch (the state `UpdateGymLeaderRematch` leaves), she is refused once (NO: no battle, no money) and
then fought: `ROXANNE_1`'s Hard team (level 59), control back, and her request consumed so the PokeNav
call no longer says the gym is ready. Last, all 64 Hoenn trainers and 8 leaders are registered and the
72-contact list is walked with a seeded mash (`PW_SEED`, default 5113). `PW_INSTANT=1` sets Instant
text. **Discrimination:** unfixed 29/32 (the step count read 1 after Petalburg's map load; Roxanne's
request stayed set and her call still said "My GYM is ready!" after the champion rematch), 30/32 with
only the step count fixed, fixed 32/32 (her call goes back to "I need some more time"), and 32/32 at
Instant text, seed 31337 and a night clock.

### `LeaderRematchRegions.lua`

Champion gym rematches in all three regions, each gated on its own region's championship. Brock,
Falkner and Roxanne are left beaten with their TMs given. As Hoenn champion only, Brock and Falkner
offer nothing and start no battle (their regions on the Normal tier), while Roxanne offers her
rematch: refused once (NO: no battle, no money), then fought on the Hard team and paid, and offered
again on the next talk. The Kanto championship opens Brock's Hard rematch (refused once, then fought)
and still not Falkner's; the Johto championship opens Falkner's, and Roxanne's still works for a
three-region champion. Prompts are answered explicitly and texts paged with a seeded mix of A and B
(`PW_SEED`, default 6151); `PW_INSTANT=1` sets Instant text. Coverage, no defect found: 43/43 on the
unfixed and fixed ROMs, and 43/43 at Instant text, seed 31337 and a night clock.

### `RelearnerHeartsMash.lua`

The move relearner hides its contest hearts while a Yes/No is up, because the box (BG0 22..26 x
8..11 plus its frame) sits over the heart sprites (x 200..232, y 52..76), and shows them again on the
list (5fac7e7f4d). `SummaryRelearnPrompts.lua` walks each prompt once from the summary pages; this
suite holds the rule on every frame (`monitor()`, called from its own frame stepper) while seeded
streams of A, B, Start, Select, L, R and the D-pad run through the list, the teach prompt, the
replacement and stop-learning prompts, the give-up prompt and the forget-move summary, from the
summary relearner and from the scripted relearners in Fallarbor (storage chooser), Blackthorn and Two
Island (party chooser), talking to them again after each lesson until six visits. Oracle, read from
the relearner's main task: no visible heart on the battle page in any state; none while the give-up
task runs or `LearnMove` waits on `PROMPT_BEFORE_LEARNING_2`, `ASK_REPLACEMENT_3` or
`REFUSE_REPLACE_3`; on the list all 16 for a move on the contest page and none on Cancel; and the 16
heart animations for a move are the same every time the list shows it. Deterministic steps first:
two Bs leave the summary relearner for the summary, a Magikarp with nothing to relearn opens no
relearner from its moves page, B at a scripted give-up prompt answers No and keeps the list, and the
stop-learning prompt after B in the forget-move screen hides the hearts. Every section also checks no
crash screen, a running frame counter, control back in the field and the same Pokemon in the party.
Against the parent ROM (`5fac7e7f4d^`) it scores 35/50 (`hearts under a Yes/No -- vis=16 state=3
cat=1`, and the give-up, teach, replacement and stop prompts in all three houses). `PW_RHM_SEED`,
`PW_RHM_ONLY`, `PW_RHM_FRAMES` and `PW_RHM_TRACE` tune it.

### `DexNavHudFrames.lua`

DexNav's search HUD draws its frame at `STD_WINDOW_BASE_TILE_NUM + 9` (0x223..0x22B) with BG palette
13 (5fac7e7f4d); before, it used the selected frame's tiles and palette 14. On Hoenn Route 101, Kanto
Route 1 and Johto Route 29, with frame types 0, 1, 7, 13 and 19 and no weather, rain, horizontal fog,
sandstorm and snow, R starts a search with real input (retrying when the search bails) and the suite
reads VRAM and palette RAM: the HUD's corners are tile 0x223/0x225 on palette 13, those nine tiles and
palette 13 are `gTextWindowFrame1_Gfx` and `sTextWindowDexNavFrame`, the message box tiles, the
selected frame's tiles and palettes 14 and 15 are byte-for-byte what they were before the search, and
the selected frame still matches `sWindowFrames[type]`. The search then meets the sign above the
start tile, read 1 to 90 frames after R (the search ends, the HUD is gone and BG0 matches its
pre-search tilemap, tile 0 counting as empty whatever its palette), a two-step walk (the HUD holds)
and the Start menu (the search ends, BG0 clean). The Start menu leaves its own colours in palettes 14
and 15 and a sign reloads them, so each comparison uses a snapshot taken after the same last window.
Run it again with `--rtc` at night: palette 13 is outside `PALETTES_MAP`, so the HUD keeps its colours
under the tint. Against the parent ROM the frame, tile and palette 13 checks fail (118/157 on Hoenn).
`PW_DNH_ONLY=<text>` picks routes.

### `HofKantoFrames.lua`

The Kanto Hall of Fame's trainer panel now draws `SetStandardWindowBorderStyle` (tiles 0x21A, palette
14) with its text on `DLG_WINDOW_PALETTE_NUM`, relying on `InitTextBoxGfxAndPrinters` to have loaded
the player's frame (5fac7e7f4d). `HofCreditsMash.lua` checks one tilemap entry for the default frame.
Here a savestate taken in the hub with the debug party is reloaded for each of the 20 frame types; the
room's own script runs the induction (frame types 3, 11 and 17 under a seeded mash), and when the
panel appears BG0 tiles 0x21A..0x222 and palette 14 must equal `sWindowFrames[type]`, the corners and
edges must use them on palette 14 and the interior palette 15. After the last induction it continues
and opens HALL OF FAME at the Viridian Center PC with real input. Against the parent ROM it scores
24/33 (the panel used tiles 0x21D on palette 13). `PW_HKF_TYPES=a,b,...` and `PW_HKF_SEED` tune it.

### `BagPartyStates.lua`

The SwSh Bag's party slot art (`graphics/bag/swsh/party_slots.bin`, `tiles.png`, changed in
5fac7e7f4d) under the states the panel decorates: a Pikachu holding an Oran Berry, a fainted
Bulbasaur, a Charmander Egg, then a poisoned, a paralysed and a sleeping member holding a Potion. At
three and at six members it opens the Bag with real input, then Potion > Use and Potion > Give, walks
the target down and back up through every slot and cancels. At each stop BG2 is read back from VRAM
as in `BagPartyFrames.lua`: occupied slots are the rounded silhouette on palette 0, the target on
palette 2, everything else the untouched diagonal. Each stop is screenshotted for the HP bar, status,
held-item and egg icons.

### `DexNavFogGrass.lua`

A DexNav search shakes one grass tile with an opaque 16x16 sprite (`FLDEFF_SHAKING_GRASS`). Fog is drawn
by full-screen sprites, opaque everywhere, that the hardware blends with the background; field sprites
draw in front of them, so the fog never reaches the shaking grass. Before #739 it was palette-blended
toward a fixed pale green (12/16 by evening and night) in horizontal fog and not at all in diagonal fog,
and it shared general_1 with the tall grass rustle, which loads it unfogged. On Route 101's grass, with
clear weather, horizontal fog and diagonal fog at 12:30, 18:30 (horizontal only) and 22:30, R starts a
search (retried until the grass shakes on screen clear of the HUD and the player), the suite reads the
target cell's mean colour from the framebuffer (`client.screenshotImage`), moves the sprite off screen
for three frames and reads the same cell again, which then shows the grass metatile under the weather.
Each channel must agree within 20 (8-bit units). Clear weather is the control (worst 4). Against the
parent ROM the five fog cases fail: horizontal fog by day 27, evening 34, night 112 (the pale square),
diagonal fog by day 104 and night 42 (an unfogged dark tile); with the fix the worst is 12.
`PW_DFG_ONLY=<text>` picks cases.
**Out of room (#1035):** three more cases stage a full pool for the length of one R press (free
slots are marked used, then handed back) and run the real search. `no_sprites_fog_horizontal` and
`no_sprites_fog_diagonal`: with all 64 sprite slots taken the search says the Pokemon could not be
found, and the fog palette (tag 0x1018) the grass took first must be gone and the free palette count
unchanged, three times over; with the slots back the grass shakes, wears 0x1018 and frees it when the
search ends. Unfixed the tag stayed loaded (free palettes 9 to 8). `no_palettes_fog_horizontal`: the
Repel is switched off until a wild Pokemon walks the route, every free palette slot is taken, and the
search must draw its grass with the ordinary grass palette (0x1005) and its HUD icon with a loaded
icon palette. Unfixed the grass evicted the wild Pokemon for 0x1018 and the icon found no slot. The
HUD icon still takes a slot from a wild Pokemon when the pool is full; that is the generic allocator
and not the grass. Whole suite **74/90** on `stress12/land` `b0d2b7761d`, **90/90** fixed.

### `BoxRibbonTitles.lua`

Opens the Viridian, Violet, and Oldale Pokémon Center PCs and uses Withdraw → Summary to clear and equip a boxed Pokémon's earned Champion title. Checks the boxed record, party lead, and Hoenn PokéNav and Match Call flags in each region.

### `VoltorbFlipStress.lua`

Goldenrod Game Corner's Voltorb Flip table (`src/voltorb_flip.c`, #990 and #1002), which no suite had
played. The Coin Case comes from a script `additem` and only the coin balance is seeded; the table is
talked to, PLAY, RULES and QUIT are picked from its menu and the board is played with the D-pad, A, B, L
and R. The hidden cards are read from RAM only to choose which card to flip. Every board must deal one
of its level's ten layouts with the cursor in the middle and the counter at 0. **Scenarios:** no Coin
Case; a Voltorb on the first flip from 0 coins; two clears (payout equals the product of the flipped
cards, Lv. 2 then Lv. 3); B then NO by B and by A, then YES with nothing flipped; a cash-out after four
flips at Lv. 3; all four memo marks on all 25 cards, erased again, then a clear; a win at 9,998 coins
(trimmed to 1 and announced as 1), a full case (refused) and a payout that fits; twelve clears with
eight or more cards flipped (Lv. 1 to 7, the streak into Lv. 8, never past it) and a first-flip
Voltorb at Lv. 8 (back to Lv. 1); and six seeded mashes of every key through the messages, the menu and
the boards with the case near empty and near full. After every talk the field must be walkable with
the same windows, sprites, tasks and heap bytes as before, the board freed and the table back at Lv. 1.
**The bug it found:** B pressed on the frame after the deciding flip opened "Quit the game?" on a board
that was already cleared or already lost. YES then ended a cleared board as a cash-out (coins paid, no
"Board cleared!", no level up) and ended a lost round with no "A VOLTORB!" line and its Lv. 8 streak
intact. `last_then_b` and `voltorb_then_b` press A then B on consecutive frames: **372/374** unfixed,
**370/370** fixed (a mashed talk asserts per board, so the total moves with the path). `PW_VF_SEED=<n>` reseeds the mashes, `PW_VF_ONLY=<text>` picks scenarios,
`PW_VF_ROUNDS=<n>` sets the number of mashed talks.
**Soft reset (stress pass 13):** `reset` saves beside the table with a seeded balance (the last round
one coin under the cap), talks, and soft resets at a seeded frame (in the messages, the menu, the fade
or on the board) or after two multipliers are flipped with winnings pending. Continue must put the
player back beside the table with the saved coins, one Coin Case, no board allocated and the table at
Lv. 1, and the next talk must deal, clear and pay as before. No defect found: **94/94** for `reset`
alone and **485/485** for the whole suite on `74849422a4`.
**Retry limit (#1027):** the last scenario, `retry`, patches every layout's `maxFreeTotal` to 0 in the
loaded ROM image (`memory.write_rom_u8`, added to the shim for this), so `VoltorbFlipRetryBoardGen`
rejects every deal, then plays a clear and a loss and puts the bytes back. The redeal loop counted to
1000 in a `u8`, so it never ended: the screen stayed black and the board never took input. Whole suite
**374/384** on `stress12/land` `b0d2b7761d`, **391/391** fixed.

### `MomSavingsStress.lua`

Mom's savings account (`src/mom_savings.c`) had a host test for its arithmetic and no suite that talked
to her. `FLAG_MOM_VISITED` is set by script so she is in her after-the-errand state. Everything after
that is real input. The first talk offers the account once, and NO leaves saving off. DEPOSIT with an
empty wallet and WITHDRAW with an empty account are refused in her words. The amount picker starts at
0, cannot pass the wallet, the balance or the room left on the other side, and never goes below 0. A
at 0 and B both move nothing, and a deposit or withdrawal moves exactly the dialled amount. The account
stops at 999,999 and so does the wallet. STOP SAVING and START SAVING flip the flag only on YES. With
saving on, a won trainer battle (started through the debug Trainers menu, so the share runs through
the real money reward and battle message) sends a quarter home and says so. With saving off it says
nothing, and at the account limit only the room left is taken. A seeded mash of every key through the
whole conversation keeps wallet plus account constant. After every talk the field must be walkable
with no window or task left behind. No bug found: **168/168**. `PW_MOM_SEED=<n>` reseeds the mash,
`PW_MOM_ONLY=<text>` picks scenarios.

### `PokedexRegionCursor.lua`

Two scenarios on the Pokedex list, with seen flags and the warp as setup and every menu step as real
input. `collapse` sees six scattered species and requires the numerical list to hold each seen entry,
one row for each run of unseen entries behind it, and nothing after the last seen entry. Down walks to
the last row and stops, and A on a collapsed row opens nothing. `travel` sees the first 386 species,
switches to REGION DEX through the search menu (SELECT, Shift, Mode), pages to the end of the Hoenn
list, views the last entry, closes the Pokedex, arrives in Pallet Town and opens it again.
**The bug it found:** the Pokedex reopens on the row of the last entry viewed, and that row was never
checked against the list being opened. The Kanto regional list is shorter than the Hoenn one, so the
list opened past its own end with every row blank and no picture until the player scrolled back up:
**18/20** unfixed, **20/20** fixed.

### `RoamerArrivalCue.lua`

Stress pass 12 on the roamer arrival cue (#947, #1007). `InitJohtoBeastRoamers` releases Entei and
Raikou (setup), a level 100 Jolteon and a Repel keep the walk clear, and nothing else is written:
the beasts move by the game's own rules. The player holds Up and Down across the Route 30 /
Route 31 seam (120 crossings by default), then walks in and out of the Route 30 house 30 times.
A per-frame sampler watches the map id, both roamer maps, the queued cue species, the "?" icon
sprites and the cry player. For each load it judges the roamers once the load has run (the save
block's map id changes a few frames before the roamers move): the cue must be queued exactly when
an active roamer is on the player's route, the frame it is consumed a "?" must rise and the cry must
start, on that route, and nothing may queue a cue between loads. The route's own wild Pokemon raise
"?" marks, so a bare icon is not counted. The last part saves on Route 102, soft resets and
continues three times, and walks into Petalburg City (map 0/0): no cue may be queued by the reload
or fire in the city. A typical run judges about 180 loads, some 25 with a beast on the route
(the beasts bounce between Routes 29, 30 and 31, so runs of several loads in a row are normal).
No bug found: **280/280** on `4354136b20`.

### `RidingMusicOption.lua`

Stress pass 12 on the Ride Music option (#948, #1007) and the per-map night track (#988). A Mach
Bike, the Surf tool, a Lapras and the fifth Badge are given by script; every mount, Surf, option
change, save, Continue and step is real input, and the song is read from the BGM player after each
one. Bike, Route 102 and Petalburg City: Theme plays the cycling theme, switching to Area on the
Options screen while riding returns the route's music at once and clears the saved music, the seam
changes the song, switching back restores the cycling theme, mounting in Area changes nothing, a
save on the bike continues with the right song in either setting, and changing the option on the
main menu (where nothing re-applies music) before Continue still plays the route and leaves no
cycling theme behind after dismounting. Surf, Petalburg pond: the same switches on the water, a
main-menu change before Continue, and stepping ashore. Night, Fallarbor Town: the clock is moved
with `localTimeOffset`; nightfall and daybreak while sitting on the bike, the option switched both
ways across each, Route 113 and back at night on the bike and on foot, the Pokemon Center door, and
a Continue at night must each play the day track, the night track or the cycling theme as the
setting and clock say. No bug found: **179/179** on `4354136b20`.
**Takeover (#1037):** `VAR_GOLDENROD_CITY_STATE` is set to 6 by script and the player walks up over
Goldenrod City's music trigger at (33,26), which starts the Rocket takeover theme and saves it. In
Area the theme must play through a mount, a dismount and three more rides, and end on riding out to
Route 34; in Theme the cycling theme replaces it on mounting, and riding over the trigger puts it
back for the rest of the ride and after it; with the state at 11 the trigger is silent and the bike
behaves as in any city. Unfixed, every dismount cleared the saved track and the city's own music
came back. Whole suite **244/250** on `stress12/land` `b0d2b7761d`, **250/250** fixed.
**Warps (pass 13, #1037):** after riding in Theme, Petalburg's Pokemon Center door (in on the bike,
out on foot), a scripted wild battle won on the bike in Theme (the cycling theme comes back) and in
Area (the city's song), Fly from the real party menu and fly map while riding, and a whiteout from an
Explosion draw while riding with the cycling theme saved must each land on the map's own song with
nothing saved. A Theme seam crossing on the bike plays the next map's song, as `TransitionMapMusic`
does in pokeemerald. No defect found: whole suite **306/306** on `f58a0f59`.
`PW_RMO_ONLY=<bike|surf|night|takeover|warps>` runs one part.

### `RoamerColdContinue.lua`

Issue #1031 expected a Johto beast on Petalburg City's ponds after a reset, because the roamers'
current maps are not saved and an unset map reads 0/0, which is Petalburg City. Played, it cannot
happen: `CB2_ContinueSavedGame` runs `UpdateMiscOverworldStates`, which moves every active roamer to
the first map of one of its location sets before the player has control. `InitJohtoBeastRoamers`
releases Entei and Raikou (setup), the game is saved below the pond at (22,9), and after each of six
soft resets and Continues both roamer maps are read at once: active, not 0/0, and in a Johto route
group every time. The player then Surfs the pond until four wild Pokemon are met (about 1,300 steps):
all Marill, no roamer battle, and no beast walking the pond as an overworld Pokemon. `PW_RCC_UNSET=1`
is the control: it zeroes both roamer maps before the surf, and Entei walks the pond within 45 steps,
so the suite fails as it should. **59/59** on `stress12/land` `b0d2b7761d` and on the fixed ROM; no
game change. `PW_RCC_CONTINUES`, `PW_RCC_STEPS` and `PW_RCC_BATTLES` size the run.

### `JohtoContactDays.lua`

Stress pass 12 on the Johto route-trainer contacts (#989). A level 10 Jolteon with Thunderbolt
leads (one met at a higher level disobeys without Badges and the battles drag); the contact
menu flags and Joey's Route 30 object are set as Mom's Pokegear scene leaves them; every talk,
answer and battle is real input (A answers each prompt and picks the first move). For Joey
(Route 30) and Liz (Route 32) the suite plays two days. First day: the real first battle, Yes to
the number; the daily flag must be set and talking again must start no battle. Later day: the two
flags a declined number would leave clear the next morning (registered, daily) are cleared, the
player swaps numbers, and the daily flag must stay clear, the next talk must offer and fight the
rematch, the rematch must set the daily flag, and a third talk must start no battle; Liz must hand
over the Lemonade. For Wade (Route 31), beaten on an earlier day: Yes to the number must leave
today's Berry waiting, and the next talk must hand it over. Screenshots are taken with the first
page of each second talk fully printed. Before the fix the number swap itself set the daily flag,
so Joey and Liz said "We already battled today." and Wade "No more BERRIES today." on a day with
no battle and no Berry: **47/53** on the parent ROM.


### `JohtoContactRollover.lua`

Stress pass 13 on the Johto contacts (#989, #1015) with the clock, not hand-cleared flags, turning the
day. A level 10 Jolteon with Thunderbolt leads; the contact menu flags, Wade's defeat flag and the
clock flag are setup, and every talk, answer, battle, list scroll and call is real input. Day 1: Joey's
and Liz's first battles and number swaps register two contacts on one day, and Wade, beaten earlier,
swaps numbers and hands over the day's Berry. The Match Call list is opened, each contact is called
(each says the day is used up), and `localTimeOffset` is wound a day on while the list is on screen.
Daily state turns over at the next map load, as every daily flag does (`DoTimeBasedEvents` runs from
the map loaders and Continue), so after closing the list the flags and `VAR_DAYS` still count day 1
and Liz starts no battle. After the next map load `VAR_DAYS` moves on once, all three daily flags are
clear, the list shows the waiting mark on all three and each phone message offers the day's battle or
Berry; Liz and Joey each fight exactly one rematch (Liz hands over the Lemonade), Wade gives one Berry,
and the phone then says the day is used up again. It found no defect: **84/84**.

### `MatchCallFullList.lua`

Stress pass 13 on the Match Call list at its limit. `LoopedTask_BuildMatchCallList` fills
`matchCallEntries[MAX_REMATCH_ENTRIES - 1]` (99) with the enabled special headers and every registered
Hoenn rematch entry no header owns. With one rival per gender that is 24 + 64 = 88 rows, the most a
save can hold. Setup sets every header's enable flag (Baoba and the three Johto contacts included)
and every Hoenn registered-trainer flag and warps to Violet City; opening the list, scrolling, paging,
Call, Check and a seeded mash (`PW_MCF_SEED`, default 8801) are real input. **Oracle:** 88 rows built
and 88 in the list window; header rows first, then rematch rows, each in ascending id order with no
repeat; Down stops on row 87 and Right (page down) stays there, Left pages back to row 0; calls to the
last row (Kira and Dan), row 44 and Joey print that contact's own message inside the buffer and return
to the list; each Check page opens and B closes it; after the mash the player is back on a walkable
field in Violet City with every flag unchanged, and a reopened list has the same rows. The list has no
delete option (Call, Check, Cancel). Entry rows are 8 bytes (`mapSec` is a u16 since the MAPSEC widening
and the ABI pads the struct). It found no defect: **40/40**.
### `KirkShuckieReturn.lua`

SHUCKIE stands on the tile west of Kirk while Kirk has it, and that tile is one of the three Kirk can
be spoken to from once SHUCKIE is on loan. With real input the suite borrows SHUCKIE (YES, then NO to
the nickname) and hands it back twice: from below Kirk, where SHUCKIE must return to its usual tile,
and from SHUCKIE's own tile, where it must come back beside Kirk but not on the tile the player
stands on. It then walks away and re-enters the house, where SHUCKIE is on its usual tile again.
The errand var is reset between the two rounds as setup only. **22/23** on the unfixed ROM (SHUCKIE
and the player both at 3,4), **23/23** with the fix.

### `OldSaveAppendedObjects.lua`

Twelve small interiors gained an appended object between #870 and #1008. A save made standing in
one of them on the parent ROM has a zeroed template slot where the new ROM's object table has an
entry. Continue never re-read templates, so the first step spawned that empty template: local id
0, graphics id 0 (the player's own sprite), standing in the wall at map tile (0,0). For Cozmo's
house, Mauville's trade house, Kirk's house and the Pacifidlog lookout the suite stands inside,
leaves the state a parent-ROM save holds (the appended object removed with the game's own
`removeobject`, its template slot zeroed as a map load leaves an unused slot), saves from the
Start menu, soft resets, continues and walks two steps. No live object may have local id 0, the
appended slot must hold this ROM's template, and the object must be present (table display,
SHUCKIE, telescope) or hidden (the Meteorite before it is returned). **29/40** on the unfixed ROM,
**40/40** with the fix. With a save argument, `PW_REAL=1` and `PW_CASE=<house>` the suite resumes
a real parent-ROM save instead: a save made on `8024639d41` in the Pacifidlog lookout goes from
3/6 to 6/6.

### `BattleUiStress.lua`

Stress pass 12 on the in-battle UI from #983 to #1006. Every battle starts from a field script
(`setwildbattle` and `dowildbattle`, or `StartMarowakBattle` for the ghost) and is then played with real
input; foe moves are written into the battler each turn so a scene is repeatable. Scenarios:
`singles` and `doubles` open Battle Status with L, walk every card with A, L, R and Down, then mash
L, A, B and Start through the fades for several seeded cycles, and compare sprite sheet tags, OBJ
tiles, palette tags, sprites, heap and the BGM before and after; `effects` stacks about 25 states on
a wild Snorlax over 29 turns and screenshots each row of both detail pages; `perish` reads the left
edge of the right-aligned Perish Song count from the window's pixel buffer on counts 3, 2 and 1
(Refs #1017: the last turn read "1 turns"); `identified` uses Foresight and then Miracle Eye and
checks the second list row stays empty (Refs #1018: two "Identified" rows); `hud` turns the opposing
HP percentage on, toggles it with Start in doubles, takes a Battle Status round trip in each state
and lands a hit; `protect` counts the frames the shield cue is on screen outside the guarding move's
own animation for a spread move (two targets), Double Slap (one cue), Feint (none), Wide Guard,
Quick Guard, Detect and Spiky Shield; `ghost` fights a ghost without the
Silph Scope, checks the blank foe card opens nothing, and counts visible sprites before and after
Battle Status and the Bag (Refs #1019: a shadow of the hidden species appeared under the ghost).
Knobs: `PW_BUI_SEED=<n>` mash seed, `PW_BUI_ONLY=<text>` scenario filter, `PW_BUI_CYCLES=<n>`.
The held item icon and the boss line for the last Pokémon are in `BattleItemBossStress.lua`.

### `BattleStatusFacts.lua`

The third part of `BattleUiStress.lua` (`PW_BUI_PART = 3`): what Battle Status says against what the
battle does. Each state is built with real moves from both sides, the card is opened with L and A, and
the suite counts the rows the effects list drew and sums the pixels of the description box.
`brick` puts Reflect and Light Screen on the player's side with Light Clay, lets the foe's Brick Break
break them and checks both rows leave at once (Refs #1024: the player's rows stayed until the old turn
count ran out), then plays seven more turns and fails on a second "wore off" line (Refs #1049), and
repeats the break on the foe's side and with Aurora Veil. `sub` checks an intact Substitute is one
row on its owner's card only, leaves when the foe breaks it or the owner switches out, shows on the
foe's card for the foe's own, and is one row among four cards in a double battle (Refs #1028: no row).
`cloud` sets rain, brings Rayquaza in with Baton Pass and checks the rain keeps its row while the
description changes, on the foe's card too, and changes back when Rayquaza leaves; meets wild Golduck
until one has Cloud Nine; and does the same across all four cards of a double battle (Refs #1030: the
row promised the Water boost). `toxic` badly poisons the foe with Toxic (a row), cures it with the
foe's Refresh (no row), poisons it with Poison Powder (no row), and repeats on the player's side
(Refs #1034: both kinds looked the same). `facts` measures Thunderbolt and Flamethrower with and
without Mud Sport and Water Sport, and the Salt Cure loss of a Normal and a Water type at the end of
a turn, and compares them with the row text read from the ROM (Refs #1041: "halved" for a third,
1/16 and 1/8 for 1/8 and 1/4). `sub` and `toxic` also mash the screen open and shut six times with the new
row up and compare sprites, sheets, palettes, heap and music.
Knob: `PW_BUI_ONLY=<text>` scenario filter (`brick`, `sub`, `cloud`, `toxic`, `facts`).

### `BattleHpSyncStress.lua`

Stress pass 13, the sixth part of `BattleUiStress.lua` (`PW_BUI_PART = 6`, scenario `hpsync`): moves that
change HP without a damage step, and whether the box still shows the real HP. The opposing HP percentage
is on, the player has a level 100 Blissey (Gengar for Curse) and a Chansey, and the foe is a wild Snorlax
(Gengar). For a move that faints its user (Final Gambit from either side, the player's Misty Explosion,
Healing Wish and Lunar Dance, and the player's Pokemon taken down by a foe's Destiny Bond) every frame
the box is up with the user at 0 HP must show neither the full bar nor the full-HP numbers or
percentage. For a move the user survives (Mind Blown, Steel Beam, Pain Split, Curse, Belly Drum,
Substitute, Clangorous Soul, Fillet Away and Struggle, each from both sides) the HP must change, and
both boxes, bar and numbers or percentage, must match what a Battle Status round trip redraws from the
real HP. Final Gambit set the user's HP to 0 before a passive bar update that asked for no loss, so the
numbers read 650/650 and the percentage 100% for 68 frames before the faint (Refs #1060): **152/156** on
the parent ROM, **156/156** with the fix. The foe's instant drops (Memento, Explosion) are `BattleComboStress.lua`'s.
Knobs: `PW_BUI_SEED=<n>`, `PW_BUI_ONLY=hpsync`.

### `BattleSelfKoStress.lua`

Stress pass 14, the seventh part of `BattleUiStress.lua` (`PW_BUI_PART = 7`, scenario `hpsync2`): the
self-KO and simultaneous-faint paths the pass 13 fixes for #1055 and #1060 did not reach. The opposing
HP percentage is on and every case records the bar, the numbers and the percentage of each watched box
on every frame of the turn, then asserts the box was seen at 0 HP and never showed the pre-turn bar or
the pre-turn numbers or percentage while the Pokemon was at 0. Cases: recoil (Double-Edge, Brave Bird
and Head Smash from the player, Double-Edge from the foe), Life Orb from both sides, Rocky Helmet and
Rough Skin taking the foe's attacker down, Aftermath with both sides fainting on one hit, the foe's
Destiny Bond claiming the player's Pokemon (the foe strikes first with Quick Attack, because using a
move ends the bond), Perish Song counting both sides out, Memento and Explosion by a wild foe in a
double battle (both of the player's boxes watched), and Final Gambit against a Ghost, against Protect
and against a Substitute, where the user still drains to 0 and the target's box does not move. Each
case starts on a free field and ends its battle with a move the foe is not immune to. **101/101** on
this tree; no defect found.
Knobs: `PW_BUI_SEED=<n>` mash seed, `PW_BUI_ONLY=hpsync2`.

### `BattleItemBossStress.lua`

The second part of `BattleUiStress.lua`: it sets `PW_BUI_PART = 2` and runs the same file, because the
whole set does not fit one run's frame cap. No bug was found by it; it is coverage. Scenarios:
`items1` plays Knock Off, Thief and Covet in a wild single battle and watches the item icon sprite
frame by frame: one icon, the right picture (the pixels differ per item), from the holder to the
taker or off the screen, and none for no item, Sticky Hold, Mail, a Mega Stone, a Z-Crystal, a
Substitute, a miss, a user that already holds something, or a hit that ends the battle. A wild
Thief sends the item to the Bag. Magician and Sticky Barb show it too. A seeded mash runs through
four animations, thirty uses in a row leave the OBJ tiles, sheet tags, palette slots, affine
matrices and heap where they were, and a second battle with the battle scene off shows no icon and
still moves the item. `items2` hits both foes in a double battle in one turn (two icons, one at a
time). `boss` fights Roxanne, the only trainer with a line for the player's last Pokémon: with three
Pokémon it comes on the third send-out and with two on the second, once, waiting for one press;
never with a party of one, after U-turn, Baton Pass, Roar, an Eject Button or a Red Card, or a
second time after a revive; it also comes after the Shift prompt, after both leads faint at once and
in the champion rematch on the Hard team. What the last Pokémon meets on the way in (Stealth Rock,
its own Intimidate) reads the same as for one that is not the last. Roxanne's Pokémon take the
player's item with Pickpocket, Knock Off and Thief (icon from the player's side) and the item is
back after the battle. `pct` checks the opposing HP percentage at 99%, at 1 HP of a large maximum
(1%, never 0%), behind a Substitute, after Transform, across a party screen and Battle Status round
trip, and in a double battle when one foe faints and the player's Pokémon level up. `reshow` opens
the party screen, the Bag and Battle Status in a ghost battle with and without the Silph Scope and
counts sprites. `second` opens Battle Status in a second battle in a row, `multi` in the Steven tag
battle (four cards, each trainer's name over the right side), `tutorial` in the catching tutorial
and `safari` in the Safari Zone, where L opens nothing.
Knobs: `PW_BUI_SEED=<n>` mash seed, `PW_BUI_ONLY=<text>` scenario filter.
Not covered: recorded battle playback (the screen opens only from the player's own command prompt),
link battles, the Lance tag battle, and a form change that alters maximum HP (none is reachable).

### `BattleComboStress.lua`

Stress pass 13, the fourth part of `BattleUiStress.lua` (`PW_BUI_PART = 4`): the battle features from #983 to
#1006 in combinations the earlier parts do not play. `instant` turns the opposing HP percentage on and lets a
wild Snorlax use Memento, Explosion and Self-Destruct, which empty the user's bar in one step instead of
draining it; the box stays up through the rest of the move, and the percentage beside the empty bar must
not still read 100% when the faint hides it (Refs #1055). Some move animations hide the boxes for a while, so the reading is taken from the last frame the box is
up with the foe at 0 HP. `money` wins Roxanne's battle with an
Amulet Coin held and Pay Day used on every knockout, with Mom saving and the wallet empty and her account
9 short of its limit, with the wallet near 999,999, with the account at its limit, and with saving off and
the wallet at its limit: the "sent home" line names the share or is absent, the account gains exactly the
share, and the wallet gains the rest of the prize and all of Pay Day, capped. `bosssub` puts Roxanne's
Pokemon behind a Substitute before the player's last Pokemon comes out, at Mid and at Instant text: her
line slides her picture in over her Pokemon's sprite buffer, and the doll must keep the doll's picture and
colours afterwards (Refs #1056: her Pokemon's own picture stood behind the Substitute until it broke or the
screen was rebuilt), and a Battle Status round trip must draw the same doll. Her AI sometimes withdraws the
doll's owner first; that battle is played out and the case repeated, at most four times.
Knobs: `PW_BUI_SEED=<n>`, `PW_BUI_ONLY=<text>` (`instant`, `money`, `bosssub`).

### `FrontierBattleStatus.lua`

Opens Battle Status with L at the first command prompt of a Battle Arena, Battle Palace and Battle
Factory challenge taken at the desk with real input, opens the first card's details, backs out, and
compares sprite sheet tags, OBJ tiles, palette tags and sprites before and after. The challenge is
then won once and retired, so the shared driver's checks (party restored, status cleared, follower
back) run after the screen was opened. `frontier_facility.lua` gained an optional per-case `onTurn`
hook for this. The screenshots show the facility trainer's name over the foe's card and the rental
Pokémon on the player's. Knob: `PW_CASE=<text>`. Not covered: Tower, Dome, Pike and Pyramid.

### `OldSaveAddedObjects.lua`

A save made inside a room, continued on a ROM whose room has one more object than the save knows.
Bill's Eevee, the Weather Institute Castform and the Silph Co. Lapras were appended to their maps'
object tables. A save made in one of those rooms before that has no template in the new slot, and on
Continue the templates stay as saved while `TrySpawnObjectEvents` runs to the ROM's object count. The
empty slot (local id 0, graphics 0, position (0,0)) spawned as a player-shaped figure in the top-left
corner of the room, inside the wall, as soon as the player stood at x <= 9 and y <= 7.

Each case warps into the room, zero-fills the appended slot (the layout the older ROM saved; the gift
Pokemon is not out, so no live object goes with it), saves from the Start menu, soft resets, picks
Continue and walks toward the corner with real input. It asserts that the saved objects come back,
that no object with local id 0 exists, that the player keeps control, and that leaving and coming
back loads the whole table again. `PW_OSA_REAL=<group>` runs only the Continue half on a real save
from the parent ROM passed to the runner; saves made on `e41b000729` in Bill's House and the Weather
Institute both showed the figure. **28/31** unfixed, **31/31** fixed.

### `KurtBallAffinityTalk.lua`

Kurt names the types each of his BALLS favours before he makes them. Setup puts Azalea past the
Slowpoke Well and gives five of each berry. For every row of his menu the player talks to Kurt, picks
the row, reads the line ("The Heavy Ball is also good at catching these types. Rock, Ground and
Steel. Shall I make five?") and answers No: the menu comes back. The same row is picked again and
answered Yes: five berries become five BALLS and control returns. Each of the three pages is
screenshotted on both visits. A last talk asks for Love Balls with no Pecha Berries left; Kurt must
name the missing berries in the plural. He said "I don't see 5 Pecha Berrys!" (the text appended an
"s" to the item name): **39/40** unfixed, **40/40** fixed.

### `VictoryCatchStress.lua`

The Friday Lapras of Union Cave B2F and the Victory Catch it offers. Setup builds the party, the
Balls, the PC and a Friday on the clock and warps to the shore; from there the player Surfs out, talks
to the wandering Lapras and plays the battle through the real menus. Cases: Yes with one Poke Ball
(nickname declined); the caught Lapras never returns; No by B and by the cursor; an empty Ball pocket
and a full party with full boxes (told so, no offer); backing out of the Ball pocket; Left, Right, L
and R in the locked Ball pocket; a Ball tried before the win (refused in the Bag, nothing spent, no R
shortcut); a full party with the catch sent to a box, and swapped into the party with a typed
nickname; a faint by poison at the end of the turn; the lead fainting first to Explosion, Final
Gambit and Perish Song with a second Pokemon behind it, accepted and declined; running; a level-up
and evolution on the catch EXP; the recoil of the Double-Edge that wins and the cost of a Life Orb,
each taken once before the offer whether the Ball is thrown or not, fainting a hurt lead with a second
Pokemon behind it (the offer still comes) and ending the battle with no offer and no Ball spent when
it takes the only Pokemon; four seeded mashes from the offer on; and a Saturday with no Lapras.
After every battle: no crash or freeze, control on the field, the one-battle flag clear, the party
and PC decode with nothing duplicated or lost, the Balls spent match, and the Lapras object and its
hide and caught flags agree with the outcome. `PW_VC_ONLY=<text>` picks cases, `PW_VC_SEED=<n>`
reseeds the mashes, `PW_VC_TRACE=<n>` logs the driver. It found no defect at first: **332/332**.

The recoil and Life Orb cases came with #1023 and #1050. The driver reads the lead's HP on every
frame of the battle and counts what it loses once the Lapras is down (its own move or item) apart
from what the Lapras dealt (a level 20 Ice Shard goes first), so the cost is checked to the point:
33% of the Lapras's HP for Double-Edge, a tenth of the holder's HP for the Life Orb. **Discrimination:**
on `stress12/land` at `b0d2b7761d` these cases fail 16 checks, 455/471 (no recoil or Life Orb cost when the
Ball is thrown, the Lapras caught by a lone Pokemon at 10 HP where declining draws the battle);
fixed, **471/471**.

### `PichuChaseStress.lua`

The spiky-eared Pichu of Viridian Forest. Setup gives the party, Master Balls and the caught-Celebi
flag and warps two tiles from each of the Pichu's three spots; the step up to it, the talk, the battle
menus, the Bag, the save and Continue are real input. In order: no Pichu before the Celebi is caught;
the first hint, which names the middle sand and leaves nothing on the south sand; the flowers are
empty while the Pichu is on the middle sand; a save beside it, a soft reset and Continue, then the
second hint; at the flowers a run (it stays), a knock-out (it slips away and is back on the next
visit), a whiteout with a lone Lv. 2 Magikarp (control returns outside the forest and the Pichu is
back), and a Master Ball with a full party (it goes to the PC, the chase var reaches 3 and all three
spots stay empty). The chase then runs twice more under seeded mashes with only the invariants
asserted. Every step checks the chase var, the Pichu's object and template, the party and PC, and
that control returns. `PW_PC_SEED=<n>` reseeds the mashes. It found no defect: **108/108**.
**Continue (pass 13, #998):** a fresh chase is saved, soft reset and continued at every stage
(beside the south sand, right after each hint, beside the flowers, after the catch) and the next step
is played each time; then three saves made on `4354136b20` (MD5 `4c249ba21a32ee4380afd85298302b54`)
at chase stages 0, 1 and 2, before the var split ran on Continue (`fixtures/pichu_4354136b20_stage{0,1,2}.srm`,
loaded by the suite), must show the Pichu where the stage puts it and run to the catch. No defect
found: whole suite **210/210** on `f58a0f59`. `PW_PC_ONLY=continue` runs only this part.

### `PichuChaseLeftovers.lua`

What happens around the spiky-eared Pichu chase (PRs #986, #998). `PichuChaseStress.lua` plays the
chase itself.

**Fresh game.** Setup gives a Lv. 100 lead that knows Fly, Dig and Teleport, Master Balls, an Escape
Rope, the Hub Pass and the caught-Celebi flag, and walks in from Route 2 so the forest has a real
way out. Real input does the rest. After the first hint and after the second: an Escape Rope from
the Bag on the spot the Pichu just left, then Dig, Teleport, Fly (picked on the Kanto fly map) and
the registered Hub Pass, each used right beside the Pichu on its new spot. At the flowers: an Escape
Rope after running from the battle, Teleport chosen as a move in the battle, Teleport from the party
menu after a knock-out, and Dig after the catch. After every exit the chase var is unchanged, the
party and PC census is unchanged, the landing is walkable, and on coming back the Pichu stands on
the right spot and on neither other spot, with the object, the saved template and `FLAG_TEMP_1` in
agreement. The first hint and all four battles run under Instant text, the second hint under Slow;
the battles run under Set (run, catch) and Shift (knock-out), and both options still hold at the end.

It then checks the split of the var the chase once shared with Mt. Moon B2F's Miguel scene. The
suite writes the shared var and Miguel's defeat flag to each value a save from that window can hold
(chase 0 to 3 with Miguel unbeaten, Miguel beaten alone, chase 2 and 3 over a beaten Miguel) and
enters Viridian Forest first, then again Mt. Moon B2F first. Both vars, the Pichu's spot, a second
entry that must change nothing, Miguel's forced battle (it fires when he is unbeaten and is fought
to the end, it stays quiet when he is beaten) and the chase var after his battle are all asserted.
This half is old-save emulation: the three values are written, not played.

**Old save.** Passed a save whose caught-Celebi flag is set, the suite runs the same split checks on
what the save really holds: forest first, then after a soft reset Mt. Moon first, then the next
chase step is played. A save made inside the forest is first checked where Continue puts it: no
object from an empty template slot, a walkable field, a clean party. A save made in the forest with
the Pichu in sight, or on Mt. Moon B2F, instead plays one thing before any transition and ends:
talking to the Pichu, which must act its real progress, or walking up to Miguel, whose forced
battle must fire and must not cost the chase its progress. `PW_PL_TALK_FIRST=0` runs the split
checks on such a save.

The saves were made with real input by `PichuFixtureMaker.lua` on the pre-chase ROM (`8024639d41`,
save format 14) and on the shared-var ROM (`b9533b506d`). Tracked fixtures:
`lua/fixtures/pichu_pre986_forest.srm` (saved in the forest before the chase existed),
`lua/fixtures/pichu_window_HHC.srm` (caught on the shared var, Miguel unbeaten),
`lua/fixtures/pichu_window_HH_forest.srm` and `lua/fixtures/pichu_window_HH_moon.srm` (two hints,
saved beside the Pichu and beside Miguel).

Discrimination: on ROM `970b881c91ab3097745f42bae8f331f9`, before the split also ran on Continue,
`pichu_window_HH_forest.srm` fails "talk before leaving: at the flowers it battles" (the Pichu gives
the first hint and runs to the middle sand) and `pichu_window_HH_moon.srm` fails "unbeaten Miguel's
forced battle fires" and the chase checks after it (his battle overwrites the chase progress).

### `IcefallLoreleiLapras.lua`

Lorelei's Lapras (#970) in `FourIsland_IcefallCave_Back_Frlg`, through the room's own script. Setup
builds the party and options and warps to (12,21); the walk onto the trigger at (12,18), every
message, the battle with the grunt, the Start-menu save, the soft reset and Continue are real input.

While the scene runs the suite reads the live objects every other frame. It asserts the Lapras comes
out at (12,15) on the "ICE BEAM" line, stays visible, in place and alone on its tile with Lorelei at
(11,15) and the player at (13,15), and is recalled after the grunt's confession, before the grunts
leave. After every play: no crash or freeze, control back, the field walkable, the party and PC
unchanged, `VAR_MAP_SCENE_ICEFALL_CAVE_BACK`, `FLAG_HIDE_ICEFALL_CAVE_ROCKETS`,
`FLAG_HIDE_ICEFALL_CAVE_LORELEI`, `FLAG_HIDE_LORELEI_IN_HER_HOUSE`, `FLAG_HIDE_RUIN_VALLEY_SCIENTIST`
and `FLAG_TEMP_1` as the script leaves them, and the object list.

Cases: Mid text as the boy with one follower; Instant text as the girl with a full party led by a
Lapras; a save beside Lorelei after the scene, a soft reset and Continue (no Lapras, no grunts, the
trigger row walked both ways with no scene); an Onix following; a loss to the grunt with a lone
Lv. 2 Magikarp (whiteout, nothing changed, the scene plays again in full); a save one step before
the trigger, a soft reset while the Lapras is on the floor, Continue (no Lapras, var 0) and the scene
again; a save in the room with the Lapras template slot zeroed as a ROM from before #970 wrote it
(Continue reloads the room because the save predates an appended object, so the template and its
hide flag are back, the scene plays in full with the Lapras, and nothing spawns from the empty slot); wild Pokemon let into the room first; four seeded mashes of every button.

The trigger row has three coord events as in FireRed. (11,18) is wall and (13,18) is only reachable
from the north, so every play enters at (12,18). A Pokemon always follows the player in this cave, so
there is no play without one. Wild Pokemon walk the room and a repel-less step can start a battle, so
every case but "wild" holds a repel and the spawn timer up on each frame.

`PW_IL_ONLY=<text>` runs the cases whose tag contains the text. `PW_IL_SEED=<n>` reseeds the mashes.
`PW_IL_REAL=1` with a save from a ROM older than #970, made at (12,21) in the room before the scene,
runs the Continue half on that real save.

### `KurtBallThrows.lua`

Kurt's seven BALLS thrown for real (PRs #991, #996, #1004). Setup builds the party, the Ball pocket,
all the badges and the CATCH RATE option and starts each wild battle from an EWRAM script; the wild
Pokemon's moves become Splash so a long row of throws is safe. Every throw is real input: BAG, the
Ball pocket, the Ball, USE. The suite never writes the odds or the RNG. It reads each throw back from
the animation the engine asked for (0 to 3 shakes, or a catch) at the moment the result line prints,
checks the line against it, and so counts shake checks passed and failed. The expected odds are
worked out in the suite from the species' catch rate, weight and types.

Cases: a matching type for every Ball and every type in the table, first and second type (340 at
catch rate 255, a certain catch); no matching type (85, or 78 for a light target in a Heavy Ball),
where the pass rate of the shake checks must sit within 3.5 standard deviations and the catch must
not be certain; a Ball's own effect together with a matching type, which takes the better one and
never both (Moon Ball on Nidorina 160, Fast Ball on Jolteon 60, Level Ball on a Lv. 60 Tauros 60);
the Level Ball's own 2x, 4x and 8x; the Heavy Ball on Onix, Snorlax and Groudon; catch rate 3 at
Lv. 1 and Lv. 100, where a light target in a Heavy Ball has odds of 1 and is not a certain catch;
the 0.5x, 1.5x and 2x CATCH RATE options on a matching throw, a plain throw and the floor; and forty
throws with a full Pokedex, where critical captures are live. Each case also checks one Ball left
the Bag per throw, every catch is stored in the Ball that was thrown, a Friend Ball catch starts at
150 friendship, and nothing in the party or the PC is lost or doubled. At the end every caught
Pokemon still holds its Ball, the summary screen is opened (screenshot), the game is saved from the
Start menu, soft reset and continued, and the Balls and the summary are checked again.

The whole table is about 850,000 frames, so it is five cases that each fit the runner's default
frame budget and each end with the summary, the save and Continue: `KurtBallThrows.lua` (a matching
type; the Heavy Ball by weight) **122/122**, `KurtBallThrowsPlain.lua` (no matching type; critical
captures) **62/62**, `KurtBallThrowsOwn.lua` (own effect with an affinity) **41/41**,
`KurtBallThrowsFloor.lua` (catch rate 3) **37/37** and `KurtBallThrowsOption.lua` (the CATCH RATE
option) **59/59**. The four wrappers set `PW_KB_PART` and load `KurtBallThrows.lua`.
`PW_KB_FULL=1` plays every section in one run (needs `--env PW_MAX_FRAMES=1500000`): **293/293**.

`PW_KB_ONLY=<text>` picks cases whatever the part, `PW_KB_SCALE=<n>` multiplies the throws,
`PW_KB_TRACE=<n>` logs the driver. It found no defect.

### `CaptureLines.lua`

The lines a catch prints with NICKNAMES off (PR #995). The battle driver is the one from
`KurtBallThrows.lua`; every battle's lines are read from the battle text buffer as they print and
the caught Pokemon is then looked for in the party and the PC. The PC owner follows the map's
region, so the suite warps to Littleroot Town, Pallet Town and New Bark Town for each region's cases.

With room in the party (a new species, an owned species, five in the party): the catch line and the
Pokedex line name the Pokemon, no nickname is asked, no transfer line prints and the Pokemon is in
the next party slot. With a full party: "Add <name> to your party?" opens, No is chosen, and the
transfer line names the Pokemon (not the Ball), the right owner and the box it really went to, for
Hoenn, Kanto and Johto before and after `FLAG_SYS_PC_LANETTE`, `FLAG_GOT_SS_TICKET` and
`FLAG_SYS_PC_BILL`, for Kanto with only the other two regions' flags set, and for an owned species.
With the current box full the full-box line names the owner, the Pokemon and both boxes. A control
case with NICKNAMES on sees the nickname question through the same driver.

It then throws one of Kurt's BALLS where nothing can be caught: a Level Ball at a trainer's Pokemon
(blocked, the Ball stays in the Bag, the battle is then won) and a Moon Ball at the Pokemon Tower
ghost started the way the tower's script starts it (dodged, then a run). Last, a real grass
encounter in Safari Zone South with a full party and Lure Balls in the Bag: only Safari Balls are
thrown, the catch is in a Safari Ball and goes to LANETTE'S PC by name with no nickname question.

`PW_CL_ONLY=<text>` picks cases, `PW_CL_TRACE=<n>` logs the driver. It found no defect: **138/138**.

### `GiftCompanions.lua`

The gift Pokemon that stand beside their givers. Setup sets the story state each giver needs and warps
beside them; the talks, the save and Continue are real input. With a full party and full boxes the
giver refuses and the Pokemon stays on its tile. With room: the Pokemon stands on its tile
(screenshot), the Castform answers with its cry line when talked to and gives nothing, the giver hands
the Pokemon over and the one on the floor is gone at once (screenshot), it is still gone after a
Start-menu save, a soft reset and Continue in the room, the giver gives nothing a second time, and
it is gone on the next visit. It found no defect: **71/71**.

### `VermilionHarborRoof.lua`

Vermilion's Port Terminal stands in the harbor water south of the ferry pier. The suite walks out of the
terminal's north door onto the pier at (34,32), steps one tile west, starts Surf through the field prompt
onto (32,32) and holds Down, then repeats to the east from (36,32). The player must not change tile and
must still float on ocean water. Against the parent ROM both sides fail: the surfer moves onto the roof
corner, a passable land cell at the water's elevation (10/14). The debug warp spinner cannot reach
Vermilion's warp 10, so the suite enters through the terminal (map 43/2, warp 0) and walks Up.

### `VermilionHarborOldSave.lua`

Vermilion's harbor changed in #870 and #871: the harbor office door at (26,29) became boardwalk, the
Port Terminal was built on the water south of the pier with its door at (34,32), and the city gained
an eleventh object (#1025, #1051). Three cases, each first with a save the suite makes itself (the
eleventh object removed with `removeobject`, its template zeroed and the parent ROM's two door
blocks written into the saved view) and then with a real save from the parent ROM `8024639d41`
(MD5 `decd404b55899b5d607875dbecac8ded`): `fixtures/v14_vermilion_office.srm` saved at (26,30) below
the office door, `v14_vermilion_door.srm` at (34,30) and `v14_vermilion_surf.srm` afloat at (34,35),
each a new game warped to the tile and saved from the Start menu. After Continue both door blocks
must be this ROM's, no object may come from an empty template, the office tile is walked over with
no warp, walking down from (34,30) enters the terminal and walking back out lands on (34,32), and
the surfer must stand on an open tile with an open neighbour and walk away.

On `stress12/land` before the fix **69/73**: both surf cases resume at (34,35) under the roof with
every side blocked. **73/73** with the fix (the surfer resumes on foot at (34,31)). A build without
the reload for a grown object table (`SavedMapPredatesAppendedObjects`) scores 59/73: the old door
block `069E` is back at (26,29), (34,32) is water `112B` and the terminal cannot be entered, which
is #1025 as filed. `PW_CASE=<office|door|surf>` runs one case.

### `KirkShuckieOldSave.lua`

Before #972 Kirk's errand var ended at 3 for both endings, and his house had no SHUCKIE object. Now
3 means handed back and shows SHUCKIE beside him, so a save whose player kept SHUCKIE showed a
second one (#1040). The house's entry script now asks whether the player owns Kirk's own SHUCKIE
(species, name and Kirk's trainer id, in the party or any PC box) and records the keep ending.

Fresh run, real input for the loan (YES, B on the nickname) and the return (YES): a real hand-back
shows SHUCKIE on re-entry; then SHUCKIE is borrowed again and the var set to 3 with SHUCKIE still
owned, in the party and then moved to a PC box (both setup), and re-entry must show no SHUCKIE, read
the errand as kept and get Kirk's closing line. Then three saves from the parent ROM `8024639d41`
are continued inside the house and checked on the first frame and after re-entry:
`fixtures/v14_kirk_kept.srm` (the errand played with real input, friendship raised to 255 before
the return so Kirk lets the player keep SHUCKIE), `v14_kirk_kept_pc.srm` (the same, SHUCKIE then
moved to the first box slot) and `v14_kirk_returned.srm` (handed back). **58/70** on the unfixed ROM
(a SHUCKIE at (3,4) in all six kept checks), **70/70** with the fix. Not covered: a kept SHUCKIE left
at a Day Care.

### `DaisyBrushSameVisit.lua`

The brush on DAISY's table is drawn by the map's load script once the TOWN MAP is handed over and
the player has a Hall of Fame entry, and its sign answers on the same two conditions (#1039). A
champion of another region can take the map with the entry already earned. Real input for every
talk, the two steps to the table and every read. Round 1, no Hall of Fame entry: the hand-over
leaves the table bare, the field tilemaps unchanged and the sign silent. Round 2, with the entry and
the hand-over pending again (setup): bare and silent before the hand-over; after it the brush block
is on (7,4), the field tilemaps in VRAM changed, the sign reads as the grooming brush, and the brush
is still there after re-entry. **21/23** on the unfixed ROM (the sign answers over a bare table),
**23/23** with the fix. A full Bag cannot refuse the hand-over: the Key Items pocket has 99 slots
and the game has 99 key items.

### `CopycatDollShelf.lua`

Copycat's room hides the gifted doll's shelf object on entry until the gift flag is set (#921), so
the lesson has to put the doll out itself (#1032). With a PIKACHU and one POKé DOLL the suite talks
to Copycat three times with real input: B on her offer, A then B in the party screen, then A all
the way. After each it compares the Bag, the gift flag, MIMIC in the move list and the shelf object;
then it walks to the tile below the shelf and reads it, leaves, re-enters and counts the doll again.
**29/31** on the unfixed ROM (no object after the lesson, and the tile below the shelf reads the
wall picture), **31/31** with the fix.

### `SafariFeederPair.lua`

The wild nature roll asks `GetPokeblockFeederWithinRange` for a loaded feeder within five steps. It
measured the second feeder from the first one's distance, so with two feeders loaded on one map the
later slot was never found unless the player also stood near the first (#1026). The suite enters
through the Route 121 gate, fills the case with pure spicy and pure dry blocks in turn (setup) and
loads the Northwest feeders at (33,15) and (31,29) from the case with real input, north first. At
eight tiles (one and five steps from each feeder, six steps from each, far from both) it calls the
game's own lookup and compares the active block's colour with the nearby feeder's. It then walks the
grass two steps from the south feeder, runs from 12 wild Pokemon and reads their natures, loading
both feeders again whenever they run down. Both feeders are then walked down and loaded south
first, and the eight tiles are asked again. **19/25** on the unfixed ROM (no active block near
whichever feeder was loaded second; 3 of 12 natures like the dry block), **25/25** with the fix
(11 of 12). `PW_FEEDER_MEETS=<n>` sets the sample size.

### `DecorWalk.lua` (manual)

The map-decoration work of #870 to #982 changed 127 maps. For each one the suite debug-warps onto its
first warp with a Lv100 party under a long Repel, every badge, the HM tools and the Mach Bike on Select.

**Talk phase.** It reads the header's sign events, the live objects and the header's object templates
(an object far from the camera has no live slot until the player walks near), plans a path over the
live map grid to a tile each can be read from, faces it and presses A. Each read logs a `TALK` line
with the text the game showed and takes a screenshot of the first box once it has printed. A target
with no path logs `UNREACHED`; an object template with nothing on its tile logs `ABSENT`.
`PW_DECOR_WARPS=<n>` re-enters by warps 1 to n and tries what is left, which reaches other rooms and
islands. After every read it checks: no crash screen, control returns, the game keeps running, the
player object sits on the saved tile and on a passable block, and a surfing player floats on water.

**Walk phase** (the first `PW_DECOR_TOP` maps, default 30). A walker plans a path to a random warp or
open tile and holds each step while a seeded noise source taps A, B, Start, Select, L and R.
`PW_DECOR_MODE=bike` mounts the Mach Bike first; `surf` walks to a shore, starts Surf through the
field prompt and wanders the water. `PW_DECOR_HOUR=22` sets the game clock for a night run (a new game
starts its own clock, so the runner's `--rtc` does not pick the time of day).

**Old saves.** `PW_DECOR_STAGE=save` with `PW_DECOR_ONLY=<map>` (and `PW_DECOR_AT=x,y`,
`PW_DECOR_VIA=x,y`) walks to a tile, saves from the Start menu and ends; run it on the parent ROM with
that tree's runner. `PW_DECOR_STAGE=continue` with the first 131072 bytes of that save boots through
Continue on the new ROM, checks the field and that no object shares a tile, reads everything, leaves,
re-enters and reads everything again.

Other knobs: `PW_DECOR_LIST=<a,b,c>`, `PW_DECOR_FIRST` / `PW_DECOR_LAST`, `PW_DECOR_WARP=<0..9>`,
`PW_DECOR_BASE=<seed>`, `PW_DECOR_FRAMES`, `PW_DECOR_TALK=0`. The whole list needs
`--env PW_MAX_FRAMES=900000` and about 40 minutes; run it in ranges.

It found the Vermilion Port Terminal roof corners a surfer could ride onto (`VermilionHarborRoof`,
#1012) and the Route 34 Day Care bookshelf typo (#1022). **Traps it paid for:** a debug warp lands on
a door warp, which is a wall block, so the passable-block check skips warp tiles. A stray direction in
a battle parks the action cursor on BAG or RUN and an A mash never ends the fight, so the walker
presses only A in battle and pins the cursor. A foe that Traces Lapras's Water Absorb heals from Surf
forever, so Ice Beam leads. A wall clock's YES/NO opens on NO. A Start-menu Bag opened by the noise
closes only with B, so the wait cycles Up, A, B, B once B alone has changed nothing. A save resumed on
a map whose layout changed shows the saved map view around the player until the map reloads, so the
old tiles stay walkable there; that is the game's own design.

### `LiveSignsStress.lua`

Stress pass 12 play of the state-dependent signs and markers added in PRs #873 to #968. Setup gives
one Pokemon, a Pokeblock case, money and a set clock, and warps to each spot; every read, pickup,
haircut, Pokeblock and Safari step is real input. Hoenn: the Route 121 gate opens a 500-step
session, the South board shows the live count and then 100, 10 and 1, each of the 11 feeders takes a
block from the case and draws that block's colour, and after a reload every feeder is still drawn
and reports its steps. Kanto and Johto: the Fuchsia and Johto gates open 600 and 500 steps, the
Center and Central boards follow the counter, and with one step left beside the board the step
raises time's up; paying refills in place and the board follows, declining returns to the gate with
the session closed. Harvest: nothing is ripe on a new save; after each regrowth every ripe site in
Berry Forest and Mt. Moon B1F is picked with A, its mark must clear at once, a second A finds
nothing, and no mark is left on re-entry. Salon: the notice reports both brothers by day, after the
older brother's cut, after dusk falls in the tunnel, after the younger brother's cut, after midnight
and the next morning. Shoal Cave: the expert's advice names the tide in the room at 02, 03, 08, 09,
15 and 21 hours.

Feeders: with blocks in the North and Northeast feeders, the Northeast block must show in North's
border strip, survive the walk across the boundary and back, and the North feeder is read at "Steps
remaining: 1" after a counted walk, emptied by the next step and then asks for a new block; a second
Northeast block is watched from North until the step that clears it across the boundary. Wild
encounters on the way are answered with Run. On the ROM before the border-strip fix this section
scores 13/17. Silph Co.: all 70 warp pads on floors 2 to 11 are stepped on, and the floor each one
leads to must be the number its label metatile shows. Kanto Route 23: at each of the seven gates the
plaques name the badge, the trigger refuses with one badge too few and names the same badge, admits
with it, and the opened gate is crossed north, south and north again unchallenged (the two southern
gates lie past y 127, out of reach of a script warp, so the player walks there from the Route 22
gatehouse door; at the two water gates the arrival warp sets the player down in the lane). Castform:
with six in the party and all 420 box slots full, Shelly is beaten on the real move menu, CASTFORM
appears beside the scientist and stays through a refused offer, and is handed over once one slot is
freed. Contest: the mats are absent on the plain park, present through a contest's judging and gone
after it. Beacon: the lens tiles and the city's night glow are dark while AMPHY is sick, a declined
offer changes nothing, the cure lights the lens before control returns, and it stays lit over a save
and Continue and a later visit. Union Cave: on seven consecutive days Bill's clue must agree with
whether LAPRAS is on B2F, exactly one day has the cry, and after the catch he hears only water.
Ilex Forest: 13 FARFETCH'D runs from every bird and both sides are watched cell by cell; the prints
must mark exactly the cells it ran over, pointing its way, with every other cell of the clearing
untouched, across two saves and Continues, and all are gone once it is herded home. Sprout Tower 3F
and Johto Route 23: the painting, each statue from every open side and the signs read as written.

Measured **374/374**. `PW_SIGNS_ONLY=<section>` runs one of `hoenn`, `feeders`, `kanto`, `johto`,
`harvest`, `salon`, `shoal`, `silph`, `route23`, `castform`, `contest`, `beacon`, `union`, `ilex`,
`sprout`, `johto23`; `PW_SIGNS_ROUNDS` sets the regrowth rounds (default 4).

### `PikeFortuneEye.lua`

The Battle Pike fortune teller's gold eye (PR #955), on the shared driver `pike_challenge.lua`. In
every three-path room the player walks to the teller and asks. A seeded choice accepts (the eye
metatile must lie before the arch she names and nowhere else, and her words must name that side and
one of the five fortunes), accepts and declines a second ask (the eye stays), or declines (no eye).
The player then walks through the marked arch and the room behind it must be of a kind that fortune
describes. Each new three-path room must start with no eye. `eye_queen` starts from a streak of 14:
before the last room the teller walks up with her warning, and no eye is drawn. Five challenges are
35 three-path rooms and about 510,000 frames, so they are three cases that each fit the runner's
default frame budget: `PikeFortuneEye.lua` (`eye_a`, `eye_b`: Lv. 50 and Open Level) **85/85**,
`PikeFortuneEyeEntrants.lua` (`eye_c`, `eye_d`: chosen entrants, a follower) **90/90** and
`PikeFortuneEyeQueen.lua` (`eye_queen`) **48/48**. `PW_CASE=<text>` runs the matching cases;
`PW_PIKE_SEED=<n>` reseeds the answers and the doors of declined rooms (default 20261119).

### `RangeInteractMash.lua`

Whole-range interaction mash for stress pass 12. The table in the file lists every object and sign
whose script, or a script it reaches, differs between the tree before #870 and `4354136b20`: 136
subjects in three regions, 54 of them added by the range (the Route 23 badge plaques, the Tanoby
nameplates, the rangers' habitat surveys, the telescope, binoculars and other picture windows, the
Voltorb Flip table, the lottery terminal, the Trainer School board, DAISY's brush, the gift
CASTFORM). Setup is debug-side: a script warp onto a tile beside the subject (a tile past 127 is
written into the pending warp, since `SetWarpDestination` takes `s8`), the hide flag cleared, and for
three subjects the story state they need. Everything after that is input. Each subject is talked
through with A and B, then (`RangeInteractMashAdded.lua`: the 54 added ones) visited again and mashed with
seeded A, B, Start, Select, L, R and D-pad for as long as the script holds control, and 22 picture
windows, boards, terminals, menus and paid talks are saved beside, opened, paged a seeded number of
frames, soft reset, Continued and opened again. After each: no crash screen, control returns, the
window count is back to the map's settled count, `sScopeViewOpen` is clear and a step works.
Trainers met on the way are fought and a wandering subject is waited for.

`PW_RIM_FULL=1` plays with six in the party, 420 boxed, full Items, Balls and Berries pockets, a
full decoration inventory, 999,999 money and 9,999 coins, and adds: nothing received or lost (party
identities, every box slot, the three pockets, the decorations, money and coins; a fee alone is
allowed). `PW_RIM_BROKE=1` plays with no money and no coins and logs every change. `PW_RIM_MASH=all`
mashes every subject in the one run. Those three need `--env PW_MAX_FRAMES=900000`.

The talk, the mash and the resets together are about 330,000 frames, past the runner's default
budget, so they are two cases: `RangeInteractMash.lua` talks to every subject and runs the 22 resets
(about 220,000 frames, **844/844**), and `RangeInteractMashAdded.lua`, which sets `PW_RIM_PART` and
loads it, visits the 54 added subjects, talks to each and mashes it (about 84,000 frames,
**482/482**). A wandering subject that steps away between the wait and the press is waited for again. `PW_RIM_SEED`, `PW_RIM_TEXT=<0..3>`, `PW_RIM_ONLY=<tag,tag>` and
`PW_RIM_SHOTS=1` are the other knobs.

Measured on `4354136b20` as one run: **1073/1073** default (126 played, 10 hidden in a fresh game's state),
**1468/1468** with `PW_RIM_MASH=all` at seed 8675309 and Mid text, **1534/1534** with everything
full at seed 27182 and Fast text, **1461/1461** with no money at seed 161803 and Slow text, where the
only changes logged were free gifts (Kirk's Shuckle, Bill's Eevee, the berry girl, the CASTFORM,
the Silph Lapras, Lostelle's berry) and trainers' prize money. No defect found.

Two harness lessons are built in. A setup script must never start while another script or a battle
transition is running: an injected warp over a step's wild encounter left a battle with an empty
foe that no key could end, which looked like a softlock and was the harness. `runScript` now plays
out whatever holds the field first. And a warp must wait for trainers who see the arrival tile.

The run did find that
`CapacityArrivals.lua` walked its castform probe onto the tile where #870 to #1008 put the gift
CASTFORM, 659/663 on master; its probe now steps Right and asserts that the CASTFORM stays when the
gift is refused.

`AuditCapacity.py` was extended for the same range. It now follows `callnative` targets and the
macros that wrap them into C and reports any that give or take a Pokémon, an item or money
(`native`), and treats `addmoney` as a gift that needs a wallet-room guard (`payout`): 902 sites,
0 unguarded (889 before). The Route 31 and Cianwood trades back, the Lake of Rage Magikarp sale and
the National Park contest removals are allow-listed as takes; the four Baoba bounty payouts are
allow-listed because `ScrCmd_baobacheckmon_Compat` always answers no, so they cannot run. They need
a wallet guard if that quest is ever wired up.

### `SaveV14FirstWrite.lua`

Save format v15 (#872) reuses four spare bits of every stored Pokémon record for the assigned title
and migrates a v14 file in RAM on Continue; the cart keeps v14 data until the next save lands.
`fixtures/v14.srm` is a save from the parent ROM (`8024639d41`, MD5
`decd404b55899b5d607875dbecac8ded`): a new game at the World Transit hub given six Pokémon, with
copies of party 0, 3 and 5 written to the first, a middle and the last box slot, the four reused
bits set by hand on party 1 and on the middle boxed record (which also carries 37 HP lost), saved
twice from the Start menu. The suite loads that image as the cart (`client.loadsave`, a fresh copy
per trial, because the loaded file becomes the cart), Continues, and checks that the save is at the
current format, every one of the nine records is present, untitled, byte-equal to its party twin
outside the title bits and keeps its lost HP. It then steps aside, saves, and cuts the power 0, 5,
10 ... frames into the 254-frame flash write, boots and Continues: the v14 save (re-migrated) or
the v15 save must come back on its own tile with the same records, and every sixth trial saves once
more and loads that save clean. `PW_V14_STEP`, `PW_V14_FROM` and `PW_V14_TO` pick the offsets.

**255/255** on `4354136b20` (52 cuts: 51 kept the v14 save, the cut after the write kept the v15
one). A mutant ROM whose migration skips the PC boxes fails every record check ("box 7 slot 18
title 15"), 20/27 over three cuts. No defect found.

### `TimerBallLongBattle.lua`

The Timer Ball's multiplier (1 + 0.3 per completed turn, capped at 4x) was built in a 16-bit field
before the cap, so at 50 completed turns `4096 + 50 * 1229 = 65546` wrapped to 10/4096 and the Ball
all but stopped working; 51 and 52 turns gave 0.3x and 0.6x (#1036). Each case is a real wild battle
against a level 14 Caterpie (catch rate 255; 95 PP between Tackle, String Shot and Bug Bite, so it
never has to Struggle; too high a level for the low-level bonus) with a level 100 Snorlax that only
knows Celebrate (no Pressure, which would halve that PP). The suite picks Celebrate on the move menu
until the game's own turn counter reads the wanted number, then opens the Bag, goes to the Ball
pocket and throws the one Timer Ball. At full HP a 4x Ball on catch rate 255 has odds of 340, a
certain catch, so every case must end caught: 10 turns (where the cap is first reached), 49 (the last
count before the wrap), 50, 51 and 52. A last case plays one real turn, writes 255 to the counter
(its ceiling; no wild Pokemon has the PP for 255 real turns) and throws. Each case also checks the
counter rose by one for each turn the suite played, that the Caterpie was at full HP and that the
Ball was spent. `PW_TB_ONLY=<n>` runs one turn count, `PW_TB_TRACE=<n>` logs the driver.

**Discrimination:** on `stress12/land` at `b0d2b7761d` the Caterpie breaks free at 50, 51 and 52
turns, 39/42; fixed, **42/42**.

### `ContinueOnAddedObjectTile.lua`

Pass 12 made Continue reload a map whose object table grew since the save
(`SavedMapPredatesAppendedObjects`), so the new object spawns from this ROM's template. A save made
on the very tile the new object stands on resumed with the object under the player: one figure
hidden under the other until the player walked off (the picture #1011 fixed for Kirk's Shuckie).
Each case warps beside the tile, takes the added object out and zero-fills its template slot (the
layout the older ROM saved; the Viridian Forest case clears the camper and the Pichu, both added),
walks onto the tile with real input, saves from the Start menu, soft resets and picks Continue. It
asserts the object is back on its own tile, no map object shares the player's tile, control
returns, and stepping back toward the tile is blocked by the object. Cases: the Petalburg Woods
ranger (19,36), the Ilex Forest ranger (20,61) and the Viridian Forest camper (26,60), each added in
the #870 to #1008 range with no hide flag. **28/31** unfixed (the player shares the tile with local
ids 14, 20 and 12), **34/34** fixed (the three blocked-tile steps run once the player is off the tile) (Refs #1058).

### `HeldItemIconStress.lua`

The fifth part of `BattleUiStress.lua` (`PW_BUI_PART = 5`, scenario `icons`), for #1054, which
registers the Knock Off, Thief and Covet icon's sheet and palette with the animation until it ends
instead of freeing them as soon as the sprite exists. Instant text and the opposing HP percentage
are on throughout. A wild single plays the three moves by the player and by the foe three times
under rain (Rain Dance each turn): one round shot, one with A and B mashed whenever
`gAnimScriptActive` is set, one with Battle Status opened between turns. A wild double does the same
with both foes, both player Pokemon and the HP numbers shown with Start. The tag battle beside Steven
(the debug multi battle) plays the moves by the player against two trainers and by the trainers
against the player and Steven's Metang, with Battle Status after each round. Every turn asserts one
icon per item that left its holder, never two at once, each with at least 20 inked words and four
colours, and the sprite sheets, OBJ tiles, palette tags, sprites, affine matrices and heap the turn
found (compared on turns where the rain and the fainted count did not change, since the weather icon
and a fainted Pokemon's sprites come and go with them). Wild foes' Knock Off and Thief take nothing
from the player (`B_TRAINERS_KNOCK_OFF_ITEMS` lets only trainers), so no icon shows; the trainers'
do. No defect found: **249/249** on `74849422a4`. The test ROM's new check in `CreateSpriteAt`
(`src/sprite.c`) is compiled only with `TESTING` (`-DTESTING=$(TEST)`), so it cannot fire in the
shipped ROM.

### `SeaCottageCellSeparator.lua`

Bill's Sea Cottage PC (#977). `RangeInteractMash` reads the PC only in a fresh game's state, so the
two states #977 drew, the cell indicator that blinks with each beep of the cell separator and the
Eevee monitor shown while the archive is open, had never been played. Setup gives one Pokemon (the
follower), sets the gender and warps in; every talk, answer, step, door, save and Continue is real
input. For each gender Bill, still a Clefairy, is talked to from the side that sends him on his
longer or shorter walk, and NO is answered first. With him in the teleporter (a temp flag kept in the
save) the game is saved, soft reset and Continued. The PC then runs the cell separator under a seeded
mash of every key; the monitor metatile is read every frame and must go PC, indicator A, then B and A
twelve times, then PC, with a camera pan, Bill in the middle of the room and control back. A full Key
Items pocket refuses the S.S. Ticket with nothing changed, one free slot takes it, and the monitor
stays the PC until the player leaves through the mat's arrow warp and comes back. Then the archive
monitor shows, each of the four Eeveelutions is viewed from the list (each marked seen) and B leaves
it; after a save, soft reset and Continue in the cottage the archive monitor and list are still
there. Party and money are compared after each part. No defect found: **121/121** on `74849422a4`.
`PW_SCS_SEED=<n>` reseeds the mash, `PW_SCS_ONLY=<male|female>` runs one gender.

### `OldSaveNewWalls.lua`

Cells that were open floor on `8024639d41` and are walls on this ROM, found by comparing every
layout's collision: TwoIsland (32,10), the Johto Safari Zone middle area (21,27), Hoenn's Safari Zone
South (30,34), Johto Route 23 (19,21), and the Goldenrod Game Corner's Voltorb Flip table, which walls
in (18..19,10..11) with the table object on (18,10). Eight saves from the parent ROM (MD5
`decd404b55899b5d607875dbecac8ded`), one per cell (all four table cells), each a new game warped onto
the cell and saved from the Start menu: `fixtures/v14_wall_*.srm`. After Continue the player must be
on the saved map with control, on an open tile with no object on it, and must walk out: a
breadth-first search over the live map grid (collision, elevation and live objects) must find a path
to a warp or to a cell outside the saved view, and the walk along it with real input must arrive. The
four maps without a reload keep the saved view of the old floor around the player and walk out. The
Game Corner gained an object, so Continue reloads it in place with this ROM's walls.
Unfixed (#1063), the mover for an appended object judged tiles from the saved view, where the table
is old floor: the saves at (18,10), (18,11) and (19,11) resumed on table walls and (19,10) was shut in
on all four sides. **58/63** on `d87fa5d9`, **64/64** fixed on `f58a0f59`.
`PW_WALL_CASE=<suffix>` runs one fixture (`gamecorner_19_10`, `johto_route23`, ...).

### `DunsparceTunnelVein.lua`

Stress pass 13 on the Dunsparce Tunnel gold vein (8b4e974f31), judged "not a bug" from source by an
earlier lane and here played on the real layout. Setup enables the National Pokedex by script and
warps in at the west end; every step, facing and A press is real input. Without the National Pokedex
the short layout is loaded and the vein's cell (21,2) is solid rock that no open tile touches. With
it the tunnel's ON_TRANSITION swaps in the dug-out layout, metatile 0x329 is drawn at (21,2), and
the vein read from the left (20,2) and from above (21,1) says it dips behind the boulder. A at the
boulder from (20,3) finds one Nugget and sets its hidden-item flag; a second A finds nothing. The vein
then reports the seam picked clean from both sides, after leaving for Three Island and coming back,
and after a save, soft reset and Continue in the tunnel (still on the dug-out layout, still one
Nugget). No defect found: **42/42** on `f58a0f59` (ROM MD5 `f58a0f590ac7329672eb8b98dfd67630`).

### `RelearnerCategorySwitch.lua`

Stress pass 13 on the summary Move Relearner's category switch (#943). Setup gives two level-50
Charizard (three moves, then four) and, mid-suite, one TM Dragon Claw; the relearner is opened from
the summary's moves page with real input, and the category (`gMoveRelearnerState`), the list and its
cursor are read from the relearner's own state after every press. Parts: with no TM in the Bag,
Select cycles Level-up, Egg, Tutor and back and never stops on the empty TM category, each list
fresh with the cursor on its first row; Select from the last row (Cancel) starts the next list at
the top; with the TM, teaching its only move leaves the TM list with Cancel alone and the cycle
skips TM from then on (TMs are reusable, so it stays in the Bag); a taught Tutor move leaves the list
and the cursor stays inside it; B on the Select frame and 12 frames after it asks to stop, and No
(Down, A) keeps the new category's list; a Level-up move on the four-move Charizard goes through the
forget-move screen and back to the same category; a seeded mash of Select, the D-pad, L, R and B at
Instant text keeps the cursor inside a list whose count matches its category at every settled read.
A B pressed within about six frames of a switch is dropped while the new list builds: that is the
relearner's own lag, not a lost input. No defect found: **83/83** on `f58a0f59`.
`PW_RCS_SEED=<n>` reseeds the mash (default 9431), `PW_RCS_FRAMES=<n>` sets its length.

### `TownMapScreenStress.lua`

Stress pass 14 on the wall-mounted Town Map, `src/field_region_map.c`, which no suite had opened:
`RegionMapAnywhereStress` plays the Story, Fly and PokeNav maps only. The TOWN MAP is given from the
debug menu and registered from the Bag with real input, then opened at five stops (the Region Hub,
a Hoenn town, Goldenrod, Pallet and One Island) with Select or, failing that, through the Bag's Key
Items pocket; `EventScript_RegionMap`'s "took a closer look at the {REGION} region map" line is
answered on the way in. Each stop checks the region map type drawn (`struct RegionMap.mapType`),
sweeps the cursor serpentine over all 420 cells and reads the MAPSEC the screen reports at each,
checks the cursor stops at all four corners, hashes the title window's tiles out of VRAM so Hoenn,
Johto and Kanto must draw three different words, mashes 300 frames of every button that does not
close the screen, closes with B, and checks the field comes back settled with the heap unchanged;
a second round mashes A and B through both fades. **Discrimination:** on `2bf503afeb` the Johto
sweep reports `(6,5) id=208 TRAINER HILL`, a Hoenn landmark on the Johto map, and the suite scores
**61/62**; with the layout cell cleared it is **62/62**.

### `PokenavCityZoomKey.lua`

Stress pass 14 on the PokeNav/PokeGear map's zoomed city panel. `src/data/region_map/city_map_entries.h`
holds city pictures for the sixteen Hoenn towns and cities only, so in Johto, Kanto and the Sevii
Islands `DrawCityMap` finds no entry and returns before it has drawn or cleared anything, while the
three animated key sprites that name the picture's coloured squares (POKeMON CENTER, MART, GYM) are
switched on regardless. The suite opens the PokeNav from the Start menu with real input at four
stops, zooms with A (polling `struct RegionMap.zoomed` rather than trusting a frame count), and at
each of a flyable city, a route and the city again reads two things out of the machine: whether
BG1's 10x10 panel rect holds a tile from the city-zoom art (its tiles sit below the panel's blank
tile; the Hoenn control asserts the panel does read as drawn, so the oracle cannot go stale), and
whether the key sprites are visible. The key must be on screen exactly when a picture is.
**Discrimination:** **11/17** on `2bf503afeb` (Johto, Kanto and Sevii show the key over an empty
panel), **17/17** fixed.

### `ResetTransitStress.lua`

Soft reset (A+B+Start+Select) and save at the moments a player is least likely to be left alone in:
inside a transition, during the endgame, and after a whiteout. Every case saves from the Start
menu's graphical wheel first, arms the transition with real input, mashes a seeded stream of A, B,
Start, Select, L, R and the D-pad through it (never the reset chord itself), holds the chord until
the game actually leaves what it was doing, then continues the file and compares the map, tile,
party bytes, count, money, saved region and whiteout point against the snapshot taken before the
save, waits for control and walks a step. Each case also asserts that the reset landed *inside* the
transition, so none of them can pass by resetting on an ordinary field.

Transitions: an Escape Rope out of Granite Cave, Dig from the party menu, Teleport, a Pokemon Center
door warp, the stairs in the player's own house, the opening of a wild battle forced by a zeroed
`sOWESpawnCountdown`, and each of the three World Transit attendants' crossings to Kanto, Johto and
Hoenn, boarded through the attendant's own YES.

Endgame: the post-league save and reset in all three regions, which checks the Continue warp
`GameClear()` writes per region (New Bark Town for Johto, the player's own house otherwise) and that
the league state survives it; and a reset at 2, 40 and 400 frames into the Johto and Kanto Hall of
Fame, where the induction is saving the game itself and the chord has to be held through
`gSoftResetDisabled`. Continue must then load either the save made before the induction or the
post-league respawn, never a half-written file. A whiteout's respawn is saved and reset the same
way, and the Johto Reception Gate's badge check is played with all eight Johto badges cleared,
before and after a save and reset, because the gate's coord trigger at (11,14) is the only thing
between a badgeless player and Victory Road: column 11 is the single path north through the gate's
collision, and the script that arms the trigger is also the one that spawns the Black Belts plugging
the side exits to Route 28 and Route 26 North.

No defect found: **204/204** on `2bf503af`, holding across seeds 141414, 20261203 and 777.
`PW_RESET_SEED=<n>` reseeds the mash (default 141414), `PW_RESET_ONLY=<substring>` runs one case.
### `LeagueLossRetry.lua`

Stress pass 14: losing to each champion, then going back through the Elite Four. Each region is
armed one step short of its champion (Hoenn `VAR_ELITE_4_STATE` 4 with the four member flags, Kanto
`VAR_MAP_SCENE_POKEMON_LEAGUE` 4 with Lorelei through Lance, Johto `VAR_LEAGUE_STATE` 5), all eight
of that region's badges set, the party cut to one level-5 Magikarp, the wallet at 300,000 and Money
Loss at 1x. The player then walks the plateau Pokemon Center so its `setrespawn` is the live one,
enters the champion's room and loses the real battle the real trigger starts. Checks per region:
the whiteout lands in that region's plateau Center with control (Hoenn 16/10, Kanto 47/0, Johto
99/4), every party slot is back to full HP, the charge is exactly `sWhiteOutBadgeMoney[8] * 5` and
the message prints that same figure, the Elite Four progress is back to zero (Hoenn state 0 and no
member flags, Kanto scene 0 and no member flags, Johto `VAR_LEAGUE_STATE` 1), the champion flag is
still unset, and the field is walkable. It then re-approaches the first member's room and proves a
real trainer battle starts again, so the run has to be replayed rather than resumed. Last, one
champion rematch is played to a win and through the Hall of Fame; the Hall of Fame saves and soft
resets, so that leg runs once at the end rather than inside the per-region loop.

Two harness notes. `gBattlersCount`, `gBattleTypeFlags` and `gBattleOutcome` all keep the previous
battle's values while the player walks around, and a warp drops the overworld callback too, so
neither "battlers > 0" nor "not in the overworld" shows that a battle started; the suite waits for
`BattleMainCB2` to be the main callback. And the driver sets Battle Style SET (`optionsU16` bit 9):
under the default Shift the champion asks "is about to send out X. Will you switch?" between every
Pokemon, and a pure-A driver answers YES and strands in the party screen. The rematch also holds
each opponent at 1 HP and tops the player up, so the win does not depend on the mash. No defect
found: **67/67** on `fee167dd`.

### `WhiteoutAdvice.lua`

Stress pass 14. Emerald's whiteout heal ends with one of two messages: the beginner version, which
tells the player to buy POTIONS at the POKeMON MART, and the short version, which does not. Which
one plays is keyed on the FIRST GYM OF THE REGION THE PLAYER IS IN: pokeemerald asks about
`FLAG_DEFEATED_RUSTBORO_GYM` and pokefirered about `FLAG_DEFEATED_BROCK`, and this game keeps both,
dispatching on `GetCurrentRegion()` in `FieldCB_ReturnToFieldNoScriptCheckMusic`'s whiteout arm.
Johto had no script of its own and fell through to Hoenn's, so a Johto-only player was told to go
buy POTIONS at every whiteout right through the Elite Four, and a Hoenn veteran taking their first
steps out of New Bark was given the veteran's short message instead.

Seven cases, each warping to a region Pokemon Center so its `ON_TRANSITION` `setrespawn` is live,
clearing all three first-gym flags and setting at most one, losing a debug battle, and reading
every distinct page the nurse prints out of `gStringVar4` while the real heal script runs
(`ShowFieldMessage` expands a field msgbox into `gStringVar4` before printing it, so the page can be
read whole even at Instant text). Hoenn before and after Roxanne and Kanto before and after Brock
are the controls. The two Johto cases are the bug: after Falkner the beginner line was still given,
and after Roxanne alone it was withheld. The fix adds `EventScript_AfterWhiteOutHeal_Johto`, keyed
on `FLAG_DEFEATED_VIOLET_GYM`, and a `REGION_JOHTO` arm beside the existing `REGION_KANTO` one.
Measured **43/43** fixed and **41/43** before, on `fee167dd` and `ae69ce45`.
`PW_WA_ONLY=<text>` runs only matching cases.

### `PokedexJohtoRegionDex.lua`

Stress pass 14 on the Pokedex's REGION DEX mode in all three regions. Setup gives the Pokedex, the
National Dex and every Gen 1-3 species seen and caught; the warp, the Start menu, SELECT, the search
menu's SHIFT page, the MODE choice and OK are real input, and each region resets the stored mode to
NATIONAL through the game's own `EnableNationalPokedex` first so the single Up on the MODE list
always lands on REGION DEX. The built list is then read out of `sPokedexView`. Cherrygrove City:
the list runs CHIKORITA to CELEBI, exactly the 100 Gen 2 natives the JOHTO SEEN/CAUGHT panel beside
it counts, and holds no TREECKO. Pallet Town control: BULBASAUR to MEW. Oldale Town control: opens
on TREECKO, no CHIKORITA and no BULBASAUR. A fourth pass goes back to Cherrygrove through the ORDER
list as well, so REGION DEX is read in A TO Z order too: the same 100 natives, starting on AIPOM,
which proves the fix lands in the membership of the list and not in one builder's numeric path.
Found #1068: in Johto the list was the whole HOENN dex ("001 TREECKO" under a "JOHTO SEEN 100"
panel), because `NationalToRegionalOrder` and `RegionalToNationalOrder` branched only on Kanto.
**33/41** before the fix (the eight Johto checks, numeric and alphabetical), **41/41** after. The
two builds were `8b8fe4281e7a37487cd84ea94d19a716` and `544cab439e5378e7711cd3d7b3f22f93`; those
MD5s are only reproducible alongside the tree that made them, because `PW_VERSION` stamps
`git describe --tags --always --dirty` into the ROM, so every commit and every dirty working tree
gives a different ROM.

### `BattleKoEdgeStress.lua`

Stress pass 14, the eighth part of `BattleUiStress.lua` (`PW_BUI_PART = 8`, same file and helpers):
knockouts with no damage step of their own, the two moves that stand on an exact HP threshold, and
Roxanne's line for the player's last Pokémon played after five different ways for the Pokémon before
it to go down. The opposing HP percentage is on for the battle scenarios. No defect found; it is
coverage over what pass 13's `hpsync` and `bosssub` left unplayed.

`koedge` (wild single, a level 100 Blissey against a Snorlax): the player's own Destiny Bond, set and
cashed in on one turn, takes a full-HP foe down with no damage step, and every frame its box is up at
0 HP must show neither the bar nor the percentage it had; Endeavor from either side sets the target's
HP to the user's and both boxes must match what a Battle Status round trip redraws; Counter and Mirror
Coat knock the foe out with twice the damage they took, measured on one turn and cashed on the next
against four fifths of it. Belly Drum needs more than half its HP and Substitute more than a quarter:
on the threshold itself both fail, say so, and leave the HP, the bar and the HP numbers untouched; one
point above it both work, leave the user on 1 HP, and Substitute puts the doll up. The message naming
a two-word move is shot while it is on screen, because a substituted name carries a non-breaking space
(`CHAR_NBSP`, `src/battle_message.c`) that has to draw as an ordinary space.

`kodouble` plays the player's own Memento and Explosion in the tag battle beside Steven, with Start
pressed so both opposing percentages are up: four boxes, two of them the doubles layout, and every one
still standing must read its real HP after the turn. The player's reserve is taken off the board before
the Explosion so the battle ends on it.

`kodraw` sends both sides down on the same move: Explosion, Self-Destruct, and Double-Edge recoil with
both on 1 HP, in a wild single the player enters with one Pokémon. Each is a draw (`gBattleOutcome == 3`),
both boxes must drain, and the field may never come back with a party that cannot battle. `kodraw boss`
does the same to Roxanne's last Pokémon: a draw counts as a defeat, so the leader may not be marked
beaten and the gym may not be marked cleared.

`slide8` plays Roxanne's "Your last Pokémon?" line (#985) after the Pokémon before it went down five
ways: her attack, her attack into the player's Rough Skin, the player's own Double-Edge recoil, poison
at the end of the turn, and the player's own Life Orb. The line must show once, her Pokémon's sprite tiles must be the same after her picture
slid through them (#1056), and `gBattleScripting.battler`, which the restore reads, must be the foe
that slid in. Roxanne is still the only trainer in the three regions with any slide line at all
(`sTrainerSlides`, `src/trainer_slide.c`), so there is no second trainer to play.
Knobs: `PW_BUI_SEED=<n>`, `PW_BUI_ONLY=<text>` (`koedge`, `kodouble`, `kodraw`, `slide8`).

### `BattleHealSacrificeStress.lua`

Stress pass 14 on the four moves that pay HP to help somebody else, played by the player and by the
foe. The player has level 100 Blissey, Chansey and Gengar, the trainer is `GRUNT_AQUA_HIDEOUT_2`
(Zubat and Carvanha, no items) and the wild foes are Gengar and Snorlax, with the opposing HP
percentage on. Scenarios: `wishplayer` damages, badly poisons and spends a PP on the Pokemon that
will come back in, all by real play, switches it out and throws the Pokemon beside it away with
Healing Wish or Lunar Dance, so a wish that heals nothing cannot pass; the replacement must come
back on full HP with no status, Lunar Dance must give the PP back and Healing Wish must not, and
the box must match a Battle Status redraw. `wishfoe` plays both wishes from the opposing trainer,
whose bench Pokemon is hurt and poisoned, and reads the opposing percentage back to full.
`nowish` is the move with nobody to heal: the user's last Pokemon, a bench that has already
fainted, and a wild foe with no party, where the move has to fail and the user has to live with
its HP and its PP spent. `hpedge` lands Curse and Pain Split from both sides on exactly 1 HP, on
exactly 0 HP, on no change at all and on a heal up from 1. `splitmash` is a seeded sweep of eight
Pain Splits from alternating sides, each from a fresh pair of HP values, which must land on the
exact average and stop at the healed side's own maximum. `dblwish` plays both wishes in a double
against two trainers and `dbledge` plays Curse (one Ghost left on 1 HP, one on 0 HP and replaced)
and Pain Split there. Every turn is read frame by frame: while the user is at 0 HP no frame may
show the full bar, the full HP numbers or the old percentage, the stale-box family of Refs #1055
and Refs #1060. In a double the BW healthbox draws the player's HP numbers and the opposing
percentage only once Start turns them on, and turning them on takes the player's bar away, so the
doubles scenarios play one case in each display mode and an undrawn channel is recorded as absent
instead of being read. No defect found: **336/336** on `2bf503af` (ROM MD5
`ae69ce45e119ceef5c80b3d4b3b2129d`), 83,962 frames. A control that moves the real HP without
redrawing the box fails exactly the four comparisons that read the box and nothing else, so the
box readings are not vacuous. Knobs: `PW_HSS_SEED=<n>` (default 1) reseeds the sweep,
`PW_HSS_ONLY=<scenario>` filters (`wishplayer`, `wishfoe`, `nowish`, `hpedge`, `splitmash`,
`dblwish`, `dbledge`).

### `EarlyLeagueGates.lua`

Early flight toward each region's Pokemon League. A Mew that knows FLY, SURF, WATERFALL and
STRENGTH is handed to a player with no badges and no story flags, and every frontier is then
driven by real input rather than read out of the scripts. Hoenn's `EverGrandeCity_PokemonLeague_1F`
is pushed from below and from both sides: the two guards hold the only approach tiles to the Hall 5
doors, both of the script's own `PlayerMoveToFrontFrom` side branches are played, each refusal must
leave the player on a walkable tile with `FLAG_ENTERED_ELITE_FOUR` still clear, and with eight
badges the same talk steps the guards aside and the door warps through. Kanto's Indigo Plateau
Pokemon Center is the same gate built from `ON_TRANSITION` plus `setobjectxyperm`, so the lobby is
saved and soft reset and the guard must still be on the door tile after Continue, which
`ON_TRANSITION` alone would not guarantee; the eighth Kanto badge and a re-entry open Lorelei's
door. Johto's `ReceptionGate` is a coord trigger instead of a guard, so the trigger tile is stepped
on three times over and each step must refuse, push the player back and leave `VAR_ROUTE27_STATE`
at 1, and the pocket beside it must dead-end; eight badges with fewer than eight Kimono Girls still
refuses with the Kimono line, and both together latch state 2 and open the corridor to Victory
Road. The three fly maps are then rastered cell by cell with the cursor, reading `mapSecId` and
`mapSecType` out of the live `RegionMap`: no map section of another region may appear, a city may
read `CITY_CANFLY` only when its own VISITED flag is set, A on a `CANTFLY` city must not fly, and a
city visited for real must become flyable and fly. Last, the hub's Sky Charm keeper is walked up to
and talked to with four, five and six Johto badges, with HM02 added through the real `additem`
command and the fly map opened from the party menu first, so the counter is asked only after the
player has been seen to fly. **One defect:** the keeper's give-gate asked for Johto badge index 5
while Fly unlocks at index 4, so a Johto player who had just earned the Storm Badge, been handed
HM02 by Chuck's wife and flown could still be told "the wild flyers won't heed you yet". Fixed by
reading `sFieldMoveBadges` through `HasFieldMoveBadge` instead of restating its indices in
`src/region_switch.c` (Refs #1072). **Discrimination:** segment G unfixed 17/19, fixed 19/19; full
suite **135/135** on the fixed ROM. The three league gates, the three fly maps and the save-reset
leg found nothing. Knob: `PW_EARLYFLIGHT_ONLY=<letter>` runs one segment (`A` Hoenn league, `B`
Kanto league, `C` Johto reception gate, `D`/`E`/`F` the Johto, Hoenn and Kanto fly maps, `G` the
Sky Charm keeper).

### `PokedexSearchStress.lua`

Stress pass 14b on the Pokedex's SEARCH, which pass 14 left unplayed after fixing the REGION DEX
list (#1068). `DoPokedexSearch` calls the same `CreatePokedexList` and then filters it by first
letter, body colour and one or two types under any of the six sort orders, so every region and
dex-mode path through the builder is reachable a second time, from a different screen, with a
different count readout beside it.

Everything is real input. SELECT opens the search menu; the top bar, each parameter row, each
scrolling option list and OK are driven by D-pad and A, and the task that owns the input
(`Task_HandleSearchTopBarInput` / `MenuInput` / `ParameterInput` / `SearchCompleteWaitForInput` /
`HandleSearchResultsInput`, added to `GenLuaSymbols.py`) is read out of `gTasks` before any key is
pressed, so a screen that did not open is a failure and not a blind press. Setup only warps, grants
the dex and writes seen/caught flags. Option lists are floored with Ups (option 0 is a hard stop)
and stepped down, so no scenario depends on where the previous one left a cursor.

No expected species list is hardcoded. The checks are invariants the game's own data has to
satisfy, so a renamed, re-typed or re-coloured species cannot make the suite lie:

- the nine first-letter groups PARTITION the searchable list, since every species name starts with
  a letter A-Z: disjoint, and their union and their counts add up to the unfiltered search;
- the ten body colours partition it the same way;
- LIGHTEST is the exact reverse of HEAVIEST and SMALLEST the exact reverse of TALLEST (one builder
  walks `gPokedexOrder_Weight` / `_Height` forwards and the other backwards through the same
  filter), HEAVIEST and TALLEST hold the same species, NUMERICAL and A TO Z hold the same species
  as each other, and the four weight and height orders hold only caught ones, proved with one
  species left seen-but-not-caught;
- a two-type search is inside each of its one-type searches, the two type slots are symmetric, a
  type in the right slot alone searches that one type, the same type twice returns a strict subset
  of that type, FIRE + WATER returns nothing, and the eighteen one-type searches cover exactly the
  caught rows of the unfiltered list;
- every result is a member of the dex being searched, and no row anywhere carries dex number 0, a
  number past `NATIONAL_DEX_COUNT`, a repeat, an unseen row or species 0;
- the count readout stops at the list's `0xFFFF` terminator, and the count the search reported at
  SEARCH COMPLETED is the count the results page shows.

Scenarios (`PW_DSS_ONLY=<name>`): `partition` and `orders` in Cherrygrove City; `types` in Pallet
Town; `readout`; `national` in Oldale Town (a NATIONAL search has to reach outside the Hoenn dex,
and REGION DEX in the same place has to shrink back to it); `nonat` with the grant revoked (the
MODE row is off the movement map, OK sits one row higher, and a Down past OK must still run the
search); `one` with exactly one species registered (searches that must return one row, searches
that must return none, and that row's info, area, size, evolution and forms pages opened and backed
out of); `empty` with nothing seen; `scroll` (the main list's row survives a search, the results
row survives a page trip, and the list comes back the whole region dex on the row it was left on);
`mash` (seeded A/B/START/SELECT/L/R/D-pad over the search screen, the SEARCHING text and the
results page build, three passes, `PW_DSS_SEED=<n>`).

`readout` is the one that found a bug. The Kanto dex is not National 1-151: it is the hand-ordered
`FOREACH_SPECIES_IN_KANTO_DEX_ORDER` list, 188 species with the expansion's cross-generation
evolutions on, whose National numbers run past its own length. `GetKantoPokedexCount` passed the
regional number straight to `GetSetPokedexFlag`, so the list page in Pallet Town counted 31 Johto
natives as Kanto and never counted Espeon, Steelix, Blissey and 28 others. The scenario registers
Chikorita, Bayleef, Meganium and Blissey, switches each region to REGION DEX through the SHIFT
page, counts the seen and caught rows of the built list, and reads the panel's figures back off
their digit sprites (`PrintDexReadoutRow` draws each as four sprites whose anim number is the
digit, at x 212/218/224/230 and y 38/52/66, leading zeros made invisible). Kanto shows one row,
`131 Blissey`, under `KANTO SEEN 3 / CAUGHT 3`; with every Gen 1-3 species registered it shows 170
rows under `SEEN 188`. Johto and Hoenn agree exactly on the same flags, which is what makes the
check non-vacuous. **456/460** on the unfixed tree (only the four Kanto checks), **460/460** fixed,
about 58 seconds. Refs #1071.

Knobs: `PW_DSS_ONLY=<name>`, `PW_DSS_SEED=<n>` (default 1). Needs `PW_MAX_FRAMES=900000`.

### `TmHmTeachStress.lua`

TM and HM teaching played end to end through the Bag's TM/HM pocket. `SWSH_ITEM_MENU_ACTION_IN_BAG`
is TRUE, so Using a TM never opens the party menu: `src/swsh_item_menu.c` draws a party panel in the
Bag and runs its own teach flow (`BagMenu_UseTMHM`, `Task_BagMenu_RotomMoveReplaceYesNo`,
`BagMenu_CB2_SummaryForMoveForget`, `Task_BagMenu_MoveLearnAfterForget`,
`Task_BagMenu_TMHMLearnDone`) beside the party-menu one in `src/swsh_party_menu.c`
(`ItemUseCB_TMHM`). Everything here goes through the Bag path, the only one a player reaches, with
real input at every prompt. Written against `I_REUSABLE_TMS` TRUE (every TM and HM has importance
1, so a teach must not consume it), `P_ASK_MOVE_CONFIRMATION` FALSE and `P_CAN_FORGET_HIDDEN_MOVE`
TRUE (an HM move may be replaced).

Seven segments. `pocket` fills the pocket with the 58 TMs and HMs the game ships (TM01..TM50,
HM01..HM08, against a cap of 64), scrolls to the bottom row and back, wraps both ways, and leaves
it scrolled while L and R switch pockets and come back; the CLOSE BAG row is hidden here
(`hideCloseBagText`), so the last index is 57. `teach` gives TM06 Toxic to every kind of party
slot: room for a fifth move, a Magikarp that cannot learn it, a mon that already knows it, a
fainted mon, an Egg (which prints nothing at all and keeps its own moves), and a full moveset.
`forget` plays the full-moveset flows: forget a move, decline the replace, and B at each prompt,
asserting position-independently that exactly one move slot changed, that it holds the new move at
base PP, and that the poof line names whatever was in the slot that moved. `hm` teaches HM01 Cut
into a full moveset and then teaches a TM over the HM move, which `P_CAN_FORGET_HIDDEN_MOVE` TRUE
allows. `reset` soft resets on the forget-move screen and after a teach, then Continues and
compares the loaded party against the save, not against the abandoned teach. `mash` is three
seeded sweeps of every button across the teach prompts at Instant text. `give` opens the pocket's
own action menu on a TM and on an HM and reads what its second row answers. `field` teaches Cut from
HM01 and then selects the party menu's CUT row in Hoenn (Petalburg), Kanto (Viridian) and Johto
(New Bark), adding badges one at a time and never clearing them, so each region also proves the
previous region's badge does not carry: Hoenn Cut opens at Stone, Kanto refuses at Boulder and
opens at Cascade, Johto refuses at Zephyr and opens at Hive, matching `sFieldMoveBadges` in
`src/field_move.c`. `JohtoBadgeFieldMoves.lua` already plays Johto's gates against real field
targets; what is new here is the cross-region isolation, Kanto's own index, and using an HM
immediately after teaching it.

Oracles: the message the game expands into `gStringVar4`, the decoded party Pokemon (species, four
moves, four PP, checksum), the TM/HM pocket's slot count and quantity, `gSpecialVar_ItemId` to
confirm the row the prompt came from, and screenshots after the palette settles. The party menu's
two field-move refusals are read differently on purpose: the badge refusal hands
`gText_CantUseUntilNewBadge` to `DisplayPartyMenuMessage` raw, so it never reaches `gStringVar4`
and is read from the follow-up task (`Task_ReturnToChooseMonAfterText`), while the "nothing to CUT"
refusal expands into `gStringVar4` first and parks on `Task_CancelAfterAorBPress`. Driving is
state-driven rather than press-counted: the Yes/No is `Task_CallYesOrNoCallback`, the item list is
`Task_BagMenu_HandleInput`, the forget screen is `Task_HandleReplaceMoveInput`, and `gStringVar4`
is seeded with EOS before every press that should print, because it otherwise keeps the previous
case's text forever.

The teaching itself held up: 157/157 on `2660cb4cb0` (ROM MD5
`22f472a23158998467190bf98c4b0d3f`). The pocket's menu did not. Every TM carries importance under
`I_REUSABLE_TMS` and every HM carries it outright, so `ItemMenu_Give` answered "The TM06 can't be
held." for every item the pocket can hold, while `sContextMenuItems_TmHmPocket` still listed GIVE
beside USE: a row that could never do anything, in the one pocket where the Key Items convention of
blanking the slot had not been applied. The template has been unchanged since the SwSh bag port
(`0268972935`), which predates the pocket's items all becoming important. The fix copies the
template into `contextMenuItemsBuffer` and blanks the GIVE slot when the hovered item has
importance, testing the item rather than the config so `I_REUSABLE_TMS` FALSE still gives TMs and
still refuses HMs. **Discrimination:** `give` is **8/10** unfixed (`THE TM06 CAN T BE HELD`, `THE
HM01 CAN T BE HELD`) and **10/10** fixed, where Right no longer reaches a row and A boots the TM up
instead. A second control, a ROM that drops the `GetItemImportance` test in
`Task_BagMenu_TMHMLearnDone` so a teach consumes the TM against `I_REUSABLE_TMS`, fails the
reusable-TM reading and then the teach cases left with no TM, **27/32** against **32/32** clean on
the `teach` segment. Knobs: `PW_TMHM_ONLY=<text>` runs the matching segments, `PW_TMHM_SEED=<n>`
reseeds the mashes.

### `HoennHofResetSweep.lua` (manual)

Manual (41 minutes measured on a loaded machine, needs `--timeout 3000 --env PW_MAX_FRAMES=900000`): even at a coarse
`PW_HOF_STEP` the every-frame cut of both Hall of Fame sectors outruns the sweep's 300,000-frame budget.

Stress pass 14 on soft resets and power cuts across the whole Hall of Fame sequence, which
`HofCreditsMash` only reset at three points of the Hoenn induction screen and `ResetTransitStress`
never swept. A power cut is `client.reboot_core()` (flash survives a core reset); a soft reset is
the A+B+Start+Select chord.

**Segment A plays the real champion battle**, because a sequence reached only by a debug warp
proves nothing about the one the player gets to. The league is armed one step short, the
Champion's-room ON_FRAME script starts Wallace, and every press is A on the real battle menu while
the foe is clamped to 1 HP and the player topped up, so the knock-out is the player's own move
through the engine's faint path (the mechanism `LeagueLossRetry` and `BattleUiStress` use). One
case carries the win through the ceremony and the save; the others cut the power or hold the chord
in the post-battle scene and the walk to the room, where nothing has saved yet.

**Segment B is the sweep, and its offsets are measured rather than assumed.** One calibration
induction records the frame of every landmark by watching `gReadWriteSector`'s footer: a sector
whose signature is `0x08012025` and whose counter equals `gSaveCounter` is one of the fourteen slot
sectors (its id says which), and a counter of 0 is a Hall of Fame sector. On `359ef7e5c4` the
induction screen comes up at ceremony frame 1025, the write starts 33 frames later, runs 275
frames, and the Hall of Fame sectors are written from write frame 240. The sweep then cuts before
the write, every `PW_HOF_STEP` frames of the slot write, **every** frame of the two Hall of Fame
sectors, after the write, and at five points of the record displays that follow it, and reports the
phase each cut actually landed in, so the coverage assertions ("cut inside every sector of the
slot", "inside both Hall of Fame sectors") are observed and not hoped for.

**Every trial marks the save with the trial's own number** in the lead's level, so the lead's level
after the reboot says whether the slot write committed. Two more markers go in the SaveBlock3
chunk, which is not a sector of its own: `CopyFromSaveBlock3` rides 116 bytes of it in every slot
sector, so a half-written slot that still loaded could pair SaveBlock1 with somebody else's
SaveBlock3. The markers sit in different chunks (the last Johto flag byte in sector 7's, a Johto
trainer flag byte in sector 11's) and must always travel with the rest of the save. Each trial then
asserts the whole pair a torn save would split: a committed save means the Hall of Fame game stat
went up by one, the champion flags are set, the Elite Four is reset for the rematch, the landing is
the region's own respawn and SaveBlock3 is this induction's; a lost save means the stat, the lead's
level, the flags and SaveBlock3 are all exactly what the file held. The main menu's status must be
OK or "previous save loaded" (the backup slot), never CORRUPT or EMPTY, and the save-error window
may only appear for a cut that really landed inside the write.

**Segments C and D read the records back through the PC**, with real input on the Center's HALL OF
FAME row, and judge what must hold however much of the write the flash kept: one record per
committed induction, oldest first, none repeated, the newest one the last induction that wrote both
Hall of Fame sectors whole, never more records than entries, and every record holding the three
Rayquaza that were inducted (so a garbled team cannot pass as a record). Segment D plays two
inductions back to back with a cut in the second, then the viewer over a torn Hall of Fame sector
and over the induction that rewrote it. Segment E cuts the power through the post-Hall-of-Fame warp
home, which saves nothing, so Continue must land there again with the record untouched. Segment F
sweeps the same write in Kanto, whose induction screen is the other file (`hall_of_fame_frlg.c`),
and in Johto.

**★ A soft reset cannot tear this write, and no guard makes that true: the loop does.** `ReadKeys`
checks the chord, and `TrySavingData` blocks the main loop for the whole flash write, so the chord
can only be seen before or after it. `gSoftResetDisabled` is never set on this path. Only a power
cut reaches the inside of the write, which is why the sweep uses both.

**★ A torn Hall of Fame sector loses the records, which is parity, not a defect.** The two Hall
of Fame sectors have no backup slot and no checksum fallback, so a cut inside them leaves the
viewer on `Task_HofPC_PrintDataIsCorrupted` and the next induction memsets the buffer and starts a
new list, while the save slot in front of them is whole and the champion keeps everything else.
Upstream pokeemerald does the same, and this fork has never touched that code: `git log -S` on
`Task_Hof_TrySaveData`, `SECTOR_ID_HOF_1` and `Task_HofPC_PrintDataIsCorrupted` returns only the
initial import. The suite asserts that shape instead of calling it a bug: the slot committed, the
stat went up, the records are gone, the screen says so, and the next induction records cleanly.

**★ Three traps this suite paid for.** Marking the save by setting the lead's level *before* the
champion battle hung the fight for 120,000 frames: the level no longer matched the experience, so
the first knock-out ran about eighty level-ups. The mark is now written after the win, and
`LeagueLossRetry` was run unchanged as the control that cleared the harness. The "data is
corrupted" viewer screen is `Task_HofPC_ExitOnButtonPress`, which prints `gText_AButtonExit` and
takes **only A**, and an exit loop that presses only B strands every later case, so the suite tries B
then A and uses which key worked as the detector for which screen the player is on (B for the
records list, A for the corrupted one). And the first Hoenn induction plays Birch's doorstep scene,
which walks the player into his lab, so the landing has to be sampled right after Continue rather
than after control returns.

Knobs: `PW_HOF_ONLY=<text>` runs matching segments ("A" to "F"), `PW_HOF_SEED=<n>` reseeds the
mash, `PW_HOF_STEP=<n>` keeps every n-th frame offset of the slot write (default 4, about four cuts
inside each of its fourteen sectors; 1 sweeps every frame), and `PW_HOF_TAMPER=dup|garble|state` is
the control.

No defect found: **2688/2688** on `2660cb4cb0` (ROM MD5 `359ef7e5c43020619f5ba568e198c9e4`), 170
inductions and 161 cuts, 41 minutes of wall time. The three controls each fail only their own
assertions and nothing else: `dup` 112/114 ("no record is duplicated", "the records are oldest
first"), `garble` 110/114 ("every record holds the three Rayquaza that were inducted", at all four
viewers), `state` 59/72 ("a committed save counts one more Hall of Fame entry", "is a champion",
"carries this induction's SaveBlock3 with it", and the PC menu's HALL OF FAME row, which
`FLAG_SYS_GAME_CLEAR` is what puts there).

### `BagActionMenuReach.lua`

Every row the Bag's action menu draws must be reachable with the D-pad. The menu is a flat 2x2 grid
(`src/swsh_item_menu.c`), and `Task_ItemContext_MultipleRows` will not move the cursor onto an
`ACTION_DUMMY` cell, so a row with blank cells on both sides can be drawn but never selected. Each
case opens the menu on one item with real input, reads the rows from `gBagMenu`, walks every D-pad
move from the first row (checking that each one can be undone), then drives the cursor to CANCEL
and presses A, which must return to the list with the item untouched. Cases: `tm`, `hm` and
`tm_again` (the TM/HM pocket, opened twice so the second open reuses the buffer), `items`
(`USE GIVE TOSS CANCEL`), `balls` (`GIVE - TOSS CANCEL`), `berries`, `key` (`USE REGISTER - CANCEL`)
and `key_register` (REGISTER, then DESELECT on the second open).

Found #1078 on `6b56e26b4d` (ROM MD5 `7CF4CBF3FC83080BE353547CBDBB166D`): stress pass 14's #1073
built the TM/HM menu as `{USE, DUMMY, DUMMY, CANCEL}`, which left CANCEL diagonal to USE with no
path to it, **106/109** (`tm`, `hm`, `tm_again`: "row 3 (CANCEL) is reachable with the D-pad").

### `OakDexRatingComplete.lua`

Prof. Oak's Kanto Pokedex rating, played in his lab. Setup puts the lab in its post-National-Dex
state (`VAR_MAP_SCENE_PALLET_TOWN_PROFESSOR_OAKS_LAB` 9, Oak home) and marks Pokedex flags; walking
up to Oak and paging his speech are real input, and each page is read from `gStringVar4`. Cases:
`two_short` (Mew and Pikachu missing, `VAR_0x8004` at 0: 186 Kanto owned, not complete, the
control), `after_item` (the same Pokedex after picking up Route 10's hidden CHERI BERRY with real
input, which leaves the hidden item's flag id in `VAR_0x8004`), `one_short` (every Kanto entry but
Mew: complete, since the ladder never asks for Mew) and `complete` (every species).

Found two bugs on `6b56e26b4d` (ROM MD5 `7CF4CBF3FC83080BE353547CBDBB166D`), **26/30**. #1079:
`PokedexRating_EventScript_Rate` lost pokefirered's `setvar VAR_0x8004, 0`, so after the pickup
`GetFrlgPokedexCount` returned the National count, the first page read "1023 seen, 1023 owned" and
the Kanto ladder called a dex missing Pikachu "entirely complete". #1080: the complete branch of
`GetProfOaksRatingMessageByCount` compares a Mew-less count against `KANTO_DEX_COUNT - 1`, which
counts Mew (the enum has a `KANTO_DEX_NONE` slot), so 187 and 188 owned both got "I have nothing
left to say!".

**Trap.** A new game hides Oak (`FLAG_HIDE_OAK_IN_HIS_LAB`) and the lab places him on load, so the
var and the flag are set while standing in Pallet Town, before the warp into the lab.

### `PokedexHubRegionDex.lua`

In the World Transit hub the Pokedex's REGION DEX must list the dex its readout names. The readout
counts `GetActiveRegion()` (the campaign region a hub gate sets); the list is built by
`NationalToRegionalOrder`, `RegionalToNationalOrder` and `GetRegionalDexCount` in `src/pokemon.c`.
Each case crosses into Johto, Kanto or Hoenn through its hub attendant with real input (talk, YES),
opens REGION DEX there through SELECT, SHIFT, MODE and OK, reads the built list out of
`sPokedexView`, then returns to the hub by debug warp (standing in for the train and the other
ways home, which leave the campaign region alone) and opens it again. The hub list must be the one
the region showed. Hoenn is the control.

Found #1081 on `6b56e26b4d` (ROM MD5 `7CF4CBF3FC83080BE353547CBDBB166D`), **49/55**: stress pass 14
keyed those lookups on `GetCurrentRegion()`, the map's region, and the hub's `MAPSEC_DYNAMIC` reads
as Hoenn, so Johto (100 rows from #152) and Kanto (185 rows from #1) both got Hoenn's 214 rows from
#252 in the hub.

**Trap.** The attendant's question is a `yesnobox`, which runs `Task_HandleYesNoInput`, not
`Task_CallYesOrNoCallback`, and at the default text speed a fixed count of A presses runs out
before the box appears. The suite sets Instant text and waits for the task.

### `BirchRatingRegions.lua`

Prof. Birch's Match Call rating of the Hoenn Pokedex must not depend on where the player calls
from. Setup gives the PokeNav with Match Call and Birch's contact, and marks every species seen and
caught except Jirachi and Deoxys, which the rating does not ask for: a complete Hoenn dex. Opening
the PokeNav, the Match Call list and each call are real input, and the call text is read from
`gStringVar4`. Oldale (Hoenn) is the control; Cherrygrove (Johto) and Pallet (Kanto) must give the
same text.

Found #1082 on `6b56e26b4d` (ROM MD5 `7CF4CBF3FC83080BE353547CBDBB166D`), **17/19**:
`GetPokedexRatingText` takes the mythicals out through `RegionalToNationalOrder`, which followed
the map's region, so from Johto and Kanto it removed Celebi or Mew instead of Jirachi and Deoxys
and Birch said "You're very close" about the dex he calls complete in Hoenn. Johto read the Hoenn
order by accident until stress pass 14 (#1068).

### `PokenavMapHubZoom.lua`

Stress pass 16, lane `regress15`: the PokeNav's own MAP page inside the World Transit hub. Pass 15
(#1091, #1092) gave Hub 1F `MAPSEC_SPECIAL_AREA` and put that section in `region_map.c`'s
`sMapSecIdsOffMap`, which both drops the player icon and swaps the map's input handler for
`HandleRegionMapInputZoomDisabled` (B and nothing else). Pass 15 played the TOWN MAP key item there
(`HubMapSection`) but listed the PokeNav's map as read, not played, so the zoom-disabled handler had
never run on a real ROM. Each case opens the PokeNav from the Start menu with real input, picks MAP,
presses every direction plus A, L, R, Select and Start one at a time, then mashes 240 frames, and
leaves with B. **Oracle**, from `struct RegionMap` at `sRegionMap` and from the help bar's own tile
buffer (bg 0, 16x2 at (1,22)): in the hub the cursor never moves, the map never zooms, no player icon
is drawn, A leaves the help bar alone, and the bar is not the bar a zoomable map draws; B gets back to
the field with the heap's free bytes and the live sprite count unchanged. Slateport City is the
control, where the same keys move the cursor, zoom, and change the bar. Last, a save and a soft reset
held on the frozen map, and Continue back to it.

Found #1095: the hub's help bar was byte-for-byte Slateport's `{A}Zoom {B}Cancel` while A did
nothing. Without the fix (ROM MD5 `5EF02F77EFAC49A86EF46115F7F8EA91`) both hub cases fail on
`hub 5830D63A, zoomable map 5830D63A`, **61/63**; with it the hub's bar reads `30FFDC80` and the run
is **63/63**, about 11,000 frames.

### `PokenavExitStress.lua`

Every way out of the PokeNav, in every region, after stress pass 14 (#1075) moved the main menu's
teardown into its own `PokenavMenuCallbacks` free functions around `FreePokenavMainMenuFrame`. At
Oldale, Cherrygrove and Pallet each case opens the PokeNav from the Start menu with real input,
plays one feature (the MAP with a zoom; CONDITION's party graph and search menu; a MATCH CALL
contact's menu; RIBBONS' summary), backs out to the main menu and leaves with B or SWITCH OFF while
a seeded stream of random buttons mashes the shutdown fade. After each exit: control back on the
field, `gPokenavResources` NULL, the heap's free bytes unchanged, the live sprite count unchanged
(object events and their shadows are left out, since wandering NPCs spawn and despawn both), and
the Bag opens and closes cleanly. The last case saves through the Start menu, soft resets in the
middle of the PokeNav's shutdown fade, and Continues to the saved map.

No defect found: **152/152** on `6b56e26b4d` (ROM MD5 `7CF4CBF3FC83080BE353547CBDBB166D`) with the
default seed and with `PW_PNX_SEED=77`.

**Traps.** Each PokeNav screen sets its menu index before its slide-in ends and ignores input
until it has, so the suite waits 90 frames after each index change. The CONDITION and SEARCH menus
are the main menu redrawn (same index, `Pokenav_Menu.menuType` 3 and 4), so a B-until-main loop
closes the PokeNav from them. RIBBONS is listed only with `FLAG_SYS_RIBBON_GET` set, whatever the
party holds.

Knob: `PW_PNX_SEED=<n>` reseeds the mash (default 1514).

### `ElevatorRidesStress.lua`

Stress pass 15 (travel). The Celadon Department Store, Rocket Hideout and Lilycove Department Store
elevators, which no suite rode (`GoldenrodElevatorRides` covers Goldenrod's). Celadon and the
Rocket Hideout run the FireRed panel (`GetElevatorFloor`, `InitElevatorFloorSelectMenuPos`,
`AnimateElevator`, `DrawElevatorCurrentFloorWindow`, `VAR_ELEVATOR_FLOOR`); Lilycove runs Emerald's
attendant (`VAR_DEPT_STORE_FLOOR`). Each car remembers the floor it was entered from in the dynamic
warp, so `GenLuaSymbols.py` gains `SaveBlock1.dynamicWarp`.

Setup gives one Pokemon so a follower walks behind the player, and warps beside the ground floor's
door. Walking in, the panel or attendant, the floor list, the ride, walking out and walking back in
are real input. Each ride must open the list with the cursor on the current floor and "Now on"
naming it, end with the floor variable and dynamic warp on the chosen floor and control back, and
walking out must land one tile below that floor's door with the follower out beside the player
after a step. Rides cover every floor, the current floor, EXIT, B, seeded mashes, and the Rocket
Hideout's refusal without the Lift Key. The `reset` part saves inside the Celadon car, soft resets
in the middle of the next ride and continues: the player stands in the car, which still knows the
saved floor, and the next ride works. Temporary flags and the floor variable surviving Continue is
vanilla behaviour, not checked as a defect.

Knobs: `PW_ELEV_ONLY=<celadon|rocket|lilycove|reset>`, `PW_SEED=<n>`.

No defect found: **260/260** on `6b56e26b4d` (ROM MD5 `7cf4cbf3fc83080be353547cbdbb166d`) and on
the fixed ROM of #1084.

### `CableCarRides.lua`

Stress pass 15 (travel). The Mt. Chimney cable car, which no suite rode. The attendants at the
Route 112 and Mt. Chimney stations ask YES/NO, lead the player into the car, run the `CableCar`
scene and warp; the far station's ON_FRAME table walks the player out while
`VAR_CABLE_CAR_STATION_STATE` is set.

Setup gives one Pokemon and warps into the Route 112 station; everything after that is real input.
NO first, then YES up, a seeded mash down, a mash up and a ride down at Instant text. Each ride must
arrive at (6,7) walked out of the car, with the station state cleared, the cable car game stat up
by one, control back and the follower beside the player after a step. The station door exit
works, and a save in the station followed by a soft reset in the middle of the scene and Continue
leaves the player where the save was, with the state clear, able to ride again.

Knob: `PW_SEED=<n>`.

No defect found: **56/56** on `6b56e26b4d` (ROM MD5 `7cf4cbf3fc83080be353547cbdbb166d`) and on the
fixed ROM of #1084.

### `BugContestJudgingText.lua`

Stress pass 15 (travel), #1083. `JudgeBugContestMon` places the kept Pokemon first, second or
third, and the script reads three lines: third place, second place, then the winner. Each placing
has its own set of lines, and the player's name must sit in the line for the place it got, with no
place announced twice. The line before the placings must read "Are you ready for this?".

Setup gives a debug team and a Weedle (level 18, HP IV 0, so 42 max HP: second or third by the
judge's roll) created inside the contest. Entry through the attendant, retiring at the exit,
choosing the Weedle and the judging are real input. The judge's roll is varied by saving a state at
the "winners" line and paging it a different number of frames later until both placings have been
read; the last branch finishes the contest, which must end at the gate with mode off and the team
back.

Discrimination: **16/18** on `6b56e26b4d` (ROM MD5 `7cf4cbf3fc83080be353547cbdbb166d`): "We have
chosen the winners! Are ready for this?" and, with the player second, "Placing second is the
COOLTRAINER BELINDA" before "Placing second is" the player. **18/18** with the fix.

### `BugContestOutOfBalls.lua`

Stress pass 15 (travel), #1084. The gate attendant's rules say "If you run out of SAFARI BALLS,
you're done.", as in Gold, Silver and Crystal, where the contest ends once the last Park Ball is
used (pokecrystal's `BugCatchingContestOutOfBallsScript`). Before the fix nothing checked: the
player walked on with no balls until the 8-minute timer, and a catch with the last ball also left
the contest running. `CB2_EndBugContestBattle` now runs `BugContest_EventScript_OutOfBalls`
("Ding-dong! The contest is over!") when a contest battle ends with no contest ball left, which
then shares the Time's up ending.

Setup gives a debug team; the ball count is cut to one after the real attendant hands out its 30.
The grass walk, the battle, the throw (the R last-ball shortcut), fleeing if the Pokemon broke free,
the steps afterwards and the judging are real input. The contest must end within 12 steps, far
inside the time limit, judging after a catch and with the team back and no contest balls left.
Three contests run; the last puts the foe at 1 HP and asleep before the throw so the catch branch is
always played. After the throw B pages the text, which also declines the nickname screen (A opened
it and stalled the harness, not the game).

Knob: `PW_BALLS_TRIES=<n>` (default 3).

Discrimination: **10/14** on `6b56e26b4d` (ROM MD5 `7cf4cbf3fc83080be353547cbdbb166d`): the contest
still running 12 steps after the last ball, after a catch and after a miss, and the third contest
unable to start. **26/26** with the fix.

### `VsSeekerRegions.lua`

Stress pass 15 (travel). The VS Seeker is a Kanto mechanic; Johto and Hoenn keep Match Call and
share the low byte of `trainerRematchStepCounter`. Used through SELECT on Johto Route 30 and Hoenn
Route 102 with trainers on screen, uncharged, charged and at Match Call's full count, plain and
with a seeded mash, it must say there are no Trainers within range and give control back, leaving
the shared step byte, the rematch offers, the flags and every object's movement type untouched
(an active seeker rewrites trainers' movement types; wandering NPCs move on their own, so only
fixed-facing objects have their facing compared). Indoors in Kanto (Pewter Gym) it gives OAK's
"not the time" line and keeps the charge.

`IsValidLocationForVsSeeker` follows expansion's list, which allows Viridian Forest, Mt. Ember's
exterior, Berry Forest and Pattern Bush where FireRed refused; none of them has a rematch table
entry, so the difference is read, not played, and not counted as a defect.

Knob: `PW_SEED=<n>`.

No defect found: **51/51** on the fixed ROM of #1084 (the seeker code is untouched).


Stress pass 15. Prof. Birch's Match Call (`BufferPokedexRatingForMatchCall`) counts the Hoenn dex and
hands the caught count to `GetPokedexRatingText` (`src/birch_pc.c`), which takes the mythicals the
rating does not require (Jirachi, Deoxys) off the count and the total. It walked the dex through
`RegionalToNationalOrder`, which follows the region the player stands in, so from Kanto it dropped Mew
and from Johto Celebi instead, kept Jirachi and Deoxys, and rated a complete Hoenn dex "very close to
completing" (the Johto arm since pass 14's #1068 gave Johto its own regional order; before it Johto
fell through to the Hoenn order). Setup: the PokeNav, Match Call, Birch's contact and every species
caught except Mew, Celebi, Jirachi and Deoxys. Opening the PokeNav, the Match Call list and the call
are real input in Oldale Town, Cherrygrove City and Pallet Town. **Oracle:** each call says "Your
POKeDEX is complete!" and the three Hoenn ratings match (the nationwide line after the rating follows
the National Dex flag and is left out of the comparison).

### `BirchRatingNoMythicals.lua`

Stress pass 15. Prof. Birch's Match Call (`BufferPokedexRatingForMatchCall`) counts the Hoenn dex and
hands the caught count to `GetPokedexRatingText` (`src/birch_pc.c`), which takes the mythicals the
rating does not require (Jirachi, Deoxys) off the count and the total. It walked the dex through
`RegionalToNationalOrder`, which follows the region the player stands in, so from Kanto it dropped Mew
and from Johto Celebi instead, kept Jirachi and Deoxys, and rated a complete Hoenn dex "very close to
completing" (the Johto arm since pass 14's #1068 gave Johto its own regional order; before it Johto
fell through to the Hoenn order). Setup: the PokeNav, Match Call, Birch's contact and every species
caught except Mew, Celebi, Jirachi and Deoxys. Opening the PokeNav, the Match Call list and the call
are real input in Oldale Town, Cherrygrove City and Pallet Town. **Oracle:** each call says "Your
POKeDEX is complete!" and the three Hoenn ratings match (the nationwide line after the rating follows
the National Dex flag and is left out of the comparison).

### `OakRatingKantoComplete.lua`

Stress pass 15. `GetProfOaksRatingMessageByCount` (`src/birch_pc.c`) takes Mew off the Kanto caught
count and called the dex complete at `KANTO_DEX_COUNT - 1`. In FRLG `KANTO_DEX_COUNT` was the dex's
151 entries; here it is `KANTO_DEX_MEW + 1`, one more than the 188 entries, so the count without Mew
(187 at most) never reached the bar and a full Kanto dex got "I have nothing left to say! You're the
POKeMON PROFESSOR now!" with the ordinary jingle instead of "Your POKeDEX is entirely complete!".
Setup: a party, Oak back in his lab (`FLAG_HIDE_OAK_IN_HIS_LAB` clear), the lab scene at 6 (he rates
the dex on talk) and the caught flags. Walking up to Oak and talking through the rating at Instant
text is real input. **Oracle:** `VAR_RESULT` after `GetProfOaksRatingMessage` (nothing later in the
script writes it while the National Dex is off) is TRUE with every Kanto species but Mew (count 187)
and with Mew too (188), and FALSE one species short (186), the control. The STR_VAR_2 count and
screenshots of every page are logged.

### `RegionTransitChaos.lua`

Stress pass 15. `ResetTransitStress` soft resets inside the hub attendants' crossings and the field
moves; this suite takes the other ways across. FLY from the party menu in Hoenn, Johto and Kanto (the
destination picked by a seeded walk of the map cursor), the Magnet Train out of Goldenrod, the S.S.
Aqua from Olivine to Vermilion and the three hub attendants. Every case saves from the Start wheel,
starts the crossing with real input, mashes a seeded stream of buttons through it (never the reset
chord), then soft resets or cuts the power and continues the file. Setup: six Pokemon with a Mew that
knows FLY leading, the PASS, a full Items pocket and 999,999 money. Knobs: `PW_RTC_ONLY`,
`PW_RTC_SEED`, `PW_RTC_GENDER`, `PW_RTC_TEXT` (default Instant), `PW_RTC_FRAME`, `PW_RTC_MONEY`;
night is the runner's `--rtc`. A row named `RegionTransitChaos<Part>` (Fly, Rail, Hub) runs one part.
**Oracle:** after each reset the map, tile, party bytes and count, Items pocket, money, saved region
and whiteout point equal the snapshot before the save, control returns and the field is walkable;
the crossing run again without a reset arrives (another town, the hub, Vermilion's port in Kanto)
with the same party members (boarding stamps their regional ids), Bag and money. All of it fits the
default 300,000-frame budget at every text speed.

### `OldSavePass14.lua`

Stress pass 15. Three saves made on 2bf503afeb, the master before stress pass 14, with that tree's own
runner: a new game given the state, warped in, stepped off the door and saved from the Start wheel.
`v15_p14_hoenn_feebas` is Petalburg City (20,18) with a Feebas and two Prism Scales first in the Items
pocket; `v15_p14_johto_fly` is Cherrygrove City (41,9) with five Johto badges, HM02, no SKY CHARM, the
PokeNav and every Gen 1-3 species caught; `v15_p14_kanto_dex` is Pallet Town (6,9) with the PokeNav
and the same dex. The suite writes each into the cart, reboots and continues it with real input.
**Oracle:** each save continues on its map, tile and party with control and no crash screen; the
Prism Scale used from the Bag evolves Feebas into Milotic and spends one scale (#1065); REGION DEX
in Johto lists 100 rows from Chikorita (152) to Celebi (251) (#1068); the hub's Sky Charm keeper,
walked to and talked to, hands over the SKY CHARM at the Storm Badge (#1072); the PokeNav map zoomed
on Pallet Town shows no city picture and no Hoenn key sprites (#1067); the field is walkable after
each. On the pre-pass-14 ROM itself the suite gets 32/39 (all seven fix checks fail), so each check
tells the fix apart. `PW_OLD14_CASE=<text>` runs matching fixtures.

### `DayCareRegionsStress.lua`

Stress pass 15, lane `life`: Day Care and breeding in every region, which no suite drove end to end.
One case plays five scenarios in turn. **Route 117, Four Island and Route 34:** a
female and a male Pikachu (the male knows FAKE OUT, a Pichu Egg move) go in through the lady's own
picker (the storage screen at Route 117, the party menu elsewhere), with a Flame Body Slugma and a
Rattata left in the party and $0. In care the female must learn FAKE OUT (Gen 8 transfer); the man
must name both and give a verdict; real steps must produce an Egg; the lady must send the player to
her husband, who must stand on his Egg spot. With six in the party the Egg is refused and kept; with
room it joins as a Pichu Egg that knows FAKE OUT with Pichu's 10 cycles, and it hatches from real
steps through the hatch scene in under half the cycles into a level 1 Pichu met in that Day Care's
section. A second Egg turned down twice is kept by the man; withdrawal with $0 and with six in the
party is refused; a paid withdrawal returns both, the female levelled with ELECTRO BALL learned at
12. **Route 5:** the single-slot Day Care's deposit, level report, refusals and a fee equal to
the one quoted. **Pairs (Route 117):** a Ditto in a PC box, deposited through the storage
picker, with a female Charmander from another trainer: the box slot empties, the man says they "seem
to get along", the Egg is a Charmander, and the Ditto comes back with its stats rebuilt; then that
Charmander with a male Pikachu (no shared Egg group): "prefer to play with other" Pokemon and no Egg
in 1100 steps. Party, money and decorations are set by script or RAM; every talk, answer, picker
choice, step and hatch is real input. Measured **112/112** on `6b56e26b4d` (116 s, inside the default
frame budget); no defect found. `--env PW_DC_REGION=<route117|fourisland|route34|route5|pairs>` runs one
scenario.

### `NameRaterRegions.lua`

Stress pass 15, lane `life`: the Name Raters of all three regions. Slateport's uses the storage
picker (it reaches the PC boxes); Goldenrod's and Lavender's use the party menu. At each: NO to the
first question, YES then backing out of the picker, an Egg (`giveegg`), a Pokemon whose trainer ID
is re-keyed to someone else's, YES then NO to a new name, OK on the empty naming screen (a nickname
screen opens empty, so the name is kept and the rater says it "looks no different"), fourteen
Backspaces then OK, and twelve A presses on W. The first letter flips the keyboard to lower case, so
the name is `Wwwwwwwwwwww`, two of its letters stored in substruct 0; it must read back from RAM
with a valid checksum, be spoken back, and be quoted on a second visit. Slateport also renames a
Pokemon in box 1 through the storage picker. Goldenrod offers to rename another trainer's Pokemon
(pokemonHnS comments out the OT check); Slateport and Lavender praise its name and leave it alone.
Measured **73/73** on `6b56e26b4d`; no defect found. `--env PW_NR_REGION=<slateport|goldenrod|lavender>`
runs one rater.

### `DecorShopStress.lua`

Stress pass 15, lane `life`: buying decorations, which no suite did with money. Lilycove Department
Store 5F's doll clerk ("You wanted PICHU DOLL?") and Fortree's desk clerk ("SMALL DESK, is it?"),
each with real input through BUY, the list and YES: $2,999 is refused with "You don't have enough
money." and nothing charged or sent; $3,000 buys the first item into the PC and leaves $0; with the
category's PC space full (40 dolls, 10 desks) the clerk says "The space for ... is full." and charges
nothing. Control and a walkable map after each. Measured **18/18** on `6b56e26b4d`; no defect found.
`--env PW_DS_SHOP=<lilycove|fortree>` runs one shop.

### `SecretBaseDecorFlow.lua`

Stress pass 15, lane `life`: decorating past a single placement. In the Route 118 red cave base a
SMALL DESK is placed and drawn; TOSS on it must refuse ("This decoration is in use") and keep it
drawn and owned. After a save, a SMALL CHAIR is taken to its "Place it here?" prompt and the console
is soft reset there: on Continue the player must be on the saved tile with control, the desk drawn,
the chair's tile the layout's own and both still in the PC. PUT AWAY must return the desk ("The
decoration was returned to the PC."), restore the layout's tile and keep it owned, and a second PUT
AWAY must say there are no decorations in use. Brendan plays it, then the gender is switched, the
game saved and soft reset, and May plays it again (her placement prompt is shot). Measured **48/48**
on `6b56e26b4d`; no defect found.

### `HubCampaignRegionText.lua`

Stress pass 15, lane `hubregion`: the field readouts a Kanto or Johto player meets in the World
Transit hub and on the Battle Frontier must follow the campaign region (`GetActiveRegion()`, which
only a hub gate or a region-changing boat sets), not the region of the map underfoot
(`GetCurrentRegion()`), which reads Hoenn on every hub and Frontier map. #1081 was the Pokedex's
case of this. Each case crosses into its region through the hub attendant with real input (talk,
YES), sets that region's badges (Kanto 3, Hoenn 2, Johto 5) and its storage PC owner's flag, and
reads, with real input: the save window (Start > SAVE, the BADGES line's pixels out of the window's
tile buffer), the SUPER ROD on SELECT on a floor tile (the advice line in `gStringVar4`: OAK, ELM or
DAD) and the Trainer Card's opening badge page (non-blank cells of BG3's badge row). It then returns
to the hub with the script `warp` the train and the Hub Pass use, reads the same three again and
boots the hub's storage PC (the "Accessed ...'s PC." line). Johto goes on through the hub's
Frontier attendant to the reception gate (save window and rod; the first visit hands over the
FRONTIER PASS, which TRAINER then opens instead of the card) and the Frontier Pokemon Center's PC.
Hoenn is the control. The `cases.tsv` row `HubCampaignRegion` runs all three in one boot; the case
names `HubCampaignRegionKanto`, `HubCampaignRegionHoenn` and `HubCampaignRegionJohto` run one region.
`HubCampaignRegion` scores **93/104** on the integration ROM `7020c5be` (the save window's BADGES,
the rod's advice and the PC owner wrong for Kanto in the hub and Johto in the hub and at the
Frontier, the card on the HOENN page in the hub; #1087 to #1090) and **104/104** with the fixes,
about 20,000 frames.

### `HubMapSection.lua`

Stress pass 15, lane `hubregion`: the hub's 1F was `MAPSEC_DYNAMIC`, the S.S. Tidal's section,
which names itself FERRY and locates the player by `SaveBlock1.dynamicWarp`. Each case crosses into
its region through the hub attendant, walks into the city's department store from the street and,
where its elevator is a warp tile (Celadon, Lilycove; Goldenrod's runs from a script trigger),
rides in and steps back out, which writes `dynamicWarp`. The TOWN MAP on SELECT there is the
control (this region's map, the player placed in it, the icon drawn). Back in the hub by script
`warp`, the TOWN MAP on 1F and on 2F must place the player in no section from another map and draw
no player icon, and the save window's location line (pixels from the window's tile buffer) must
read the same on 1F as on 2F. Reads `struct RegionMap` at `sRegionMap` with TownMapScreenStress's
offsets plus `playerIconSprite` (0x20). Measured **85/96** on the integration ROM `7020c5be` (Celadon's
section on Hoenn's map in the hub, the icon in the map's corner on 2F, FERRY on 1F against SPECIAL
AREA on 2F; #1091, #1092) and **96/96** with the fixes.

### `SaveWindowHubLocation.lua`

Stress pass 18, lane `saves`: the save window's first line is where the player is, and in the World
Transit hub it read `SPECIAL AREA`. Pass 15 (#1093) gave hub 1F `MAPSEC_SPECIAL_AREA` so the PokeNav
would drop the player icon and refuse to zoom (2F already had it), and pokefirered's name for its
link rooms came with the section. The save window is the only screen that shows it:
`BufferSaveMenuText`'s `SAVE_MENU_LOCATION` calls `GetMapNameGeneric(gMapHeader.regionMapSectionId)`
with no map-cell check, while the TOWN MAP and the PokeNav map send a section with no cell through
`InitMapBasedOnPlayerLocation`'s `MAPSEC_NONE` branch, and both hub maps set `show_map_name: false`,
so no popup and no map crawl could ever see the line.

The window's five lines all build into `gStringVar4` inside one frame, so the drawn string cannot be
read back. The suite reads the `gRegionMapEntries` row that the LIVE `gMapHeader.regionMapSectionId`
selects while the real Start > SAVE window is up with its YES/NO live, and proves that read with
Slateport City as a named control plus the window's own location-line pixels (from the window's tile
buffer): hub 1F and hub 2F must draw the same line, the hub and Slateport must draw different ones.
The last case saves for real, soft resets, Continues and requires the line back pixel-identical. One
assertion is deliberately fix-shaped: `MAPSEC_SPECIAL_AREA` is also the stand-in for every met
location a u8 cannot hold (`include/gametypes.h`, `CreateBoxMon`, #1120), so renaming it alone would
make a Pokemon met on a late Johto map claim World Transit, and the suite requires the sentinel to
keep a name of its own. Needs `gRegionMapEntries` and `RegionMapLoc` from `GenLuaSymbols.py`.

Measured **21/25** on `E2F34F70` (`SPECIAL AREA` on 1F, on 2F and after the Continue, against
`SLATEPORT CITY` on the control) and **25/25** on `75782DDF` with the fix, which gives the hub its own
appended `MAPSEC_WORLD_TRANSIT`.

### `ContinueSealedSceneEscape.lua`

Stress pass 18, lane `saves2`. The earlier save suites cut the power (`client.reboot_core`) in a
handful of places. This one presses the player's own soft reset, A+B+Start+Select held in the
overworld, and aims it at the rooms whose only way out is a script, a trainer or one warp tile:
an Elite Four room in each League (Hoenn Sidney, Kanto Lance, Johto Will), Mt. Silver's summit
before Red, Trainer Tower 1F, Trainer Hill 1F, the S.S. Aqua cabin and its lower deck. Kanto uses
Lance's room rather than Lorelei's because Lorelei's warp 0 sits in the layout's wall band with all
four neighbours impassable, so no scene could step off it.

The suite's lever is that **a fresh warp into the same room is the control for every scene**, so a
resumed room is compared with a room entered normally rather than with a hand-written expectation.
Each scene warps in, waits for real control, steps off the arrival warp tile, probes which of the
four neighbours a real step can enter (stepping back each time, so a one-way tile is reported as
`oneway` rather than silently desyncing the probe), reads the live object table, then saves through
the real Start > SAVE wheel, soft resets, Continues and repeats the reads in the same order. The
object table is read AFTER the walkability probe in both phases on purpose: a step runs the camera
update's `TrySpawnObjectEvents`, so a table read before any step would not compare with one read
after. Each scene must come back on the saved map and tile with control, the same party, money and
campaign region, the same object roster as a fresh entry, the same walkable neighbours, and at least
one walkable neighbour.

The object comparison is split in two, because an NPC that walks on its own moves between any two
observations and says nothing about the save. The **roster** (which local ids are live, and whether
each is shown or hidden) is compared in full. **Tiles** are compared only for objects that held
still across a pair of reads 60 frames apart in both phases. SSAqua_B1F's sailor, local id 6, is
`MOVEMENT_TYPE_WALK_SEQUENCE_UP_RIGHT_LEFT_DOWN` over a 4x4 range; the first run of this suite
failed on it at 104/105 with `6@(2,3)` against `6@(1,4)`, which is the NPC walking, not a save bug.

Measured **113/113** on `c0982a889dec3219af384d4e87eb0e7f`. All eight scenes resumed on the saved
tile with control, an identical roster, identical still-object tiles and identical walkability, and
the paired `_fresh` / `_resumed` screenshots render the same room. No save or load defect was found
in these scenes, so this suite is a regression net rather than a bug reproduction.

### `FishingWaterKinds.lua`

Stress pass 15, lane `fishing`. `FishingAcrossRegions` fishes three shores; this suite fishes every
kind of water. Fifteen on-foot shore cells, picked from `ValidateReachability`'s flood (elevation 3,
facing fishable water, as `CanFish` needs): sea (Route 40, Route 19, Route 110), lake (Lake of Rage),
river (Route 24, Route 120), pond (Route 42, Celadon, Route 102), cave water (Union Cave B1F, Seafoam
B4F, Meteor Falls 1F) and each region's Safari Zone. At each, the Old and Good Rod are cast once and
the Super Rod until a fish bites (at most eight casts), all through SELECT. **Oracle:** each foe is in
that map's `fishing_mons` (species ids listed in the suite from `wild_encounters.json`); the battle has
`BATTLE_TYPE_SAFARI` exactly when Safari mode is on (entered with `EnterSafariMode`, as the gate
attendants call it); a cast spends no Safari step or ball; after fleeing the rod is away (player
graphics restored), a step lands and the follower walks out beside the player. The night pass winds
`localTimeOffset` to 22:30 and fishes one spot per region with screenshots of the cast, the bite and
the battle, checking `gTimeOfDay` is night. The encounter tables have no time-of-day variants
(`OW_TIME_OF_DAY_ENCOUNTERS` is FALSE), so night only changes the tint. Measured **334/334** on the
pass 15 integration tree (`stress15/land`); no defect found. About 150,000 frames.

### `FishingFeebasRoute119.lua`

Stress pass 15, lane `fishing`. No suite had fished up a Feebas, the only Milotic route since link
trade is compiled out. Emerald hides Feebas on six of Route 119's 447 fishing spots, numbered left to
right and top to bottom in three bands (y 0-45, 46-91, 92-139, with 131, 167 and 149 spots; the shipped
layout still has exactly those counts). The suite reads the save's `dewfordTrends[0].rand` (SaveBlock1
offset 12908, probed with the build's flags), reproduces `FeebasRandom`'s pick (ISO_RANDOMIZE2,
spots 1-3 skipped) over a spot list generated from the layout with each spot's facing from a reachable
surf cell, surfs beside the first reachable Feebas spot and casts with all three rods until twelve fish
have bitten. **Oracle:** at least one bite is Feebas at level 20-25 (half the casts there should be),
every other bite is from Route 119's table (Magikarp, Tentacool, Carvanha), and the player stays
surfing on the cell with the rod put away. The nearest reachable non-Feebas spot is the control: six
bites, no Feebas. Measured **28/28** on the integration tree (9 Feebas in 12 bites at spot 9, none
in 6 at spot 10); no defect found. About 75,000 frames.

### `FishingChainStress.lua`

Stress pass 15, lane `fishing`, on New Bark Town's shore. **Chain:** `I_FISHING_CHAIN` (upstream
expansion's XY approximation) adds one to `gChainFishingDexNavStreak` per hooked fish of any species,
resets it on "Not even a nibble" and on every map load, and keeps it while walking on the same map;
upstream has no step reset either (only `overworld.c`'s map load, the nibble, the got-away and a shiny
catch clear it). **Full:** a party of six and all 420 box slots filled; a bite still starts a battle,
the last-ball shortcut is hidden (`CanThrowLastUsedBall` asks `CanThrowBall`, which refuses with no
room) and R throws nothing, no Poke Ball is spent, and fleeing leaves the party and every box slot
byte-identical. **Reset:** after a Start-menu save on the shore, the soft-reset chord is held with the
rod out (dots), at "Oh! A bite!", at "A POKeMON's on the hook!" and on the battle transition; Continue
must land on the saved tile with normal graphics, a free field, no fishing task, the saved party, the
rods in the Bag, a step that lands and a new cast that works. **Bag:** at night the Super Rod is used
from the Key Items pocket (USE on the action menu): the Bag closes, the cast runs and bites, and facing
land the Bag shows "ELM's advice" and gives the field back. A follower placed by a warp stays hidden
until the first step, also across a save and Continue; that is the follower system's normal emergence,
not a fishing effect. Measured **96/96** on the integration tree; no defect found. About 35,000 frames.

### `FishingRodEdgeStress.lua`

Stress pass 19, lane `headbutt`: the rod edges the other fishing suites leave. Its fast-water case
runs as its own suite, `FishingFastWaterSeafoam.lua`, which loads this file.

**Fast water** (#1141) tests Seafoam Islands B3F and B4F with the current running.
The suite sets the boulder hide flags as Route 20's OnTransition does; without them, a debug warp
lands on the calm layout. The player stands on the rock stairs at B3F (20,10) and (27,11) and B4F
(12,12), facing the `MB_FAST_WATER` cell below. pokefirered casts there, because its
`IsPlayerFacingSurfableFishableWater` takes any tile with the water terrain bit. Ours used Emerald's
behaviour list, which leaves out fast water, so every rod got Oak's refusal: **17/26** on the unfixed
ROM, **34/34** with the fix. Each rod must now bite or nibble, a bite must come from Seafoam's table,
and control must come back. About 40,000 frames.

**`FishingRodEdgeStress.lua`** runs the other five cases:
- **waterfall:** surfing at the foot of Route 119's and Icefall Cave's falls, facing up. Every rod is
  refused with the region's adviser line, and the player is still surfing.
- **bridge:** a Super Rod bite from each map's table on foot from Route 44's bridge and Route 12's
  Silence Bridge, and surfing under Route 120's bridge. The player is back on the same cell
  afterwards. A nibble is not followed by a face press, because pressing toward the bridge swims a
  surfing player under it.
- **abmash:** six seeds mash only A and B from SELECT through the bite prompt, with each rod. Every
  cast ends in a battle or a nibble, with the rod away.
- **follower:** at New Bark, Vermilion and Route 104 the lead Lapras walks beside the player. A
  follower placed by a warp or a battle stays hidden until the first step, so the suite steps off
  the shore and back before each rod. Each rod bites from the map's table, and afterwards a step
  lands and the follower walks beside the player again.
- **fullstore:** the same three shores with six Lapras and all 420 box slots taken. The ball is
  refused and not spent, and the party and boxes stay byte-identical.

The Old Rod bites one cast in four, so a rod gets 24 casts to bite. Measured **147/147** on the
fixed ROM and on master. Removing `CanFish`'s waterfall refusal fails it. About 106,000 frames.

### `FishingFastWaterSeafoam.lua`

`FishingRodEdgeStress.lua`'s fast-water case (#1141) as its own suite; see that entry.

### `PartySurfWaterEdges.lua`

Stress pass 19, lane `headbutt2`. #1141 gave the rods their own water check and left
`IsPlayerFacingSurfableFishableWater` to SURF; this suite plays its callers, the party menu's SURF row
and A at the water, with an Old Rod cast through SELECT on the same tile. The lead is a Lapras that
knows only SURF, so the selection rows are SUMMARY then SURF. The party menu prints its refusals
raw, so the suite names the line by the string the live text printer is walking
(`sFirstTextPrinter`), with each string's length read from the ROM.

**`PartySurfWaterEdges`** (default) plays one edge of each kind. Fast water: Seafoam B3F's two
stairs and B4F's with the current running, and Four Island's beach, where the current carries the
collision bit. The rod casts from the stairs and gets Oak's refusal on the beach, A says the current
is too fast, and the party menu must refuse with "The current is much too fast!" as pokefirered's
`DisplayCantUseSurfMessage` does (#1148). Cycling Road: Route 17 and 18 facing a wall, where FireRed
answers "Let's enjoy cycling!". Ordinary water (Seafoam B3F with the current stopped, Route 119,
New Bark), Route 134's sandbar facing a westward current, and on foot on Route 12's and Route 44's
bridges: the rod casts, A asks the SURF question and the party menu starts SURF. Surfing at the foot of Route 119's falls: DAD's refusal, the
waterfall line and "You're already SURFING.". On top of Route 120's elevation-15 bridge everything
refuses, as in Emerald. Every probe checks the player stays put and control comes back.

**`PartySurfFastWaterShores`** and **`PartySurfFastWaterShoresSevii`** find every walkable tile
beside an `MB_FAST_WATER` cell from the live map grid and play each one: the rod casts where the
current is open (Seafoam) and gets Oak's refusal where it carries the collision bit (the Sevii seas,
as in FRLG), and the party menu refuses SURF with the current line. The first row plays Seafoam B3F
and B4F, Four Island, Three Island Port and Six Island (60 tiles); the second Two Island, Seven
Island, Sevault Canyon Entrance, Birth Island and Navel Rock.

**`PartySurfWaterEdgesDexNav`** runs eight water searches (R with a water species registered) at
each spot. On foot it searches from Seafoam B4F's stairs and from Route 12's, 44's and 120's
bridges. Surfing, it searches in Seafoam B4F with the current stopped, at the foot of Route 119's
falls and on Route 134 beside the currents. The search data's `tileX`/`tileY` are map-grid
coordinates (the save position plus 7). Every hidden Pokemon must be on open water, with no
collision, at the player's elevation. On foot the water is below the player, so every search
answers "It couldn't be found nearby." Surfing, the suite then watches overworld wild Pokemon
(local ids 249-252) for 1800 frames, and each must stand on encounter water. DexNav still places
hidden Pokemon on Route 119's waterfall and Route 134's currents, because it accepts any surfable
tile, as pokeemerald-expansion does. The log names those tiles. The debug menu opens with R, so the
suite unregisters the species after each search, or the next warp would start another one.
Measured **29/29**, about 32,000 frames.

Four Island's first arrival plays the rival's scene, which walks a warped-in player onto the sea,
so the suite sets `VAR_MAP_SCENE_FOUR_ISLAND`. Route 120's bridge is walked onto from (6,15); a warp
straight onto it leaves the player free to walk onto the water. On the unfixed ROM the rows scored **65/71**, **11/16** and **11/16**: each refusal said "You can't SURF here.". With the fix they score **71/71**, **16/16** and **16/16**. The rows take about 35,000, 109,000 and 199,000 frames. The Route 134 spot came later and adds five checks, so the first row now measures **76/76**.

### `BugContestTimeLastBall.lua`

Stress pass 15, lane `fishing`, a regression check on #1084. The contest has two endings:
`BugContestCheckTimeLimit` runs "Time's up!" on a field step once the wall-clock limit (28,800 frames,
counting through battles) has passed, and #1084's `CB2_EndBugContestBattle` runs "The contest is
over!" when a battle ends with no contest ball left, turning the timer off first. Three contests with
real input, each waiting in battle until the limit really passes: the last ball thrown at a weakened
foe 60 frames before the limit (caught), the last ball thrown at a full-HP foe 60 frames before the
limit, and two balls with one thrown 200 frames before the limit and the battle fled. The
announcements are read from `gStringVar4` as they print. **Oracle:** with no ball left exactly one
"The contest is over!", no "Time's up!", no step needed, one judging after a catch and none after a
miss; with a ball left exactly one "Time's up!" on the first step; each time the team is back at the
gate with contest mode and the timer off and no contest balls. An overworld Pokemon can charge the
player after the battle and before the first step; that battle is fled. Measured **47/47** on the
integration tree; the two endings never both fired. About 130,000 frames.

### `HofPcMixedRegions.lua`

Stress pass 15, lane `leftovers`. HofEggRecord and HofSharedCap open the Hall of Fame viewer at the
Viridian PC (`hall_of_fame_frlg.c`) and the Oldale PC; a Johto Center PC takes the Emerald viewer's
other branch of `AccessHallOfFamePC`, which no suite opened. Three real inductions through each
room's script make the records, each team different: Hoenn inducts Mewtwo and Pidgey, Johto adds a
Togepi Egg, Kanto adds three more (six, the full-team layout). HALL OF FAME is then opened at the
Cherrygrove PC and the Viridian PC with real input. Every record must show its own member count;
Down must stop on the last member and Up on the first; A must step to the next older record and, on
the oldest, hand back to the PC menu; a second Cherrygrove pass leaves with B on the middle record.
The field must come back with control and the party intact. Measured **67/67** on `ee860dcc43`; no
defect found.

### `PokedexEmptyListEnds.lua`

Stress pass 15, lane `leftovers`. REGION DEX lists only the region's own dex, so a player whose
seen Pokemon are all from another region (a Johto starter's team in Hoenn, a Hoenn team in Johto or
Kanto) gets an empty list. In the Oldale Pokemon Center with only Chikorita seen and caught, the
suite switches to REGION DEX through the real search menu and checks the empty list: the cursor on
row 0, the D-pad and A doing nothing, then Start, LIST BOTTOM: the cursor must stay on row 0 and the
D-pad and A must still do nothing, and LIST TOP and B must work. With Treecko seen too (one row),
LIST BOTTOM and LIST TOP must land on it and A must open it.
**The bug it found (#1085):** LIST BOTTOM set the cursor to `pokemonListCount - 1`, which for an
empty list is row 65535; Up then walked rows 65534, 65533 and on, reading list entries far past the
array. **19/21** on the integration ROM `ee860dcc43` (MD5 `7020C5BE4EE68E1BEC6482CA63331419`).

### `DayCareMailPc.lua`

Stress pass 15, lane `leftovers`. Four cases, each its own `cases.tsv` row and file so it fits the
frame budget: `DayCareMailPc.lua` plays Route 117, and the thin `DayCareMailRoute34.lua`,
`DayCareMailRoute5.lua` and `DayCareRefusalPc.lua` run the same driver, which picks the case from
the case name. The Mail cases: a Rattata holds Orange Mail
(its letter in mailbox slot 0, linked the way `GiveMailToMonByItemId` leaves it) and a Zubat holds
Harbor Mail in slot 1. The Rattata goes in through each Day Care's own picker (the storage screen at
Route 117, the party menu at Route 34 and Route 5). Its letter must move into the Day Care's mail
record byte for byte, slot 0 must free, the Rattata in care must hold nothing and the Zubat must
keep its letter. After 120 real steps a paid withdrawal must return it holding the Orange Mail,
linked to a party mailbox slot with the same letter, with the Day Care record clear and exactly two
letters left. `DayCareRefusalPc`: Route 117's lady picks from the storage screen. Her first check
counts only the party, so one party Pokemon and one boxed gets "you have just one", as in
pokeemerald-expansion's script. Her second check counts the PC too, so two healthy party Pokemon
and the boxed one open the picker, and the boxed Pikachu must be taken with its box slot emptied and
the party unchanged. With the second party Pokemon fainted and the PC empty, the healthy one must be
refused ("what will you battle with?"). Measured **17/17** for each mail case and **12/12** for the
refusals on `ee860dcc43`; no defect found.

### `RecallFullPcEggs.lua`

Stress pass 15, lane `leftovers`. Hoenn remembers team A (five Pokemon and an Egg); in the hub the
player carries Y (two Eggs, a Mail holder and three Pokemon) with A boxed and every other PC slot
full. `keep_preview` and `recall_preview` read the gate's previews through real talk and menus and B
out at the confirmation; `exact` recalls A, withdrawing six and depositing six into the full PC, and
checks order, Eggs, the Mail moving to the PC mailbox byte for byte, no Pokemon lost or doubled and
every Pokemon decrypting; `short` releases one of A and checks the "will not fit" refusal, then a
keep-current crossing with the PC still full. About 16 seconds.
**The bug it found (#1086):** both previews printed an Egg's real species under its EGG name
(`1. EGG` / `Togepi`). **30/32** on the integration ROM `ee860dcc43` (MD5
`7020C5BE4EE68E1BEC6482CA63331419`).

### `BagAfterTmMenu.lua`

Stress pass 15, lane `leftovers`. What the player does after the TM/HM pocket's action menu
(USE / CANCEL since #1078), which BagActionMenuReach does not reach. In Petalburg City the field Bag
opens on the TM pocket, the TM's menu opens and closes, Right twice reaches Key Items and REGISTER
puts the Mach Bike on SELECT; SELECT must mount and dismount, and after a second TM menu SELECT must
still mount. In a wild battle BAG must open on the TM pocket the field Bag was left on, the TM's menu
must be the one-row CANCEL menu, and the Potion's menu (`BATTLE_USE CANCEL`, drawn as Use / Cancel)
must heal the hurt lead, spend one Potion and return to the battle. **42/42** on `65c395b9dc` plus
the two fixes; no defect found.

### `SecretBaseMidFlow.lua`

Stress pass 15, lane `basekeys`: leaving the secret base PC part way. In the Route 118 red cave base
Brendan presses B at the PC menu, answers NO to PACK UP, backs out of the actions, categories and
items lists, answers NO then YES to "Cancel decorating?" while placing, and holds a SMALL DESK and a
SURF MAT over the exit mat, both refused ("It can't be placed here"). He answers NO to "Place it
here?", places the desk, backs out of PUT AWAY with B, NO and the PC square's "Stop putting away?",
and answers NO to tossing the SURF MAT, which stays owned. He walks out over the exit mat and back
in, saves, soft resets and continues. The gender is switched, saved and reset, and May repeats the
menu exits and the SURF MAT over the exit mat is shot. A seeded mash (`--env PW_SBM_SEED=<n>`, default 15) then drives
the PC flow, reopening the PC whenever control returns; each round checks control, a walkable map
and that every placed decoration is still owned. Measured **82/82** on `ee860dcc43`; seeds 1 to 6
also passed. No defect found.

### `SecretBaseDeskLoad.lua`

Stress pass 15, lane `basekeys`: decorations on desks. For each of the nine desks, placed at the red
cave base's bottom left, a RED PLANT on top is refused. On the SMALL and POKEMON desks a doll is
refused too; on the other seven a PICHU DOLL, a PIKA CUSHION and a SNORLAX DOLL go on the desk's
holding squares and three doll objects appear. PUT AWAY on the desk must say it was returned to the
PC, empty the base's list, remove the doll objects, free all fourteen decoration flags, restore the
layout's tiles and keep every decoration owned. Save, soft reset and Continue after the COMFORT desk
and at the end. Measured **137/137** on `ee860dcc43`; no defect found. `--env PW_SBD_ONLY=<desk id>`
runs one desk.

### `SecretBaseFullMove.lua`

Stress pass 15, lane `basekeys`: a full base, then moving it. Brendan fills the red cave base to
sixteen decorations (a HEAVY DESK carrying two dolls, the small desks, chairs and TVs): sixteen
listed, fourteen drawn, two dolls. A seventeenth must say no more decorations can be placed, name
all sixteen and open no cursor. Save, reset, Continue; the gender is switched to May, saved and
reset. Secret Power at the Route 114 brown cave must name the base "near Route 118" and say its
decorations go to the PC; the new base lists nothing, has no dolls and frees every flag, and all
seventeen decorations stay owned. A SMALL DESK placed there is accepted; save, reset, Continue.
Back at the red cave the move question names "near Route 114", and NO leaves the brown base intact.
Measured **46/46** on `ee860dcc43`; no defect found.

### `NamingKeyboardStress.lua`

Stress pass 15, lane `basekeys`: the naming keyboard in three modes. Player name (Oak's intro): the
keyboard opens upper case and empty, Select cycles lower, symbols and upper with the cursor clamped
on the symbols page, and Back at 0 letters does nothing. The first capital flips to lower case;
"Ab1CDEF" fills to OK and Oak repeats it; "Ghijklm", B, Start gives "Ghijkl"; seven spaces give the
preset name; a seeded mash (`--env PW_NK_SEED=<n>`) gives 1 to 7 valid characters; "Red" is saved
and survives a reset. Box name (debug PC storage): eight spaces keep BOX1; "PArtybox", B, Start
leaves "PArtybo", saved and shown in the box title. Nickname (Slateport Name Rater, a Zigzagoon of
the player's own): twelve spaces keep the name ("no different"); a name built across every page,
"Zigzagoon20X", B, Start leaves "Zigzagoon20" with a valid checksum, and the rater repeats it.
Measured **47/47** on `ee860dcc43`; no defect found.

### The MapCrawl suites

`MapCrawlHoenn/Kanto/Johto/Hub.lua` and their `*Night.lua` twins share one engine,
[`lua/mapcrawl.lua`](mapcrawl.lua), and between them visit **every map in `MAP_GROUP_COUNT`** that a
player can warp into: 1,060 of the 1,151 maps, in four map-group spans so each case fits the sweep's
300,000-frame budget. The host validators read map DATA (`ValidateMapEvents.py`,
`ValidateBorderTerrain.py`, `ValidateReachability.py`, `ValidatePinTraps.py`); this is the runtime
check they cannot do, on what the engine actually builds after a map load.

Each arrival goes through the debug menu's Warp-to-map-warp, which runs the same
`SetWarpDestinationToMapWarp` + `DoWarp` pair a door runs, and then asserts: the warp arrives on the
map the spinners named; control comes back inside 2,400 frames; no assert screen; the player stands
inside the live map grid; if the player lands on a blocked tile, at least one neighbour is open;
every active object event stands inside the grid; no two visible object events share a tile; the
header names a song and a real region map section; the map names itself on arrival exactly as its
header's `showMapName` says; the pop-up's window registers (`WINOUT` 0x0101, `WIN0H` 0x00FF,
`BG0HOFS` 0) come back; and sprites and the heap return to the crawl's baseline.
Each invariant is one assertion per case naming every offending map, so a case reads as one verdict.
`SaveBlock2.currentRegion` is asserted REGION_NONE first: on a fresh save
`ResyncCurrentRegionFromMap` then re-seeds `gCurrentRegion` from each map, so every map is crawled
as a player of its own region without the suite writing the region.

**Knobs.** `PW_CRAWL_SHOTS=1` screenshots every arrival after the fade settles (off by default: a
sweep does not need 1,060 PNGs). `PW_CRAWL_WARPS=all` visits every warp-in point rather than warp 0,
which needs `--env PW_MAX_FRAMES=1500000` and is a by-hand run, not a sweep row. `PW_CRAWL_FROM` /
`PW_CRAWL_TO` cut the case down to a range of map indices. Pass them with `mgba-run.sh --env`:
`NativeRunner` strips every `PW_*` variable from the inherited environment.

**Five traps this engine paid for.** `MUS_NONE` is `0xFFFF`, not 0 (include/constants/songs.h), so
the first version of "every map header names a song" compared against 0, passed every map and
asserted nothing; the eight maps that really carry `MUS_NONE` are the ones in `M.SILENT`.
`grp() == g` is not "arrived": a warp whose R+Start was
swallowed leaves the player where they were, and on the first map of a span that test passes having
warped nobody (`lib.lua`'s `warpTo` has the same hole) — so the crawl waits for the overworld
callback to DROP first. A facility room entered cold keeps the field forever and every later warp in
the case then fails behind it, which burned a whole 300,000-frame run; the crawl takes a whole-machine
savestate after boot and reloads it, and the maps a challenge script walks you into are skipped by
name. Landing on a blocked tile is NOT wrong by itself: a cave-entrance warp (Altering Cave on Route
103, Island Cave on Route 105, Terra Cave on Route 118) sits on the rock that hides the cave, and the
FRLG interiors put warp 0 on the door metatile with warp 1 on the mat below, so the oracle is the
neighbourhood, not the tile. And the warp's own fade runs its blend through the windows
(`WINOUT=0121`, `WININ=3F3F`) for about 110 frames after control is already back, so only a window
state that outlives the fade counts.

**Skips (91 maps), with the reason, in `M.SKIP`:** the 24 secret bases and the 16 Battle Pyramid
squares (built at runtime), the 9 link rooms, the 13 unused and prototype maps, the Pyramid floor,
and the 25 Battle Tent and Battle Frontier corridors, pre-battle rooms and battle rooms that only a
challenge script walks you into. [`ValidateMapCrawl.py`](../ValidateMapCrawl.py) (in
`test/validate-host.py`) checks `M.COUNTS`, every `M.SKIP` key, the lane spans, `M.MAPSEC_NONE` and
`M.SILENT` against `data/maps/map_groups.json`, the map JSON and
`src/data/region_map/region_map_sections.json`, so a new or reordered map cannot fall out of the
crawl and a map that newly loses its song cannot hide behind a stale allowlist.

**The name pop-up.** `gMapHeader.showMapName` is the map's own answer to "do I name myself when a
player warps in", and every warp exit calls `ShowMapNamePopup` when it is TRUE, so the crawl asserts
the banner both ways round on arrivals that really came through a warp event. (A map with no warp
event, 97 of them, is entered by a connection or a facility script, and the debug menu drops the
player on the map's centre instead; `LoadMapFromCameraTransition` shows a banner of its own there,
so that arrival proves nothing about the header.) It is a whole-arrival question, not a one-frame reading: the pop-up is a
200-frame animation that starts during the fade, so the crawl watches for `Task_MapNamePopUpWindow`
from the first frame of the arrival and, if control comes back first, gives it 90 more. Three states
are not the map's choice and are exempt. A dark cave is skipped by `IsDarkPlace`, because
`SetDefaultFlashLevel` gives any map with `cave` set a flash level on a save with no Flash. A Kanto
section with an FRLG map preview (`M.PREVIEW_MAPSECS`, from `sMapPreviewScreenData`) shows the
preview instead, which names the place itself. And a map that sets `FLAG_HIDE_MAP_NAME_POPUP` in its
own transition script means it. Arriving on a second map of the same region section is NOT exempt:
`sLastMapSectionId` is read only inside `LoadMapFromCameraTransition` (`src/overworld.c:974`), so
walking across a connection can suppress the repeat banner but a warp never does, and an oracle that
exempted the Battle Frontier's two outside maps scored 18 false failures on them before this ran.
That last flag is also why the crawl clears the flag before every warp and counts the clears: a cutscene sets it and clears it when
the scene ends, and the crawl warps out of scenes it never finishes, so one interrupted scene would
otherwise turn the banner off for every later map in the case and the oracle would pass on silence.

**Day and night.** Both halves wind the clock, the night twins to 22:30 and the day cases to 13:00,
and each asserts `gTimeOfDay` against the engine. mGBA takes its RTC from the host, so a day crawl
started after 18:00 local time would otherwise have run as a second night crawl and reported a pass.

**Stacked objects, in `M.KNOWN_STACKED`.** Emerald and HGSS both place alternates on one tile: two
NPCs, each behind its own hide flag, where the story sets one and clears the other. A save that has
run no story has neither flag set, so both spawn, which is a crawl artefact and not a collision.
One map trips it (`MahoganyHideout_B3F`, Petrel and Giovanni on (10,3)), and the host check holds
the entry to a tile that really carries two differently flagged objects. Note that "no object on a
solid tile" is NOT an invariant here and cannot be: 714 object events in the shipped maps stand on
blocked tiles on purpose (163 light sprites, 106 berry trees, NPCs behind counters and tables), so
the crawl asserts the grid and the collisions between objects instead.

**Walled-in warps (19), in `M.KNOWN_BOXED`.** With `PW_CRAWL_WARPS=all` the crawl lands on warp
tiles no door uses. Nineteen of those are walled in on all four sides and are meant to be: a lift
door (Trainer Tower 2F-8F, Goldenrod Department Store 1F-6F) is a wall tile the lift script warps
onto by coordinate before `GoldenrodDeptElevator_OnFrame` walks the player out with `applymovement`,
which ignores collision; the rest are spare door warps left inside a building wall (New Bark Town's
lab, Ecruteak's sage office) that no warp event names. The twentieth shape is the Dunsparce Tunnel's
east mouth, which is solid rock until `ThreeIsland_DunsparceTunnel_OnTransition` swaps in
`LAYOUT_THREE_ISLAND_DUNSPARCE_TUNNEL_DUG_OUT`, and whose Three Island Port end sits in a pocket
only the dug-out tunnel reaches, exactly as in FireRed. `ValidateMapCrawl.py` holds every entry to
that claim: it fails if a warp event anywhere names one as its destination and that map's scripts
never call `setmaplayoutindex`, so wiring a door into one of them breaks the host check instead of
stranding a save.

**Measured** on `bb98186946` + this branch, ROM `e68c4424`, all 19/19: Hoenn 415 maps in 102s,
Kanto 394 in 99s, Johto 249 in 57s, the hub 2 in 6s, and the night twins 111s, 98s, 62s and 5s.
`PW_CRAWL_WARPS=all` covers every warp-in point instead of warp 0: 1,114 in Hoenn, 1,173 in Kanto
and 662 in Johto, about 200s each, which is a by-hand run rather than a sweep row.

### `FrontierFlightBadgeRegion.lua`

Stress pass 16, lane `regress15b`. Stress pass 15 fixed five readouts that keyed on
`GetCurrentRegion()` (the region of the map underfoot) where they should have keyed on
`GetActiveRegion()` (the campaign a hub gate set), because the World Transit hub and every Battle
Frontier map are Hoenn maps whatever region the player is travelling: the save window's badge count
(#1087), the item-refusal mentor line (#1088), the storage PC owner (#1089), the Trainer Card's
opening page (#1090) and the regional dex (#1081). `src/field_move.c` still keyed the HM unlock
gates the same wrong way. Fly and Flash have no `QOL_FIELD_MOVES_ITEM_GATE` item fallback, so on a
Frontier map a Kanto or Johto player was measured against HOENN's badge bank, which their campaign
never fills. Two entry points share the gate: the party menu's FLY row (`CursorCb_FieldMove` ->
`IsFieldMoveUnlocked`) and the SKY CHARM, the hub's own free-flight key item
(`CanUseOverworldFlight`).

The SKY CHARM is the oracle: one SELECT press, no destination picker, and its refusal is a distinct
line. Each case crosses into its region through the hub attendant with real input (talk, YES), is
given that region's badges up to and including its Fly badge (Kanto Thunder, Johto Storm, Hoenn
Feather), and presses SELECT on an outdoor tile at home, where flight must start. It then returns to
the hub, walks to the hub's Frontier attendant and rides to the reception gate with real input,
steps out to Battle Frontier Outside West and presses SELECT there: flight must start and the
refusal must not name a BADGE. Hoenn is the control, since the Frontier is a Hoenn map. `sFlightActive`
is the oracle for "the player left the ground" and `gStringVar4` for the line printed.

All three regions in one boot, Hoenn first. The hub attendants take a different flow once a
campaign has been opened, and `RegionalTravel_IsOpeningComplete` calls a region open as soon as it
holds one badge, so the run empties all three badge banks before each crossing.
`--env PW_FFB_REGION=<kanto|johto|hoenn>` plays a single region locally. About 25,000 frames.

**The bug it found (#1099):** outside the Frontier gate the party menu's FLY row opened no fly map
and the charm answered "The SKY CHARM won't respond without this region's BADGE that commands the
skies." to a Kanto player holding the Thunder Badge and a Johto player holding the Storm Badge,
three assertions each. **121/127** on the pre-fix ROM `d85e369cfd41e92166e9bd137706b9aa`, with the
Hoenn control passing every leg; **129/129** with the fix (ROM
`3b3eaf529c459f72b6d66d881b5057bd`).

### `CeladonRoofDrinkTrade.lua`

The Celadon Department Store roof, which no suite had driven. Setup only warps, sets Kanto, picks
Instant text and writes bag slots and the wallet; every purchase and every line of the trade is
real input, and both boards (the machine's and the girl's) open on the row the suite wants, so a
pure-A mash with no directional press cannot slide onto a neighbouring row. **Machine:** a 1,000
wallet A-mashed through the `ChooseNewDrink` loop must buy exactly five FRESH WATER at 200 and end
at 0 with "Oops, not enough money!"; 199 buys nothing and keeps the 199; a full Items pocket at
999,999 is refused with "There's no more room for stuff!" and the wallet untouched. **The girl**
is `MOVEMENT_TYPE_WANDER_AROUND` over x 3..7, y 3..5, so the suite reads her live object-event
position each attempt, stands on a walkable neighbour and turns into her; a fixed approach tile
walked onto her empty home tile and talked to nobody. **The bug it found:**
`CeladonCity_DepartmentStore_Roof_EventScript_GiveDrink` ran `removeitem <drink>` *before*
`checkitemspace <TM>`, so with all 64 TM slots full of other TMs she said "Yay! FRESH WATER!
Thank you! You can have this from me!", took the can, then said "You don't have space for this!" --
the can gone, no TM16 in the bag and `FLAG_GOT_TM16_FROM_THIRSTY_GIRL` still clear, so those 200
bought nothing. The two lines are now swapped. The no-regression half frees one TM slot and trades
the same can for TM16 (one can spent, TM16 in the pocket, flag set, LIGHT SCREEN explained).
Measured **30/32** unfixed, the two failures being the can counts, and **32/32** fixed (#1097).

### `Route43Toll.lua`

The Route 43 gate's Rocket shakedown, which had a `cases.tsv` row and no entry here. Setup writes
money, the region, the Mahogany story var and (for the last part) the gate's hide flags; the toll
itself runs off the map's real `ON_FRAME` entry script and every talk is real input. 2,000 pays
500; 300 and 499 pay everything and end at 0; 0 gets the "totally broke" wave-through and the
player walks out of the north door onto Route 43; the money cap pays 500 and keeps 999,499. The
toll is charged per entry, so a 1,200 wallet that passes twice ends at 200. **After the Rockets
leave** (`VAR_MAHOGANY_TOWN_STATE` 14, `FLAG_HIDE_MAHOGANY_ROCKETS` set and
`FLAG_HIDE_MAHOGANY_COP` clear, as `MahoganyHideout_B2F`'s Ariana scene leaves them): entering
takes nothing, neither Rocket object is alive, and the policeman is. His TM is then asked for with
all 64 TM slots full of other TMs -- "Too bad! The BAG is full", no SLUDGE BOMB and
`FLAG_GOT_TM_FROM_MAHOGANY_COP` still clear -- and again with one slot free, where it lands and the
flag is set; a third talk gives the grass line and no second copy. He stands at (3,5) inside the
gate's wall band and is only talkable from (5,5) across the counter metatile at (4,5), which is
what `ValidateReachability.py` calls his "face" route. Measured **29/29**; no defect found.

### `CeladonPrizeMonsCoinsBox.lua`

Stress pass 18, lane `gifts`: Celadon's Pokemon prize clerk past the one row anybody plays.
`CeladonSlotsPrizes` covers her ABRA row at its coin edges and stops there, so the other four rows
and the nickname question had never been driven. **Rows:** each of the five is chosen through the
real multichoice with exactly its own price in the case, and must take that price to the coin and
hand over that species at FireRed's level -- ABRA 180/9, CLEFAIRY 500/8, DRATINI 2,800/18,
SCYTHER 5,500/25, PORYGON 9,999/26, matching pokefirered's FireRed arm (the `DratiniPinsir` and
`ScytherDratini` label names are upstream, FireRed's and LeafGreen's two versions of the same two
rows). The price lives in `VAR_TEMP_2` and the level in a per-row `givemon`, so a row and its own
`GiveX` branch can disagree without failing to build; levels and species are read from the party,
prices from the wallet. The five purchases fill the party, which sets up the rest.
**The counter window across the keyboard:** her script shows the coins box and hides it only at
`EventScript_EndPrizeExchange`, so a nickname answered YES crosses `fadescreen` + `special
ChangePokemonNickname` with that window open. naming_screen.c ends on `FreeAllWindowBuffers()`
(`:694`) and the field returns through `InitOverworldBgs_NoResetHeap` -> `InitStandardTextBoxWindows`
-> `InitWindows`, which resets the whole window table, while `sCoinsWindowId` (`src/coins.c:13`)
survives; the `hidecoinsbox 0, 0` afterwards therefore clears and removes what is now a dummy
entry. It is inert only because `IsInvalidBg` drops every write for the dummy's bg 0xFF and
`GetNumActiveWindowsOnBg(0xFF)` is never 0, so `RemoveWindow` frees no tilemap buffer -- three
guards deep, stated nowhere, and played by no suite anywhere: Route 4's Magikarp salesman, the one
other paid gift that can name a boxed Pokemon, hides its money box between the `fadescreen` and
`special ChangePokemonNickname` (`data/maps/Route4_PokemonCenter_1F_Frlg/scripts.inc:60`, `:70`),
so its keyboard never runs with that window live. Goldenrod's clerk is the one site with the
identical path: its party prize offers a nickname and hides the coins box only at
`EndPrizeExchange`, exactly as Celadon's does, and only its boxed prize skips the nickname for
`Common_EventScript_TransferredToPC`; `GoldenrodPrizeClerk.lua` answers NO to every nickname
question (`:100`), so it never crosses the keyboard either. **Oracle:** the live window table
(`gWindows[i].window.bg != 0xFF`, with each window's bg, corner, width and height) is censused on
the field before the clerk is first spoken to and must come back to exactly that set after every
scenario; the boxed purchase that answers NO is the control for the one that answers YES, so a
leak would be attributable to the keyboard and not the purchase. The keyboard opens on an empty
field and fills to the ten-character cap before OK, so that case is also the full-length-name one.
The PC notice, the species and the typed name are read from the box slot and `gStringVar4`.
Measured **46/46**; no defect found. The notice reads "It was placed in BOX "BOX1."" because the
box name already begins with BOX -- `data/text/pc_transfer.inc` is byte-for-byte pokeemerald's, so
that is upstream wording, not this tree's.

### `IngameTradeRegionsStress.lua`

Every in-game trade in the game, played for the first time. `src/data/trade.h` holds 17
`sIngameTrades` rows and every one is wired to a real NPC: four in Hoenn (Rustboro, Fortree,
Pacifidlog, Battle Frontier Lounge 6), nine ported from FireRed (Route 2, Cerulean, Underground
Path north entrance, Vermilion, Route 11 gate 2F, Route 18 gate 2F, the Cinnabar lab lounge twice
and its experiment room) and four from HGSS (Violet, Goldenrod Dept. Store 6F, Olivine,
Blackthorn). No suite had driven any of them; `JohtoTradeOddEgg` talks to Blackthorn's Emy about
the Odd Egg, and `CeladonRoofDrinkTrade` is a drink-for-TM item trade.

**Two script shapes.** Hoenn and Johto use the `ingame_trade` macro (`asm/macros/event.inc:2725`),
whose `chooseboxmon SELECT_PC_MON_TRADE` opens the **PC storage picker** because
`OW_CHOOSE_FROM_PC_AND_PARTY` is TRUE, and whose completion line is preceded by
`bufferspeciesname STR_VAR_1, VAR_0x8009`. The nine FireRed NPCs call
`EventScript_ChooseMonForInGameTrade` (`data/event_scripts.s:1967`), which is `special
ChoosePartyMon`: the **party menu** only, no PC. Neither script carries a `waitstate` after its
picker or after `DoInGameTradeScene`; both specials are declared `waitstate=1` in
`data/specials.inc`, which is what stops the context, so the missing keyword is not a defect.
Both paths read `EventScript_ShowReceivedTradeMailToPcStatus` out of `gSpecialVar_Result`, which
`BufferInGameTradeMonName` writes on the way back to the field (PR #232 moved it there so an
evolution during the scene cannot clobber it).

**Oracle, per trade, against that trade's own `sIngameTrades` row:** the offer text names the
species asked for and the species offered; the Pokemon that arrives is the right species at the
level of the one handed over, with the row's nickname, OT name, OT ID, OT gender, ability number,
held item and six IVs; its met location is `METLOC_IN_GAME_TRADE` (0xFE) and its ball is a POKE
BALL; a census of every personality in the party and all 14 PC boxes loses exactly the Pokemon
handed over and gains exactly one; the trade's own flag is set; and a second visit prints a
different line and opens no Yes/No box. Mail trades (PLUSLE, HORSEA, MEOWTH, JYNX) additionally
require the Mail to arrive attached.

**Branches:** a MAGIKARP offered and an Egg offered (`GetTradeSpecies` returns `SPECIES_NONE`) on
both script shapes, each refused by name with nothing moved and the trade still on offer after;
NO at the offer then a real trade next visit; a **boxed** Pokemon handed over for a Mail trade,
where `TradeMons` cannot hang Mail on a box mon and sends it to the PC MAILBOX ("The MAIL was sent
to your PC."); a held item on the offered Pokemon leaving with it and not returning to the Bag; a
save from the Start wheel and an A+B+Start+Select soft reset after a trade, then Continue; the
real summary screen, whose trainer memo must read "Met in a trade" (`sText_MemoTraded`,
`src/swsh_summary_screen.c:500`); and a seeded mash of A, B, Start, Select, L, R and the D-pad
across one whole trade.

**Traps paid for:** the conversation driver must press A itself and wait for the script to take
the field, or it sees a free field on frame one and reports the visit finished before anyone
speaks; and `gStringVar4` must be wiped **before** that A, not inside the driver, because the
NPC's opening line is already expanded by the time the script is live. Blackthorn's Emy and Route
11's Turner wander, so the approach faces whichever object event is actually adjacent (skipping
the follower, local id 254) instead of facing Up blind. The POKEMON icon only joins the Start
wheel once `FLAG_SYS_POKEMON_GET` is set, which a debug-built party does not do.

Setup is coordinate warps, `createmon`, `giveegg` and flag writes; every A, YES/NO, party-menu and
storage-picker choice and mash key is real input. `PW_TRADE_ONLY=<substring>` runs matching
scenarios and `PW_TRADE_SEED=<n>` reseeds the mash. Measured **479/479** in about 293 s on a loaded machine, inside the sweep's default frame budget; no defect found.

### `GoldenrodPrizeMonNicknameKeyboard.lua`

Goldenrod's Pokemon prize clerk, crossed with her coins box still on screen.
`GoldenrodPrizeClerk` already drives her refusals, her Abra at exactly 120 and a full-party Dratini
boxed, but it answers NO to every nickname question, so her keyboard had never been crossed.
`CeladonPrizeMonsCoinsBox` crosses Celadon's, and that is the BOX path
(`Common_EventScript_NameReceivedBoxMon`, which sets `VAR_0x8004` to `PC_MON_CHOSEN` and re-`lock`s
and `faceplayer`s afterwards). Goldenrod's keyboard is the PARTY path:
`GoldenrodCity_GameCorner_PrizeRoom_EventScript_NicknamePartyMon` works the slot out as
`getpartysize - 1` into `VAR_0x8004` and calls `Common_EventScript_NameReceivedPartyMon`
(`data/event_scripts.s:1770`), which is `fadescreen FADE_TO_BLACK` then `special
ChangePokemonNickname` and nothing else, with no re-`lock` and no `faceplayer`, so
`GetSelectedBoxMonFromPcOrParty` indexes the party instead of a box slot.

Celadon's suite types one letter. This one types to the cap, which is the point: with
`POKEMON_NAME_LENGTH` raised to 12 here, `struct BoxPokemon` carries only
`nickname[min(10, POKEMON_NAME_LENGTH)]` in plaintext, and characters 11 and 12 live in substruct 0
as `nickname11` (word 1, bits 21-28) and `nickname12` (word 2, bits 22-29), inside the
XOR-encrypted block. Only a full-length name exercises that write (`src/pokemon.c:2665`) and the
checksum repair over it, so only a full-length name can show it landing. Pressing A alone is
enough to get there: `KeyboardKeyHandler_Character` types, and when `AddTextCharacter` reports the
field full the screen moves the cursor to OK itself (`STATE_MOVE_TO_OK_BUTTON`,
`src/naming_screen.c:1498`), so the next A is OK. The cadence crosses the automatic swap to the
lowercase page after the first capital (`SwapKeyboardToLowerAfterFirstCapitalLetter`) on the way,
and START is never pressed, because START also dismisses a crash screen.

**nickname_no** buys ABRA at exactly 120 with one party member and refuses the nickname: the row
names it, 120 coins go and no more, it joins at level 15 under its species name. It is also the
control for the substruct reads, and it pins the upstream contract they rest on. `givemon` names
the mon from `GetSpeciesName`, which points at `gSpeciesInfo[].speciesName[POKEMON_NAME_LENGTH + 1]`,
a 13-byte array the compiler zero-pads, and `SetBoxMonData(MON_DATA_NICKNAME)` copies data[10] and
data[11] unconditionally. A four-character species name therefore stores CHAR_SPACE, not EOS, in
both fields: in bounds, and exactly the case the getter's "vanilla Pokemon have 0s" branch
(`src/pokemon.c:2113`) maps back to EOS, which is why the name still reads back as four characters.
Measured `c11=00 c12=00` here against `c11=D5 c12=D5` after the keyboard, so the read is live and
not a constant.

**nickname_yes** buys CLEFAIRY at exactly 500 and accepts: the typed name is twelve characters,
both substruct characters hold a letter, and the checksum still verifies. **nickname_last_slot**
fills the party to five with Magikarp first (a species the prize is not, so the slot check means
something), buys WOBBUFFET at exactly 2,800 and accepts: the typed name must land on slot 5, the
slot `getpartysize - 1` names, and no other member may be renamed. **boxed_no_keyboard** buys
DRATINI at exactly 5,500 with the party full: the PC notice prints, no nickname is offered at all,
the box slot wears the species name and the party is still six.

Oracle throughout: the live window table (`gWindows[i].window.bg != 0xFF`, with each window's bg,
corner, width and height) is censused on the field before she is first spoken to and compared after
every scenario, because her script shows the coins box at `ChoosePrizeMon` and hides it only at
`EndPrizeExchange`, so an accepted nickname crosses `FreeAllWindowBuffers` and the field's
`InitWindows` with that window live while `sCoinsWindowId` (`src/coins.c:13`) survives; the coin
balance must fall by the row's own price and no further; species, level and the full twelve-character
nickname are read out of the party or box slot; and the field must still be walkable afterwards.
Setup is a coordinate warp, `createmon`, the Coin Case and a coin write; every A, prize row, YES/NO
answer and typed letter is real input. Measured **36/36** in about 76 s. No defect found: the
window table came back byte-identical after every crossing, and the twelve-character name survived
the encrypted-substruct round trip intact.


### `CeladonPrizeRoomEdges.lua`

The Celadon Game Corner prize room's two clerks that hand over an ITEM; `CeladonSlotsPrizes` drives
the third (the Pokemon one) and the machines, so the pair that spends coins and then calls
`additem` had never been played. Setup warps, sets Kanto, picks Instant text and writes the Coin
Case, the coin balance and bag slots; every prize is chosen through the real multichoice and
Yes/No boards with A presses only, both of which open on the row the suite wants. **TM clerk:**
with no Coin Case the board never opens and 9,999 coins stay put; 3,999 is refused with "you need
more COINS" and nothing moves; exactly 4,000 buys TM13 and empties the case; a second attempt at
TM13 is refused in its own words ("you already have that TM") with the coins kept; and with all 64
TM slots full of other TMs the clerk says the BAG is full, 9,999 coins stay and no TM13 arrives.
**Battle-item clerk:** a full Items pocket refuses the 800-coin SMOKE BALL with the coins intact,
and with the pocket cleared exactly 800 buys it. Navigation climbs column 4 and crosses row 4: the
balding man on (2,6) and the old man on (6,7) stand in the clerks' own aisles, so a straight walk
up either column talks to a loiterer instead. Measured **27/27**; no defect found.

### `HiddenItemPocketEdges.lua`

Hidden items dropped into the two pockets that hold one stack per item. #1096 was `checkitemspace`
overstating the room in exactly those pockets, so an item ball could announce a find and then lose
it; `EventScript_HiddenItemScript` takes the other route -- `additem` first, branch on
`VAR_RESULT` -- so its check and its add are the same call and cannot disagree. That claim had
never been played. What each case asserts is the pair: an item that reaches the Bag sets its
hidden-item flag, and one that does not leaves the flag clear so the tile stays diggable.
**Berry Pouch** (SS Anne kitchen, the PECHA tile at (14,4)): a pouch full of 46 other berries gives
"TOSH found one Pecha Berry!" then "Too bad! The BAG is full", no berry and the flag clear; a lone
999 stack with 45 empty slots is refused the same way and the stack is untouched, which is the
trap #1096 was about -- free slots a one-stack pocket cannot use; a cleared pouch takes it and sets
the flag; a second press on the spent tile gives "It's empty." and no second berry; and the CHERI
tile at (14,6) with 998 held and every other slot taken tops the existing stack up to 999 rather
than looking for a slot that is not there. **TM Case** (Route 113 (22,5), the game's only hidden
TM): 64 slots of other TMs refuse DOUBLE TEAM with the flag clear, and one freed slot lands it.
Two navigation notes: the kitchen berries sit in the counter wall, so facing them can never walk
onto them, but Route 113's TM is on open ground, so the approach reads the player's object-event
facing instead of trusting `F.face`, which walks when the player already faces that way; and the
line in from the workshop door runs row 6 to the ledge at column 26 and hops west, touching no
ash-grass tile, so no wild encounter can interrupt the run. Measured **41/41**; no defect found.

### `MoveManiacMushroomFee.lua`

Two Island's Move Maniac is the only move tutor in this world that charges for the lesson -- one
BIG MUSHROOM, or two TINY MUSHROOMs -- and the only one that charges a choice of fees. No suite had
talked to him. Two things can go wrong with a fee like that and both are silent. The first is the
shape #992 and `RelearnerDeclineHeartScale` found at Fallarbor: the script checks the fee, runs the
relearner and takes the fee on the way back, so a decline that leaves `VAR_RESULT` stale is billed
for a lesson that never happened. The second is the fee the player did not pick: the board lists
"2 TINYMUSHROOMS" on row 0 and "1 BIG MUSHROOM" on row 1, and the `switch` under it maps case 0 to
the tiny pair and case 1 to the big one, so a list written in the other order would quietly bill
the wrong mushroom.

Every talk is real input; setup gives the debug party, writes the mushrooms into the Items pocket
and warps into the house. An empty bag and a single TINY MUSHROOM are both one short, because the
tiny fee is two, and neither may reach a Yes/No. With both fees held, the lesson is taken as far as
"TEACH SAFEGUARD?" and declined with a cursor-verified NO: nothing is handed over and the bag still
holds two tiny and one big. The same bag is then taken through to the fee board, row 1 is picked by
cursor, and exactly the one big mushroom leaves while the tiny pair the player did not pick stays.
One navigation note: B at the relearner's "Give up?" prompt answers NO and drops straight back onto
the move list, so a B-only exit flip-flops forever -- the exit here answers by what is on screen,
A at the give-up prompt and B at the list and the party chooser. Measured **27/27**; no defect found.

### `EvolutionStonePathsStress.lua`

The evolution stone down the paths the catalogue did not cover, every one driven through the real
Bag: `openBagOnFirstItem` puts the cursor on row 0 of the Items pocket, presses USE, and the suite
only continues once `gSpecialVar_ItemId` holds the stone it meant to arm, so a mis-navigated menu
cannot pass as a game result. Party members are built by the debug Give menu at their level with
matching EXP and kept as raw bytes, the way `EvolutionMashStress.lua` does it.
**Scenarios:** a Thunder Stone used on a fainted Pikachu (it evolves, stays at 0 HP, and its max
HP is recalculated upward for the evolved form); the same stone offered to a Bulbasaur (refused,
and both stones are still in the pocket); the last Thunder Stone in the pocket (spent, the pocket
row count drops to zero, and the Bag comes back rather than the party panel, shot
`laststone_bag_after` beside the control `laststone_bag_control_empty`, an Items pocket emptied the
ordinary way, so a pocket emptied by the item's own use cannot draw differently); nicknames across
the scene, where a "ZAPPY" Pikachu keeps its name and an unnamed one is renamed to Raichu by
`EvolutionRenameMon`; the Pokedex after a stone evolution in the World Transit hub while the
campaign region is Johto (the hub reads as Hoenn underfoot, which is the case pass 15's region
split could get wrong) and again in Pallet Town on a Kanto campaign, requiring Raichu SEEN and
CAUGHT in the national bitfields and Pikachu's own two bits untouched; a Rare Candy evolution
cancelled on B and then offered again on the next level, with the cancelled candy still spent; the
party panel the Bag re-enters on, then the Start-menu party screen and the summary opened from
MENU_SUMMARY (shots `party_panel_after_evo`, `party_screen_after_evo`,
`party_action_menu_after_evo`, `summary_after_evo`), with the nickname intact and the summary's
callback replacing the party screen's; and last, because it reboots, a soft reset inside a
**Bag-started** scene. The Bag path removes the stone and allocates its own menu state *before* the
scene opens, which the battle-started reset in `EvolutionMashStress.lua` never exercises: after
A+B+Start+Select at `EVOSTATE` 8 and Continue, the saved party must load byte for byte, the Pikachu
must still be an unevolved "ZAPPY", and both stones must be back in the pocket.
Measured **79/79** on ROM `e68c4424268d6a76aa79f2e6b406ebc9` in 16.6s; no defect found.
`PW_EVOSTONE_ONLY=<text>` runs only the scenarios whose tag contains the text.

### `EvolutionHoldItemGates.lua`

The held item as a gate on evolution, which nothing in the catalogue asserted. Each case gives the
mon a real held item through the debug Give flow and then runs the evolution through the real path
(a Rare Candy or a stone from the Bag), so the gate is read where the game reads it.
**Scenarios:** an Everstone on a Bulbasaur 15 fed a Rare Candy (it levels to 16, stays a Bulbasaur
and keeps the stone, while the next candy with the stone taken off does evolve it, the control); an
Everstone against a Thunder Stone on a Pikachu (refused, and both stones are still in the pocket,
so the item is not burned on a blocked evolution, with the same control); the Linking Cord, the
item this build uses for trade evolutions because link trading is compiled out, run on Machoke,
Haunter and Graveler in one party (three cords spent, three species) and then offered to a Pikachu
that has no trade evolution (refused, cord kept); a Kadabra holding an Everstone given a cord,
which **must still evolve** into Alakazam, because `P_KADABRA_EVERSTONE` is `GEN_LATEST`, with the
Everstone still held after; a Golbat 20 at friendship 0 fed a candy (level 21, no scene, still a
Golbat and still under its level row) and the same Golbat at friendship 255 on the next candy
(Crobat); and a Nincada 19 holding a Potion levelled into Ninjask, where Ninjask keeps the Potion,
the Shedinja that arrives holds nothing and decodes clean, exactly one Poke Ball is spent, no copy
of the Potion reaches the Bag, and the party counts two.
Measured **59/59** on ROM `e68c4424268d6a76aa79f2e6b406ebc9` in 21.3s; no defect found.
`PW_EVOHOLD_ONLY=<text>` runs only the scenarios whose tag contains the text.

### `GymStatueCertifiedNames.lua`

All 24 gym statues, read after that gym's badge is won. Debug setup only sets the badge or
gym-defeated flag each plaque branches on; the plaque itself is walked up to and read with real
input, out of `gStringVar4`. Hoenn and Johto plaques must spell the settlement the way the rest of
the game does (`region_map_entries.h`, `regional_centers.c`, the town signs, the gym guide and the
pre-win plaque in the same room), Kanto keeps FRLG's bare form plus `LEADER: <name>`, and every
plaque must name its own Leader. **Discrimination:** unfixed 120/121 (Goldenrod's plaque reads
`GOLDENROD TOWN POKéMON GYM`), fixed 121/121. `--env PW_GYM=<name>` runs one gym.

### `StormBadgeFlySpeech.lua`

Chuck's badge speech, read in play. The gym's three Strength boulders are shoved aside with real
steps, Chuck is fought, and the STORMBADGE speech is read out of `gStringVar4`. Johto's Fly gate is
the Storm Badge (`sFieldMoveBadges[REGION_JOHTO][FIELD_MOVE_FLY]` is 4, and Fly has no
`QOL_FIELD_MOVES_ITEM_GATE` tool item), so the speech must name FLY the way every other field-move
badge speech in the game names its own move. Two party-menu screenshots bracket the badge and show
the FLY action appearing. **Discrimination:** unfixed 21/22 (the speech promises only the L60
obedience cap), fixed 22/22.

### `ChampionTicketGate.lua`

Stress pass 16, lane `endgame2`. OLIVINE's ticket woman is the only in-game source of the AURORA
TICKET, and with it the BIRTH ISLAND / DEOXYS trip that the LILYCOVE, VERMILION and OLIVINE
counters all serve. Her gate is a title flag, so the suite earns a title rather than writing one:
it warps into the KANTO Hall of Fame, lets the room's own ON_FRAME ceremony run (that is what calls
`EventScript_SetDefeatedEliteFourFlagsVars`), mashes a seeded button stream through the induction
to the title screen, Continues the file into PALLET TOWN, and only then crosses to OLIVINE and
talks to her with a real A press. Before the induction she must refuse; after it she must hand over
exactly one ticket plus `FLAG_ENABLE_SHIP_BIRTH_ISLAND`, and a second talk must add nothing.
`PW_CTG_SEED=<n>` reseeds the mash.

Discriminates: on `bb98186946` (issue #1098) **19/22**, the three champion-branch rows red, because
the gate read the HnS `FLAG_IS_KANTO_CHAMPION`, which only a second JOHTO clear sets. **22/22**
with the gate on `FLAG_SYS_GAME_CLEAR`.

### `JohtoHofSnorlaxRespawn.lua`

Stress pass 16, lane `endgame2`. KANTO's two SNORLAX (ROUTE 12 and ROUTE 16) are the only ones in
the game: no wild table lists the species and there is no MUNCHLAX, and each route sets its hide
flag *before* the battle, so a catch, a faint and a flight all use the encounter up. The suite
plays that: POKe FLUTE in the bag, a real A press and YES on the ROUTE 12 SNORLAX, the wild battle
won, the route confirmed empty across a re-entry, then JOHTO's league cleared twice through the
Hall of Fame's own ON_FRAME ceremony. The first clear must restore nothing (that branch has no
respawn list); the second must clear both hide flags, put SNORLAX back on (14,70) and let the
encounter run again. `PW_SNORLAX_SEED=<n>` reseeds the induction mash.

Discriminates: on `bb98186946` (issue #1100) **23/25**, the two ROUTE 12 rows red, because the
rematch branch cleared HnS's `FLAG_HIDE_VERMILION_SNORLAX`, a flag with no object and no reader.
**27/27** with `JohtoHoF_RespawnSnorlax`.

### `HarborTicketLadder.lua`

Stress pass 16, lane `endgame2`. The WORLD TRANSIT Harbor Master hands out the EON TICKET, the
MYSTIC TICKET and the OLD SEA MAP one Hall of Fame at a time, and each ticket is the only in-game
source of its island. The suite walks up to him with no title at all, then after HOENN's induction,
then after JOHTO's with `VAR_LEAGUE_STATE` set to its cleared value, then after KANTO's, talking to
him twice at every rung: each ticket must arrive exactly once, with its ship flag, and the rungs
above it must stay shut. One rung is played with the Key Items pocket packed to its cap, so a
refused gift cannot silently vanish. `PW_HTL_SEED=<n>` reseeds the induction mash.

Measured **44/44** on `bb98186946`; no defect found. The ladder gates on the count of region titles
(`IsNRegionChampion`), not on any one region's flag, so the out-of-order orders all behave.

### `MtSilverRedRetry.lua`

Stress pass 16, lane `endgame2`. Nothing played the SILVER gate or a defeat by RED before this: the
JOHTO campaign wins that fight first time. The suite plays the BLACK BELT sealing the RECEPTION
GATE corridor west before the JOHTO title and gone after it, walks out of the gate's west arm
through the ROUTE 28 door (an `MB_SOUTH_ARROW_WARP` at the foot of the arm, so it opens on a held
DOWN, not on a step west), loses to RED with a Lv5 MAGIKARP and checks the whiteout lands at the
MT. SILVER centre with `FLAG_DEFEATED_RED` still clear and the respawn not yet moved, then beats
him properly through the engine's own faint path and plays the Hall of Fame, Continue, and a
rematch that must run the fight again and induct nobody. `PW_RED_SEED=<n>` reseeds the mash.

Measured **48/48** on `bad528511e`; no defect found. `setrespawn HEAL_LOCATION_NEW_BARK_TOWN` only
lands on the win, which is what the loss rows prove.

### `KantoLeagueRoomDoors.lua`

Stress pass 16, lane `endgame2`. Each FRLG league room seals its entry with `setmetatile` as the
player walks in and opens its north door only once its owner is beaten, so the whole ladder's state
is six metatiles plus `VAR_MAP_SCENE_POKEMON_LEAGUE`; a whiteout anywhere runs
`EventScript_ResetEliteFour`, which clears the four DEFEATED flags and puts that var back to 0.
Nothing played any of that before this, because the KANTO suites all warp straight to the Hall of
Fame. The parts: this file arms each member's own rung, lets the room's entry scene run, walks the
sealed entry and the shut north door (reached around the side aisle, since the member stands in the
door's column), throws the fight and checks what the whiteout leaves;
`KantoLeagueRoomDoorsLadder1.lua` and `KantoLeagueRoomDoorsLadder2.lua` win the four members for
real and walk through every door; `KantoLeagueRoomDoorsCrown.lua` plays the CHAMPION's room
starting its own fight, the Hall of Fame, Continue, and a champion's thrown rematch, which must
cost the ladder and leave `FLAG_KANTO_CHAMPION` and `FLAG_SYS_GAME_CLEAR` alone.

Measured on `bad528511e`: losses **50/50**, Ladder1 **19/19**, Ladder2 **19/19**, Crown **21/21**,
and **101/101** for `PW_KLRD_FULL=1` with `--env PW_MAX_FRAMES=900000`. No defect found. Two notes
for anyone extending it: LANCE's room is the only one whose entry was walkable before the seal, so
the other three rooms' `CloseEntry` swap is cosmetic and their rows prove the warp tile was always
a wall; and AGATHA's room is swept with PSYCHIC, because SWIFT cannot touch a GHOST and a GENGAR
held at 1 HP that nothing can hit deadlocks the driver.

### `OptionFrameScreenTour.lua`

Stress pass 16, lane `options`: every window frame type carried across the whole UI. The frame is
chosen the way a player does it (Start menu, OPTIONS, Down to the Frame row, Right until the row
reads the wanted type, B to leave and commit), the saved option word is read back, and then 17
screens are opened with real input and shot once their palette has settled: the Start menu and its
second page, all five Bag pockets and the item action menu, the party list, the party action menu
and two summary pages, the Pokedex list and an entry, both sides of the Trainer Card, the PokeNav
menu and its map, the PC choice, the PC menu and a box, the mart welcome, buy list and quantity
spinner, the save window, the Town Map from the Key Items pocket, the PC player menu and item
storage, a field message box, two naming keyboard pages, and the battle action and move menus.

The detector does not rely on reading the PNGs. The 20 frame palettes in `sWindowFrames` are byte
distinct, so every screen is checked three ways: the chosen frame's palette is present in some BG
palette slot (and which slot is logged), no OTHER frame type's palette is loaded anywhere in
`gPlttBufferUnfaded`, and, across the whole run, a screen that loaded the frame under one type but
not another is reported. That last check is what catches a screen which quietly stops honouring the
option. The Bag walks pockets by reading `gBagPosition.pocket` rather than counting presses, because
the bag remembers the pocket it was left in and would otherwise shoot a different screen under the
same name on the next iteration.

The single case walks all 20 frame types, then frames 1 and 13 again with Text Speed set to Instant
on the real Options screen. `PW_OFST_FRAMES=a,b,...` overrides the frame set (and skips the Instant
pass), `PW_OFST_ONLY=<text>` picks screens and `PW_OFST_TEXT=<0..3>` sets the text speed.
Measured **1853/1853** on `e68c4424268d6a76aa79f2e6b406ebc9` in about 132 s; no defect found, and the contact
sheets of each screen across all 20 types show no wrong palette, stray tile or clipped text.
Discrimination measured: with `LoadUserWindowBorderGfx` hardcoded to frame 5, a two-frame run drops
to **113/169**, each failure naming the planted frame (`pal14=frame5`).

Known by design, and asserted as such rather than reported: the SwSh message box takes
`GetOverworldTextboxPalettePtr()`, and the naming keyboard, the Pokedex and the BW battle HUD carry
their own art, so they do not load a frame palette at all.

### `OptionsScreenMashStress.lua`

Stress pass 16, lane `options`: the Options screen itself played adversarially. Every stored option
is a narrow bitfield and several draw helpers index a fixed-size table with the stored value
(`sRunShortcutValuePos[selection]`, `styles[selection]`), so a value the screen can leave out of
range is a real hazard. After every scenario the suite reads the option word, the rates word and
`optionsButtonMode` back and range-checks all fifteen fields.

`walkTheList` presses Down through all 16 rows and Up past the top, asserting the cursor stays on a
real row, that the 7-row window actually reaches every row, and that `tScrollOffset` stays inside
0 to 9. `mashCycle` runs seeded single buttons and chords, but only while the Options task is live,
and recovers with B alone so a stray A can never land on SAVE. `openCloseRace` opens and closes the
screen 25 times with B pressed during the fade. `saveRoundTrip` moves every row Right, saves for
real from the Start menu wheel, soft resets, Continues, reopens the screen and compares the stored
words and the Frame row with what was chosen.

`PW_OSM_SEED=<n>` reseeds the mashes, `PW_OSM_CYCLES=<n>` sets the mash count and
`PW_OSM_ONLY=<text>` picks scenarios. Measured **84/84** on `e68c4424268d6a76aa79f2e6b406ebc9` in
about 79 s (and 60/60 with `PW_OSM_CYCLES=6`); no defect found.

### `FieldStateAfterWildBattle.lua`

Stress pass 16, lane `fieldbattle`: the field state a wild battle starts from must come back when
the battle ends. Six cases, each reached with a debug warp and then driven by real input. Hoenn
Route 104: `surf` (A on the beach at (14,55) starts Surf, then the elevation-1 ocean lane
(9,53)-(9,61)), `mach` and `acro` (SELECT on the registered bike in the grass band at
(21..28,57)), and `follower` (on foot with the party's follower walked out, since a follower
spawned by a map load stays invisible until the first step). Then `surf_johto` at Cherrygrove City
(shore (25,10), water row (12..23,10)) and `surf_kanto` at Cinnabar Island (shore (8,14), water row
(5..20,15)), whose water encounter rate of 1 needs a long swim. **Oracle:** after running from the
battle, control returns, the avatar keeps its surf blob or bike, the player is on the tile the
battle started from, the song is the one that played before it (`MUS_SURF`, `MUS_HG_SURF`,
`MUS_RG_SURF`, `MUS_CYCLING` or the map's own), the follower is back beside the player, the map is
the one the battle started on and the field is walkable. `PW_FSAWB_CASE=name,name` runs a subset;
`PW_FSAWB_SEED=<n>` mashes A, B, Start, Select, L, R and the D-pad through the battle intro
transition and the fade back. The player still stands on an encounter tile when control returns, so
a second overworld encounter there is resolved before the assertions read the field. Measured
**68/68** on `bb98186946`, clean, under seed 31337, and with `--rtc 1704160800` (21:01, night); no
defect found.

### `CaveAndRodBattleReturn.lua`

Stress pass 16, lane `fieldbattle`: a wild battle out of a cave and off a rod. `cave_dark` and
`cave_flash` walk Granite Cave B1F's row 12 (plain `MB_CAVE`; row 1 is `MB_CRACKED_FLOOR` and drops
the player to B2F). Both enter from Granite Cave 1F, because `LoadMapFromWarp` clears
`FLAG_SYS_USE_FLASH` only when the destination is outdoors, so a hop through a route would undo
Flash. `oldrod` fishes from Route 104's beach at (14,55) facing west with the Old Rod registered on
SELECT and no Surf tool in the bag, since mashing A at the water's edge with one would start Surf
instead. **Oracle:** after the battle the flash level and the DISPCNT window bit are what they were
(the scanline effect rewrites `REG_WIN0H` every line, so the radius itself is not readable), the
player is still on Granite Cave B1F, the rod battle's environment is water or pond and not the sand
the player stands on, and the player comes back on foot on (14,55) facing west with the map's song
and a walkable beach. `PW_CARBR_CASE=name,name` runs a subset. Measured **38/38** on `bb98186946`;
no defect found.

### `TrainerSightFieldReturn.lua`

Stress pass 16, lane `fieldbattle`: a trainer who spots the player during forced movement. Route
116's ledge at (22,12) is `MB_JUMP_SOUTH`, so a step down from (22,11) jumps the player onto
(22,13), three tiles in front of Karen at (22,16), who faces up and down on her own schedule: the
battle starts from a tile the player never stood on, mid-jump. Three cases, `foot`, `mach` and
`acro`, each clearing her trainer flag first so she challenges again. The lead is a level 100
Lapras with every region's badges set, because a debug-given Pokemon is somebody else's and with no
badge of the active region it naps through the battle while Leech Seed drains it; how the battle is
won is not under test, so the move cursor aims at the second slot and its PP is topped up.
**Oracle:** after the win, control returns, the avatar keeps its on-foot or bike state, the player
is on the tile the battle started from, the map's own music or `MUS_CYCLING` plays again, the
follower is in the state it went in with and catches up within six steps (the jump leaves it on the
terrace above), Karen is still an object on the map, and 420 frames in the same sight line do not
start the battle again. `PW_TSFR_CASE=name,name` runs a subset; `PW_TSFR_SEED=<n>` mashes the
battle intro and the fade back, and only the keys that cannot move or dismount while waiting to be
spotted. A mashed SELECT on the way back legitimately ends the bike cases on foot, and the run then
expects the map's own music. Measured **50/50** on `bb98186946`, clean, under seeds 4242, 9001 and
31337, and with `--rtc 1704160800` (21:01, night); no defect found.

### `BugContestEndReasonText.lua`

Stress pass 16, lane `leftovers`. The Bug-Catching Contest ends for three reasons and only one of
them is the clock. #1084 gave the last contest ball its own "The contest is over!", but the
attendant's "Would you like to end the contest?" and a catch that fills the party both still ran
`BugContest_EventScript_TimesUp`, so the PA announced "Ding-dong! Time's up!" with most of the
8-minute (28,800 frame) limit unspent. Crystal's officer never does: an early finish there answers
"OK. Please wait here for the announcement of the winners."

`retire` enters the contest and walks onto the exit trigger, answering YES. `full_party` enters and
catches five Pokemon for real, each foe weakened to 1 HP and asleep before the throw so the roll
lands; the fifth catch makes the party six and `CB2_EndBugContestBattle` ends the contest. Both read
the announcement out of `gStringVar4` as it prints and record the contest timer's elapsed frames
beside it, then play on to the gate. `PW_BCEND_ONLY=<retire|full_party>` runs one.

**Oracle:** no announcement contains "Time's up", the retire line is "The contest is over!", the
full-party line names the party ("can't carry any"), the elapsed frame count is under the limit in
both, and each contest still ends at the gate with contest mode off and the parked team restored.
**Discrimination:** unfixed 18/22 (retire announced "Time's up!" at 613 frames, the fifth catch at
15,470 of 28,800), fixed 22/22.

### `BagTmMenuPcDeposit.lua`

Stress pass 16, lane `leftovers`. The TM/HM pocket's USE/CANCEL action menu (#1078) is the only one
built by shrinking the shared `contextMenuItemsBuffer` to two rows, so it is also the only one that
could leave a later pocket's menu short. `BagActionMenuReach` and `BagAfterTmMenu` already play it
on a small pocket; this suite plays the two places they do not reach.

`full_pocket` loads the pocket with the game's own `Fill Pocket TMHM` debug action, so every row is
a machine the Bag can name. 50 TMs and 8 HMs exist, so 58 rows is the longest TM list the game can
draw and the 64-slot `BAG_TMHM_COUNT` cap is unreachable by design. The menu is opened on row 0, row
30 and row 57 (HM08 Dive), each row index read back out of `gBagPosition`. `pockets` then visits
Berries, Key Items, Items and Poke Balls in the same Bag visit. `pc_deposit` walks to the bedroom PC
and drives ITEM STORAGE > DEPOSIT ITEM into the TM pocket, on the first TM and on the last HM.

**Oracle:** the TM menu is exactly `USE`, `CANCEL`, drawn by `Task_ItemContext_SingleRow`, Down
reaches CANCEL and A on it returns to the list with the pocket's ids unchanged; each later pocket
draws its own four-row list containing CANCEL; the PC refuses both machines ("Important items can't
be stored in the PC!") and leaves them in the Bag, which is why no TM can ever appear in the
withdraw list. **Discrimination:** this is coverage, not a bug fix, and no reverted-fix run was
made. The assertions key on `contextMenuNumItems` and the row ids read out of `gBagMenu`, on
`Task_ItemContext_SingleRow` being the live task, and on the pocket's ids before and after, so the
four-row default #1078 replaced would fail all three `USE / CANCEL and nothing else` checks, and a
deposit that went through would fail `depositing a TM leaves it in the Bag`. 46/46 today.

### `LotteryMasterBallFullBalls.lua`

Stress pass 16, lane `leftovers`. `PickLotteryCornerTicket` pays `sLotteryPrizes[3]`, a MASTER BALL,
when all five digits of the ticket match a party member's ID, and the Goldenrod and Lilycove
counters then `giveitem` it. A Poke Balls pocket of 999-stacks refuses the add, so this is the
Oak's-five-Poke-Balls class of silent drop (#460 and neighbours) if the counter does not hold it.

Both counters are played the same way: a declined draw first, so the clerk's own
`dotimebasedevents` runs and the day roll cannot clobber the setup; `VAR_POKELOT_RND1` set to the
lead's own `otId & 0xFFFF`; every Balls slot filled to 999; then a real Yes at the counter, one slot
freed, and a second conversation. `PW_LOTTO_ONLY=<radio|lilycove>` runs one.

**Oracle:** the draw says all five digits matched and names the Master Ball, a full pocket is told
so ("no room"), no ball is conjured into the full pocket, the prize sits in that counter's own var
(`VAR_RADIO_TOWER_POKELOT_PRIZE_ITEM` in Goldenrod, `VAR_POKELOT_PRIZE_ITEM` in Lilycove), and
freeing a slot hands over exactly one and clears the var. **Discrimination:** this is coverage, not
a bug fix, and no reverted-fix run was made. Both counters pass today, 30/30. The prize var and the
pocket are both read out of RAM, so a counter that dropped the prize instead of holding it would
fail "the clerk holds the prize", and one that conjured it into the full pocket would fail "no
MASTER BALL was conjured into the full pocket".

### `HubArrivalWhiteout.lua`

Stress pass 16, lane `leftovers`. `HEAL_LOCATION_REGION_HUB` sits in
`src/data/heal_locations.json` with a nurse and a respawn tile, and nothing in the game ever sets
it: `RegionHub/scripts.inc` task 5a says the hub must never be a whiteout target (its PokeCenter is
one of the most OAM-starved maps in the build) and arms the DESTINATION region's respawn on the
gate cross instead. A cross that failed to re-arm would teleport the next whiteout back into the
region the player just left, so each gate is crossed with the respawn deliberately poisoned to
another region first.

Each scenario walks to the region's attendant, answers YES, arrives, reads `lastHealLocation` back
out of SaveBlock1, takes a fresh party (the cross boxes the carried one) and faints it with the
debug battle, the same device `WhiteoutEveryCenter` uses. No in-game battle at the hub can white
out at all: the Battle Net leader sim sets `B_FLAG_NO_WHITEOUT` for its duration, so the question
is the respawn the cross armed, not how the faint happened.

**Oracle:** Kanto arms `HEAL_LOCATION_PALLET_TOWN` and Johto `HEAL_LOCATION_NEW_BARK_TOWN`, both
the town doorstep beside Mom. Hoenn is the one region that does not keep
`SetRegionArrivalRespawn`'s doorstep entry: `RegionHub_EventScript_FirstVisitHoennMale` overwrites
it with `HEAL_LOCATION_LITTLEROOT_TOWN_BRENDANS_HOUSE_2F`, deliberately and with its reasoning
written out in the script, so the bedroom is the correct answer there. All three are listed in
`IsLastHealLocationPlayerHouse`, so all three must print "scurried back home" and never "scurried
to a POKeMON CENTER". **Discrimination:** this is coverage, not a bug fix; 33/33 today and no bug
found. The respawn is read as raw warp bytes and the recovery line out of `gStringVar4`, so a
cross that left the previous region's respawn in place would fail "the cross re-armed the respawn"
and then land on the wrong map, and a respawn that was not a player house would print the Center
line and fail "the cutscene says the player went home".

### `MartInBagFourDigits.lua`

Stress pass 16, lane `leftovers`. A pass-15 note filed the fourth digit of the shop's "IN BAG:"
counter as unreachable, on the grounds that one stack caps at `MAX_BAG_ITEM_CAPACITY` (999). It is
reachable: `BagPocket_AddItem`'s `default` branch in `src/item.c` spills a buy across as many free
slots as the pocket has for every pocket except TM/HM and Berries, and
`CountTotalItemQuantityInBag` adds them up, so the Items pocket alone holds 60 x 999 = 59,940 of
one item. `Task_BuyHowManyDialogueInit` prints that total through
`ConvertIntToDecimalStringN(..., MAX_ITEM_DIGITS + 1)`, a four digit field, which is exactly right
up to 9,999.

Three totals are stacked into the Items pocket the way a run of buys would lay them out, and the
Violet City Mart clerk's How-many dialogue is opened on each with real input.

**Oracle:** what the counter prints cannot be asserted from RAM. `Task_BuyHowManyDialogueInit`
expands it into `gStringVar4` and then calls `BuyMenuPrintItemQuantityAndPrice`, which overwrites
`gStringVar4` with the quantity-and-price line, inside the same frame, so a frame-by-frame poll
never sees it. The assertions cover the input the printer is handed (the real multi-slot total)
and that the dialogue opens and gives control back; the glyphs are the screenshots. Measured on
`ed5839296707019dcfa54db9794c2be7`: 900 prints "900", 2,200 prints "2200", and 10,990 prints
"?990" -- `CHAR_QUESTION_MARK` for the digit the field cannot hold, a visible refusal rather than
a wrong figure. **Discrimination:** coverage, not a bug fix. 18/18 today, no bug found; ten
thousand of one item is several full wallets of buying, and widening the field would need a wider
window for a case that already degrades honestly.

### `RegionDexCountScreens.lua`

Stress pass 16, lane `dexcounts`: the Pokedex count on the three screens that print one outside the
Pokedex itself. Each region is entered through its hub attendant with real input, the Pokedex is
taken the way Oak's and Mr. Pokemon's scripts take it (`setflag FLAG_SYS_POKEDEX_GET` then
`release`, with no field load since), and the Trainer Card, the save window and the Continue screen
are opened from the Start menu and read as screen pixels. The same three are read again after the
next load, which is where `ResyncCurrentRegionFromMap` turns the National Dex on, and the drawn
count must be the same pixels because nothing was caught in between. A tamper round removes one
caught species and requires all three rectangles to change, so a rectangle that had drifted onto
the clock or off the digits cannot pass. REGION DEX is read out of `sPokedexView` in the same
scene to show which dex the player's own Pokedex is counting. Hoenn is the control: its regional
dex is the Hoenn dex, so it passes either way. Measured **60/60** on the pass 16 fix; on
`bb98186946` the six Kanto and Johto comparisons fail (all three screens print 0 beside a Pokedex
reading 8 and 5). `--env PW_DEXSCREEN_ONLY=<tag>` runs one region.

### `DexMilestoneRewards.lua`

Stress pass 16, lane `dexcounts`: the hub's Pokedex reward researcher
(`RegionHub_EventScript_DexReward`), the only Pokedex-count-gated prize outside Kanto's aides.
Driven as the real NPC from the tile above him at (12,6) - he stands on (12,7) and is the obstacle
blocking the way down to (12,8), so that tile is unreachable. The caught set is written as dex
flags and the researcher is talked to at 149 (progress message, nothing given), 150 (PP MAX, first
claim flag), again at 150 (no second PP MAX), 299 (nothing more), 300 (MASTER BALL), a complete
National Dex (10 RARE CANDY), and once more with every tier claimed. The last round fills the
Items pocket to its 60-slot cap with items that are not the prize and requires the refusal to
leave the claim flag clear, then frees one slot and requires the same prize to still be there -
the script sets each flag only after a successful give, and that is the behaviour being pinned.
Measured **49/49** on the pass 16 fix; no defect found.

### `IceSlideInterrupts.lua`

Stress pass 16, lane `puzzles`: interrupting an ice slide. Mahogany Gym (Johto), whose whole floor
is `MB_ICE`, and Sootopolis Gym (Hoenn), which no suite had walked. Every scenario reaches the ice
with real input from the entrance warp and uses the shortest press list the slide rules allow.
A seeded mash (`--env PW_ICE_SEED=<n>`) rides 40 slides while pressing every button, re-entering
through the door when it slides out; Clarissa challenges from the tile a slide stops on and the ice
still slides after the battle; the Start menu opened on the landing frame of a nine tile slide, the
Trainer Card in and out, and the follower returning beside the player; a one-Pokemon party loses on
the ice, and the whiteout lands outside the gym with control, a revived party and a floor that
still slides; the Sootopolis thin ice is mashed up the middle; and the Sootopolis puzzle is cracked
tile by tile until the floor breaks and drops the player to B1F, after which the gym is re-entered
and the floor has to be whole and crackable again (the puzzle lives in temp vars, so a map load is
its reset). `PW_ICE_ONLY=<name>` runs one
scenario, `PW_ICE_CLEAR=<n>` shortens the budget for clearing one interruption (a gym trainer can
Sing a level 80 Lapras and stall for minutes of game time). Measured **57/57** on
`e68c4424268d6a76aa79f2e6b406ebc9`; no defect found.

### `BoulderHolesAndPanels.lua`

Stress pass 16, lane `puzzles`: Strength boulders dropped down holes, spin panels and warp pads.
The two ports wire a drop up differently, so both are played. Ice Path B1F: a 63 press plan walks
from the 1F ladder and pushes the boulder at (14,13) into the hole at (11,16) (a push walks the
player in place, so each push is two presses), the drop is remembered, B2F shows the frozen boulder
its on-load script places, and the boulder is not standing on B1F again. Seafoam Islands B1F: one
push drops the boulder beside the hole at (23,8) and reveals the boulder a floor below. Rocket
Hideout B2F: one press onto the panels rides the whole maze to the stop tile at (1,4), then a
seeded mash. Mossdeep Gym: three warp pad hops land on their partners with control, then a seeded
mash. The Ice Path floor is also saved on and continued, since that floor carries its own save
migration hook. `PW_BLD_ONLY=<name>` runs one scenario, `PW_BLD_SEED=<n>` reseeds the mashes.
Measured **47/47** on `e68c4424268d6a76aa79f2e6b406ebc9`; no defect found.

### `OakNationalDexWording.lua`

Stress pass 16, lane `textaudit`: Prof. Oak's National Dex upgrade scene at Olivine Port, driven
through the real script path. The Johto story var the map's `ON_TRANSITION` gate reads is set and
`FLAG_HIDE_OLIVINE_PORT_OAK` is cleared, the suite warps into the port, walks the corridor and
talks to Oak, and reads every line out of `gStringVar4` as the scene pages. The oracle is the
sentence on screen: the closing line must read "you will make an honest attempt on our behalf",
not the article-less wording this tree inherited from pokemonHnS. Found a defect (see the issue
referenced by the fix commit).

### `PyramidBagRefusalAdvice.lua`

Stress pass 16, lane `frontier`. Each region keeps its source game's "there's a time and place for
everything" line: FireRed's OAK, pokemonHnS's ELM, Emerald's DAD. Pass 15 routed the field refusal
through the campaign region for #1088 and left the Battle Pyramid, where `DisplayCannotUseItemMessage`
(`src/item_use.c`) threw the chosen line away and handed the Pyramid bag's own message window
`gText_DadsAdvice` outright; `battle_pyramid_bag.c`'s Key Item / Ball / TM / Mail refusal was
hardcoded the same way. The Pyramid is a Hoenn map, so `GetCurrentRegion()` reads HOENN there, but
the campaign (`GetActiveRegion()`, the persisted `SaveBlock2.currentRegion`) is whatever hub gate the
player last crossed, and the hub's Frontier attendant does not change it. The suite crosses into the
region through its hub attendant with real input (talk, YES), which is what sets the campaign; takes
the real Lv. 50 Pyramid challenge at the lobby attendant with real input; picks up a DIRE HIT through
the game's own `additem`, which `AddBagItem` routes into the Pyramid bag exactly as a floor item ball
does (DIRE HIT is on the Pyramid's own pickup table); then opens Start > BAG and chooses USE on it.
DIRE HIT's field use is `ItemUseOutOfBattle_CannotUse`, so that is the refusal. **Oracle:**
`gStringVar4` while the box is up — `DisplayMessageAndContinueTask` expands whatever string it is
handed into that buffer, so it is exactly what the player reads. **★ The crossing boxes the party**
(`DepositPartyToPC`), so the challenge party has to be built on the far side; a party built in the
hub first leaves the lobby attendant answering "You seem to not have the three POKéMON qualified".
The whole refusal is then read a second time after a mid-floor Rest, the soft reset it forces and
Continue, which is where the Frontier's campaign would be lost if the paused challenge's save did
not carry `SaveBlock2.currentRegion`. The case plays the Kanto campaign, then starts a second game
over the first one's save with the title menu's NEW GAME and plays Johto the same way; ~34,500
frames. **★ The second campaign's challenge save adds the "different save file, okay to overwrite?"
prompt, and that one opens on NO** (`SaveConfirmOverwriteDefaultNoCallback`), so the entry mash
presses Up before every A: the menu does not wrap, so Up is a no-op on a prompt already on YES.
**Discrimination:** unfixed **22/24** (the case stops at the first bad refusal), printing `DAD's
advice? TOSH, there's a time and place for everything!` under `campaign=1`; fixed **80/80**, with
`OAK: TOSH! This isn't the time to use that!` and `ELM's advice? KENE, there's a time and place for
everything!` read before and after the Rest in each campaign.

### `FrontierCampaignTour.lua`

Stress pass 16, lane `frontier`. The hub's Frontier attendant deliberately makes no region claim:
it warps to the reception gate without touching `SaveBlock2.currentRegion`, so a Kanto or Johto
player keeps their campaign while standing on maps whose MAPSEC reads as Hoenn. Passes 15 and 16
found that class of bug in code keying on `GetCurrentRegion()` where it meant `GetActiveRegion()`;
the facility code itself (`battle_tower.c`, `battle_dome.c`, `battle_palace/arena/factory/pike`,
`battle_pyramid.c`, `frontier_util.c`) names no region at all, so what this suite watches is the
shared field and menu layer the facilities sit on. The player crosses into the region through its
hub attendant with real input (talk, YES), which is what sets the campaign, and is then driven
through all seven facility lobbies plus the Ranking Hall, the Exchange Service Corner, the Mart,
the Pokemon Center and the reception gate. At each lobby the player walks to the facility's own
attendant and talks with real input: a one-Pokemon party is ineligible everywhere, so each facility
answers with its refusal, screenshotted so the text can be read. Every stop asserts the campaign
region is unchanged, control comes back, the field is walkable and no crash screen is up. The whole
tour then runs again on the Johto campaign, started with a soft reset and the title menu's NEW
GAME; ~50,100 frames.
**★ `ensureFree` probes Left/Right only**, which is useless in the one-tile doorways these lobbies
warp into, so the walkability probe here tries all four directions. **★ The Factory lobby's row 11
is walled west of x=5**; its attendant is approached along row 8. Measured **192/192** on
`6ce7584c81`; no defect found, and every facility's refusal read as its own region-neutral line
("Where the talents / strategies / hearts / courage / battling spirit / intelligence / luck of
TRAINERS is put to the test").

### `MapWeatherBattleHandoff.lua`

Stress pass 16, lane `fieldbattle2`: the map's weather handed to a wild battle and handed back.
Four beds, each reached by warp and then played with real input. **snow:** Mt Silver Snow, patrolling
row 16 until a wild battle, which must open with `B_WEATHER_SNOW` and no terrain (`B_OVERWORLD_SNOW`
is `GEN_LATEST`, so the map's snow is Snow, not Hail). **sand:** Route 111, walked from a sunny tile
east and then north onto the SandstormTrigger (`setweather WEATHER_SANDSTORM; doweather`), with the
GO-GOGGLES in the Bag so the vicious-sandstorm trigger does not push the player back, then patrolled
in the deep sand for `B_WEATHER_SANDSTORM`. **ash:** Route 113's ash grass, which must give a battle
with no weather at all. **thunder:** the Lake of Rage, fished with the SUPER ROD on SELECT, for
`B_WEATHER_RAIN_NORMAL` plus Electric Terrain (`B_THUNDERSTORM_TERRAIN`). After each battle the suite
runs, then reads the map's own weather, the tile and whether the field is walkable again.
`PW_MWBH_CASE=<name,name>` runs a subset. Measured **53/53** on `bb98186946`; no defect found.

### `TrainerSightOnIceAndWater.lua`

Stress pass 16, lane `fieldbattle2`: a trainer whose sight lands on a tile the player cannot stop on.
**ice:** Mahogany Town's gym floor is one sheet of `MB_ICE`; one Up from (8,14) slides the whole of
column 8 and is stopped at (8,4) by the trainer on (8,3), who rotates with a sight range of one, so
the challenge comes at the end of forced movement rather than after a step. After the win the suite
reads the tile, the avatar, that the beaten trainer is still there and visible, that the ice still
carries the player more than one tile, and that she does not challenge again. **surf:** Route 103's
swimmers stand on the water with a sight range of five, so a surfing player on (36,9) is seen from
the water; a land trainer never can, because `CheckPathBetweenTrainerAndPlayer` collision-checks the
approach and water blocks it. The northern swimmer is marked already beaten so the southern one
challenges alone instead of the pair opening a double. After the win: control back, still surfing,
the same tile, the surf theme playing again and the water still surfable. `PW_TSIW_CASE=<name>` runs
one case. Measured **24/24** on `bb98186946`; no defect found.

### `TrainerLossAndResetEdges.lua`

Stress pass 16, lane `fieldbattle2`: the two moments a real trainer battle hands control back.
The bed is Route 102's Calvin (33,14), who faces down with a sight range of three; column 33 is
walkable only as far as row 17 and rows 15 to 17 are all inside his cone, so the player waits at
(34,17) and steps west into it. Each case clears his trainer flag only after reaching the waiting
tile, because clearing it while standing in the cone starts the battle immediately.
**loss:** a lone Lv5 Magikarp loses to him. The whiteout must charge the wallet, heal the party and
land in the Centre of the recorded heal point; because `OW_WHITEOUT_CUTSCENE` is `GEN_LATEST` and
Oldale's warp data is in the heal-location table, that is the Centre's interior beside its nurse,
not the town tile. The loss must leave his flag clear and he must challenge again on the way back.
**intro:** the game is saved on the waiting tile and the A+B+Start+Select reset is held in the gap
between `gBattleTypeFlags` being filled and the battle's own main callback taking over. **back:**
the same save, the battle won, and the reset on the first frame `hasControl` returns. Both require
Continue to give back the saved tile and party byte for byte, with no battle in progress, an
unbeaten Calvin and a challenge that fires again. `PW_TLRE_CASE=<name>` runs one case.
Measured **35/35** on `bb98186946`; no defect found.

### `FieldStartFullStorage.lua`

Stress pass 16, lane `fieldbattle2`: the field's own ways of opening a wild battle, each played with
a full party and no room in the PC. Fishing already had this ground (`FishingChainStress` casts with
a full party and full boxes), so this suite takes the four starts that did not. **scent:** SWEET
SCENT picked off the field party menu on Route 114's grass. **honey:** HONEY used from the Bag on
the same tile; the Items pocket is emptied first so HONEY is the only row, because SELECT is for
registered key items and `ItemUseOutOfBattle_Honey` writes through `gBagMenu`, which only exists
while the Bag is open. **smash:** Route 114's rock at (12,43) faced from (12,44), one of the maps
that carries `rock_smash_mons`. **headbutt:** Azalea Town's tree at (28,12) faced from (28,13),
whose only wild table is its Headbutt one.

In each case the first throw is made with all 420 box slots taken: `gLastUsedBallMenuPresent` must
be 0 (the R shortcut reads `CanThrowBall` directly), the Bag must answer with its own message and
spend nothing, and the action menu must come back with the battle still running. One slot is then
freed and the same throw must catch, spend exactly one ball, fill that slot and leave the party at
six. The field must come back on the starting tile after both.

**Two harness traps this suite had to clear, recorded so the next lane does not re-find them as
bugs.** A smashed rock is written into `gSaveBlock3Ptr->region.clearedObstacleBits` and never comes
back, so reloading the map does not give a second roll: without clearing those bits, forty
"attempts" smash nothing and the roll looks broken. And every attempt is the same two warps and the
same keys, so `Random()` stands in the same place at every roll; the suite reseeds `gRngValue`.
`PW_FSFS_CASE=<name>` runs one case. Measured **86/86** on `bb98186946`; no defect found.

### `HubDexRewardTiers.lua`

Stress pass 16, lane `rewards`: the World Transit hub's dex researcher must hand over everything his
text promises. All three tiers are reached by walking to (12,6) and pressing A, with only the dex
bits, the bag and the reward flags seeded: 149 caught (the progress line quotes the count and names
150, 300 and the full dex), 150 (PP MAX, `FLAG_DEX_REWARD_1`), 299 (the progress line again, nothing
given), 300 (MASTER BALL, `FLAG_DEX_REWARD_2`), a complete dex with the Items pocket full (the BAG
is full, no candies, the flag stays clear so it can be claimed later), the same with room (ten RARE
CANDY, `FLAG_DEX_REWARD_3`, and the DIPLOMA the closing line promises), and a seventh visit for the
all-claimed line with no fourth handout. Text is read from `gStringVar4` and quantities from the bag
pockets. An eighth visit replays the whole tier-3 scene under a seeded key mash
(`--env PW_HUBDEX_SEED=<n>`, default 31337; Start is left out because it dismisses an assert
screen): still no crash, still the diploma, still exactly ten candies and the flag set once.
Measured **42/45** on the unfixed ROM (the tier-3 script promised "my personal DIPLOMA" and never
called `Special_ShowDiploma`) and **45/45** fixed, also 45/45 on seeds 7 and 1234567.
`DiplomaRegionName.lua` covers the Celadon and Lilycove diplomas.

### `KantoAideDexGifts.lua`

Stress pass 16, lane `rewards`: Prof. Oak's five aides. Route 2 East Building (HM05, 10), Route 10
Pokemon Center (EVERSTONE, 20), Route 11 East Entrance 2F (DOWSING MACHINE, 30), Route 16 North
Entrance 2F (AMULET COIN, 40) and Route 15 West Entrance 2F (EXP. SHARE, 50) each run the same
offer. Every one is walked up to and talked to at five dex and bag states: a 156-entry dex made
only of Gen 5 species, which holds no Kanto Dex entry at all (he must read 0, never 156 - the
wrong-region dex count behind #1071, #1077, #1081 and #1104); one Kanto species short (he quotes
the count, the threshold and the gift); on the threshold answering NO (come back, nothing given);
on the threshold with the Items pocket full, where the gift has one (refused, the flag stays
clear); on the threshold with room (the gift and its `FLAG_GOT_*`); and once more (the explanation
only, never a second copy). Text is read from `gStringVar4`. Measured **165/165**; no defect found.

### `DiplomaRepeatVisits.lua`

Stress pass 16, lane `rewards`: what happens around the diploma `DiplomaRegionName.lua` reads.
Celadon's game designer and Lilycove's are each talked to with real input four times: with an empty
dex (the come-back line, no diploma), with their own region complete and the National Dex one
species short (the diploma, naming that region), straight away again on the same map visit, and
after warping out to the hub and back. Celadon keeps no state and re-shows the diploma every talk;
Lilycove's `FLAG_TEMP_2` is cleared by the map load, so his greeting and fanfare come round again
on the return visit and the diploma still follows. A step after each diploma proves control. Text
is read from `gStringVar4`. Measured **43/43**; no defect found.

### `DojoHitmonBallsStayTaken.lua`

Stress pass 18, lane `gifts`: the Saffron Fighting Dojo's two Hitmon balls, which no suite had
driven. PR #240 moved each ball off the shared `FLAG_GOT_HITMON_FROM_DOJO` gate on to its own hide
flag so that taking one no longer locks the other, and rewrote the refusal line to "You already
took this one." `ValidateGreedyGifts.py` pins that each ball reads its own hide flag; neither ball
script writes one. What writes it is the engine, inside `removeobject VAR_LAST_TALKED` --
`RemoveObjectEventByLocalIdAndMap` calls `FlagSet(GetObjectEventFlagIdByObjectEventId(...))`
(`src/event_object_movement.c:1716`). One load-bearing engine side effect holds up the whole QoL
change, in a room whose `AlreadyGotHitmon` branch nothing can reach while it works, so a map-event
or engine change that broke it would be silent until a player walked back in and was handed a
second Hitmon. **Scenarios:** take Hitmonlee; leave to Saffron City (40,13) and return, where the
emptied ball must already be gone and the other must still answer (#240's QoL); take Hitmonchan;
then two more round trips, pressing A at each emptied ball's tile. **Approach:** each ball from the
tile below it, (5,4) and (7,4), never from (6,3) or (6,4). Both ball scripts run
`applymovement LOCALID_KARATE_MASTER, Common_Movement_WalkInPlaceFasterUp`, which turns the Karate
Master at (6,5) from FACE_DOWN to facing up, and his sight of 2 then covers his own column at (6,4)
and (6,3); a first run taking the gift from (6,3) was challenged the moment the gift ended, which
is real behaviour for a player who has not beaten him and not what this measures. A map reload puts
him back to FACE_DOWN. **Oracle:** a census of HITMONLEE and HITMONCHAN across the party and all 14
PC boxes must read one each throughout, no ball object may stand on (5,3) or (7,3) once emptied
(`objdump`), no offer line may print again, and control must come back each time. Setup is a
coordinate warp only; every A, each YES and the nickname answers are real input. Measured
**36/36**; no defect found. **Discrimination:** not measured against a tamper build. The check that
would go red is the census: drop `removeobject VAR_LAST_TALKED` from the two receive branches and
nothing writes the hide flag, so every re-entry re-offers both balls and the census climbs 1, 2, 3.

### `DowsingMachineNameAgreement.lua`

Stress pass 16, lane `itemfinder`: the buried-item detector answers to one name. `ITEM_ITEMFINDER`
is only an alias for `ITEM_DOWSING_MACHINE` (`include/constants/items.h`, "Pre-Gen IV name") and
`src/data/items.h` names that item "Dowsing Machine", so the Bag, the obtain message and every
`bufferitemname` said Dowsing Machine while the hand-written text said ITEMFINDER. The suite plays
the whole chain: Pokédex Flags All, then Route 11 East Entrance 2F, where the aide is talked to with
real input, the Yes/No answered YES and the item taken through the real `giveitem`; then Two Island
Cape Brink, where the item the player just received is registered on Select and used standing on the
Rare Candy hidden item (the "shaking wildly" branch) and one tile west of it (the "responding"
branch). **Oracle:** every message, read out of `gStringVar4` where the game expands it, names the
item the way the Bag does, no message in the chain says ITEMFINDER, control returns and the field
stays walkable. **Discrimination:** unfixed 13/19 (the aide's lecture, the shaking message and the
responding message all read ITEMFINDER while the same scene's obtain message read Dowsing Machine),
fixed 19/19.

### `MartNpcItemNamesMatchTheBag.lua`

Stress pass 16, lane `itemfinder`: the shoppers in the marts must call the items on the shelf what
the Bag calls them. The expansion modernised several item names that the hand-written chatter still
spells the Gen III way: the Bag sells "X Defense", "X Sp. Atk" and "Paralyze Heal" while the
shoppers asked for X DEFEND, X SPECIAL and PARLYZ HEAL. The same lines name ANTIDOTE, ESCAPE ROPE
and X ATTACK correctly, so the odd ones out are stale, not a style. Four shoppers are warped to and
talked to with real input, two in Hoenn and two in Kanto: Mauville Mart's expert, Verdanturf Mart's
boy, Lavender Mart's shopper and Rustboro Mart's Pokefan. The Pokefan wanders a tile up and down,
so the suite waits for her to stand on her own tile before turning toward her (`F.face` holds the
key long enough to step onto an empty tile, which would leave the player facing the shelf behind
her). **Oracle:** each line, read out of `gStringVar4`, names the item the way `src/data/items.h`
names it, and none of the four says X DEFEND, X SPECIAL or PARLYZ. **Discrimination:** unfixed
17/27, fixed 27/27.

### `QuestTextNamesTheBagKeyItem.lua`

Stress pass 16, lane `itemnames`: hand-written quest text must name a key item the way the Bag names
it. `ITEM_DEVON_GOODS` and `ITEM_OAKS_PARCEL` are only aliases (`include/constants/items.h`,
"Pre-Gen VI name" and "Pre-Gen IV name") for `ITEM_DEVON_PARTS` and `ITEM_PARCEL`, which
`src/data/items.h` names "Devon Parts" and "Parcel". Everywhere the game builds the name itself (the
Bag, the `putitemaway` box, `Common_EventScript_PlayerHandedOverTheItem`) it says Devon Parts or
Parcel, while the script text said DEVON GOODS and OAK'S PARCEL. Three more places in Johto run an item's
name together where every other mention spaces it: MR. POKéMON offers an EXP.SHARE for the Red
Scale (one of eleven mentions), the Radio Tower quiz's third question calls the ball Kurt makes a
POKéBALL (one of twenty-seven), and the S.S. Aqua crossing writes S.S.TICKET on the Johto side
where Kanto's half of the same crossing writes S.S. TICKET. Six scenes are played with real input: Stern's Shipyard, where
DOCK's line is gated on `checkitem ITEM_DEVON_PARTS` and then asks "Are they ...?"; the Viridian
Mart's real on-frame parcel scene, whose hand-over message and `putitemaway` message land in
consecutive boxes; Oak's lab delivery scene; MR. POKéMON's trade offer; and the Radio Tower quiz,
answered YES twice to reach question 3; and the Olivine port
sailor, who turns an empty-handed player away and names the ticket twice in one box. **Oracle:** not a
hardcoded name. The suite asks the game for each item's name with a real `bufferitemname`, the same
`CopyItemName` the Bag draws from, and requires every message it reads out of `gStringVar4` to spell
the item that way and never the legacy way. **Discrimination:** unfixed 28/39 (the Mart printed
"received OAK'S PARCEL" and then "put away the Parcel" one box later), fixed 39/39.

### `FrontierWhiteoutAdvice.lua`

Stress pass 16, lane `frontier2`. Walking into `BattleFrontier_PokemonCenter_1F` runs its
`ON_TRANSITION` `setrespawn`, so from then on every whiteout lands there.
`Task_RushInjuredPokemonToCenter` (`src/field_screen_effect.c`) picked the heal script with
`GetCurrentRegion()`, the region of the map underfoot, and every Battle Frontier map is
`MAPSEC_BATTLE_FRONTIER`, which reads as Hoenn. A Kanto or Johto campaign player was therefore
asked Hoenn's question: `EventScript_AfterWhiteOutHeal` keys the beginner "you should buy some
POTIONS" page on `FLAG_DEFEATED_RUSTBORO_GYM`, a flag neither campaign can ever set, so both were
given the beginner advice at every Frontier whiteout for the rest of the game. The same chain names
the mentor (PROF. OAK / ELM / BIRCH) for a whiteout that ends at the player's own house. The fix
reads `GetActiveRegion()`, as #1069, #1088 and #1105 did for the same class.

Each case crosses into its region through the hub attendant with real input (talk, YES), which is
what sets the campaign, sets that region's first-gym flag and clears the other two, rides the hub's
Frontier attendant to the reception gate, steps into the Frontier Pokemon Center so its
`setrespawn` is live, warps back outside to `BattleFrontier_OutsideEast` and loses a battle there.
The whiteout must land back in the Pokemon Center, keep the campaign, hand back control on a
walkable field, and print no beginner page. Hoenn is the control that passes either way.
Pages are read out of `gStringVar4`, where `ShowFieldMessage` expands a field msgbox before
printing it. **Discrimination:** unfixed **55/57** (Kanto and Johto both given the POTIONS page),
fixed **57/57**. `PW_CASE_NAME` (or `--case-name`) `FrontierWhiteoutAdviceKanto` / `...Johto` /
`...Hoenn` runs one campaign. About 17,000 frames for all three.

### `FrontierBrainSymbolAward.lua`

Stress pass 16, lane `frontier2`. No suite had ever fought a Frontier Brain outside the Battle Pike
(`PikeChallengeStress` reaches Lucy), so `sFrontierBrainsMons`, `GetFrontierBrainMonSpecies`, the
Brain's slot in `InitDomeTrainers`, the symbol-award scripts and `GiveBattlePoints`' Brain bonus had
no runtime coverage at all. Two facilities are played to their Brain.

Each case seeds the facility's own Lv. 50 singles win streak with its `winStreakActiveFlags` bit
(without the bit the challenge's init zeroes the streak) and `FLAG_SYS_FRONTIER_PASS`: the state a
player arrives with, reached faster. It then plays a whole Lv. 50 singles challenge with real input
on the shared `frontier_facility` driver, and meets the Brain the way the game schedules it. Both
cases assert the Brain was the expected battle, that every Pokemon it sent out was one of its own,
that the silver symbol was awarded and the gold one was not, and the driver's own ending: the party
byte-identical, the frontier status cleared and the follower back.

- `dome_brain`: `gFrontierBrainInfo[DOME].streakAppearances[0]` is 4 and a Dome tourney adds 1 to
  the streak, so `domeWinStreaks[SINGLES][LV_50] = 4` puts Tucker in the bracket. He fields two of
  Swampert, Salamence and Charizard (a Dome round is 2 on 2). The win awards the Tactics Symbol, 13
  Battle Points (the tier-5 Dome award of 3 plus the Brain's 10) and a streak of 5.
- `palace_brain`: the Palace's is 21 with a +1 adjustment for the battle not yet counted, so
  `palaceWinStreaks[SINGLES][LV_50] = 14` plus the challenge's first six wins puts Spenser in battle
  7, with all three of Crobat, Slaking and Lapras. The win awards the Spirits Symbol, 15 Battle
  Points (the tier-3 Palace award of 5 plus 10) and a streak of 21.

After the Dome win, with that real streak on the books, the player is walked to the Ranking Hall's
Dome records board (the bg event at (8,7), read from (8,8) facing Up) for both of its pages, and the
Frontier Pass is opened from the Start menu; both must hand the field back with no crash screen.
Measured **35/35**; no defect found. About 43 seconds.

The driver gained three optional per-case hooks for it: `pre(F, S, tag)` (setup that must land
before the lobby warp), `after(F, S, tag)` (play once the challenge has ended), and `streakAfter` /
`bp` overrides of the facility's defaults.

### `FrontierHofPcRegion.lua`

Stress pass 16, lane `frontier2`. One cartridge holds two Hall of Fame viewers over one saved
record: FireRed's `CB2_InitHofPC` and Emerald's `CB2_DoHallOfFamePC`. `AccessHallOfFamePC`
(`src/hof_pc.c`) picked between them by `GetCurrentRegion()`, the region of the map underfoot, so a
Kanto champion who opened the PC in the Battle Frontier's Pokemon Center got Emerald's Hall of Fame:
every Frontier map is `MAPSEC_BATTLE_FRONTIER`, which reads as Hoenn. The record is the same
`gHoFSaveBuffer` either way, so nothing is lost, but the screen is the wrong game's. #1087 (save
window), #1089 (PC owner) and #1090 (Trainer Card page) settled that what belongs to the player
follows `GetActiveRegion()`.

Each case crosses into its region through the hub attendant with real input (talk, YES), which is
what sets the campaign, sets that campaign's own league champion flag and `FLAG_SYS_GAME_CLEAR`
(the PC lists HALL OF FAME only for a champion, and the hub's Frontier attendant only travels for
one), rides the hub's Frontier attendant to the reception gate, and opens the Frontier Pokemon
Center's PC at (10,2) with real input: A at the PC, the cursor moved down to HALL OF FAME, A again.
The viewer that comes up is read from the main callback, and A must hand the field back through the
PC menu with the field walkable. The `kanto` case then does the same at the Viridian City PC, the
same campaign on its own map, which must show FireRed's viewer: that is what makes the Frontier the
odd one out rather than the campaign. Johto and Hoenn are controls that pass either way, since both
use Emerald's viewer at home.

Each case also opens the TOWN MAP at the Frontier on SELECT, which no suite had. The island is
Hoenn's, so Hoenn's map is the right one for every campaign (`GetRegionMapType` reads the map's own
section), and the player must be placed on `MAPSEC_BATTLE_FRONTIER` with their icon drawn; the
screenshot shows the HOENN title over it. No defect there.

A fresh save has no Hall of Fame record, so each viewer reports its own game's "data is corrupted"
page. That is the harness, not a defect: the viewer is chosen before either of them reads the
record, and the two pages are drawn by different games, which the screenshots show (FireRed's blue,
Emerald's green). Measured **83/84 against the unfixed ROM** (only the Kanto Frontier assertion
fails) and **84/84 with the fix**. About 6 seconds, 13,540 frames.

### `HofPcTopBarPalette.lua`

Stress pass 16, lane `regionsweep`. `HofPCTopBar_AddWindow` (`src/menu.c`) builds the strip across
the top of the Hall of Fame PC and loads its palette, choosing between FireRed's text-window
palette and Emerald's `graphics/interface/hof_pc_topbar.pal`. It chose with `GetCurrentRegion()`,
the region of the map underfoot, while the viewer above it is chosen by `GetActiveRegion()`
(`src/hof_pc.c`, #1111). The two disagree on every map whose section is region-agnostic, and all of
`MAPSEC_BATTLE_FRONTIER` is: a Kanto champion got FireRed's Hall of Fame PC with Emerald's green
bar over it instead of the blue one the same screen has in Kanto.

The check carries no palette constants. The run crosses into Kanto through the hub attendant with
real input, sets the Kanto champion flag and `FLAG_SYS_GAME_CLEAR` so the PC lists HALL OF FAME at
all, rides the hub's Frontier attendant, and opens the **same** viewer twice with real input (A at
the PC, the cursor down to HALL OF FAME, A again): once at the Battle Frontier Pokemon Center's PC
and once at Viridian City's. Both must report `CB2_InitHofPC`, and the sixteen colours of the bar's
palette slot, read from `gPlttBufferUnfaded` so a fade in flight cannot change the answer, must
match. The map underfoot is the only thing that differs between the two reads. A Johto or Hoenn
campaign uses Emerald's viewer at home and at the Frontier alike, which is the other branch of the
same two-way choice.

Stress pass 17 added that Johto arm, case `HofPcTopBarPaletteJohto`. Pass 16 had dropped it because
New Bark Town has no Pokemon Center to compare the Frontier's PC against; Cherrygrove City's is the
first one a Johto player ever uses, and both stops must report `CB2_DoHallOfFamePC` with the same
sixteen bar colours. The arm is not a formality: nothing else in the battery has ever opened the
Hall of Fame PC on a Johto campaign at the Frontier, and if the bar were ever rekeyed on the map
again it is the arm that would stay green while Kanto's went red, or the other way round.
The sweep's case, `HofPcTopBarPalette`, plays both arms in one boot, which is why each arm gives
itself a Pokemon before crossing; a case name of `HofPcTopBarPaletteKanto` or
`HofPcTopBarPaletteJohto` narrows a manual run to one arm. One row per suite is the inventory's
rule, which `TestCaseInventory.py` enforces.

A fresh save has no record, so the viewer reports its own "data is corrupted" page. That is the
harness, not a defect: the bar is drawn before the viewer reads the record.

Measured **29/30 against the unfixed ROM** (colour 15, the bar's own fill, is `2E20` at the
Frontier and `71C2` at Viridian) and **30/30 with the fix**. With pass 17's arms,
`HofPcTopBarPaletteKanto` is **31/31** in 9,183 frames and `HofPcTopBarPaletteJohto` **31/31** in
9,115 frames, about 6 seconds each, and the sweep's own case, both arms in one boot, is **59/59** in
11,433 frames.

### `CatchOddsBadgeBankByMap.lua`

Stress pass 16, lane `regionsweep`. `ComputeCaptureOdds` (`src/battle_script_commands.c`) counts the
player's badges for the Gen 9 missing-badge catch malus with `HasCurrentRegionBadge`, which read
the region of the MAP from `gMapHeader.regionMapSectionId`. Obedience and the EV caps in the same
battle used `HasActiveRegionBadge`, the campaign's own bank, exactly because a battle's badge count
is the player's and not the ground's (`src/event_data.c`). The two disagree wherever a map's section
is region-agnostic, and `MAPSEC_ARTISAN_CAVE` is one: Artisan Cave is two warps off the Battle
Frontier, which the hub's Frontier attendant reaches from any campaign, so a Kanto champion with all
eight Kanto badges is counted there as having none.

Shake tallies are far too noisy to settle that, so the check carries no statistics. A NET BALL at a
full-health wild MAGIKARP is worth 255 * 350 / 300 = 297 odds, and anything over 254 is handed
straight to `FinalizeCapture`: with the campaign's badges counted, every throw catches, with no RNG
in it at all. The malus costs a fifth of the odds per badge tier the wild Pokemon out-levels, and at
Lv. 70 that is all eight tiers, 297 down to 48, which catches about one throw in five. So the
measurement is only "did every throw catch it".

Three rows, one campaign, one Ball, one wild Pokemon. **viridian** is Viridian City, a Kanto map
section where both banks agree: it is the control for the odds themselves and can only pass if the
Ball, the species, the level and the CATCH RATE option are all what the suite believes.
**artisan** is Artisan Cave with the same campaign and the same eight badges, and must catch every
throw too. **nobadge** is Viridian City again with the Kanto badges cleared, so the malus is owed on
any reading of the rules, and that row must NOT catch every throw: it is what proves the malus is
visible to the suite at all, rather than the first two rows passing because nothing in this build
applies it. The Kanto badges live in SaveBlock3's bank, out of the debug flag editor's reach, and
the campaign is set by crossing the hub gate with real input. Every throw is real input: BAG on the
action menu, Right to the Ball pocket, the Ball, USE. The party is filled before the first throw so
every catch takes the same sent-to-the-BOX path, and the wild Pokemon's moves become Splash on its
first turn so its HP never moves. Critical capture cannot touch the first two rows, since over 254
odds the capture is finalized before the shake loop is reached.

Stress pass 17 split the suite into two arms and added Johto's, the other campaign that reads as
Hoenn at the Frontier and that nothing had ever thrown a Ball on. `CatchOddsBadgeBankByMapJohto`
crosses the Johto gate instead, keeps its badges in the Johto bank, and uses Cherrygrove City, the
first Pokemon Center a Johto player sees, as its home row. It also adds the mid-campaign pair the
full-badge rows cannot see: **mid_artisan** gives the player FOUR Johto badges and a Lv. 45
MAGIKARP in Artisan Cave, which `sBadgeLevel[4] = 45` leaves entirely unmalused, so every throw must
catch, while the Hoenn bank's zero owes four tiers and drops 297 odds to 120. **mid_nobadge** is the
same map and level with the Johto badges cleared and must not catch every throw. That pair tells the
campaign's own count from a zero rather than merely "some badges" from "none", and it throws
eighteen Balls rather than ten because a half-and-half row is the closest call in the suite; ten
would run all-caught about once in a thousand, eighteen about once in three hundred thousand.
`PW_CO_MID_THROWS` sets that row's count.

`PW_CO_THROWS` sets the throws per row (default 10, already one chance in ten million of a malused
row catching them all). The sweep's case, `CatchOddsBadgeBankByMap`, plays both arms in one boot,
crossing back through the hub crest between them; `CatchOddsBadgeBankByMapKanto` or
`CatchOddsBadgeBankByMapJohto` narrows a manual run to one arm. Crossing in that order leaves the
Kanto bank cleared by Kanto's own zero-badge row, so the Johto arm's mid-campaign pair is read
against a Kanto count of zero as well as Hoenn's.

Measured **34/35 against the unfixed ROM** (Viridian City 10 of 10 caught, Artisan Cave 3 of 10,
the zero-badge control 1 of 10) and **35/35 with the fix** (Artisan Cave 10 of 10, the control 2 of
10). About 20 seconds, 50,654 frames. Run alone the Kanto arm is **35/35** in 50,780 frames and the
Johto arm **53/53** in 91,533 frames, about 50 seconds: Cherrygrove City 10 of 10, Artisan Cave 10
of 10, the zero-badge control 4 of 10, mid_artisan 10 of 10 and mid_nobadge 11 of 18. The sweep's
own case, both arms in one boot, is **86/86** in 135,974 frames, about 5 minutes.

### `JohtoFrontierPassCardAndHatch.lua`

Stress pass 17, lane `johtohub`. Pass 16 closed its list of `GetCurrentRegion()` callers with a
Kanto player; this case is the Johto one, and it starts from a configuration none of the earlier
Frontier suites were ever in. The hub's Frontier attendant asks
`RegionHub_ScrIsAnyRegionChampion`, `IsNRegionChampion(1)`, so one league is enough, but every pass
15 and 16 suite that reached the Frontier set `FLAG_HOENN_CHAMPION` to get past it. This case leaves
that flag clear and proves it stays clear, so the Johto clear alone opens the gate and nothing
downstream can be reading Hoenn's.

Three readings on those maps had been played by nobody. **The Trainer Card**: the first Frontier
visit hands over the FRONTIER PASS, and the Start menu's TRAINER icon then opens the pass rather
than the card (`src/unbound_start_menu.c`, as in vanilla Emerald), which is why
`HubCampaignRegionText` skips the card at the Frontier. The card is still reachable, behind the
pass's own CARD area, and it opens on `CardPageForRegion(GetActiveRegion())`
(`src/trainer_card.c`). The case reads the card in Cherrygrove City first, as the control, then
drives the pass's cursor to CARD and compares the badge cells the two draw. The pass's cursor is a
free sprite, not a row list: `Task_HandleFrontierPassInput` moves it two pixels per held frame and
only reads A on a frame the D-pad did not move it, and on a Frontier map it starts at (176, 48) in
the MAP area, so 28 held frames of Down put it in the middle of CARD. **A key item refused**: the
ESCAPE ROPE on SELECT reaches `GetCannotUseItemAdviceText` down a different gate from the rod pass
16 played, and must give ELM's line on Frontier ground; the MACH BIKE is the third gate into the
same text (`Overworld_IsBikingAllowed`), taken in the reception gate, which sets `allow_cycling`
false. Between the three callers and `PyramidBagRefusalAdvice`'s Johto arm, every refusal path the
lane names is now played by a Johto player on Hoenn-sectioned ground. **An Egg hatched off every region**:
`AddHatchedMonToParty` rebuilds the hatchling with `CreateMonWithIVs`, which stamps the met location
from the map underfoot.

The player also WALKS out of the reception gate's north door on to Battle Frontier Outside West
before reading anything, swinging round column 3 past the tile Scott stands on, so the readouts are
taken on outdoor Frontier ground and not only in the gate the attendant drops the player in. The
door tile is the warp back inside, so the case steps three tiles clear of it first; `ensureFree`
alone would step off the tile and back on to it and land the run back in the gate.

The met location is read out of the Pokemon rather than off the screen: the four 12-byte substructs
start at +32, are XORed with `personality ^ otId` and ordered by `personality % 24`, and
`metLocation` is byte 1 of substruct 3. A hatchling's met level is 0, and the case requires that
before it trusts the met location, which is the control that the decode landed on the met bytes and
not on plausible garbage. `GetMonData` decrypts a box in place for the length of the call, so the
read is resampled until the met level reads 0.

Artisan Cave is section 198 and records 198. The Ice Path is section **254**, and records **192**,
`MAPSEC_SPECIAL_AREA`. That is not a defect in this suite's reading but a documented cost: map
sections run past 255 in the three-region merge, a met location is a raw `u8` in `BoxPokemon` and
0xFD upwards are the special encounters, so `CreateBoxMon` stores `MAPSEC_SPECIAL_AREA` for any
section it cannot hold (`include/gametypes.h`, `src/pokemon.c:1012`). Thirteen late Johto sections
are over that line (Route 46, Ice Path, Dragon's Den, Dark Cave, SS Aqua, Safari Zone Gate, Mt.
Silver, Routes 26 to 28, Tohjo Falls, Johto Victory Road, Johto Indigo Plateau), so a Pokemon met in
any of them says SPECIAL AREA on its summary. The row pins that where it can be seen: if the field
is ever widened or the sections renumbered, this is the check that will ask to be rewritten.
Refs #1120, which records the thirteen and the runtime proof; no fix is proposed there, because
every one of them reaches data already written into saves.

Found no defect: **64/64** in 12,942 frames, about 17 seconds.

### `FrontierEscapeAttempts.lua`

Stress pass 16, lane `frontier2`. Every Frontier map sets `allow_escaping` false and is
`MAP_TYPE_INDOOR`, so the Escape Rope, Fly and Teleport all refuse there, and the HUB PASS, this
hack's one-way warp to the World Transit hub, refuses whenever `frontier.challengeStatus` is set or
the player is inside the Pyramid or the Pike (`CannotUseHubReturnHere`, `src/item_use.c`). A raw
`SetWarpDestination` + `DoWarp` out of a live challenge would leave the streak, the stored party and
the challenge status behind it. None of that had runtime coverage inside a facility:
`TravelSaveContinue` and `ArtisanCaveDeparture` play the escape items on the Frontier's OUTDOOR
maps, where Fly, Teleport and the Hub Pass are all meant to work.

`lobby` is the Battle Dome lobby with no challenge open: the Escape Rope used from the Bag must
refuse, stay in the bag and give the field back, Teleport from the party menu must refuse, and the
HUB PASS on SELECT must still offer its confirm and land the player on the hub, since nothing is
running. `pyramid` carries an Escape Rope and the HUB PASS into the Pyramid lobby, takes the real
Lv. 50 challenge at the attendant with real input and, on the first floor, finds BAG opening the
pyramid bag instead of the player's (so the carried rope is on no shelf they can reach and is still
there untouched afterwards), Teleport refusing, and SELECT with the HUB PASS registered doing
nothing at all: `UseRegisteredKeyItemOnField` turns the registered item off outright inside the
Pyramid and the Pike, before `CannotUseHubReturnHere` is ever asked. The challenge, its three
Pokemon and the status must come through all of it unchanged.

`lost` is the other way out, and the only involuntary one: a Dome challenge taken with real input
and lost for real. The case builds its own team of three Lv. 5 Pokemon that know only Splash and
sends them against the Dome's Lv. 50 field, so the opponents knock them out in a turn or two.
Nothing writes the outcome and no HP is touched: the loss is the game's. A fainted party inside a
facility must not white out. The challenge must end in the Dome's own lobby, not at the Pokemon
Center, with the whole team back and healed, the challenge closed and the field walkable. Nothing
had ever lost a Frontier challenge in a suite. Teleport is no good for this, which is why the case
rebuilds the party: its modern behaviour switches the user out instead of letting it be knocked
out, so a Teleport-only team sits in the replacement picker forever.

There is no Dome case for the escape items: its rounds run from the lobby into each battle under
one script, and the player never gets the field back in the corridor or the pre-battle room (which
holds them at `sLockFieldControls = 1` until the next battle), so no escape can be attempted there.
That was measured, not assumed.

It found no defect: **54/54** in about 28,500 frames. `PW_CASE=<lobby|lost|pyramid>` runs one case.

### `ViridianGymSpinMaze.lua`

Stress pass 16, lane `puzzles2`: Viridian Gym's spin-panel floor. All twelve panels are ridden from
their own entry tile and each must stop the player on the tile the floor's layout says, which needs
a ride-aware planner: half the floor can only be reached by riding, so a plain four-neighbour walk
strands the player. Mashed rides must hand control back on a walkable tile, a save and Continue in
the middle of the maze must restore the same tile and leave the floor still spinning, and the maze
must stay walkable from the door to the leader. Giovanni awards the Earth Badge and TM26, leaves on
the second talk, and the tile he stood on then holds the Macho Brace as an Itemfinder-only underfoot
item. `--env PW_SPIN_SEED=<n>`, `--env PW_SPIN_ONLY=<scenario>`. Measured **68/68** on `bb98186946`;

### `VictoryRoadFloorSwitches.lua`

Stress pass 16, lane `puzzles2`: the Strength puzzles of all three Victory Roads, played with real
pushes rather than staged state. Kanto 1F and 2F are solved end to end, nineteen and six plus
nineteen pushes, and each floor switch must open its rock barrier, record `VAR_MAP_SCENE_...` as
100 and hand control back; after leaving and returning the var and the opened barrier must survive
and the barrier tiles must be walkable, while the boulder returns to its own tile, because
`copyobjectxytoperm` only lasts until `LoadObjEventTemplatesFromHeader` runs again. 2F's second
boulder is pushed from the tile the 3F hole drops the player onto, which the suite reaches by that
same stair. 3F plays the guard instead of the haul: its coord event is armed on var value 99, which
the floor never writes, so walking onto the switch, twice, must open nothing. Hoenn's and Johto's
Victory Road B1F have Strength boulders and no buttons, so a push there must move the boulder one
tile, leave the player clear of it, and be undone by a reload. A save and Continue beside a pressed
switch, and a seeded mash held over every push, close the suite.

The walker plans off the live map grid and reads metatile behaviour the way `src/fieldmap.c` does,
so it refuses ladders and holes, crosses an arrow warp only sideways, and jumps a straight ledge as
the two-tile move it is. Strength is set again before every push because leaving a map clears
`FLAG_SYS_USE_STRENGTH`. A walking wild Pokemon that parks in a one-tile corridor is waited out and
then fought, which is what a player would do. `--env PW_VRS_SEED=<n>`, `--env PW_VRS_ONLY=<scenario>`.
Measured **62/62** on `bb98186946`; seeds 7 and 23 also passed. No defect found.

### `GymLeaderLossRecovery.lua`

Stress pass 16, lane `puzzles2`: losing to a gym leader, in all three regions. A loss is the one
gym outcome a player does not plan for, and three region-local tables have to agree about it: the
money taken is counted from the active region's badges (`HasActiveRegionBadge`, used by
`Cmd_getmoneyreward`), the recovery cutscene picks a script per region, and the respawn comes from
that region's own heal location. Roxanne, Falkner and Brock are each walked up to and lost to on
purpose, with the player's lead held at one point and the leader's Pokemon held at full so the
outcome is never in doubt. Each loss must take exactly `sWhiteOutBadgeMoney[regional badges]`
times the highest party level, wake the player on the respawn tile inside that city's own Pokemon
Center with a healed party and control back, leave the badge unawarded and the gym unmarked, and
leave the leader standing and ready to be challenged again. A cross-region case gives the player
all eight Hoenn badges and then loses in Pewter: the beginner's rate must still apply, because the
Kanto bank is empty. A seeded mash runs through the Hoenn whiteout, where a player hammers A.
`--env PW_GLL_SEED=<n>`, `--env PW_GLL_ONLY=<scenario>`. Measured **65/65** on `bb98186946`; seeds
1 and 9 also passed. No defect found.

### `GoldenrodSwitchRoomShutters.lua`

Stress pass 16, lane `puzzles2`: the Goldenrod Underground switch room, the Johto port of Crystal's
Goldenrod Underground Switch Room Entrances. Six shutters separate the panel corridor, the three
middle chambers and the bottom corridor that holds the exit warp, and three wall panels toggle
them in a pattern where only the order 3 -> 2 -> 1 opens a route out.

A shut shutter here is not sealed by the collision bit: its middle column has collision 0 on every
row, and the map's scripts pass `FALSE` to every `setmetatile`. What seals it is the metatile
behaviour, read the way `IsMetatileDirectionallyImpassable` reads it: the shutter's upper row is
`MB_IMPASSABLE_NORTH` and its lower row is `MB_IMPASSABLE_SOUTH`, so both edges of the opening are
wall. Both ways out of the room are arrow warps rather than stairs, so they fire only while the
player stands on the tile and holds the arrow's direction. Reading collision alone says the room is
wide open and that neither exit works, so every reachability answer in this suite goes through the
engine's own rule instead.

The scenarios walk in and try to leave the panel corridor untouched, press a panel twice to open a
shutter and shut it again, solve 3 -> 2 -> 1 and walk the opened route out through the exit warp,
leave mid-puzzle by the entrance arrow warp and come back, save and Continue on a solved room, and
mash every button but the soft-reset chord in front of a shut shutter. Each one ends by checking
that every shutter still does what it is drawn as. `--env PW_GSR_SEED=<n>`,
`--env PW_GSR_ONLY=<scenario>`. Measured **120/120** on `bb98186946`; seeds 1 and 7 both passed.
No defect found.

### `CianwoodGymBoulders.lua`

Stress pass 16, lane `puzzles2`: Chuck's gym, the Johto port of Crystal's Cianwood Gym. The gym is
a grid of walls whose gaps all sit in one column, with three pushable boulders parked in that
column, and the only way into Chuck's room is the one-tile gap at (10,3). Nothing had ever pushed
one of these boulders. From the door only the right-hand half of the gym is reachable, so the
three pushes have a forced order, and four of Chuck's students have line of sight along the
corridors the boulders travel, so the walk across the gym starts battles that the suite wins
outright and carries on.

`clear` plays the three-push solution and then fights Chuck, so the puzzle is checked by the badge
it leads to. `jam` plays the losing line a real player can walk into, shoving a boulder north into
the gap at (10,3) where it plugs the only way to Chuck and cannot be pushed further: the player
must keep control, must still be able to walk out by the gym door (a south arrow warp, held rather
than stepped through), and the boulders must be back on their own tiles on re-entry, which is what
the map reload does. `continuesave` pushes once, saves, soft resets and Continues: the pushed
boulder is still where it was pushed, because object events are part of the save
(`SaveObjectEvents`, src/load_save.c), and only a map reload puts it back. `mash` hammers every
button but the soft-reset chord during each push. `--env PW_CGB_SEED=<n>`,
`--env PW_CGB_ONLY=<scenario>`. Measured **36/36** on `bb98186946`; seeds 1 and 11 both passed.
No defect found.

### `SeafoamBoulderDrops.lua`

Stress pass 16, lane `puzzles2`: the Seafoam Islands boulder drops, pushed with the D-pad instead
of written into the save. A boulder shoved onto a hole tile is removed and clears the hide flag
named in its own template's `trainerType` field, which is the flag of the boulder waiting on the
floor below (`HandleBoulderFallThroughHole`, src/field_control_avatar.c); two boulders in a
floor's water make that floor's `ON_TRANSITION` set the stopped-current flag and swap in the
`CURRENT_STOPPED` layout. `SeafoamCurrents.lua` already rides both currents, but it sets the hide
flags directly, so the pushes themselves had never been played.

They are not simple. On B3F the boulder that reveals B4F's second one sits at (12,16) behind a wall
at (11,16), inside a pocket that can only be entered after the decoy boulder beside it is shoved
clear twice, so that floor takes nine pushes in a forced order. The order in `PLAN_B3F` was solved
against the floor's own collision and then played on the real ROM. Four wild Pokemon spawn in the
water the boulders cross, so the walker fights or routes around whatever is standing in a push
lane.

Every scenario walks Route 20 first, because the puzzle's reset lives on that map's
`ON_TRANSITION` and is what a player passes on the way in. `b4f` plays the nine-push B3F solution
and checks that the first drop reveals exactly one B4F boulder, that the second reveals the other,
that a B3F drop leaves B3F's own current alone, and that B4F then reports a stopped current and
loads the stopped-current layout. `b3f` pushes both B2F boulders into the B2F holes and checks the
same chain one floor up. `continuesave` drops a boulder, saves, soft resets and Continues: the
reveal and the missing boulder both survive, and control comes back on the same tile. `mash`
hammers every button but the soft-reset chord through each push. `--env PW_SBD_SEED=<n>`,
`--env PW_SBD_ONLY=<scenario>`. Measured **38/38** on `bb98186946`.

The suite discriminates: commenting out the `FlagClear` in `HandleBoulderFallThroughHole` and
rebuilding turns the `b4f` scenario into 13/17 with the two reveal checks and both stopped-current
checks failing (`hidden: true true`, `(3,1) mid 310 beh 52`); reverting it returns 17/17.
No defect found.

### `CrackedFloorFalls.lua`

Stress pass 16, lane `puzzles2`: every floor on the cracked-floor step callback, played. Six maps
carry `setstepcallback STEP_CB_CRACKED_FLOOR`: Granite Cave B1F, Mt Pyre 2F, Mirage Tower 2F and
3F, and Sky Pillar 2F and 4F, and two different mechanics hide behind them.

The cracked floors proper (`MB_CRACKED_FLOOR`) run through `CrackedFloorPerStepCallback`
(src/field_tasks.c). Stepping onto one below `PLAYER_SPEED_FASTEST` zeroes `VAR_ICE_STEP_COUNT`,
which is what the map's `ON_FRAME_TABLE` entry waits for, so the player falls on arrival; at full
Mach Bike speed the var is left alone and the floor crumbles three ticks later, behind the player,
into `MB_CRACKED_FLOOR_HOLE`, and stepping onto a hole takes the player at any speed. The fall is
`warphole MAP_UNDEFINED`, which keeps x and y and takes the map from `sFixedHoleWarp`, armed by
the map's own `ON_RESUME` script. Mt Pyre's single hole is the other mechanic, `MB_MT_PYRE_HOLE`
caught in `TryStartWarpEventScript`, which goes through a real warp event and lands where the map
file says.

Two things can break quietly here: a coordinate-preserving fall can land the player where the
floor below has no floor, and an unarmed hole warp makes
`SetWarpDestinationToFixedHoleWarp` fall back to `gLastUsedWarp`, throwing the player out of the
dungeon instead of down a floor. Every cracked tile on all six floors was checked offline against
the collision of the floor below; they all land on open ground. The one exception, Sky Pillar 2F's
crack at (0,8), lands on an impassable 1F tile, but those two layouts are byte-identical to
pokeemerald's and the player can walk straight off it, so it is vanilla behaviour and not
something this hack introduced.

`granite` walks onto a Granite Cave B1F crack and checks the landing, then comes back in to find
the floor whole again, because a crumbled floor lives in the map grid and not in the save.
`mtpyre` steps into Mt Pyre's hole and lands on 1F's warp. `mirage` plays the chain, 3F down to 2F
and then 2F down to 1F. `skypillar` is the Mach Bike crossing: three cracks at full speed without
falling, the floor crumbling into holes behind, then a step back onto a hole and down to 1F.
`continuesave` saves on the cracked floor, soft resets, Continues and then falls, which is the
scenario that needs `ON_RESUME` to have armed the hole warp again. `mash` hammers every button but
the soft-reset chord through a fall. Every landing is checked four ways: the right map, the right
coordinates, control back, and a tile the player can actually walk off.
`--env PW_CFF_SEED=<n>`, `--env PW_CFF_ONLY=<scenario>`. Measured **63/63** on `bb98186946`;
seeds 1 and 5 both passed.

The suite discriminates: forcing `SetWarpDestinationToFixedHoleWarp` down its `gLastUsedWarp`
branch, which is what an unarmed hole warp does, drops the run to 46/56, with the falls landing on
the region hub, on Petalburg and on Mt Pyre 1F instead of the floor below. No defect found.

### `MauvilleGymBeamSwitches.lua`

Stress pass 16, lane `puzzles2`: Wattson's gym, four floor switches and two complete barrier
layouts. Standing on a switch runs its coord event: the script refuses if
`VAR_MAUVILLE_GYM_STATE` already names that switch or the gym is beaten, otherwise it records the
switch and runs `MauvilleGymSetDefaultBarriers` and `MauvilleGymPressSwitch`
(src/field_specials.c), which walk the barrier block and swap every green and red beam between its
on and off metatile, impassable bit included. The press then toggles
`FLAG_MAUVILLE_GYM_BARRIERS_STATE`, and the map's `ON_LOAD` rebuilds the whole block from that
flag and the var on every entry. The barriers are therefore not in the save as tiles: they are
rebuilt from two numbers each time the map loads, which is the part that can break quietly.

The suite never trusts what the map file draws. It reads the live map grid, hashes the barrier
block's metatiles and impassable bits (with a second hash that leaves the four switch tiles out,
since the pressed switch is drawn differently from the raised ones), and asks the grid itself
whether Wattson is reachable from the door rather than assuming which layout opens the route.

`flip` checks that the route is shut on arrival, that the switch at (4,12) changes the beams and
opens it, that standing on the same switch twice is refused and moves nothing, and that the switch
at (3,9) puts the beams back and shuts the route. `rebuild` presses a switch and walks out through
the gym door, which is a south arrow warp: Mauville City's own `ON_TRANSITION` clears the flag and
zeroes the var, exactly as pokeemerald's does, so the puzzle resets by stepping outside and the
gym is rebuilt in its default state on the way back in, and the switch opens the route again
afterwards. `continuesave` presses a switch, saves, soft resets and Continues, where the rebuild
has to reproduce the pressed layout rather than the default one. `defeated` sets
`FLAG_DEFEATED_MAUVILLE_GYM` and re-enters: the puzzle is deactivated, the route is open and the
switches do nothing. `mash` hammers every button but the soft-reset chord while a switch is
pressed. `--env PW_MGB_SEED=<n>`, `--env PW_MGB_ONLY=<scenario>`. Measured **42/42** on
`bb98186946`; seeds 1 and 3 both passed.

The suite discriminates: making `MauvilleGymSetDefaultBarriers` return at once, so a press moves
the switch tiles but not the beams, drops the run to 38/42 with the beam hash unchanged across the
press and all three route checks failing. No defect found.

### `FortreeGymRotatingGates.lua`

Stress pass 16, lane `puzzles2`: Winona's gates, pushed for real. The gates are neither tiles nor
object events: they are eight sprites with arms, described by `sRotatingGate_FortreePuzzleConfig`
(src/rotating_gate.c), and their rotations live in four temporary vars. `VAR_TEMP_0` is read as a
byte array, one byte per gate, by `RotatingGate_GetGateOrientation`; the gym's `ON_TRANSITION`
runs the `RotatingGate_InitPuzzle` special, which writes each gate's configured orientation back
into that array, and its `ON_WARP_INTO_MAP_TABLE` entry rebuilds the sprites from it. Whether the
gates exist at all is two EWRAM statics, `sRotatingGate_PuzzleConfig` and
`sRotatingGate_PuzzleCount`, which this pass added to the symbol generator so a suite can read
them.

A step into a gate is not a normal collision: `CheckForRotatingGatePuzzleCollision` looks the step
up in the rotation tables and either rotates the gate and lets the step through or, when the
rotation itself is blocked, refuses the step. So a push both moves the player and changes the
puzzle, and the only record of the change is that byte array.

The suite therefore watches the array. A push has to move exactly one gate by exactly one quarter
turn and leave the other seven alone, every gate has to stay inside 0..3, a refused push has to
leave the player on the tile it started from, and the player has to keep control and stand on a
tile the map agrees is walkable. `rotate` walks a fixed line west along row 22 past the arms of
the (12,22) and (6,23) gates, asserting the whole array after every step. `reentry` turns gates,
walks out of the gym door and comes back: `ON_TRANSITION` puts every gate back where the config
has it. `continuesave` turns gates, saves, soft resets and Continues, and the rule there is the
opposite one: Continue runs the map's `ON_RESUME` and its warp-in table but not its
`ON_TRANSITION`, so the rotations the save holds are the ones that come back, the sprites are
rebuilt from the same bytes, the puzzle's own config and count are reloaded, and a push afterwards
still turns one gate. `soak` aims a gate-aware walk at Winona, remembering which (tile, direction)
pairs were refused and forgetting them whenever a push changes the gym's shape; it makes 61 real
pushes and refusals in a row and is not expected to solve the puzzle. `mash` hammers every button
but the soft-reset chord while a gate turns. `--env PW_FGG_SEED=<n>`, `--env PW_FGG_ONLY=<scenario>`.
Measured **495/495** on `bb98186946`; seeds 1 and 7 both passed.

The suite discriminates: making `RotatingGate_SetGateOrientation` return without writing, so the
gates animate but never actually turn, drops the run to 383/388 with all five
rotation-happened checks failing. No defect found. Solving the gym's puzzle end to end, to Winona,
is not automated.

## MahoganyPasswordDoor.lua

Covers the password door that guards Giovanni's room on Mahogany Hideout B3F. The door is drawn as
metatiles across a one-tile gap at x 12, and it is sealed by directional collision rather than by a
solid tile: `(12,11)` is `MB_IMPASSABLE_NORTH` and `(12,12)` is `MB_IMPASSABLE_SOUTH`, so collision
alone would call the gap open. `locked` stages the hideout with a fresh password counter and proves
the seal from the live grid, proves that a plain collision read would be fooled, proves that no
route exists to the floor beyond it, and proves that talking to it with no password does not open
it. `password` enters from the eastern warp, beats the grunt who holds the first half, walks the
western half of the floor for Eto's half, checks that each half is paid exactly once and that two
halves make a count of 2, goes up to B2F and back down because the door's block and the grunts'
block connect only through B2F, then opens the door, walks through it, and talks to it again to show
that an open door does nothing. A trainer refuses to battle a player with no Pokemon, so the debug
menu puts one in the party first. `reentry` leaves the floor through the stairs and comes back, and
the rule there is that `ON_LOAD` rebuilds an opened door from `FLAG_HIDE_ROCKETHIDEOUT3_GATE`.
`continuesave` saves past the open door, soft resets, Continues, and asserts the tile and the flag
come back together so the player is never sealed in. `mash` hammers every button but the soft-reset
chord at the sealed door. `--env PW_MPD_SEED=<n>`, `--env PW_MPD_ONLY=<scenario>`.
Measured **49/49** on `bb98186946`; seeds 1 and 7 both passed.

The suite discriminates: dropping the two gap tiles from the `ON_LOAD` rebuild, so the door redraws
itself closed over an opened gate, drops the run to 46/49 with the three door-persistence checks
failing. No defect found.

## EcruteakGymInvisibleFloor.lua

Covers Ecruteak Gym, where the floor is a grid of panels and nothing on screen separates a panel
that holds from one that does not. 592 of the layout's 816 tiles carry `MB_MT_PYRE_HOLE`, so the
behaviour by itself does not make a tile a hole: `TryStartWarpEventScript` only falls through
`MetatileBehavior_IsMtPyreHole` after `GetWarpEventAtMapPosition` has found a warp event on the
tile, which 102 passable hole tiles have and the rest do not. All 102 point at warp 1, the pad at
(10,43) just inside the door; four more warp events sit on impassable tiles and can never fire, and
the pad carries a warp event of its own that is harmless only because its tile is plain floor.
`floor` reads the live warp table out of `gMapHeader.events` against the live grid and asserts that
split, that the pad is neither a hole nor hole-behaviour (a pad that was either would be a fall with
no end), that the door is the only way out, and that a hole-free route still exists to all four
trainers and to Morty. `path` walks it: from the door to a talk tile beside Jeffrey, Martha, Ping
and Grace and then to Morty's face tile, 52 steps in all, asserting at every step that the player
landed on the planned tile and got control back. A step refused outright is replanned, because a
trainer standing on the planned tile only becomes visible once the camera spawns them; a step that
moves the player anywhere else is a fall and fails. Martha and Grace stand on the shortest line, so
the walk is aimed at their off-line talk tiles to prove the detour exists. `fall` steps into holes
in three different parts of the gym, including the far corner by Morty's room, and asserts each
lands on the pad, hands control back and lets the player walk away. `leave` walks in to Martha,
back out of the door into Ecruteak City and in again. `continuesave` saves beside a hole deep in the
gym, soft resets, Continues, and asserts the player neither arrives on the pad nor loses the hole.
`mash` hammers every button but the soft-reset chord through a fall, watching for the landing while
it runs because the mash holds directions and can walk off the pad again.
`--env PW_EGI_SEED=<n>`, `--env PW_EGI_ONLY=<scenario>`.
Measured **80/80** on `bb98186946`; seeds 1 and 5 both passed.

The suite discriminates: making `MetatileBehavior_IsMtPyreHole` return FALSE, so every hole in the
gym becomes ordinary floor and the puzzle is inert, drops the run to 71/80 with every fall check
failing. No defect found.

## MahoganyElectrodeGenerator.lua

Covers the Lake of Rage generator on Mahogany Hideout B2F. Three Electrode guard it at (11,9),
(11,12) and (11,15), each running a real wild battle and, on any outcome that is not RAN or
TELEPORTED, a `removeobject VAR_LAST_TALKED` and `addvar VAR_ELECTRODES_FAINTED, 1`; three more
Electrode sit on the machine at x=20 and share the same three hide flags, crossed, so beating a
guard clears one off the machine too. At three the floor's trigger at (14,16..18) runs Lance's
scene, which shuts the generator down, pins the counter at 4 and hands over HM Whirlpool.

The counter and the objects have to stay in step, because the trigger tests the counter for exactly
3 while the floor's `ON_LOAD` tests it for 4 or more. If a beaten Electrode could come back while
the counter kept its count, a player who left the floor and fought one again would push the counter
past 3 and the scene, and the HM with it, would be unreachable for good. It cannot:
`removeobject` goes through `RemoveObjectEventByLocalIdAndMap`, which sets the object's own hide
flag before despawning it, and those flags are cleared once, by Mahogany Town's own scene. `guards`
checks the floor as a player finds it. `fight` beats all three, leaving for B1F after the first and
saving and Continuing after the second, and checks each one counts once, stays gone with its machine
twin, and that three wins make exactly three. `trigger` walks onto the generator trigger with the
counter at three and asserts the scene runs, the counter pins at four, the story var moves on, every
tile of the machine becomes 0x303 and HM Whirlpool lands in the bag. `refight` saves mid-puzzle and
Continues to show a beaten Electrode does not come back. `mash` hammers every button but the
soft-reset chord through one Electrode battle and asserts the guard is gone exactly when it was
counted. Entry is always the B1F stairs at (3,21): of the floor's five warps only that one and
(28,20) are on the generator's side, the other three land in pockets reached from B3F.
`--env PW_MEG_SEED=<n>`, `--env PW_MEG_ONLY=<scenario>`.
Measured **51/51** on `bb98186946`; seeds 1 and 4 both passed.

The suite discriminates: dropping the `FlagSet` from `RemoveObjectEventByLocalIdAndMap`, so a
removed object comes back on the next entry, drops the run to 45/51 with every persistence check
failing. No defect found. It replaces `MahoganyGeneratorElectrodes.lua`, an earlier and thinner
suite of this same lane that played the same three battles without the machine twins, the HM, the
generator's own tiles or a tamper proof; keeping both would have run the puzzle twice in every
sweep.

## MahoganyMurkrowGate.lua

Covers the Murkrow gate on Mahogany Hideout B2F, the only way from the south half of the floor to
the generator. Unlike the B3F password door this gate is solid metatiles rather than directional
behaviour: shut, all six of (14..16, 19..20) are impassable, and `sealed` proves the seal is total
by trying all five of the floor's stairways in turn, with the scene triggers allowed, and finding
that none of them can reach the gate corridor. Opening it is not a door the player touches. With
`VAR_MAHOGANY_TOWN_STATE` at 11, stepping on any of the six trigger tiles south of the gate runs
`MahoganyHideout_B2F_Trigger_MurkrowGate`, which jumps the Murkrow at (15,22), rewrites the six
tiles, sets `FLAG_HIDE_ROCKETHIDEOUT2_GATE`, flies the Murkrow off and moves the story to 12.
`open` walks onto the westmost trigger and checks all of that, then walks north through the gate.
`reentry` goes down to B1F and comes back, which is what proves the floor's `ON_LOAD` rebuild: with
the gate flag set it replays the same six setmetatile calls. `continuesave` saves standing in the
gate corridor, soft resets and Continues; it is the weaker half of the pair, because the emulated
soft reset leaves EWRAM alone and the map buffer survives it, so what it really shows is that the
player is neither sealed in nor stranded. `mash` steps onto the trigger, waits for the scene to
take hold and then hammers every button but the soft-reset chord; it waits first on purpose,
because a Start press in the frame before the script starts swallows the trigger, which is the
player's own doing and not a defect.

The planner treats a scene trigger as wall only while the story state arms it, the six Murkrow
tiles at 11 and Ariana's three at 12, which is also the honest limit of the walk: the floor north of
row 18 can only be entered across Ariana's tiles, and her scene walks the player back south, so the
gate's own tile is as far as a gate test goes. `--env PW_MMG_SEED=<n>`, `--env PW_MMG_ONLY=<name>`.
Measured **48/48** on `bb98186946`; seeds 1 and 6 both passed.

The suite discriminates: dropping the `call_if_set FLAG_HIDE_ROCKETHIDEOUT2_GATE` from the floor's
`ON_LOAD`, so an opened gate is drawn shut again on the next entry, drops the run to 46/48 with both
re-entry checks failing. No defect found.

### `SafariEntryStepBudget.lua`

What each region's Safari Zone sells and how long it lasts, with the whole clock walked off for
real. Pass 16 left "the Johto Safari Zone gives the player Emerald's 500 steps" open; this suite is
the runtime half of settling it. Each zone is entered through its own counter script (the fee, the
balls and `EnterSafariMode`), and then the player shuttles along a free left/right lane until
`gSafariZoneStepCounter` reaches zero. Nothing is ever written to the counter: it is read after
every step, so the number is the game's own. The lane search walks too, and its steps are counted
in. Each zone checks the attendant taking ¥500, handing over 30 balls and starting the clock on
that region's own budget (Kanto 600, Johto 500, Hoenn 500); every real step costing exactly one
step; no script opening before the budget is spent; the clock hitting zero on the last step of the
budget and the times-up script taking the field there; and declining the pay-to-continue offer
landing the player in that region's own entrance with Safari mode off. `SafariStress` covers the
ways out and the refill `ExtendSafariZone` gives; the entry budget was not asserted anywhere.

The three numbers are each region's source: pokefirered `src/safari_zone.c` sets 600, pokeemerald
and pokemonHnS both set 500, and no Johto-facing line in this tree quotes a step count (the
"walked 500 steps" string belongs to Route 121's attendant and is used on that map alone). Measured
**41/41** on `bd1f8ea991` (ROM `91aca469`) in about 34 s, 1,600 real steps in all. It discriminates
on the number it pins: a build whose `EnterSafariMode` gives Johto 600 runs **34/36**, failing the
Johto budget and the Johto step cost on step 3. A zone whose walk stops early retires through the
start menu before the next one starts, so an abandoned session cannot carry Safari mode or
`FLAG_IN_JOHTO_SAFARI_ZONE` forward and turn one zone's failure into three. No defect found.
`--env PW_SESB_ONLY=<zone>` runs one zone (`kanto`, `johto`, `hoenn`).

### `KantoChampionTowerRounds.lua`

A whole Battle Tower Lv. 50 singles challenge played as a real League champion, on the shared
`champion_facility.lua` driver over `frontier_facility.lua`. No suite had reached the Battle Tower's
attendants before this one, so no challenge had ever been played there at all (`FrontierMidSave`
only seeds a paused one), and no suite had entered any facility as a champion: they all played the
Frontier on the fresh game's own campaign with no badges, no champion flag and `VAR_DIFFICULTY` at
NORMAL.

The champion state is reached by play, in `frontier_champion.lua`: the hub's attendant for the
campaign is talked to and answered YES, which is what sets `SaveBlock2.currentRegion` (and which
boxes the carried party, the INVARIANT at the head of `src/region_switch.c`, so the party is given
on the far side); that region's eight badges are set in its own flag bank and none in anyone else's;
then the league's Hall of Fame is entered and the whole induction runs to its soft reset, which
writes the record (`GAME_STAT_ENTERED_HOF`), sets the champion flag and `FLAG_SYS_GAME_CLEAR` and
turns `VAR_DIFFICULTY` to HARD. Continue resumes there and every case starts from that save. Badges
are debug setup because a gym run is not playable inside a suite; everything else is real input.

Each battle checks what that state could break: every battler on the field is level 50; the lead is
a traded Pokemon (the save's own trainer id is rewritten in RAM so the party reads as another
trainer's) above every obedience cap, and with no badge in the Hoenn bank it would disobey if the
bank were read from the map underfoot, so no disobedience line may be printed; the campaign, the
eight badges, the empty other banks, the champion flag and HARD difficulty hold through every
battle, the between-round menus and the award. The round must also move no money, the only other
battle path that counts the campaign's badges (`sWhiteOutBadgeMoney[count]` in `Cmd_getmoneyreward`,
`src/battle_script_commands.c`).

BAG is picked out of the FIGHT/BAG/POKeMON/RUN menu with real input and the refusal is read from
`gDisplayedStringBattle` ("Items can't be used now.", `BATTLE_TYPE_FRONTIER_NO_PYRAMID`); the cursor
is then put back on FIGHT, or every later A press re-opens the refusal and the challenge stalls.
Afterwards the suite reads the Ranking Hall's Battle Tower records board, the Frontier Pokemon
Center's storage PC and the Frontier Pass from the Start menu. The PC is the region read taken
where it matters: the Battle Frontier is a Hoenn map section, and `GetPcCreator` follows the
campaign, so the box must be BILL's for a Kanto or Johto champion and LANETTE's for a Hoenn one.

`--env PW_REGION=kanto|johto|hoenn` picks the campaign; Johto and Hoenn are the controls that tell a
region bug from ordinary facility behaviour. A `--case-name` ending in `TowerSingles` runs the round
alone. Measured **54/54** as a Kanto champion on `91ACA469` (the pass 17 master ROM), and **54/54**
in each of the three campaigns; the PC named BILL for the Kanto and the Johto champion and LANETTE
for the Hoenn one, as it must. No defect found.

The suite discriminates for the region class: making `GetPcCreator` read `GetCurrentRegion()`
instead of `GetActiveRegion()`, which is the #1089 bug class on a map section that reads Hoenn,
drops the Kanto champion's run to **53/54** with the Frontier PC saying "Accessed SOMEONE'S PC."
Making `HasActiveRegionBadge` read the map region the same way does NOT move the run, and that is
worth writing down: `GetAttackerObedienceForAction` returns OBEYS for `BATTLE_TYPE_FRONTIER` before
it reads any badge (`src/battle_util.c`), and `B_BADGE_BOOST` is `GEN_LATEST`, so no badge bank is
read inside a facility battle at all. The in-battle obedience check is the guard on that bypass, not
evidence about the bank.

### `KantoChampionTowerModes.lua`

The Battle Tower's other modes as a champion, on the same driver: a Lv. 50 doubles round at the
doubles attendant (its own `towerWinStreaks[1][0]` and its own 2 BP award, both of the player's
battlers steered), an Open Level round with a Rest, a soft reset to the title and a Continue in the
middle, and a round lost on purpose. Open Level is what tells the scaling apart: the player's own
levels are the ones that entered and the opponent is pulled up to the mode's floor of 60
(`GetFrontierEnemyMonLevel`). The lost round inverts the driver's steering, holding the player's
battlers at 1 HP while the foes stay at full, so the challenge is lost to real attacks; it must end
with `gBattleOutcome` 2, no Battle Point and no money moved. The traded lead is
skipped in the Rest case alone, because a full save with a rewritten trainer id comes back from
Continue with no party. Measured **76/76** as a Kanto champion on `91ACA469`, and **76/76** as a
Hoenn champion. No defect found.

**★ The lost round's streak check was flaky until pass 18 and is now `streak == wins`.** The lose
steering holds the foes at full HP, but a strong hit can still knock one out, so the loss lands in
battle 1 on some seeds and battle 2 on others. The old assertion demanded `streak == 0`, which only
holds for a battle-1 loss: as a Johto champion the run won battle 1 and lost battle 2, and the
suite reported `streak=1` as a failure (**75/76**). It is not a game bug, and it reproduces on the
ROM before pass 18's own Frontier fix. `EventScript_LostChallenge` in both the Battle Tower and
Battle Pike lobbies deliberately clears only the facility's `WIN_STREAK_ACTIVE` flag and leaves the
value for the next challenge's init to zero, so the battles the lost run won are exactly what the
streak should still hold.

### `KantoChampionFacilityRounds.lua`

Whole Battle Dome, Palace, Arena and Battle Factory rounds as a champion, on the same driver and
with the same per-battle checks. The Dome picks two Pokemon per round and ends on one tourney win;
the Factory rents three and the rounds run to seven wins. Grouped into one suite file because each
round is about twenty seconds and the four together fit the runner's default budget. Measured
**95/95** as a Kanto champion on `91ACA469`, and **95/95** in each of the three campaigns. No
defect found.

### `KantoChampionPikeRound.lua`

A whole Battle Pike challenge as a champion, on the shared `pike_challenge.lua` driver, which the
champion setup is handed as its `opts.setup` hook. The hook runs before the driver's six entrants
are given, because the hub crossing boxes whatever party is carried, and the driver's own ending
checks still apply: the lobby with control, the party byte-identical, seven rooms played, the streak
up by 14, the record and total updated, 1 BP and the follower back. The suite's own `pre` and
`after` hooks read the champion state on either side of the challenge. The Pike is the one facility
whose challenge walks real maps between battles, so it is where a campaign state could leak into the
rooms. Measured **42/42** as a Kanto champion on `91ACA469`, and **42/42** as a Hoenn champion. No
defect found.

### `KantoChampionPyramidRound.lua`

A real Battle Pyramid battle fought as a champion. `PyramidRestUsm` takes the challenge and
`PyramidBagRefusalAdvice` opens the Pyramid bag on the floor, both on the fresh game's own campaign;
neither fights. This suite takes the Lv. 50 challenge at the lobby attendant with real input, walks
the dark floor towards whatever object is nearest (pressing A when a step is blocked, which talks to
a trainer, bumps a wild Pokemon or picks up a ball) until a battle starts, and fights it. A whole
seven-floor round is not scriptable: the floors are dark procedurally laid mazes and `F.leg` is a
greedy walk, not a pathfinder.

One real battle is the coverage that was missing, because the Pyramid is the one facility where the
bag IS allowed in battle (`BATTLE_TYPE_FRONTIER_NO_PYRAMID` leaves the Pyramid out,
`src/battle_main.c`), so it is the control for the refusal the other six print: BAG is picked with
real input and the line must not be the refusal. The player's Pokemon must fight at level 50 and
the floor's at 50 or below (`src/battle_pyramid.c` takes 5 and a little off 50 for the Lv. 50
round), nothing may disobey, and
the campaign, the badges, the champion flag and HARD difficulty must survive the battle. Retire then
returns to the lobby and must pay nothing and leave no streak; its prompt is `menu.c`'s own Yes/No
opened on NO (`DisplayYesNoMenuWithDefault(1)`, `BattlePyramidRetireYesNoCallback`), not a script
task, so the cursor is moved and read back from `sMenu.cursorPos` instead of pressing A, which would
cancel the retire. Measured **48/48** as a Kanto champion on `91ACA469`, and **48/48** as a Hoenn
champion; the bag opened on the Pyramid's own Hyper Potion and Ether instead of refusing. No defect
found.




















### `VendorAndFerryTextNamesTheBagItem.lua`

Stress pass 18, lane `regress17`: the sibling strings of pass 16's item-name fixes. #1112 to #1115
corrected five phrases that named a Bag item the way the Bag never shows it, and left the same
mistake in the strings beside them. The clearest one is ten lines down the same file: pass 16
changed `VermilionCity_Text_OhMysticTicketTakeYouToNavelRock` from `MYSTICTICKET` to
`MYSTIC TICKET` and left `VermilionCity_Text_OhAuroraTicketTakeYouToBirthIsland` saying
`AURORATICKET`, so a player holding both Sevii tickets reads both spellings in one conversation.
`ValidateItemNameText.py` passed on all of them because its spacing rule only failed a phrase when
some other text already spelled the same name the table's way, and `AURORATICKET`, `DEEPSEATOOTH`,
`DEEPSEASCALE` and `BRIGHTPOWDER` are each the only text in the game that names their item.

Three scenes, all triggered with real input on the real script:

- **Vermilion City's Seagallop pier.** Both tickets in the Bag, both ship flags set and the Rainbow
  Pass scene var seeded, so `VermilionCity_EventScript_HasMysticAndAuroraTickets` prints both ticket
  lines back to back. B declines the World Transit offer the sailor makes first.
- **Battle Frontier Exchange Service Corner, the hold-item clerk.** The scrollable list's rows are
  read out of `sScrollableMultichoice_ListMenuItem`, the live `struct ListMenuItem` array
  `ShowScrollableMultichoice` allocated, so the oracle is the text the open menu is drawing and not
  a copy of the table. Row 4 is then picked, and the confirm box it opens is built by the script's
  own `bufferitemname`: the row said `BRIGHTPOWDER` and the next box said "Bright Powder".
- **Slateport City Harbor.** With the Scanner in the Bag and the seventh badge set, CAPT. STERN's
  trade offer names the two items he would swap it for.

**Oracle:** not a hardcoded name. Every item's name is asked of the game with a real
`bufferitemname`, the same `CopyItemName` the Bag draws from, and every message read out of
`gStringVar4` and every menu row must spell the item that way and never the run-together way.
**Discrimination:** unfixed 27/35, fixed 35/35.

### `ControlsGuideTopBarPalette.lua`

Stress pass 18, lane `regress17`: the third caller of `HofPCTopBar_AddWindow`. Pass 16 (#1116)
changed that function from reading the region of the map underfoot to taking a flag from its
caller, and `HofPcTopBarPalette.lua` plays two of the three callers, Emerald's Hall of Fame PC and
FireRed's. The third is FireRed's controls guide at the start of a new game (`src/oak_speech.c`,
`Task_NewGameScene` case 7), which asks for `hof_pc_topbar.pal` and then recolors four of its
entries to blue because FRLG's guide bars are blue and that palette is Emerald's green.

The bar tiles are `0xD00F`, `0xD002` and `0xD00E` of `graphics/oak_speech/bg_tiles.png`, which
between them ink palette indices 12, 13, 14 and 15. Index 15 is `hof_pc_topbar`'s green and is one
of the four the recolor fixes; 12, 13 and 14 are already blue in the palette file and the recolor
never touches them, so a recolor that missed an index the tiles use would leave a green band across
the top of every new game. The suite boots without pressing anything (a press pages the guide away),
waits for `CB2_NewGameScene`, reads BG palette slot 13 out of palette RAM and takes the screenshot.
**Oracle:** the four recolored entries hold their intended blue, 12, 13 and 14 hold
`hof_pc_topbar`'s own values, and no index from 12 to 15 is left holding that palette's green.
**Control:** `PW_TAMPER=1` writes the green into index 14 just before the read; the suite must FAIL.
No defect found: measured **13/13** in 411 frames to the guide; the tamper control reports 11/13.

### `PyramidFloorTrainerFlags.lua`

Stress pass 18, lane `frontier3`. Nobody had ever fought two trainers on one Battle Pyramid floor.
`PyramidRestUsm` and `PyramidBagRefusalAdvice` stand on the first floor without fighting, and pass
17's `KantoChampionPyramidRound` fights whichever trainer the dark floor happens to hand it and then
retires; its own header says a whole round "is not scriptable" because the floors are dark
procedurally laid mazes and `F.leg` is a greedy axis-first walk that stops at the first wall. The
floor's collision and its `METATILE_BattlePyramid_Exit` are in `gBackupMapLayout` whether the floor
is lit or not, so **pyramid_floor.lua** breadth-first searches that grid and hands out one step at a
time, which is what makes a second trainer, the stairs and the next floor reachable at all.

**★ Only the objects inside the camera's spawn window are in `gObjectEvents`,** and a Pyramid floor
is 32x32, so the first version of this suite saw exactly one trainer and reported "the floor spawned
at least two trainers -- n=1". The placed positions are in `SaveBlock1.objectEventTemplates`
(`0xF94`, stride `0x18`, which `LoadBattlePyramidObjectEventTemplates` rewrites per floor), and a
trainer is a template whose `frontier.trainerIds[localId - 1]` is not `0xFFFF`; the suite walks to
the template's tile and switches to the live object's coordinates once the floor spawns it.

**Oracle, from the floor's own save state rather than an implementation detail:**
`MarkPyramidTrainerAsBattled` sets bit `localId - 1` of `frontier.pyramidTrainerFlags` for the
trainer it beat, so a trainer whose own bit is still clear has not been beaten and owes the player a
battle when talked to. The suite talks to trainers lowest local id first, on purpose, because that
is the order under which a mask of all the lower bits would mark every later trainer as beaten, and
it requires that at least one of its attempts was on a trainer above an already beaten id, so a run
that never got the chance says so instead of passing vacuously. A trainer that spots the player on
the way is counted as a real battle and the flags are re-read.

**Found #1124:** `GetBattlePyramidTrainerFlag` read `((1u << localId) - 1)`, a mask of every lower
bit, where the setter and Trainer Hill's `GetHillTrainerFlag` both number the bits `1u << (localId -
1)`. With bit 0 set, local ids 2 to 8 all read "already battled", so after the first trainer on a
floor every other one refused a battle (`GetTrainerFlag` ->
`EventScript_NoNormalTrainerBattle` -> `gotopostbattlescript`) and would not spot the player either
(`trainer_see.c`), while the floor's own hint still counted them as waiting. The suite runs inside
the sweep's default frame budget and passes in all three campaigns on the fixed ROM: Kanto
**46/46**, Johto **47/47**, Hoenn **47/47** (the count moves with how many battles the floor
starts, which is one check each).

**★ A Pyramid floor starts battles of its own, and the two kinds are not interchangeable.** A wild
Pokemon must not cost the suite a round, while a trainer that spots the player ends that round
because it has just been beaten. The flags cannot tell them apart:
`MarkApproachingPyramidTrainersAsBattled` sets the bit when the trainer walks up, before the battle
begins, so it is already set when the battle is first seen. `gBattleTypeFlags & BATTLE_TYPE_TRAINER`
is what knows. The Hoenn control run spent all three of its rounds on wild battles before this was
right, beat one trainer and honestly reported that the floor had never offered the case under test.

A floor can also place a trainer the walk cannot get to: the search plans around objects, and a
wandering wild Pokemon in a one-tile corridor blocks the only route while it stands there, so the
walk waits and replans before giving up, and then asks the same question with the objects ignored
to say whether it was an object or the floor's own walls. Reaching one more trainer after that is a
bonus round, not a failure, because the mask is already answered once two trainers are beaten and
one of them sat above an already beaten local id.

### `PyramidSevenFloorClimb.lua`

Stress pass 18, lane `frontier3`. The first suite to leave a Battle Pyramid floor. It climbs all
seven floors of a real Lv. 50 round with real steps on `pyramid_floor.lua`'s search, scanning each
floor's stairs once (1024 reads) and replanning after every step, because the floors' trainers and
their wild Pokemon wander and a trainer only spawns when the player is near it. It takes whatever
battles the floors start, stands next to an item ball and picks it up with a real A press, and on
floor 3 opens the Start menu's ITEM row, which inside a challenge is `CB2_PyramidBag` rather than
the normal bag.

The summit is reachable only on the right streak: `gFrontierBrainInfo[FRONTIER_FACILITY_PYRAMID]`
has `streakAppearances = {21, 70, 35, 0}`, and `BattlePyramid_WarpToNextFloor` calls
`IncrementWinStreak` on each of the seven floors, so the Lv. 50 streak is seeded to **14** before
the challenge — with `STREAK_PYRAMID_50` in `winStreakActiveFlags`, or the challenge's own init
zeroes it again, the trap `FrontierBrainSymbolAward` already paid for. Seven floors then bring it to
21, `GetFrontierBrainStatus` returns `FRONTIER_BRAIN_SILVER`, and the summit's `OnResume` leaves
BRANDON at (17,7) instead of parking him at (0,0). The suite talks to the summit attendant, who
steps aside, walks north onto the coord event at (17,9), fights the Pyramid King for real and then
reads the Brave Symbol, the Battle Points, the Ranking Hall's Battle Pyramid board at (44,7) — found
by the same search over the hall's collision — and the Frontier Pass, none of which had ever been
read on a real Pyramid streak. A whole round is about eight minutes and needs
`--env PW_MAX_FRAMES=900000`, well past the sweep's default, and a Pyramid round cannot be cut in
half: the challenge lives in one run. It is registered `manual` for that reason. **73/73** as a
Kanto champion: seven floors climbed, ten battles, one item ball, streak 14 to 21, the Brave Symbol
awarded.

Three traps cost this suite a run each, and all three are the same mistake in different clothes —
**a button press is an action in the world, not a way to pass time**:

- `BattlePyramid_WarpToNextFloor` sets `FRONTIER_DATA_BATTLE_NUM` *before* its warp, so a loop that
  waits on the floor number breaks out with the old floor still loaded and reads the last floor's
  grid. Every floor therefore waits for the new one to hand the field over before it scans.
- An A-mash cannot fight a battle. Two A presses pick a move, the first move runs out of PP over
  seven floors of battles (so the suite tops the PP up, as it already does the HP), and a B press
  thrown in between walks back out of the move list: with one there, the climb sat at "What will
  CHARIZARD do?" with the foe on 1 HP until its budget ran out.
- After the Pyramid King, the script's own pauses hand the field back for a moment and an A press
  there opens the Start menu; the next one picks POKEMON. The suite ended a run in
  `CB2_UpdatePartyMenu` on the summit, having beaten Brandon. The wait for the lobby presses B.

### `PyramidQuitWithoutSavingPenalty.lua`

Stress pass 18, lane `frontier3`. Every Frontier lobby warns that "If you don't save before
interrupting, your challenge will be ruled a loss" and nothing had ever taken it up on that.
`FrontierMidSave` seeds a PAUSED Battle Tower challenge and `PikeRoomSave` saves inside a Pike room;
neither resets out of a live challenge. The suite earns a real streak first (one floor climbed with
real steps, which is what `IncrementWinStreak` counts), then holds the four-button reset on the next
floor with no save of its own and Continues. The save is still on `CHALLENGE_STATUS_SAVING`, so the
floor's `OnResume` warps to the lobby and the lobby's `OnFrame` table runs
`EventScript_QuitWithoutSaving`. **Oracle:** the lobby says the challenge was not saved and hands
the BAG back, the win streak and `STREAK_PYRAMID_50` are both cleared, the challenge status is 0, no
Battle Points were paid, the held bag's slot count is the one that went in, the lobby is walkable,
and the campaign, the eight badges, the empty other banks, the champion flag and HARD difficulty are
untouched. **46/46** as a Kanto champion; the penalty path is correct, so this one found nothing.

**★ Press nothing after the Continue.** The lobby's `OnFrame` disqualification runs during the
Continue itself and `F.boot`'s own scene-dismisser pages it, so the message has to be read out of
`gStringVar4`, which `message` expands into and leaves alone, before anything else writes a string.
The first run of this suite instead mashed A while hunting for that text, and because the save puts
the player back in front of the lobby attendant facing north, those presses took a whole new
challenge: it ended in the party-select menu and reported the lobby as not handing the field back.

### `PikeChampionLoss.lua`

Stress pass 18, lane `frontier4`. Nothing had ever LOST a Battle Pike challenge.
`PikeChallengeStress` and `KantoChampionPikeRound` win every room (the driver holds every foe at
1 HP), `PikeChallengeStress`'s `reset_in_room` case leaves a challenge by the four-button reset
rather than by losing it, and `FrontierEscapeAttempts` loses a Battle **Dome** challenge, not a
Pike one. The Pike is the facility whose challenge walks real maps between battles, so its loss
path is the one that has to put the player back through a warp rather than end a battle screen.
`pike_challenge.lua` gained `lose`, the mirror of its normal steering and the same shape
`frontier_facility.lua` already used: the room's foes are held at full HP and the player's
battlers at 1, so the three entrants faint to real attacks and the challenge is lost in the first
room that has a battle. Everything else is real input, the forced switch each faint opens
included. **Oracle:** the loss ends in the Battle Pike **lobby** and not at a Pokemon Center, it
moves **no money** (`Cmd_getmoneyreward`'s whiteout charge reads the campaign's badge count out of
`sWhiteOutBadgeMoney`, and a champion's eight badges sit in that table's top bracket, which is why
the case is fought as a champion), the party comes back byte-identical, the frontier status is
cleared, the Pike's `WIN_STREAK_ACTIVE` flag is cleared, the completed-challenge total is
unchanged, no Battle Points are paid, the follower walks again, and the campaign, the eight badges,
the empty other banks, the champion flag and HARD difficulty are untouched.

**It found #1125 on its first run.** A Pike wild-room loss took the whole wallet: `3000 -> 0`, the
blackout payout `sWhiteOutBadgeMoney[8] * 50 = 6000` clamped to what the player held. Every jump
into `BattleScript_LocalBattleLostPrintTrainersWinText` is a facility battle, and its first line
sent any of them *without* a trainer into `BattleScript_LocalBattleLostPrintWhiteOut`, which opens
with `getmoneyreward` -- so the two facilities that can be lost to a wild Pokemon (this room and the
Battle Pyramid) charged a blackout fee for a loss that never leaves the lobby. **Discrimination:**
**39/43** before the one-line fix (md5 `7691305d2a1f5713cc34318f7acd7752`), **43/43** after
(md5 `1d07283045b7fc0582cb9dc95ee60af0`), same seed and same campaign.

**★ `gBattleOutcome` is cleared on the way out of the battle**, so the first version of this suite
read it after `F.ow()` came back and logged `outcome=0` for a loss it had just watched happen. It
is sampled inside the battle loop now, which reads `outcome=2`. **★ The streak and record are
logged, not asserted:** the run enters one room and clears none, yet both move to 1.
`EventScript_LostChallenge` clears only `PIKE_DATA_WIN_STREAK_ACTIVE` and leaves the value for the
next challenge's init to zero, which is what vanilla does, so the active flag is the contract this
suite holds the Pike to. **Where the `+1` is written is no longer an open question:** lane
`frontier5`'s `PikeLostRunStreakWrites` watched the field and caught the one write that happens,
`BattleFrontier_BattlePikeThreePathRoom_EventScript_WarpNPCRoom` falling into `_EventScript_RoomWarp`
as the player steps through an arch, with the run's battle count still zero. It is the three-path
room's own door pick, one of the Pike's fourteen rooms per challenge, and it is upstream's design.

### `PikeChampionQueen.lua`

Stress pass 18, lane `frontier4`. The Pike Queen had never been met by a champion:
`PikeChallengeStress`'s `queen` case reaches Lucy on the fresh game's own campaign (no badges, no
champion flag, NORMAL difficulty), and `FrontierBrainSymbolAward` says in its own header that it
covers the Brains fought "outside the Battle Pike". The Lv. 50 streak is seeded to 14 with its
`winStreakActiveFlags` bit, as `PikeChallengeStress` does it, so the seventh room of a real
challenge is hers. **Oracle:** the driver's own ending (seven rooms, the streak, the record, the
total, the eleven-point award, the last room typed `queen`, `FLAG_SYS_PIKE_SILVER` set, the party
byte-identical, the follower back) plus the champion reads before and after: the campaign, the
eight badges in their own bank, the empty other banks, the champion flag and HARD difficulty all
survive a Frontier Brain battle.

### `SafariJohtoLastBallPrompt.lua`

The Johto Safari Zone's out-of-balls prompt. Pass 16 left Johto's step budget out of lane and pass
17 played the last ball in Kanto and Hoenn only, so this is the third zone's first run through that
prompt. Setup gives one Pokemon and a Pokeblock case; paying Baoba's counter, the walk north out of
`SafariZone_Enterance` across the map connection into `SafariZone_Low_Mid`, the wild battle in the
grass at (13,26) and every answer to the prompt are real input. The ball count is lowered in RAM to
one left, which is what 29 throws leave. A wild Pokemon that leaves before the throw is retried, so
a flee is not a failure. Checks the 500 charged at the counter, Johto's own 500-step clock (not
Kanto's 600), the prompt taking the field back inside the zone, Start opening no menu underneath
it, paying 500 for 30 more balls and 500 more steps, declining into the walk back to the gate with
`FLAG_IN_JOHTO_SAFARI_ZONE`, `VAR_SAFARI_ZONE_STATE` and the counters all cleared, and re-entry
selling a fresh game. Measured **29/29**. No defect found.

The Low Mid waypoints come from a flood of that layout's blockdata under the game's own collision
and elevation rules, not from reading the map by eye; `SafariZone_Low_Mid` is map **6** of
`gMapGroup_SafariZoneJohto`, not 5, which is `SafariZone_Low_Left`.

### `SafariEntryFeeAndRefusals.lua`

Every way the three Safari Zone counters can say no, and every way they can say yes. For Kanto,
Johto and Hoenn in turn: money 0, 499, exactly 500 (the wallet ends empty), 999,999, NO at the
offer, a full party with room in the boxes, and two seeded mashes of A, B, Start and the D-pad
through the whole counter script. The invariant every scenario asserts is the one the script exists
to keep: the fee is taken if and only if the game started, and a game that started is a whole game
(30 balls and that region's own 600 or 500 steps). Each refusal then pushes the turnstile, walking
at the door up to three more times, because all three entrances put the warp into the zone one tile
past the counter's coord event and only the trigger re-firing keeps a refused player out. Measured
**169/169**. No defect found.

Two traps this suite walked into first. The "is the field free" probe steps one tile and back, and
at the counter the tile it reaches is the coord event itself, so the probe re-ran the entry script
and then read its lock as a frozen field; it now skips the trigger direction. Inside the zone the
tile below the arrival point is the warp straight back out, so the probe must try Up first there.

### `SafariKantoBaitHoldsMon.lua`

Kanto's Safari Zone attendant explains BAIT and ROCKS in
`FuchsiaCity_SafariZone_Entrance_Text_ExplainSafariZone`: bait makes a Pokemon "less likely to
flee, but harder to catch", a rock the reverse. This suite measures the flee half the way a player
would. It pays the Kanto counter, walks into the grass, and feeds BAIT on every turn of each wild
battle, which keeps the bait counter topped up so the Pokemon is eating continuously; a Pokemon
that is eating must not run away. Battles run until 50 fed turns have accumulated, and a
Pokemon that will not leave is walked away from so every battle costs the same.

The action menu is driven by reading `gActionSelectionCursor`, not by mashing a direction: the 2x2
menu's cursor is an XOR toggle, so repeated Right walks BALL, BAIT, BALL, BAIT and throws Safari
Balls. The suite's first run measured itself that way. The "only BAIT was ever chosen" assertion is
the guard, since any stray ball shows up in the ball count.

Measured **6/6** fixed and **5/6** on the unfixed ROM, where 13 of 14 wild Pokemon ran away while
being fed on every turn, over 51 fed turns and without a single Safari Ball thrown. Five battles
reach the 50-turn target on the fixed ROM against fourteen on the unfixed one, because nothing
leaves early any more. `--env PW_BAIT_TURNS`, `PW_BAIT_PER_BATTLE` and `PW_BAIT_BATTLES` move the
budget.

### `UnionCaveLaprasWeekdayClock.lua`

Union Cave B2F's `ON_TRANSITION` is the only map script in the game that asks what day it is
(`specialvar VAR_RESULT, ScriptGetDayOfWeek`), so it is the one reachable player path through
`ConvertTimeToDateTime()`. The suite warps in on a Thursday and on a Friday and reads
`FLAG_HIDE_UNION_CAVE_LAPRAS`, which is what the script writes and what `TrySpawnObjectEvents`
reads; the Lapras stands at (15,35) and warp 0 at (7,3) is far outside the spawn window, so
`gObjectEvents` cannot answer this and the flag is the discriminating read.

The clock lever is `SaveBlock2.localTimeOffset`, the field `StartWallClock` itself writes
(`RtcCalcLocalTimeOffset`): `gLocalTime = sRtc - localTimeOffset`, so winding the offset forward
winds the clock back. Setup only moves the clock; every verdict comes from the map's own script
running on a real warp.

Two defects, both found here and fixed in the same branch:

* **The clock behind the wall-clock date froze the map.** `struct Time.days` is `s16` and
  `ConvertTimeToDateTime` handed it to `DateTime_AddDays(struct DateTime *, u32)`, so one day
  behind arrived as 4,294,967,295 and the month-at-a-time loop ran roughly 141 million times.
  Measured on `E2F34F70`: control never came back in 1,800 frames, screen black, `vblankCounter1`
  still advancing (a CPU-bound loop with interrupts on, not a crash), and the hide flag already
  set, which places the stall at the `specialvar` the `setflag` precedes. Reachable without a
  debugger two ways: a console clock moved back, and a dead RTC battery, which makes
  `RtcGetInfo()` return the 2000-01-01 `sRtcDummy`.
* **The debug Get-time readout named the wrong day.** `DebugMenu_CalculateTime` counted from the
  wrong epoch weekday and read `gLocalTime` before refreshing it, so on the Friday the Lapras gate
  had just fired for, the box read `Thursday, 7:02`.

Measured 10/12 on `E2F34F70` before the fixes and 12/12 after. The Thursday and Friday halves were
green on both runs, which is what makes the clock lever and the gate itself trustworthy: only the
two attacks moved. After the fix the same wound-back clock hands control back in 0 frames with
`gLocalTime.days=-1`, and the debug readout reads `FRI`.

### `WeekdaySiblingDayGuess.lua`

The seven Johto weekday siblings hand over a type-boost item only to a player who names their day.
Six of them ask with `MULTI_DAYS_OF_WEEK`; Route 29's Tuscany asked in her text and then handed the
Silk Scarf over with no question, a leftover from the first Johto port (`@ Slice: MULTI_DAYS_OF_WEEK
list is out of scope`) that the later sibling work did not reach. The suite plays Tuscany and, as
the control, Monica on Route 40: a wrong day first, then their own.

The discriminating read is `menu.c`'s `sMenu`. A drawn 8-row list leaves `maxCursorPos == 7`, and a
sibling who hands the item over with no list never gets there, so the wrong-day talk ends with the
item already in the Bag. Both are asserted. `sMenu` is a static that keeps the LAST menu's fields,
so `maxCursorPos` is zeroed before every wait, and `F.pick` reads the cursor instead of counting
blind Downs. The greeting is paged with A on a per-press budget, not a per-page one, because a
press landing mid-typewriter only finishes the line it is on: Monica's two-page greeting needs 12
presses and Tuscany's three-page one needs 15.

Measured 16/19 on `E2F34F70` before the fix, Monica green throughout and Tuscany red on all three
(`tuscany: a wrong day hands over nothing -- count=1 flag=true`: she hands the Silk Scarf over and
sets `FLAG_GOT_SILK_SCARF` having been asked nothing), and 21/21 after, where Tuscany's two
`is selectable` checks reach the list and run instead of being skipped.

### `ViridianTeachyTvGone.lua`

The TEACHY TV is not in this game, and Viridian City's tutorial old man still asks about it. FRLG
ends his catching demonstration with `giveitem ITEM_TEACHY_TV`, and the port dropped the gift:
nothing in the tree gives the item, no mart sells it, and its `fieldUseFunc` is
`ItemUseOutOfBattle_CannotUse`. `reference/FrlgPortSymbols.json` still records the item as one the
upstream `ViridianCity_Frlg` script used. The FAME CHECKER got the same treatment in
`CeruleanCity_Frlg` and its gift lines were rewritten to stop naming the device; the old man's were
not. `ViridianCity_EventScript_TutorialOldMan` tests `FLAG_KANTO_BADGE_1` **before** every
scene-state branch, so from the BOULDERBADGE onwards every talk opened
`AskIfTeachyTVHelpful`: "Incidentally, is my old TEACHY TV helping you?", with a YES/NO whose NO arm
scolded the player for being "too busy ... for TEACHY TV". He stands on the Route 2 road out of
Viridian, so every Kanto campaign walks past him after Pewter.

No suite had read what this NPC says, and no suite covers the TEACHY TV or the FAME CHECKER at all.

Three real talks on one fresh save. **A**: lying across the road with no badge
(`VAR_MAP_SCENE_VIRIDIAN_CITY_OLD_MAN` 0), where he must only refuse to let the player past.
**B**: the same tile with `FLAG_KANTO_BADGE_1` set, which is the whole difference. **C**: scene
state 2, what the finished tutorial leaves (its coord triggers beside him need Oak's parcel
delivered), with the city reloaded through the school so `ON_TRANSITION` moves him off the road,
talked to under a seeded mash of every button (`PW_TTV_SEED`, default 7261).

**Oracle:** every field message the flow prints, read out of `gStringVar4` — `ShowFieldMessage`
expands the script's string into it, so what the box prints is readable without decoding glyphs out
of VRAM — decoded against `charmap.txt` and logged. None may name the TEACHY TV. Also
`sMenu.maxCursorPos`, zeroed first because `sMenu` is a static that keeps the last menu's fields:
no YES/NO may be offered about a device the save cannot hold. And the Key Items pocket must hold
neither `ITEM_TEACHY_TV` nor `ITEM_FAME_CHECKER`.

**Discrimination:** unfixed **17/19** on ROM `E2F34F707F155077C877334FF83B9121`, both failures
naming the defect (`sMenu.maxCursorPos=1`, and the decoded box "Incidentally, is my old TEACHY TV /
helping you?"); fixed **19/19** on `3DD0364289588E69C33050DCD3672F9C`, where box 2 reads
"Incidentally, are you filling your POKéDEX?" instead. Segment A passes on **both**, so the line is
the badge branch and nothing else.

**Trap.** Page with B, not A. Each of these scripts releases the player at its end, and an A press
while he still faces the old man re-opens the same script, so an A-spam driver re-prints the first
box of the scene forever instead of reaching the next one. B pages a box just as well, starts
nothing, and answers a YES/NO as NO — which is the arm the second TEACHY TV line is on.

### `MatchCallSafariZonesRefuse.lua`

`MapAllowsMatchCall` (`src/match_call.c`) kept random Match Calls out of the Safari Zone by testing
one map section, `MAPSEC_SAFARI_ZONE`, which is Hoenn's. This game has three zones — Hoenn's,
Kanto's FRLG zone (`MAPSEC_KANTO_SAFARI_ZONE`) and Johto's HGSS zone (`MAPSEC_SAFARI_ZONE_GATE`) —
all `MAP_TYPE_ROUTE`, so `Overworld_MapTypeAllowsTeleportAndFly` passes them and only Hoenn's was
named in the refusal. The Bug-Catching Contest was closed off the other way round, inside
`Overworld_MapTypeAllowsTeleportAndFly` itself, so the two ported zones were the only step-limited
minigames a Hoenn trainer could still phone into. No suite had rung a call in any Safari Zone;
`PhoneMatchCallRegions` paces cities.

The trigger is the real one, `TryStartMatchCall` on the player's own tenth step, with the state the
Rustboro PokeNav scene and five registrations leave. Only the clock gate is stood down:
`sMatchCallState.minutes` is held above the local time so `UpdateMatchCallMinutesCounter` answers
yes on every tenth step instead of once per ten RTC minutes, which is what a player walking for ten
minutes gets. The 30%/60% roll, the map test and the trainer selection run untouched, and a
Lightning Rod Rhyhorn lead doubles the roll. `VAR_REPEL_STEP_COUNT` is topped up so grass
encounters do not interrupt. Each zone is paced 400 steps along a row the layout's blockdata shows
is clear of warps, reached by stepping off the arrival row first. Mossdeep City is the control and
the no-regression half: a call must ring where the shipped game allows one.

**Oracle:** whether `StartMatchCall`'s own `ExecuteMatchCall` task is live — *not* whether the field
controls are locked, which a first draft used and which scored a ring on the frame it entered the
Kanto zone having walked no steps at all. Plus control back, a walkable field, and money and
registrations unchanged across each zone.

**Discrimination:** unfixed **34/36** on ROM `E2F34F707F155077C877334FF83B9121` — Mossdeep rang
after 20 steps, Hoenn's zone was silent for 400, and Kanto's rang after 6 and Johto's after 28, the
two failures; fixed **36/36** on `3DD0364289588E69C33050DCD3672F9C`, Mossdeep still ringing after
20 steps and all three zones silent for 400. Knobs: `PW_SAFARI_CALL_SEED` (default 2618),
`PW_SAFARI_CALL_STEPS` (default 400).

### `RubyPathFrlgBoulderRocks.lua`

Stress pass 18, lane `fieldmoves`: Mt. Ember's Ruby Path B2F, the only floor whose puzzle is built
out of Kanto's own obstacle sprites. `OBJ_EVENT_GFX_PUSHABLE_BOULDER_FRLG` and
`OBJ_EVENT_GFX_BREAKABLE_ROCK_FRLG` go down separate arms of every check that matters
(`CheckObjectGraphicsInFrontOfPlayer` in `fldeff_strength.c` and `fldeff_rocksmash.c`,
`IsObstacleGraphicsId` in `event_object_movement.c`, the boulder test in `field_player_avatar.c`),
and no suite had ever pushed or smashed one: the earlier boulder suites all drive Johto's and
Hoenn's objects. Four FRLG rocks seal the arrival pocket and three FRLG boulders stand between it
and the B3F ladder, so the floor cannot be crossed without both moves.

Five scenarios, one `cases.tsv` row each so that every part fits the runner's default frame budget;
each row but the first loads this suite from a one-line file that sets `PW_RPB_PART`, the way
`KantoLeagueRoomDoors` splits. `PW_RPB_ONLY=<name>` picks one by hand, `PW_RPB_ONLY=all` plays them
all, and `PW_RPB_SEED=<n>` reseeds the mashes.
**`RubyPathFrlgBoulderRocks`** is the refusal: with no badge, and then with all eight JOHTO badges
and no Kanto one, A on the arrival rock only describes it, and the Marsh Badge alone smashes it,
because `sFieldMoveBadges` in `src/field_move.c` reads the campaign's own bank and Mt. Ember is a
Kanto mapsec. **`...Cross`** plays the floor out: both corridor rocks smashed, Strength refused at
the boulder with the Rainbow Badge cleared and granted once it is held, two pushes east on the row
boulder, one east on the middle one, one north on the top one, and the step onto the B3F ladder.
**`...Persist`** smashes, pushes once, saves, soft resets and Continues (the rocks stay smashed out
of `SaveBlock3.clearedObstacleBits`, the pushed boulder stays where it was pushed), then leaves and
re-enters: the boulder is back on its template tile and the rocks are still gone.
**`...Mash`** answers the smash prompt with A and then hammers every button but the reset chord
through the animation and through a push. **`...Follower`** is the one that keeps a follower in
front: Mew performs the Rock Smash, so `EventScript_FollowerSwap` walks the **player** one tile
with `applymovement`, and the suite reads back where that leaves them.

Traps this suite had to work around, all of them the harness and not the game. Strength makes a
turning press dangerous: `F.face` holds a direction for four frames, which is a real step input, so
facing a boulder you already face pushes it. The suite reads `ObjectEvent.facingDirection` and only
turns when it has to, and it reaches Strength through the boulder's own prompt rather than setting
`FLAG_SYS_USE_STRENGTH`. The follower displaces the player, so every approach is a BFS over the
live map grid that re-plans after each move instead of a fixed step list, and there is no way to
send the follower away (`B_FLAG_FOLLOWERS_DISABLED` is 0 and `followerSlot` 0 means the lead
follows). The follower also trails the player onto the tile a pushed boulder just left, so "the
obstacle is gone from here" ignores local ids 254 and 255. The mash owns the D-pad, and (1,7) is
the B1F ladder, so the mash can walk itself off the floor; the floor is re-entered from a known
tile afterwards and the obstacle bits prove the smash.

Measured **refuse 10/10, cross 21/21, persist 22/22, mash 17/17, follower 10/10**, and **75/75**
for the five played back to back, on `e2f34f707f155077c877334ff83b9121`; no defect found.

### `WeekdaySiblingFamilyOrder.lua`

`WeekdaySiblingDayGuess.lua` plays two of the seven Johto weekday siblings and stops at the gift.
This suite plays the other six and goes one talk further, to the page a sibling prints once its
gift is gone: Tuscany (Route 29), Wesley (Lake of Rage), Arthur (Route 36), Frieda (Route 32),
Santos (Blackthorn City) and Sunny (Route 37). Each is given the day before theirs and the day
after theirs, which must hand over nothing, then their own day, which hands the gift over exactly
once, then a second talk the same day, which must hand over nothing more.

None of these six reads the clock: each asks the player to name a day on its own
`MULTI_DAYS_OF_WEEK` list, so every guess is a real pick read through `menu.c`'s `sMenu` cursor
rather than counted in blind Downs, and `maxCursorPos` is zeroed before each talk because `sMenu`
is a static that keeps the last menu's fields. A sibling 78 tiles down a route costs the same as
one beside a door: the player is put on the approach tile by a real `warp` script command written
into a buffer, which runs a real map load. Route 37's Sunny is `MOVEMENT_TYPE_WANDER_AROUND`, so
the talk tries her declared facing, then the other three, then re-warps (a map load puts every
object back on its template tile) and tries again.

The discriminating read is the second-talk page, decoded out of `gStringVar4` in the game's own
charmap. The family's order is fixed by the family's own lines: Sunny says "My sisters and brothers
are MONICA, TUSCANY, WESLEY, ARTHUR, FRIEDA and SANTOS. They're all older than me!", so Sunday is
the youngest and Monday the eldest, and Tuscany says "Have you met MONICA, my older sister? Or my
younger brother, WESLEY?", so Monday precedes Tuesday precedes Wednesday. That makes the ranks
Monica 1, Tuscany 2, Wesley 3, Arthur 4, Frieda 5, Santos 6, Sunny 7. Any ordinal a sibling's page
claims for itself has to be that number, and a rank counted from Sunday instead -- the row order of
the list they ask with, where `WEEKDAY_SUN` is 0 -- comes out one too high.

Measured 109/111 on `F5C5DE45` before the fix, with the two siblings that state a rank both red
(`Tuscany: the rank Tuscany claims matches the family's own order -- says third (3), the family's
order makes Tuscany 2` and `Arthur: ... says fifth (5), the family's order makes Arthur 4`) and the
other four green, each logging "claims no rank". Every other check -- the day before, the day
after, the gift on their own day, no second gift, control back, no crash -- is green throughout, so
the two reds are the ranks and nothing else. 111/111 on `B6107741` after the fix, where the same
two pages read "the second of seven children" and "the fourth son out of seven".

### `DailyGiverClockNeighbours.lua`

#1127 was a console clock standing behind the date the wall clock was set on: `struct Time.days`
(`include/global.h`) is an `s16`, so it goes negative, `ConvertTimeToDateTime()` handed -1 to
`DateTime_AddDays(u32)` and Union Cave B2F's `ON_TRANSITION` froze. `UnionCaveLaprasWeekdayClock.lua`
covers that one caller. This suite plays the other consumers of the same clock, on five clocks:

* the six daily givers behind the `DAILY_FLAGS` window (`0xA08..0xA47`) that `UpdatePerDay` clears
  when `VAR_DAYS` reaches a new day -- the Route 123 Berry Master, the Route 104 Pretty Petal
  flower-shop girl, the Lilycove Dept. Store lottery clerk, the Route 111 girl, the Route 120
  beauty and Sootopolis's Kiri, each one a `dotimebasedevents` plus a `goto_if_set` in its own
  script, so each talk runs the day check on the real clock rather than on anything the suite wrote;
* `GetWeekCount()`, which the Mossdeep Space Center launch counter quotes into `VAR_RESULT` and
  draws into the four wall metatiles above him (`DrawSpaceCenterLaunchTally`, `src/field_specials.c`);
* the lottery number, which `SetRandomLotteryNumber(daysSince)` rerolls on the same rollover.

The clock lever is `SaveBlock2.localTimeOffset`, the field `StartWallClock` itself writes
(`RtcCalcLocalTimeOffset`, `src/rtc.c`): `gLocalTime = sRtc - localTimeOffset`, so winding the
offset BACK moves the clock FORWARD. Setup only moves the clock and places the player; every
verdict is an NPC's own script answering a real A press, and the clock is always recomputed through
the game's own path (`gTimeUpdateCounter = 0`, which makes the time-of-day tick call
`RtcCalcLocalTime`) rather than read back from a value the suite poked.

Two of the suite's own assumptions are asserted rather than assumed. `DAILY_FLAGS_START` is
`FLAG_SYS_DEXNAV_DETECTOR_MODE` rounded up to a byte, so it moves whenever the flag chain above it
moves: the suite sets the window's first and last bit and the bit one past the end, lets a real
rollover run, and reads which of the three the game touched -- without that, every "the flag
cleared" verdict would be vacuous. And `VAR_DAYS` on a fresh save need not agree with the clock, so
a throwaway map load syncs it first and the suite asserts the two match before measuring any
rollover from it.

The phases are: day 1, six givers each used up once and the day counter still where it started; one real day
forward, wound while the player stands in front of Kiri, where nothing may turn over until her own
`dotimebasedevents` or a map load asks, and then exactly one day, both window edges cleared, the
bit below the window untouched, the lottery rerolled and all six giving again; the clock behind the
wall-clock date, where nothing may roll over, control must come back and the field must stay
walkable; a year at once, so `UpdatePerDay`'s per-day helpers run 365 iterations inside one talk;
and the clock wound back a day, which must not roll the day over or lose state.

Measured 134/134 on `F5C5DE45`. Nothing here is broken: #1127's neighbours hold up, including the
clock behind the wall-clock date, where `gLocalTime.days` reads -1, no giver rolls the day over,
the launch counter answers with a tally the four wall windows can hold, and the field stays
walkable. The suite is a regression net around the fix that landed on the lane it branches from.

### `BerryTreeClockJumps.lua`

`UpdatePerMinute` (`src/clock.c`) is the half of `DoTimeBasedEvents` that `DailyGiverClockNeighbours.lua`
does not reach: it diffs `SaveBlock2.lastBerryTreeUpdate` against `gLocalTime`, turns the difference
into minutes and hands that to `BerryTreeTimeUpdate` (`src/berry.c`), which walks every planted tree
one simulated minute at a time. Two things in there deserve real input. The growth loop is
`while (time != 0)` over `minutesUntilNextStage`, so a long jump would be hundreds of thousands of
iterations inside one map load if the guard above it did not fire first -- that guard is
`minutes >= GetStageDurationByBerryType(berry) * 71`, which blanks the tree instead. And the whole
update is skipped when `minutes < 0`, which is the clock wound back; the trees must then be exactly
as they were, or the next forward step would double-count.

Three trees, one per region, each a real object on a real map: Route 104's tree 8, Route 29's tree 90
and Route 24's tree 111. They are planted through the game's own `setberrytree` and read back through
the tree's own `BerryTreeScript`, whose first act is `ObjectEventInteractionGetBerryTreeData`, leaving
the stage the game sees in `VAR_0x8004`; the save's bytes are only a cross-check of that reading, and
every reading is taken after walking up to the tree and pressing A.

Two setup details the suite asserts rather than assumes. `setberrytree` is
`PlantBerryTree(..., allowGrowth = FALSE)`, which sets `stopGrowth` -- right for the new-game seeding
it exists for, wrong here, so the suite clears that one bit, which is the only thing that differs
from the player's own planting path. And a fresh save's `lastBerryTreeUpdate` is still at the epoch
while the console clock reads 8767 days, so the first map load hands `BerryTreeTimeUpdate` twelve
million minutes and blanks every tree in the game; that backlog is burnt off before anything is
planted, so each phase measures only the jump it made.

The expected stages are berry-specific, which is what makes the day phase sensitive to the duration
table at all. A Cheri's `growthDuration` is 12 hours, so 180 minutes a stage: over a day it reaches
BERRIES in 720 minutes, spends the next 720 ripe, then drops the crop and restarts at SPROUTED with
`regrowthCount` 1. A Lum's is 48 hours, so 720 minutes a stage: two stages, TALLER, never fruited. A
year blanks all three, with control back and the field walkable. A day back leaves all three at
PLANTED with their berry intact.

Measured **68/68** on `B6107741`. No bug: every one of these matches upstream pokeemerald.

### `BerryForestPouchGone.lua`

There is no BERRY POUCH in this game. FRLG kept Berries in a separate key item with its own screen
(`src/berry_pouch.c` in pokefirered); this port dropped it. Nothing in the tree gives
`ITEM_BERRY_POUCH`, its `fieldUseFunc` is `ItemUseOutOfBattle_CannotUse`, and Berries live in the
BAG's BERRIES POCKET like Emerald's — which is what the game's own berry-tree scripts call it
(`data/scripts/berry_tree.inc`: "The BAG's BERRIES POCKET is full."). Two ported FRLG scripts were
left naming the dropped pouch at the player, and one of them is live: rescue LOSTELLE in the Berry
Forest with no room for her IAPAPA BERRY and she says "Your BERRY POUCH is full." Same class as
#1131, the Viridian old man's TEACHY TV. (The other, `CeruleanCity_House4`'s Wonder News man, is
dead code — `WonderNews_GetRewardInfo` returns `NEWS_REWARD_NONE` unconditionally, so his script
can only ever reach the "no news" line and never a `giveitem`.) No suite had read what LOSTELLE
says, and no suite covered the BERRY POUCH.

The suite plays her rescue twice on one fresh save, by real input both times. Each pass walks the
197-step forest path from warp 0 to the tile below her and fights the HYPNO her script starts with
a pure-A driver (a Lv100 Mewtwo whose move 1 is Psychic). Pass A fills all 46 Berries slots with
distinct Berries other than IAPAPA, so the script's own `giveitem ITEM_IAPAPA_BERRY` fails and
takes the no-room arm. Pass B clears the rescued and hide flags and empties the pocket, walks the
same path and mashes every button through the scene: the Berry must actually arrive, which proves
pass A read the full-pocket arm and that the fix does not touch the give path.

**Oracle:** every field message the scene prints, decoded out of `gStringVar4`; plus the Berries
pocket read where `AddBagItem` keeps it, control back, a walkable field, and no crash screen.

**Trap.** The forest path is not the one the blockdata alone gives. Eleven cuttable trees and three
item balls stand on cells the layout calls open, and a straight run east along y=23 walks into the
tree at (38,23). `pw-s18/scratch/comms2/path.py` floods the map with ValidateReachability's own
rules *and* the object-event tiles, which is where the 197-step route comes from.

**Trap.** Page with B, not A, and give the battle a frame budget rather than an iteration count: a
first draft spent its whole 900-iteration budget inside the HYPNO fight and never reached the line
under test.

**Discrimination:** unfixed **20/21** on ROM `E2F34F707F155077C877334FF83B9121` — box 4 read "Your
BERRY POUCH is full." while box 9 of the same scene read "TOSH put away the Iapapa Berry in the
BERRIES POCKET". Fixed **21/21** on ROM `1F755C970CB571CEA552F3EE2694831C`. Issue #1137. Knob:
`PW_BFP_SEED` (default 52846).

### `TownMapSafariFerryUnderwater.lua`

The TOWN MAP key item's screen (`src/field_region_map.c`) opened from the places a player cannot
simply walk out of: afloat on the S.S. AQUA, inside the Magnet Train's Goldenrod station,
underwater off Route 124, in the Battle Frontier, and inside all three Safari Zones — Hoenn's,
Kanto's FRLG zone (`MAPSEC_KANTO_SAFARI_ZONE`) and Johto's HGSS zone (`MAPSEC_SAFARI_ZONE_GATE`).
`TownMapScreenStress` plays this screen in the Hub, Hoenn, Johto, Kanto and the Sevii Islands and
`RegionMapAnywhereStress` plays the Story, Fly and PokeNav maps from odd places, but nothing had
opened this screen in a step-limited zone, on a vessel or below the sea.

With the TOWN MAP registered to Select, each stop opens the screen with real input and checks the
map drawn is the region map that place's region uses, that the cursor opens on the map section the
player's own map declares, that the cursor still reaches all four corners, that the screen survives
a 300-frame mash of every key that does not close it, and that B gives back a settled field on the
same map with the malloc arena byte-for-byte as it was.

**Oracle:** the live `sRegionMap` struct — `regionMapType`, the section id and the name string the
screen has drawn — not a screenshot. The screenshots are kept for the eye: each title window reads
HOENN, JOHTO or KANTO correctly and no stop drew a stray or clipped tile.

**Not a defect.** Underwater is deliberately not its own cell: `CorrectSpecialMapSecId` folds every
`MAPSEC_UNDERWATER_*` onto the surface route above it, so Route 124's underwater map must and does
report ROUTE 124. A first draft asserted `MAPSEC_UNDERWATER_124` and failed on correct behaviour.

**Trap.** Do not close a stop with `F.ensureFree()`. It proves control with a Left/Right step, so
it reports "stuck" in the S.S. AQUA's corridor and on the walled tile a debug warp lands on
underwater (see README section 5); four of the five failures in the first run were that, not the
game. The suite reads `sLockFieldControls` and the map instead.

Measured **85/85**; no defect found. Knob: `PW_TMSFU_SEED` (default 90413).

### `MatchCallRacesBattlesAndDoors.lua`

A random Match Call rolls on the player's own tenth step, so the step it lands on can be the step
that also starts a wild battle or fires a warp. Both races are real and neither had been played:
`PhoneMatchCallRegions` and `MatchCallSafariZonesRefuse` both top `VAR_REPEL_STEP_COUNT` up and
pace a row the layout shows is clear of warps, precisely so nothing interrupts the pacing. This
suite removes both guards and keeps walking. Only the ten-RTC-minute clock gate is stood down
(`sMatchCallState.minutes` held above the local time); the 30%/60% roll, `MapAllowsMatchCall` and
the trainer selection run untouched, and a Lightning Rod Rhyhorn lead doubles the roll.

**A — Route 110 tall grass, no Repel.** 300 steps along a row with eleven tall-grass cells.
Encounters and calls compete for the same step. Every battle is fled on the spot and the walk
resumes; a call that rings must still play out and hand control back. Measured 19 rings against 2
wild battles, every ring answered and control back each time.

**B — the Mossdeep Pokemon Center doorstep.** 200 steps on and off the door, 199 map loads, clock
gate open the whole way, and no call rang — which is the finding, not a gap.
`ProcessPlayerFieldInput` runs `TryStartWarpEventScript` before `TryStartStepCountScript`
(`src/field_control_avatar.c:724` and `:728`), so a step that lands on a warp tile returns on the
warp and never reaches the roll; the step counter is not advanced either, so no roll is lost. The
other half of the walk is inside the Center, where `MAP_TYPE_INDOOR` fails
`Overworld_MapTypeAllowsTeleportAndFly`. The ring-on-the-warp-frame race is not reachable from the
field at all, and the suite asserts that ordering rather than assuming it.

**Oracle:** `StartMatchCall`'s own `ExecuteMatchCall` task live in `gTasks` for a ring — not "the
field controls are locked", which a battle and a warp both read as. Plus no crash screen, control
back, a walkable field, and money and the five registrations unchanged across each segment.

**Trap.** Flee with no directional press. Pin `gActionSelectionCursor` to RUN (3) and
`gMoveSelectionCursor` to 0 and press only A: a stray Right/Down drifts the battle menu and
strands CB2 in a submenu (README section 8), which is how the first draft hung in a Route 110
encounter.

**Trap.** On the doorstep `not F.ow()` means a map load, not a battle — the fade out, the load and
the fade in all run under `CB2_LoadMap`. A second draft counted 99 of them as wild battles.

**Trap.** The step budget can run out on the frame the player steps onto the door, so the last
recorded position is a warp tile with a load already in flight. `settleOffWarp` walks one tile
clear before the verdict is read; without it the segment's control and walkable checks both fail
on correct behaviour.

Measured **16/16** on ROM `1F755C970CB571CEA552F3EE2694831C`; no defect found. It fits the sweep's
default frame budget. Knobs: `PW_MCRACE_SEED` (default 31771), `PW_MCRACE_GRASS_STEPS` (300),
`PW_MCRACE_DOOR_STEPS` (200).

### `MatchCallOnIceAndBike.lua`

`TryStartMatchCall` sits outside the forced-movement guard in `TryStartStepCountScript`
(`src/field_control_avatar.c` — the `if (!(gPlayerAvatar.flags & PLAYER_AVATAR_FLAG_FORCED_MOVE) &&
!MetatileBehavior_IsForcedMovementTile(...))` block closes before it), so on paper a random trainer
call can start on a tile the player neither chose nor can stop on. It can also start while the
player is on a bike, a different avatar state machine. Neither had been played: every Match Call
suite before this one paced a plain walkable row on foot.

**Ice — no call can ring, and that is the finding.** Ice Path B2F (94,9), 220 slid tiles, the clock
gate open throughout, zero rings. Every ice tile in this game is on a cave floor, and the Ice Path
is `MAP_TYPE_UNDERGROUND`, which `Overworld_MapTypeAllowsTeleportAndFly` refuses — it passes only
ROUTE, TOWN, OCEAN_ROUTE and CITY — so `MapAllowsMatchCall` turns the roll down on every one of
those tiles. The forced-move path is dead for Match Call because the one terrain that uses it is
dead for Match Call. The suite asserts both halves: the map really is a refused type, and nothing
rang. A first draft asserted the opposite and failed on correct behaviour.

**Bike — calls ring and the ride survives them.** Route 110's warp-free row on the MACH BIKE, used
out of the Bag by real input (the item submenu's first entry is USE, so no Select registration is
needed). 13 rings in 220 steps, every one answered, control back each time, and the avatar still
carries `PLAYER_AVATAR_FLAG_MACH_BIKE` afterwards — a call that silently dismounted the player
would be a visible change of state.

Wild battles are held off in both segments (`VAR_REPEL_STEP_COUNT` topped up); the
call-versus-battle race belongs to `MatchCallRacesBattlesAndDoors`.

**Oracle:** `ExecuteMatchCall` live in `gTasks` for a ring, `gMapHeader.mapType` for the refusal,
and `gPlayerAvatar.flags` for the mount. Mid-slide is read from
`PLAYER_AVATAR_FLAG_FORCED_MOVE`, with a position drift under no input as the second reading.

**Trap.** Do not warp into Ice Path B3F and pace freely: a slide ends on a ladder and the segment
is over four tiles in. `pace` takes a rehome callback that warps back and keeps sliding.

**Trap.** Pick the row direction once and keep it until a wall or an end turns it round. Choosing
afresh every step rocks the bike between two tiles: an earlier run rang ten of its thirteen calls
from the same tile.

Measured **15/15** on ROM `1F755C970CB571CEA552F3EE2694831C`; no defect found. Knobs:
`PW_MCIB_ICE_STEPS` (default 220), `PW_MCIB_BIKE_STEPS` (220).

### `FastWaterSurfRefusal.lua`

Stress pass 18, lane `fieldmoves2`. Fast water (`MB_FAST_WATER`) reaches the player only on the
FRLG-ported Kanto maps, and `GetInteractedWaterScript` (`src/field_control_avatar.c`) answers it
before the Surf branch, so facing it on foot always runs `EventScript_CurrentTooFast`: "The current
is much too fast! SURF can't be used here…". Four Island's west beach has two such sand tiles,
(5,6) and (5,9), both of them a tile an ordinary walk reaches.

The refusal belongs to the tile, so the suite presses A there with three party shapes that differ
only in where a Surf user sits: a Lapras that knows SURF alone, a Caterpie ahead of that Lapras,
and a Caterpie alone. Each case gives the player all eight Kanto badges first, so nothing in the
answer can be a badge gate, reads the message out of `gStringVar4`, and asks
`checkfieldmove FIELD_MOVE_SURF` itself where the Surf user sits (0, 1 and `PARTY_SIZE`) so the
case is pinned to its party shape whether or not the refusal still looks at it. It then asserts the
player did not move, is not surfing, has control and can walk away. Seafoam Islands B3F's ordinary
deep water is the control: the same party there must still be offered SURF.

The guard in `EventScript_CurrentTooFast` compared that slot against `FALSE`, which is slot 0, so
the one party shape it silenced was the ordinary one, a Surf user leading. Pressing A at the sea
then did nothing at all: no sound, no message, no prompt. pokefirered, which these maps and this
message come from, prints it with no party check at all, and the guard has been dropped to match.
**Discrimination:** unfixed 48/50 (both lead-surfer cases print nothing), fixed 50/50, on
`e2f34f707f155077c877334ff83b9121`. `PW_FASTWATER_ONLY=<text>` runs matching cases.

### `SurfWaterfallDiveMash.lua`

Stress pass 18, lane `fieldmoves2`. `WaterFieldMoves` plays Surf, Waterfall and Dive cleanly; this
one plays them badly. Each case starts the move with a real A press at the real prompt and then
hammers A, B, Start, Select, L, R and the D-pad across the whole transition: the Yes/No, the
message, the mount or climb animation and the frames the avatar flags change on. Route 32's pier
for the mount and the dismount, the same pier with the lead Lapras at 0 HP, Hoenn Route 119's falls
for the climb, Route 124 for a dive and a surface.

The mash owns B, so it is allowed to answer a prompt NO; the contract is about what it may not
leave behind. Every case asserts no crash screen, control back, the avatar holding exactly one of
on-foot, surfing and underwater, a field that still moves, and the party count and the lead's HP
unchanged. The Surf cases add the stronger one: after the mash, a clean A press at the shore must
still mount Surf, so a cancelled prompt cannot poison the tile. The fainted-lead case is clean
rather than mashed, since the question there is whether a fainted Surf user carries the player at
all; it does, and it is still fainted afterwards.

Coverage; no defect found: **29/29** at seeds 20518, 1 and 90210 and **33/33** at 31337 (the seed
decides how many prompts get far enough to assert on), on `e2f34f707f155077c877334ff83b9121`.
`PW_SURF_SEED=<n>` reseeds, `PW_SURF_ONLY=<text>` runs matching cases.

### `FieldMoveBadgeMatrix.lua`

Stress pass 18, lane `fieldmoves3`. `src/field_move.c` holds one table, `sFieldMoveBadges[region]
[fieldMove]`, and every field move asks `HasFieldMoveBadge(GetActiveRegion(), move)` before it
does anything. The active region is the persisted campaign region (`SaveBlock2.currentRegion`,
mirrored in `gCurrentRegion`), and every cross-region entry runs `SetCurrentRegion` or
`ResyncCurrentRegionFromMap`, so a player standing in Kanto is always measured against Kanto's
eight badges. Three cases, one per region, each inside that region's own Flash-dark cave (Granite
Cave B1F, Rock Tunnel 1F, Dark Cave south), since the badge test happens before `SetUpFieldMove`
and the cave is the one place where exactly one of the ten moves can succeed.

`JohtoBadgeFieldMoves` plays Johto's gates against real field targets and `TmHmTeachStress`'s
`field` segment plays Cut across the three regions; what is new here is every HM in every region,
both ends of each gate, and the two field moves that are switched off at build time.

Segments. `iso` fills the other two regions' banks and empties this one: all eight HMs are still
refused, so no region's badges reach another's gate. `edge` walks each HM's own index, taken from
the region's source game rather than from the table under test (FireRed for Kanto, Emerald for
Hoenn, pokemonHnS for Johto): `idx` badges refuse and `idx + 1` allows. FLASH is the move the cave
lets through, so its allowed case asserts the cave really lights (`FLAG_SYS_USE_FLASH`) rather
than a message. `cfg` selects ROCK CLIMB and DEFOG with all 24 badges held.

Oracles: the party menu's two refusals read differently, as `TmHmTeachStress` found. The badge
refusal hands `gText_CantUseUntilNewBadge` to `DisplayPartyMenuMessage` raw and parks on
`Task_ReturnToChooseMonAfterText`, so nothing reaches `gStringVar4`; a field refusal expands into
`gStringVar4` and parks on `Task_CancelAfterAorBPress`. SURF and FLASH are a third shape, their
own refusals being raw too. The task is therefore the oracle for "was this a badge refusal". The
lead knows exactly four field moves, which fills the action buffer, so the
`QOL_FIELD_MOVES_NO_TEACH` rows are never appended and row N is move slot N.

Trap: `F.selectStartIcon` steps Left and Right up to a dozen times each, so a swallowed Start
press walks the player, and one step in a cave is a wild encounter that eats the rest of the run.
Each cell re-arms a Repel before it opens the menu.

The gates held: **61/65** in every region on `e2f34f707f155077c877334ff83b9121`, with the four
failures all in `cfg`. `OW_ROCK_CLIMB_FIELD_MOVE` and `OW_DEFOG_FIELD_MOVE` are FALSE, so
`IsFieldMoveUnlocked` answers no for those two forever, and `CursorCb_FieldMove` was reading that
no as "no badge yet" and promising a badge that does not exist, for a row a Hoothoot that learnt
Defog at level 15 puts in front of the player. The fix picks the message by what the lock is: the
badge line for the eight HMs (the condition the comment above the test already named), and the
row's own `PARTY_MSG_CANT_USE_HERE` for a field move switched off at build time.
**Discrimination:** `cfg` is **0/4** unfixed and **4/4** fixed. `PW_FMBM_ONLY=<text>` runs
matching segments.

**Facing half (stress pass 19, lane `badgefacing`).** The `...Facing` rows press A at the field
target itself, the half pass 18 only read. `REGION` is the campaign. Each row stands at one tree,
rock and boulder per region; play reaches another region's maps only through the hub gate, which
sets the campaign, so those cross cells stage the campaign by hand, and the Battle Frontier shore
is the one cross-campaign spot real play reaches. Eight cells per target: no capable Pokemon with
the badge and with the tool item, no badge, only another region's badges, this region's other
seven badges, the tool item alone, the badge with a Pokemon that can learn the move (answered
NO) and one that knows it (answered YES). Oracles are the exact text, whether any script ran
(`sGlobalScriptContextStatus`, `sLockFieldControls`), and the end state: the tree or rock gone
and its tile walkable, the boulder pushed, the player surfing, up the falls, underwater on a
`MAP_TYPE_UNDERWATER` map and back on Route 124.

Water follows the engine, not the object scripts. A at a shore runs `EventScript_UseSurf` only
when Surf is unlocked and the party can surf; otherwise nothing runs, as in Emerald and FireRed. A
waterfall says "A wall of water..." when locked. Dive and its B underwater run nothing when
locked. Whirlpools (Route 41, Dragon's Den) check the Johto Glacier Badge whatever the campaign
and ask for no Pokemon, as pokemonHnS does; YES slides the surfer three tiles over the quad and
back. Headbutt trees check the Ilex Forest tutor flag and a Pokemon that knows or can learn
Headbutt, and no badge. `JohtoWhirlpool` and `JohtoHeadbuttTrees` already play the plain refusal
and use; the matrix adds the other banks' badges, the seven-badge gap, a party that cannot learn
the move, the slide back and the campaign split. The dark caves (Granite Cave B1F, Rock Tunnel 1F, Dark Cave) darken and
run no script: Flash has no facing or map prompt. Rock Climb and Defog are off at build time and no
tileset holds an `MB_ROCK_CLIMB` metatile, so neither has a target.

Traps: the follower jumps to the obstacle and walks the player back one tile, so a cleared tile
is reached with `F.leg`, not one step. The question's first page ends in `\p`, which waits for a
press even at Instant speed. Holding Up while already facing a waterfall steps onto it, and the
current pushes the surfer back facing Down (`ForcedMovement_PushedSouthByCurrent`, as in
Emerald), so the suite turns only when not facing the falls. The bag's error boxes
(`HandleErrorMessage`) read only A, so the mash settler answers that one box with A.

**Bug found:** the Goldenrod Department Store rooftop's floor beside the stairs (7F and 7F night,
(23,6)) carried pokemonHnS's Headbutt-tree behaviour on `shop_rooftop` metatile 1, so A there
printed "Mew used Headbutt!". The `rooftop floor` cell fails on the master ROM and passes with the
attribute set to `MB_NORMAL`. About 52,000 frames per facing row and 31,000 for the mash row.
### `PikeLostRunStreakWrites.lua`

Stress pass 18, lane `frontier5`. The open question `PikeChampionLoss` left behind: a lost Battle
Pike challenge entered one room, cleared none, and the Pike's win streak and record still moved
0 to 1. Lane frontier4 logged the two values rather than asserting them, because nothing had
watched the field. This suite watches it and names the writer.

**There is no watchpoint to arm.** `mgba_shim.lua` keeps mGBA's core object private and exposes no
debugger, so `pike_challenge.lua`'s new `watch` option samples
`SaveBlock2.frontier.pikeWinStreaks[lvlMode]` once a frame instead and, at every change, logs the
frame, the map underfoot, how many battles the run had seen, the live `gSaveBlock2Ptr`, the main
callback and the live `sGlobalScriptContext.scriptPtr` -- which names the writer, because a
script-driven write leaves the pointer inside the label that did it.

**Verdict: design, and upstream's, measured rather than argued.** The run logs exactly ONE write:

```
STREAK 0 -> 1 at frame 1319 on 26/36 (battles=0 inBattle=false scriptStatus=0
  scriptPtr=0842546B sb2=02014368 cb2=08190CE0 ow=true)
```

`0842546B` is `BattleFrontier_BattlePikeThreePathRoom_EventScript_WarpNPCRoom +10`, which falls
straight into `_EventScript_RoomWarp`, and `08190CE0` is `CB2_Overworld`. So the `+1` is **the
three-path room's own door pick**, written as the player steps through an arch, with the run's
battle count still zero. The Pike counts FOURTEEN rooms in a challenge, not seven (`NUM_PIKE_ROOMS`
is 14, and `GetCurrentFacilityWinStreak() / NUM_PIKE_ROOMS` is the challenge number): the door pick
is one and the room behind the arch is the next, which is why `_EventScript_RoomWarp` and each
room's `_EventScript_Exit` each raise it and a won challenge adds exactly 14 for seven rooms. A run
lost in room k carries k door picks and k - 1 room exits and reads `2k - 1`; lost in room one it
reads 1. `git diff` against the project's initial pokeemerald-expansion import shows
`data/scripts/battle_pike.inc`, `BattleFrontier_BattlePikeLobby/scripts.inc` and
`src/battle_pike.c` byte-identical, so the counting is upstream's.

**★ The first run of the watch found an artifact, not a second write.** It logged a `1 -> 0 -> 1`
pair on consecutive frames with the script context WAITING at the same address both times -- which
no script command can do. Logging `gSaveBlock2Ptr` with every sample settled it: the pointer moved,
`02014368 -> 0201434C`, under `cb2 = CB2_InitBattle`. `MoveSaveBlocks_ResetHeap`
(`src/load_save.c:251`) backs the save blocks up into `gHeap`, slides all three to a new random
base, and only then copies the data back, and `CB2_InitBattle` runs it on every battle entry
(`src/battle_main.c:514`). A once-a-frame sampler can land between the slide and the copy-back and
read the old occupant of the new address. The watch now counts a change as a write **only while
`CB2_Overworld` owns the screen**, which loses no real write -- `pikeWinStreaks` has exactly three
writers, `SetBattlePikeData` (`src/battle_pike.c:656`, reachable only as
`BATTLE_PIKE_FUNC_SET_DATA` through the `CallBattlePikeFunction` special) and the two zeroing paths
at `src/battle_pike.c:1616` and `src/frontier_util.c:1891`, and all three run from script specials
-- and every change seen under another callback is recorded as a TRANSIENT and **asserted** to lie
within two frames of a relocation, so the artifact is proven rather than hidden. The trap is now in
`test/overworld/README.md` section 3, because it applies to any suite sampling a save field across
a battle.

The checks hold the ROM to that story rather than restating it: every write is a single step up, no
write lands inside a battle, the writes on the three-path room number exactly the rooms entered,
the writes inside a room number one fewer, the ending streak is `2k - 1`, the record only ever
holds the streak the run reached, and the first write of all lands on the three-path room with the
run's battle count still zero. A battle that wrote the field would fail three of those at once.

No champion setup: the question is the Pike's own room counting and does not touch the campaign, so
this runs on the fresh game inside the sweep's default frame budget. `PikeChampionLoss` remains the
champion-state version of the same loss, and its own manifest paragraph no longer calls the `+1` an
open question.

### `PyramidWildLossNoBlackoutFee.lua`

Stress pass 18, lane `frontier5`. #1125's other half. Lane frontier4 found that
`BattleScript_LocalBattleLostPrintTrainersWinText` sent any battle reaching it without
`BATTLE_TYPE_TRAINER` into `BattleScript_LocalBattleLostPrintWhiteOut`, whose first command is
`getmoneyreward` -- the blackout payout. Every jump to that label is a facility battle, so the two
reachable paths were the Battle Pike's wild room and a Battle Pyramid wild battle.
`PikeChampionLoss` proved and fixed the Pike one; the Pyramid one had never been played at all.
`PyramidQuitWithoutSavingPenalty` resets out of a challenge rather than losing it,
`KantoChampionPyramidRound` wins its battle and retires, and `PyramidSevenFloorClimb` climbs.

The walk does not take whatever the floor offers: `pyramid_floor.lua`'s search routes to a tile
beside an object whose `frontier.trainerIds` entry is `0xFFFF` -- a wild Pokemon or an item ball,
never a trainer -- and the suite bumps it. A trainer battle that starts on the way is WON and the
walk goes on, because a trainer loss already ended at `BattleScript_LocalBattleLostEnd_` before the
fix and proves nothing. **★ The money is set to 123,456 first**, well clear of the 120 x 50 = 6000
the eight-badge bracket of `sWhiteOutBadgeMoney` would take, so a charge shows up as a charge
instead of being clamped to an empty wallet and looking like a smaller bug.

**★ The foe is pinned unkillable, `hp` AND `maxHP`, not merely restored.** Restoring the foe's HP
once a frame is what `pike_challenge.lua`'s `steerBattle` does and it is not enough here: a KO
registers inside the frame the damage lands, so the restore comes too late, and a champion's Lv. 50
lead outruns and one-shots a Battle Pyramid wild Pokemon every time. The first version of this
suite read `outcome=1`, a WIN, on **ten consecutive wild battles**, even with the move cursor
cycling the whole 2x2 grid; the hunt-and-retry loop that found those ten is kept, because a win
leaves the player on the same floor with the challenge live and the next wild Pokemon is a few
steps away. Writing `hp` and `maxHP` both makes a win arithmetically impossible. It touches
`gBattleMons`, which is torn down with the battle, so nothing persists into the party or the save
-- and the party and the save are what the post-loss checks read.

**★ An unwinnable battle is still an ESCAPABLE one, and A-mashing runs away.** The action menu is
FIGHT/BAG over POKEMON/RUN, so an A press at whatever the cursor happens to sit on picks RUN often
enough to break the suite outright: with the foe pinned, a **Kanto** champion's hunt spent its
whole 600-step budget without ever losing -- three wild battles, one ending `outcome=4`,
`B_OUTCOME_RAN`. Running ends the BATTLE without ending the CHALLENGE, so the blackout fee this
suite exists to watch is never charged either way and every check after it fails for a reason that
has nothing to do with the fee. The driver now homes the cursor on FIGHT (Up, Left) whenever
`S.ActionInputFunctions` says the battle is asking for an action, and only cycles the move slot
under `HandleInputChooseMove`. It also reads `gBattleOutcome` once more on the frame the battle
hands the screen back, because sampling only while `inBattle()` can miss the outcome entirely --
that is what `outcome=nil` in the hunt log meant.

**Regions played: Johto (the registered case, 46/46) and Hoenn (`--case-name PyramidWildLossHoenn
--env PW_REGION=hoenn`, 46/46).** Lane frontier5 also asked for a **Kanto** champion and it does
not land: 38/46, reproducibly, and the eight failures are all one wedge rather than a finding. The
Kanto run reaches the floor, wins its trainer battle and fights three wild battles (steps 21, 22,
33), then the player stops moving at `26/26 (27,19)` and stays there for all 600 hunt steps. The
pin survives every lever tried on it -- ignoring the item-ball spots, bypassing `P.firstStep`'s
route to the exit, stepping raw directions, and backing out of the party menu -- so it is not the
bump loop and not the router. The readable clue is the text the lobby check scrapes:
`Venusaur is already in battle!`, with two of the three entrants fainted and the third active and
unfainted, which says the run is parked in a battle-adjacent state the overworld will not accept
steps in. **The product behaviour this suite exists to prove is region-independent** -- the
blackout-fee charge is in the Pyramid's own loss path, not in anything a champion's region
touches -- and it is proven twice, so the Kanto gap is a harness limitation, not an untested
behaviour. Anyone picking it up should start from that string and from `(27,19)`.

**Oracle:** the loss moves no money, it ends in the Battle Pyramid lobby and not at a Pokemon
Center, the lobby hands the bag back in words, no Battle Point is paid, the challenge status is
cleared, the Pyramid's win streak never moved (`IncrementWinStreak` runs per FLOOR climbed, in
`BattlePyramid_WarpToNextFloor`, and this run climbs none), `STREAK_PYRAMID_50` is cleared, every
Pokemon comes back the same one at the same level and healed, only the three that entered have their
held item cleared (`ClearPyramidPartyHeldItems` clears exactly those three), and the campaign, the
eight badges in their own bank, the empty other banks, the champion flag and HARD difficulty all
survive.

**#1125's Battle Pyramid half was real, and the one-line fix covers it.** The same run against the
frozen pass 17 ROM (md5 `e2f34f707f155077c877334ff83b9121`) reads
`123456 -> 117456` -- exactly `sWhiteOutBadgeMoney[8] * 50 = 120 * 50 = 6000` -- and against this
branch reads `123456 -> 123456`. That is the whole reason the money is set to a round 123,456
first: on an ordinary wallet the charge would have clamped to empty and looked like a smaller bug.

**It also found #1134 on its first completed run.** Losing the battle left the player standing on
the Pyramid floor in front of a resumable crash screen,
`SRC/SCRIPT.C:79: LEAVING SCRIPT WHILE A WARP IS IN PROGRESS!`, whose two frames resolve (through
the 0x0A ROM mirror) to `ScrCmd_end +17` and `StopScript +41`. The Pyramid floor's `OnResume`
warped the player out on a lost battle, and an `OnResume` script is run by `RunScriptImmediately`,
which executes the whole script inside one call; `waitstate` only flags the **global** script
context, so it cannot wait there, and execution ran straight on to the script's `end` with the warp
still queued. The warp now happens from the floor's `OnFrame` table, where the global context runs
and `waitstate` does what it says, which is how every other Frontier lobby already drives
`CHALLENGE_STATUS`. `BattlePyramid_Retire` still calls `EventScript_WarpToLobbyLost` directly and is
untouched, because it already ran in the global context. **Discrimination:** **39/46** before the
fix (md5 `4da137534f3ffe3d6493dd44963b721f`), **46/46** after (md5
`f546f743f4b8cf2516dd61474dbdcd43`), and **38/46** on the frozen pass 17 ROM, so the crash predates
pass 18. A trainer loss in the Pyramid takes the same `B_OUTCOME_LOST` branch.

### `ChampionMidChallengePause.lua`

Stress pass 18, lane `frontier5`. A champion pausing a Battle Dome, Palace, Arena or Factory
challenge in the middle: Rest, save, the soft reset the save forces, Continue, and the rest of the
challenge played out. `FrontierFacilityStress` takes the Rest in the Arena, the Palace and the Dome
and `FactoryModesStress` in the Factory, all four on the fresh game's own campaign -- no badges, no
champion flag, NORMAL difficulty. A champion's state is the one a save and a Continue can lose,
because the Battle Frontier is a Hoenn map section while the campaign is the persisted region the
player last crossed into, and Johto's badge bank lives in SaveBlock3. Only the Tower's Rest had ever
been taken by a champion (`KantoChampionTowerModes`'s `tower_open_rest`).

**★ The party is not made to read as traded in a case that Continues.** `champion_facility.lua`
rewrites the save's trainer id so the obedience cap applies at all, and a full save with a rewritten
trainer id comes back from Continue with no party; the reset cases are now excluded from that for
the same reason the Rest cases already were.

### `ChampionMidChallengeResetNoSave.lua`

Stress pass 18, lane `frontier5`. Every Frontier lobby warns that "if you don't save before
interrupting, your challenge will be ruled a loss", and only two suites had ever taken it up:
`FrontierFacilityStress`'s `dome_reset_on_tree` and `FactoryRentalStress`'s reset on the swap
screen, both on the fresh game's own campaign. **The Arena and the Palace had no reset point at
all**, because `frontier_facility.lua` only armed the soft reset on the Dome's tourney tree and the
Factory's swap screen, two screens the other facilities never show. The driver's new `resetAtMenu`
holds the four-button reset on the **between-battle board** instead of picking its Rest row, which
is where a player would quit.

The Arena and Palace battle rooms have no `CHALLENGE_STATUS` `OnResume` of their own, unlike the
Battle Pyramid floor which warps itself out, so what has to catch this is the save the challenge
took on the way in -- the lobby's. Continue must land in the lobby and the lobby's own `OnFrame`
table must run the "didn't save" ending: streak 0, no Battle Point, the party byte-identical. On top
of that the champion reads: the campaign, the eight badges in their own bank, the empty other banks,
the champion flag and HARD difficulty all have to survive a reboot out of a live challenge.

**★ A reset case that never resets still passes most of its own checks**, which is how this one
read 84/88 twice while `palace_reset_at_board` and `arena_reset_at_board` quietly played their
challenges out: "soft reset hit its screen" was false and the player was still standing in the
battle room, but the streak and Battle Point checks after it were satisfied by a run that had
simply not finished. **The cause was the idle press, not the menu test.** The driver pressed B
instead of A for the whole of a `resetAtMenu` case, and the between-battle board is opened by
talking to the attendant -- so `liveMenu()` never returned anything and the reset branch was
unreachable. B is right only *after* the reset, where an A press on the frame the lobby's "didn't
save" script hands control back takes a whole new challenge (the trap
`PyramidQuitWithoutSavingPenalty` lost its first run to); the press is now
`(c.resetAtMenu and resetDone) and "B" or "A"`. The menu test was widened from `k == "multi"` to
any live menu in the same pass, which is correct on its own terms but fixed nothing by itself.
Only `palace_reset_at_board` and `arena_reset_at_board` set `resetAtMenu`, so neither change
touches the Dome's tourney tree or the Factory's swap screen.

### `PyramidMiddleFloorRestAndLateLoss.lua`

Stress pass 18, lane `frontier5`. What was left after lane frontier3's `PyramidSevenFloorClimb`,
which climbs all seven floors and wins: nobody had paused a challenge anywhere but floor one, and
nobody had lost one deep in the Pyramid. A pause on floor one is the easy case -- the save has
nothing to carry but the challenge itself. A pause on floor three has to bring the floor number, the
Battle Bag's contents, the win streak and the three entrants back through a core reboot, and a
champion's badge bank with them.

Three things it plays that nothing had: **REST on floor three** and the Continue after it; a **full
Battle Bag** (ten slots, `PYRAMID_BAG_ITEMS_COUNT`) met by a real item ball; and a **loss on floor
four**, which must end in the Pyramid lobby with the player's own party back, the money untouched,
no Battle Point paid and the streak still holding the floors the run really climbed.

**★ `PYRAMID_BAG_ITEMS_COUNT` is a count of SLOTS, not of items, and the first run of this suite
asserted the wrong contract.** The floor handed over a Hyper Potion the bag already held, so it
stacked -- `30x1` became `30x2` -- and three checks failed at once on a bag that had behaved
correctly: "a full Battle Bag took no eleventh item", "the floor says in words that there is no
room" and "the item ball the full bag refused is still standing there". The suite cannot choose
what the floor drops, so it now asserts what holds either way -- never more than ten slots, and no
new slot id -- and then branches on the case it actually got: a stack must take the ball off the
floor, a new item id must be refused in words with the ball still standing, because
`BattlePyramid_FindItemBall` only calls `pyramid_hideitem` when the pick-up took.

**★ `gSaveCounter` is not evidence that REST saved.** It lives in RAM, the soft reset reinitialises
it, and the read after Continue came back 0 against 2 before -- a failure that said nothing about
the save. The check is gone rather than relaxed: what proves the save is the resume itself, the
floor index, the three entrants, the Battle Bag, the win streak and `STREAK_PYRAMID_50` all coming
back. The late-floor loss also needs the unkillable-foe pin from `PyramidWildLossNoBlackoutFee`
(`hp` **and** `maxHP`), because restoring HP once a frame is too late: a KO registers inside the
frame the damage lands, and the battle kept reading `outcome=1`, a win.

**★ A battle you cannot win is not a battle you have lost, and on a Pyramid floor the difference is
whether a trainer is standing in it.** With the foe pinned, the late-floor battle still ended
`outcome=nil` twice and `outcome=4` -- `B_OUTCOME_RAN` -- once: a wild Pyramid battle
(`typeFlags=00200004`, no `BATTLE_TYPE_TRAINER`) can be **fled**, and mashing A through the battle
menu eventually lands on RUN, which ends the battle without ending the challenge and leaves the
player on the same floor. The suite therefore hunts: it loses whatever the floor starts, and on any
non-`B_OUTCOME_LOST` result rebuilds the floor reader and goes looking for the next battle. The run
that passes loses battle 4, a trainer (`typeFlags=0020000C`), which cannot be run from. Pinning the
foe also does not make the turn **advance** -- a move slot with no PP re-opens the same menu
forever -- so `fightItOut`'s losing branch cycles the slot off `HandleInputChooseMove` the way the
wild-loss driver does.

The climb is `pyramid_floor.lua`'s search with the seven-floor climb's three hard-won rules kept:
wait for the NEXT floor to hand the field over before reading its grid, top the party's PP up as
well as its HP, and press A only inside a battle, never B. One Pyramid challenge is one run from the
lobby onwards, so this cannot be split by `PW_CASE_NAME`; registered `manual`, wants
`--env PW_MAX_FRAMES=700000`.

### `ChampionApprenticeAndScott.lua`

Stress pass 18, lane `frontier5`. Two Battle Frontier people nothing had ever spoken to, met as a
champion. `grep -rl Apprentice lua/` finds only `LiveSignsStress`, which clears the Johto
overworld's unrelated hide flags; `grep -rl Scott lua/` finds only suites that name the tile he
stands on so they can walk around him.

**Neither case seeds a flag**, which is the point of playing them rather than reading them:
`BattleFrontier_BattleTowerLobby_OnTransition` clears `FLAG_HIDE_APPRENTICE` and runs
`apprentice_setgfx` on every entry while `FLAG_DAILY_APPRENTICE_LEAVES` is clear, so a fresh save
shows the Apprentice at (1,5) with no setup at all; and `EventScript_Scott` takes its
`WelcomeToFrontier` branch while `FLAG_SCOTT_GIVES_BATTLE_POINTS` is unset, which is the fresh-save
state. Where a flag would normally be asserted the suite **walks out and walks back in and plays
the conversation a second time**, because that is what the flag is for and it is observable: the
Apprentice has to be gone, and Scott has to hand over no second helping of Battle Points. **★ A
warp to the map you are already on no-ops and leaves the debug menu open**, so each return trip
goes out through the Frontier's own outside map first.

**Oracle, apprentice:** he is standing there unseeded; the first-meeting pages ask to be taught;
both menus come up live and are taken by **reading menu.c's cursor** (`F.pick`) rather than
counting blind Downs, so a changed row order fails instead of silently picking the other level
mode; row 0 (`gText_Lv50`) lands as `PLAYER_APPRENTICE.lvlMode == APPRENTICE_LVL_MODE_50`, which is
worth naming because `apprentice_setlvlmode VAR_RESULT` copies `VAR_RESULT` into `VAR_0x8005` and
then does `addvar VAR_0x8005, 1`, so the menu row and the saved value are deliberately off by one;
`apprentice_shufflespecies` filled his `speciesIds`; no Battle Point and no money moved; and the
second entry does not bring him back.

**Oracle, scott:** the welcome runs, `GiveFrontierBattlePoints` pays 1 to 4 Battle Points by
`VAR_SCOTT_STATE` and says so in words, the **money is untouched** because BP and money are
different currencies and the script moves only one of them, and a second visit pays nothing and
mentions no Battle Points -- it falls through `CheckGiveItems` to `RandomComment`, having no
symbols and no fifty-win Tower streak. On top of both, the champion reads once at the end: the
campaign, the eight badges in their own bank, the empty other banks, the champion flag and HARD
difficulty all survive two conversations and four warps.

**★ An object event only exists while it is inside the spawn window around the camera**, so where
you stand decides whether `F.objdump()` can see an NPC at all. The first version read for the
Apprentice from the lobby's warp tile at (12,9), eleven tiles from his (1,5), and found nothing for
a man who was standing right there. Worse than the one failure: the matching "he is gone after the
second visit" check then **passed for the same empty reason**, so a vacuous presence oracle was
paired with a vacuous absence oracle. Both reads are taken from (1,6) after the walk now, and both
log `objectList()` so an empty window is distinguishable from an empty tile.

### `CoinDeskBuyEdges.lua`

Stress pass 19, lane `coins`. The two coin desks that sell for money, played with real menu input.
`CeladonCoinCaseRegions` and `EconomyStress` cover a few of their edges and never read a line the
clerk says; this suite reads every last line from `gStringVar4` and compares it whole. The COIN
CASE is found in the Goldenrod Underground with real input, so both desks see a case from another
region; only the wallet and the coin balance are seeded. Celadon is asked with no case (her own
refusal after the row is picked, and her "No?" for B) and Mauville is asked with none (refused
before the list opens). With the case, each desk is asked at money 0, 999 for 50 coins, exactly
1,000, 9,999 for 500, exactly 10,000, 99,999 for 5,000, then with 9,950 coins held: 50 and 500
coins must each fill the case for 980, 979 must be refused and exactly 980 must fill it to the
last coin; 9,999 held is a full case even with money 0; B and EXIT decline. Three seeded mashes per
desk (`PW_COIN_DESK_SEED`, default 19) run 6 to 10 talks in a row and require, in every talk, 20
per coin gained, a case at most 9,999 and a last line that matches what happened to the coins.
`PW_COIN_DESK_SPEED=<0..3>` sets the text speed (default Instant); `PW_COIN_DESK_ONLY=<text>`
runs matching cases. About 22,000 frames.

**Measured:** 216/216 on master `6d0560b0c8` (ROM `a60810c0`) at seeds 19, 7 and 5, and at text
speeds Slow, Mid and Instant; no defect found. With `BuyGameCornerCoins` charging the whole block
again (`cost = gSpecialVar_0x8004 * GAME_CORNER_COIN_PRICE`) it scores **204/216**: both desks
charge 1,000 or 10,000 for 49 coins, refuse 980 for the fill, and the mashes catch the overcharge.

### `PrizeCounterEdges.lua`

Stress pass 19, lane `coins` (issue #1140). Prize counters at the edges no suite played. Mauville's
doll counter: no COIN CASE (the welcome and nothing else), 999 coins (refused, back to the list),
exactly 1,000, three dolls in one talk, NO at the confirmation, B on the list, a full doll shelf
in `gDecorationInventories` ("no room left for another TREECKO DOLL", coins kept) and a seeded mash
with room for three (`PW_PRIZE_SEED`, default 23) that may spend only 1,000 per doll. Mauville's
TM counter: 1,499 and 1,500 for TM32 and a TM pocket filled with other TMs ("The BAG is full",
coins kept). Celadon's item counter with 999 Smoke Balls held: a full Items pocket refuses and keeps
the coins, and a free slot takes a 1,000th for exactly 800 in a second stack. Goldenrod's Pokemon
counter: ABRA at exactly 120 into the party, a full party with every box full (refused in the
Weather Institute line, coins kept) and one free box slot (ABRA to box 14 for every coin).

**Every row quotes its price.** The Mauville doll and TM rows and Goldenrod's five Pokemon rows are
each bought at 9,999 coins, and the coins taken must equal the price the row's own text quotes.
The rows are read from `sMultichoiceLists`, found by their first words rather than an enum value.
Goldenrod's `MultichoiceList_PrizeMons` was written to replace a `MULTI_YESNO` alias (e8458b5b2f)
with names only, so the menu showed ABRA, CLEFAIRY, WOBBUFFET, DRATINI and PORYGON and no cost;
pokemonHnS quotes each one (`gText_Abra`, `"ABRA{CLEAR_TO 0x40}120 COINS"`). `PW_PRIZE_ONLY=<text>`
runs matching cases. About 13,000 frames.

**Measured:** master **61/66** (each Goldenrod row quotes no price; ROM `a60810c0`); fixed **66/66**.
The Goldenrod confirmation plays SE_SHOP and redraws the coins box before `givemon` even when the
boxes are full and nothing is taken; pokemonHnS orders it the same way, so that is left alone.

### `RouletteAndSlotsEdges.lua`

Stress pass 19, lane `coins`. The roulette tables, which no suite had played, and the slot machines
at their coin edges, all with real input after a coordinate warp and a seeded balance. Mauville's
table 1 (minimum 1) and table 2 (minimum 3) and Goldenrod's table: 0 and 2 coins refused in the
table's own words with the coins kept, B at the minimum-wager question, 1 and 3 coins played to the
end, 9,990 for twelve balls, 9,999 (the first ball costs one coin and a win stops at 9,999), and one
ball per visit from 9,998 at table 2 until a win, which must stop at 9,999 rather than reach 10,004.
The bet grid is driven by a seeded mash (`PW_TABLES_SEED`, default 29). The coins live in the
roulette task (`data[13]`) until the game ends, so the count is read at every "Keep playing?" and
must stay within 0 to 9,999, and the saved coins after the fade must equal the count shown where B
quit, or fall below the minimum when the coins ran out. A save beside table 1, a talk, a bet and a
soft reset while the ball spins must Continue at the table with the saved 500. Slots: Mauville's
machine 0 at 0, 1, 2 (a max bet refused), 9,998 and 9,999 coins and through a mash of A, B, Start,
Down and R, and Celadon's machine 5 at 0, 1 and 9,999 after its "Want to play?". Every case must
hand back a walkable field with no crash screen. `PW_TABLES_ONLY=<text>` runs matching cases. About
42,000 frames.

The refusal and the NO leave the script context waiting with the field unlocked, because
`special PlayRoulette` carries an implicit `waitstate` and those paths never resume it. The
expansion does the same (`data/specials.inc:181`, `src/roulette.c:3400-3419`) and the player is not
held, so those cases check the field lock and a walk instead of the script context.

**Measured:** 86/86 at seed 29; no defect found. With `Task_GivePayout` stopping at `MAX_COINS + 50` instead of
`MAX_COINS` it scores **82/86**: table 2's counts reach 10,004 and 10,031 and Goldenrod banks
10,017.

### `EggGiftOfferEdges.lua`

The four Egg gifts through each giver's own script: the Lavaridge Wynaut Egg, Elm's aide's Togepi Egg in
the Violet City Pokemon Center, the Route 34 Day Care son's Odd Egg and the Five Island Water Labyrinth
gentleman's Togepi Egg. `CapacityArrivals` plays three of them with every box full and `JohtoTradeOddEgg`
plays the Odd Egg answers; this suite plays what they do not. Each giver is talked to with six in the party
(A to every line at Mid text, then a seeded mash at Instant), refused and asked again (NO at Lavaridge;
NO, NO and YES to the aide, who asks again after every NO; a lead one point short of full friendship at the
Water Labyrinth; B and "Quit editing?" out of the Odd Egg question), taken, and asked a second time. Then
with an empty party (the state a hub crossing leaves when it boxes another campaign's team), with five on a
save whose campaign is another region's, across a save and soft reset (an Egg taken after the save and reset
away must take its flag with it; one taken and saved must come back with it), and under a seeded mash with
five. The aide also gives his Egg while the Items pocket is full: the EXP. SHARE waits, he stays, and the next
talk gives the EXP. SHARE and no second Egg. The Odd Egg is refused once more with every PC box full. Every
scenario asserts the giver's line, the flag, that exactly the expected party slot changed and no box slot,
that the Egg is an Egg of the right species with the player as its trainer, no crash screen, control back
and a walkable field. Setup is debug-side only (party from `createmon`, the giver's flags, the region and a
coordinate warp); facing the giver every press is real input. **258/258** on master `6d0560b0c8` (ROM
A60810C0). **Discrimination:** a build without `setflag FLAG_RECEIVED_LAVARIDGE_EGG` scores 52/60 on
`PW_EGG_ONLY=wynaut` (the flag checks, the second talk's line and the mash's Egg-and-flag agreement fail).
`PW_EGG_ONLY=<text>` runs matching givers, `PW_EGG_SEED=<n>` reseeds the mashes.

### `EggHatchStepEdges.lua`

Where and how an Egg hatches. The hatch is a step-count script: a trainer's sight, a coordinate trigger and a
warp tile run before it on the same step and the Safari Zone's step limit after it. Each case arms the hatch
(the Egg's cycles at 0, the Day Care step counter one short) and takes the step by real input. The step onto
the Route 45 Dark Cave mouth warps and the Egg hatches on the first step inside; the jump off a Route 45 ledge
hatches on landing; the step into Hiker Erik's sight starts his battle and the Egg hatches on the first step
after it; the hub's stairs trigger turns a new player back and the Egg hatches on the next step, on the hub
floor; on Route 40 the Surf mount is not a step, the first Surf step hatches and the player keeps surfing,
and a second Egg armed one tile out waits through the dismount and hatches on the first step on land. In the
Hoenn, Kanto and Johto Safari Zones (entered with EnterSafariMode and the gate's flags) the hatch step is not
a Safari step, and a hatch on the last step leaves the time-up to the next step, which still ends the game
(declined with B). Also a Battle Tower lobby, a save and soft reset one step before the hatch, YES to the
nickname with "Aa" typed (the keyboard drops to lower case after the first capital), NICKNAMES off with
nothing pressed during the scene, and a seeded mash of every button at Instant and Mid text with the Egg
second and first. Every case asserts the step that started it, one Togepi with a valid checksum, every other
party slot byte for byte (the friendship walk counter is reset so the step cannot raise friendship), no crash
screen, control back and a walkable field. The party is a level 100 Lapras (Surf, Ice Beam) and the Egg; a
level 100 lead never levels into a move prompt in Erik's battle. **207/207** on master `6d0560b0c8` (ROM
A60810C0). **Discrimination:** a build that runs the step-count scripts before the coordinate and warp
events scores 200/207 (the warp tile and stairs trigger cases hatch on the wrong step). Not played: an Acro
Bike rail. `PW_HATCH_ONLY=<text>` runs matching cases, `PW_HATCH_SEED=<n>` reseeds the mashes.

### `DayCareAcrossRegions.lua`

The Day Cares across the World Transit hub, at the wallet's edges and two at once. Route 117, Four Island
and Route 34 share `SaveBlock1.daycare`; Route 5's single slot is `SaveBlock3.route5DayCareMon`.
`DayCareRegionsStress`, `DaycareFullWithdraw` and `MoneySinkEdges` play each Day Care inside its own
region; this suite plays what they do not. **hub:** after a real gate crossing to Johto, a level 9 Rattata
with four moves (PP Ups 1, 2 and 3 on moves two to four, every move's PP partly spent) goes in at Route 34
through the lady's party menu. The Hub Pass takes the player out of Johto and the hub gate into Hoenn, and
real steps in the Route 117 Day Care grow it to 13. With $999,999 and six in the party the lady refuses with
the money unchanged; with room she quotes and charges $500 (100 plus 100 a level), and the Rattata comes
back at 13 knowing QUICK ATTACK, FOCUS ENERGY, BITE and LASER FOCUS: the kept moves with their spent PP and
their PP Ups (2 and 3), the new ones with full PP and none, the Day Care empty. **two:** a Pidgey at Route 5
and a Rattata at Four Island at once; every real step in the Four Island Day Care counts once in each.
Four Island refuses $0 and the exact fee leaves $0; Route 5 takes its exact fee; each comes back with its
Exp. plus the steps walked. Every scenario counts each Pokemon by personality across the party, the PC and
both Day Cares. Setup is debug-side (party, PP, PP Ups, money, flags, warps onto a counter tile); every talk,
answer, picker choice, Hub Pass use, gate menu and step is real input. **36/36** on master `6d0560b0c8` (ROM
A60810C0). **Discrimination:** a build whose `DeleteFirstMoveAndGiveMoveToMon` does not shift the PP Ups
scores 35/36. An Egg offered with a full party is not replayed here (`DayCareRegionsStress` plays it in all
three two-slot Day Cares). `PW_DCX_ONLY=<hub|two>` runs one scenario.

### `CyclingRoadNoBikeWalker.lua`

A player with no bike can land on Kanto's Cycling Road side with the Sky Charm. The first tile inside
Route 18's gate from that side ran `EventScript_SetEnteringCyclingRoad`, so stepping straight back out
made Route 18's warp script force an Acro Bike the Bag did not hold: no item could get the player off,
the Sky Charm refused to take off, and the gate's guard stopped the "pedestrian" who was riding. With
Kanto's third badge and the Sky Charm, the suite takes off east of the gate, lands at (38,9), walks in
by the west door, takes one step and walks back out. It does the same at Route 16's north gate (land at
(18,13)), then repeats Route 18 carrying a Mach Bike. Each part starts from a clean road, on foot.
**Oracle:** the walker stays on foot with `VAR_MAP_SCENE_ROUTE16` 0 and `FLAG_SYS_ON_CYCLING_ROAD`
clear and can take off again at both gates; the bike owner is put on the Mach Bike with the road armed,
as FRLG puts every bike owner on the road. **Discrimination:** unfixed 27/33 (at both gates: avatar
0x24 with no bike in the Bag, road armed, Sky Charm refused), fixed 33/33.

### `CyclingRoadSlopeBrake.lua`

Route 17's sign says to press B to stay in place on a slope, and FRLG's bike obeys. Kanto's Bicycle
rides on the Acro Bike's handlers, and their slope state kept `runningState` at MOVING, so it never
returned to the normal state where B is read: a braking rider rolled to the bottom and Start could not
open the menu mid-slope. Entering by Route 18's gate with the Bicycle, the suite climbs to (16,140)
holding Up, lets the slope pull, then holds B. **Oracle:** the bike stops within three tiles and stays
put for 120 frames, Start opens the menu on that tile, and with B released the slope pulls again.
**Discrimination:** unfixed 9/11 (y 143 -> 153 -> 159 under B, then nothing left to pull), fixed 11/11.

### `EggHatchAcroBikeRails.lua`

An Egg hatching under the Acro Bike. The hatch is a step-count script, so it starts on the tile the bike lands
on. Each case arms the hatch (the Egg's cycles at 0, the Day Care step counter one short), mounts the Acro Bike
with SELECT and takes the step by real input: a ride to the middle of Route 119's first rail (16,18) and onto
its last tile (17,18), a ride down the vertical rail to (5,8), a moving bunny hop along the rail paged with A
taps, the same hop paged with B and B held again as the field comes back (a held B does not pop a wheelie,
since `AcroBikeHandleInputNormal` reads a new press, as pokeemerald's does; a fresh press hops on), a wheelie
ridden along the rail, a sideways hop onto the isolated stone (17,17), a wheelie hop off the ledge at (9,19)
that hatches on landing at (9,20), a seeded mash through the scene with the Egg leading, the Hoenn Safari Zone
South rail and its last tile (neither hatch step is a Safari step), and the Safari Zone North bumpy slope hopped
down to (22,22), onto its last bump and off it (Instant text, a mash). Every case asserts the step that started
it, one Togepi with a valid checksum, the other party slot byte for byte, no crash screen, control back, the
player on the landing tile in the Acro Bike graphics, the bike state the tile needs (a normal ride on a rail, a
kept wheelie on the bumps) and that it rides on as the tile allows: along a rail but never off its side, off a
stone only by a sideways hop, down the bumps only by hopping. Setup is debug-side (party, Egg cycles, step
counter, warps, EnterSafariMode, the bike in the Bag); the mount, the step and the scene are real input.
**217/217** on `stress19/eggs2` (game code equal to master `6d0560b0c8`, ROM 5319B49D). **Discrimination:** a
build whose `AcroBikeHandleInputBunnyHop` leaves a moving hop `NOT_MOVING` (so a hop is not a step) scores
186/217. `PW_ABH_ONLY=<text>` runs matching cases, `PW_ABH_SEED=<n>` reseeds the mashes.

### `EggSummaryEntryPoints.lua`

The SwSh summary screen opened on an Egg from every place that reaches one, by real input after a debug-side
setup (party of Lapras, a Togepi Egg, a Pichu Egg and Marill, with copies of Egg, Lapras, Egg in box 1). From
the party menu, the PC's Move Pokemon box, the Route 34 Day Care's party picker (an Egg's only action there is
SUMMARY) and the boxes that R opens from that picker (`SWSH_PARTY_MENU_PC_ACCESS`), the suite opens the Egg's
summary; on the Route 117 Day Care's box picker (`chooseboxmon SELECT_PC_MON_DAYCARE`) an Egg is greyed and A on
it opens nothing, so the Egg's summary is reached with Up from boxed Lapras's. On each, Left, Right, L, R, A and
START keep the Egg on its Info page; Up and Down on Info reach the other Egg and the Pokemon (the party list
wraps, a box list does not, as in pokeemerald's `AdvanceStorageMonIndex`); Up and Down on a Skills page never
land on an Egg; a seeded mash of every button but B, START and SELECT (a dev build's SELECT opens the sprite
visualizer) fails if an Egg is ever shown off the Info page. B then lands on the party menu or picker at the
member last shown, in the box, or back in the box picker where A on the Egg still opens nothing. The Day Care
passes cancel with nothing taken, then deposit: Lapras from the box at Route 117, Marill from the party at
Route 34, and Marill again after the detour through the boxes reopens the Day Care picker. The member shown,
its page and the summary's own index fields come from the summary's heap struct, found by its copy of the
Pokemon (the party pass checks the index fields against what it shows, so a moved field fails). Every path
asserts no crash screen, Eggs byte for byte and the rest by personality, species and checksum (A on a moves page
may reorder moves) unless it deposits, and control back. About 34,000 frames. **169/169** on `stress19/eggs2`
(game code equal to master `6d0560b0c8`). **Discrimination:** a build whose `ChangePage` turns an Egg's pages
scores 35/52 (every path fails at its first Left). `PW_ESE_ONLY=<party|pc|daycare|daycare34>` runs one path,
`PW_ESE_SEED=<n>` reseeds the mashes.

### `RematchOffersRegionTravel.lua`

Stress pass 19, lane `rematch`. Every crossing is real: the Hub Pass from the Select key and the
hub attendants' remembered-team, arrival and confirm menus. Setup gives five Hoenn badges, the
Hoenn championship, three Kanto badges and the first Johto badge, Calvin beaten and registered,
Roxanne beaten, the Route 3 trainers beaten, and the VS Seeker and Hub Pass (an injected
`giveitem`). Petalburg walks the shared step byte (`trainerRematchStepCounter`'s low byte) to 255
and crossings into Route 102 roll until Calvin asks; Roxanne's champion request is posted as
`UpdateGymLeaderRematch` leaves it. Then the hub (steps), Kanto by the attendant (Vermilion steps),
Route 3: Kanto steps charge the seeker, a mashed use (`PW_SEED`, default 1919) makes Ben, Colton
and Janice offer, Ben's rematch is fought, and 60 more steps leave a part charge with two offers
pending. Then the hub, Johto by the attendant, 30 steps on Route 30, a first battle with Youngster
Mikey, a Start-menu save, a soft reset and Continue. Then Hoenn by the attendant: Petalburg walks the
byte full again, Route 102 is entered (where Calvin is still asking), Calvin fields `CALVIN_2` and
Roxanne `ROXANNE_1`. Last, Kanto again and one more seeker use.

**Oracle:** after every leg, Calvin's and Roxanne's requests are exactly as posted and no other
Hoenn entry (`trainerRematches[0..77]`) moves; the Kanto offers and the charging window are gone
after the first map load out of Kanto (FireRed's `MapResetTrainerRematches`) and come back on no
later map, Continue included; Ben, Mikey, Calvin and Roxanne field the right parties and pay; the
shared byte survives the save; control returns and no crash screen shows.

**Open, #1146 (needs the owner's decision):** the seeker leaves Kanto with 62 steps of charge and
comes back with 7, because Hoenn's roll on Route 102 clears the byte the two counters share; the
last seeker use says "The battery isn't charged". The suite logs the charge and asserts it only with
`PW_SEEKER_CHARGE_KEPT=1` (52/53 on master). **Discrimination:** with `ClearAllTrainerRematchStates`
clearing the whole array again (the old Match Call breakage) 3/4, Calvin's roll wiped on the same
map load; with `MapResetTrainerRematches` skipped outside Kanto 49/52, Colton's and Janice's offers
and the charging flag carried to the hub, Route 30 and through the Johto save. Master 52/52 in
46,649 frames.

### `VsSeekerEverywhere.lua`

Stress pass 19, lane `rematch`. Setup gives a level 100 Rattata, the VS Seeker and the Bicycle
(injected `giveitem`), three Kanto badges and a Repel count, and sets the Route 3 trainers without a
rematch party, the Route 17 bikers, Tony, David and Douglas on Route 19, and Nash and Logan beaten.
Each spot is reached by a scripted warp; every use is a real SELECT press and every charge step a
real step. Route 3 east, nobody on screen: uses at 0, 99 and 100 charge, and a mash at 100. Then
beaten trainers with no rematch party (Calvin, James, Robin), Pewter City, Mt. Moon 1F with unbeaten
Iris on screen, the Kanto Safari Zone, then Mt. Ember Exterior, Berry Forest, Pattern Bush and
Viridian Forest (unbeaten Rick on screen). Back on Route 3 among unbeaten Ben, Janice and Greg, then
Ben's first battle by sight. Route 19: 100 surf steps, a use among Tony and David, Tony's rematch on
the water. The Bicycle: steps on Route 3 and a use among Ben, Colton, Janice and Greg; steps again
and a use at the top of the Route 17 cycling road while holding B (the brake). Last, the hub, Union
Cave, Cherrygrove, the Johto Safari Zone, Granite Cave, underwater on Route 124 (plain and mashed),
Rustboro Gym, Battle Frontier west, the Battle Tower lobby and the Hoenn Safari Zone.

**Oracle:** FireRed's `FieldUseFunc_VsSeeker` in Kanto: route, town and city maps run the seeker,
other map types and Viridian Forest, Mt. Ember Exterior, Berry Forest and Pattern Bush give OAK's
"not the time" line, never start the seeker and keep the charge. Under 100 steps the battery line
names the steps still needed (100, then 1); at 100 with nobody fightable it says nobody is in range
and keeps the charge; unbeaten trainers alone answer "unfought", spend the charge and get no offer;
Ben, Colton, Tony and Isaiah are offered and Tony fields `TONY_2`. Outside Kanto a usable map says
nobody is in range and a refused one gives ELM's or DAD's line; neither touches the step byte or any
offer. Control returns after every use, the surf, bike and dive states and the player graphics come
back, and on the cycling road the player has not moved.

**Discrimination:** master (#1147) 114/119: the seeker runs on the four maps FireRed refuses
(nobody-in-range on Mt. Ember Exterior and Berry Forest; on Pattern Bush unbeaten Joana answers and
the charge drops from 100 to 0, so Viridian Forest then shows the battery line). With the fix
119/119 in 28,802 frames.

### `BagRegisterSlotPrompt.lua`

With a key item already on SELECT, REGISTER on another asks which wheel slot to use and waits for a
D-pad direction. The prompt was printed while the Use/Register/Cancel menu was still drawn over the
description window, so the menu hid most of it, and its three lines overflowed the two-line window, so
"in that slot." never appeared. From a free hub with a Mach Bike, an Old Rod and a Good Rod (setup),
every key is real input: the Mach Bike registers to slot Up with no prompt; REGISTER on the Old Rod
opens the prompt and Right puts it in slot Right; REGISTER on the Good Rod opens it again and B
registers nothing. **Oracle:** at each prompt no action-menu window is open (`gBagMenu->windowIds`
for the four menu shapes, an offset the suite first checks against an open menu) and
`gText_PressAnyDpadKey` has at most two lines; the slots match each choice and the list returns
with no menu window. **Discrimination:** unfixed 20/24 (window 14 still open at both prompts, 3
lines), fixed 24/24.

### `FrontierCampaignWaterPrompts.lua`

Stress pass 19, lane `badgefacing2`. The Battle Frontier is a set of Hoenn maps that a Kanto or a
Johto campaign reaches through the hub's Frontier attendant, which leaves `SaveBlock2.currentRegion`
alone. Every field move asks `HasFieldMoveBadge(GetActiveRegion(), move)`, so at the Frontier a
Kanto player must still be measured against Kanto's badges and a Johto player against Johto's, never
against the Hoenn bank the maps' MAPSEC names. `FieldMoveBadgeMatrix` stages the campaign by hand at
the Frontier West shore and has no Frontier waterfall; this suite travels there with real input.

For each campaign (champion flag and campaign region are setup) the player walks to the attendant at
(4,2), talks and answers YES, walks through the reception gate and out onto Battle Frontier West, then
80 steps east to the Frontier East shore at (34,58), the nearest shore a walker reaches. **★ The first
visit runs the gate's welcome, which walks the player off the door**, so the walk returns to the
door's column before heading north. At the shore A runs seven cells: a Magikarp with the campaign's
Surf badge, and with the Surf tool, runs nothing; a Mew that can learn Surf runs nothing with no badges
or with only the other two banks full, is offered Surf with the tool or with the campaign's own badge
(NO stays ashore), and a Mew that knows Surf surfs on YES. On the sea, A with every badge and the Dive
tool runs nothing: the Frontier has no dive map. Then, warped surfing into the pool below the Frontier
East falls (the shore's upper pond is walled off from them), A facing the falls must refuse with the
falls' own line with no badges, with the other banks plus every own badge but the gate, and for a
Magikarp with the badge; offer with the tool or the badge; and ride up on YES. Gates come from each
source game: Kanto Surf = Soul (4), Waterfall = Volcano (6); Johto Surf = Fog (3), Waterfall = Rising
(7). Cut and Rock Smash have no target on the Frontier or in the hub, and the hub's four doors stand
behind attendants who never move. No ITEM_*_TOOL is sold, given or found anywhere in the game data;
the tool cells hand it over as setup.

**Discrimination:** a mutant `HasFieldMoveBadge` that reads the map's region (`GetCurrentRegion()`)
instead of the campaign measured both campaigns against Hoenn's bank at the Frontier: **58/72**,
with each campaign's Surf and Waterfall refused under its own badge, the other banks unlocking both,
and no surf or climb on YES. Measured **72/72** on master `a60810c0d7ed75557fe98b88a20e62e5` and on
`49c0b30434910ddff4b45592fb6d8c9a`, about 17,500 frames.

### `HubDeskMidSaves.lua`

Stress pass 19, lane `midsaves`. The World Transit desks and the clerks that ferry back to them,
saved and soft reset mid-conversation, with a follower out and four Pokemon holding four different
items. `ResetTransitStress` and `RegionTransitChaos` reset a seeded number of frames into a hub
crossing. This suite resets with each of the desk's menus up in turn instead, and once a region's
opening is done those are menus nothing had reset on: the regional travel flow asks which team to
take, how to arrive, and a final Yes/No.

Each desk case saves in front of the desk, resets at each menu, Continues and compares the hub
tile, the party bytes and count, the held items, the first two PC boxes, the persisted region, the
whiteout point, money and the Hub Pass, then needs control and a walkable field. Then it crosses
for real, checks that the persisted region is the desk's, saves on the arrival tile before the first
step, resets and Continues. The legacy cases take Kanto, Johto and Hoenn before their openings (one
Yes/No); the regional cases take all four desks, the Frontier's included, with a badge in every
region (keep the party, standard arrival, YES). The return clerks (the Vermilion sailor, the
Slateport harbor attendant, the Battle Frontier shuttle) add a reset ten frames after YES, while the
departure is being recorded and the screen fades, and a save on the hub arrival tile. No desk
charges a fee, so the lane's "right after paying" is that reset after YES.

**★ The held item is ten bits.** Substruct 0 packs `heldItem:10` with `regionalId0:6` above it, and
a return clerk's departure capture stamps the regional id, so a reader that takes the whole
halfword sees 1496 for Leftovers (472 + 0x400) after a hub return. Mask with `& 0x3FF`.

**★ The first Frontier arrival plays Scott's scene in the reception gate**, so the arrival wait
needs a long budget and B presses, or "arrives with control" times out.

Measured **348/348** in about 95,000 frames; no defect found. Built without `SetCurrentRegion`'s
`gSaveBlock2Ptr->currentRegion = region` (the line that keeps the region across a reset) it scores
**342/348**: the region check after each Kanto, Johto and Hoenn crossing fails.
`--env PW_HDM_ONLY=<text>` runs matching cases.

### `TentContestMidSaves.lua`

Stress pass 19, lane `midsaves`. The three Hoenn Battle Tents, the Lilycove contest desk and the
Bug-Catching Contest gate, saved and soft reset at their odd moments, with a follower out, four
Pokemon holding four different items and the autosave made due throughout. `FrontierLobbyContinue`
saves in the Tent lobbies and `OddSaveSpots` resets inside the Bug-Catching park, but nothing had
taken a Tent's own REST and "save and quit" in the middle of a challenge, reset with that prompt up,
or reset between a contest desk and its first round.

**Tents.** `rest` wins battle 1, takes REST and YES, and Continues in the lobby with the challenge
PAUSED at battle 2, the full party byte-identical and Hoenn kept; the challenge is then won through
and the prize goes into the Bag once. `prompt` resets with the "save and quit" Yes/No up: Continue
lands in the lobby, which rules the challenge lost with no prize, as in Emerald (only YES writes the
PAUSED save). `corridor` resets after the challenge's own save, before battle 1. `desk` resets with
the lobby's "save before the challenge" Yes/No up. `rental` resets on Slateport's rental screen.
Every Tent case ends in the lobby with control, the party byte-identical, the challenge status
cleared, the follower shown with its own graphics, and no autosave inside the corridor or battle
room.

**Contests.** Save in front of the desk, then reset at one moment: Lilycove's rank menu, party menu,
after registering, in the hall, in the first round; the Bug-Catching attendant's first or second
Yes/No, the team parked, or standing still in the park past the autosave's settle time. Continue must
give exactly the desk save: the tile, the party bytes and held items, the entered flag and hall
state, contest mode off and no Park Balls, the region, control, a walkable field and the follower.

**★ The autosave is made due by stamping `sLastAutosaveFrame` ten minutes in the past** after every
boot and every load. After a soft reset it is 0, so the real game would not autosave for ten minutes
and a "no autosave here" check would pass for that reason alone. A manual save stamps the same
variable, so the watcher counts an autosave only while `Task_Autosave` is live, and re-arms
otherwise.

**★ The park's entry scene forfeits the autosave on its own.** A build without `GetBugContestFlag()`
in `IsAutosaveBlocked` still passes "no autosave in the park": the gate's warp arms the autosave,
but the park's `ON_FRAME` table starts `NationalPark_BugContest_EventScript_Enter` on the first field
frame, and any script inside the settle window cancels it. The flag check only matters if that
scene ever goes away.

**★ The contest counter is row 3**, so the receptionist is talked to from (14,4) facing Up; a walk
to (14,3) stops at (14,4) and looks like a blocked path.

Measured **247/247** in about 191,000 frames (each Tent challenge won through costs 30,000 to 36,000);
no defect found. Built without `LoadPlayerParty()` in `SaveGameFrontier` it scores **240/247**: the
three `rest` cases come back with the three challenge Pokemon instead of the four that entered
(Slateport's with the rentals and the wrong follower). `--env PW_TCM_ONLY=<text>` runs matching
cases.

### `RideArrivalSaves.lua`

Stress pass 19, lane `midsaves`. Rides taken with a follower out and a full party whose last slot is
an Egg: soft resets inside the ride, then a save on the tile the ride leaves the player on, before
the first step, then Continue. `RegionTransitChaos` resets inside the Magnet Train and the S.S. Aqua
and `CableCarRides` resets mid-scene, but nothing had reset inside the Seagallop, the S.S. Tidal's
boarding or Mr. Briney's boat, or saved on any ride's arrival tile.

The Seagallop (Vermilion to One Island and back), the Magnet Train to the hub, the S.S. Aqua to
Olivine and the S.S. Tidal from Slateport each save in front of the clerk and reset at seeded
moments while every button is mashed through the ride. Continue must load the clerk save (map, tile,
party, money, persisted region, whiteout point), give control back and leave the field walkable.
The ride then runs for real and saves on the arrival tile; the S.S. Aqua's arrival must also read
Johto. Mr. Briney's boat resets the same way and saves on Dewford's dock; the cable car and the S.S.
Anne's departure scene (mashed, then a save in Vermilion and another on the empty berth) add arrival
saves. Aboard the S.S. Tidal a Repel with 25 steps left wears off mid-cruise, the game is saved
mid-cruise and must Continue with the cruise flag and step count, an Egg hatches aboard, and the
first half still ends on its step count. A last pass mashes every button through the train,
Seagallop, S.S. Aqua and Briney rides and needs each to arrive with control and the same party and
money.

Measured **319/319** in about 103,000 frames; no defect found. Built without `SetCurrentRegion`'s
`gSaveBlock2Ptr->currentRegion = region` it scores **318/319**: the S.S. Aqua's arrival save reads
Kanto. `--env PW_RAS_ONLY=<text>` runs matching cases, `PW_RAS_SEED=<n>` reseeds the mashing.
