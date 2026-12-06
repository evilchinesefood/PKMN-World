-- A champion pausing a Battle Dome, Palace, Arena or Factory challenge in the middle: Rest, save,
-- the soft reset the save forces, Continue, and the rest of the challenge played out.
--
-- `FrontierFacilityStress` takes the Rest in the Arena, the Palace and the Dome, and
-- `FactoryModesStress` in the Factory, all four on the fresh game's own campaign: no badges, no
-- champion flag, VAR_DIFFICULTY at NORMAL, `SaveBlock2.currentRegion` whatever a new game starts
-- with. A champion's state is the one that can be lost across a save and a Continue, because the
-- Battle Frontier is a Hoenn map section while the campaign is the persisted region the player
-- last crossed into, and the paused challenge's save is what has to carry that across the reboot.
-- `champion_facility.lua` asserts it in every battle of every round, before and after the Rest.
--
-- The lane this came from had the Tower's Rest already (`KantoChampionTowerModes`'s
-- `tower_open_rest`) and nothing else: the other four facilities had never been paused by a
-- champion. The Dome is the interesting one of the four, because its Rest row sits on a board whose
-- row count moves with whether a Record row is drawn, and its challenge is four tourney rounds
-- rather than seven battles.
--
-- The driver's own ending applies (the lobby with control, the party byte-identical, the win
-- streak at the challenge length, the facility's lowest Battle Point award paid, the frontier
-- status cleared, the follower back) plus, from the Continue onwards, that the challenge came back
-- PAUSED rather than as a fresh one. The party is NOT made to read as traded in these cases: a
-- full save with a rewritten trainer id comes back from Continue with no party at all.
--
-- PW_REGION: kanto (default), johto or hoenn. The lane's question was a Johto champion, which is
-- the campaign whose badge bank lives in SaveBlock3 and whose flags the Frontier's own map section
-- cannot see.
--
-- About four minutes; the reset-without-saving half is ChampionMidChallengeResetNoSave.lua.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/ChampionMidChallengePause.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path

local SUITE = os.getenv("PW_CASE_NAME") or "ChampionMidChallengePause"

require("champion_facility")(SUITE, { "DomeRest", "PalaceRest", "ArenaRest", "FactoryRest" })
