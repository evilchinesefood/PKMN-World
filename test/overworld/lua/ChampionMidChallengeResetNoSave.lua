-- A champion walking out of a Battle Dome, Palace, Arena or Factory challenge by pulling the plug:
-- the four-button reset mid-challenge with no save of its own, then Continue.
--
-- Every Frontier lobby warns that "if you don't save before interrupting, your challenge will be
-- ruled a loss", and only two suites had ever taken it up: `FrontierFacilityStress`'s
-- `dome_reset_on_tree` and `FactoryRentalStress`'s reset on the swap screen, both on the fresh
-- game's own campaign. The Arena and the Palace had no reset point at all, because
-- `frontier_facility.lua` only armed the soft reset on the Dome's tourney tree and the Factory's
-- swap screen -- two screens the other facilities never show. The driver now also takes it on the
-- **between-battle board**, which is where a player would quit: `resetAtMenu` holds the reset on
-- that multichoice instead of picking its Rest row.
--
-- The Arena and Palace battle rooms have no `CHALLENGE_STATUS` `OnResume` of their own (unlike the
-- Battle Pyramid floor, which warps itself out), so what has to catch this is the save the
-- challenge took on the way in, which is the LOBBY's: Continue must land in the lobby and the
-- lobby's own `OnFrame` table must run its "didn't save" ending. The driver asserts exactly that --
-- Continue lands in the lobby, the soft reset hit its screen, the win streak is 0, no Battle Point
-- was paid and the party is byte-identical to the one that entered -- and `champion_facility.lua`
-- adds the champion reads on top: the campaign, the eight badges in their own bank, the empty other
-- banks, the champion flag and HARD difficulty all have to survive a reboot out of a live
-- challenge. The party is NOT made to read as traded here: a full save with a rewritten trainer id
-- comes back from Continue with no party.
--
-- PW_REGION: kanto (default), johto or hoenn. A Johto champion is the campaign whose badge bank
-- lives in SaveBlock3, so it is the one a reboot could drop.
--
-- Each case ends after its first battle, so the four together are short; the pause-and-save half is
-- ChampionMidChallengePause.lua.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/ChampionMidChallengeResetNoSave.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path

local SUITE = os.getenv("PW_CASE_NAME") or "ChampionMidChallengeResetNoSave"

require("champion_facility")(SUITE, { "DomeReset", "PalaceReset", "ArenaReset", "FactoryReset" })
