-- The Battle Pike Queen fought as a League champion.
--
-- PikeChallengeStress's `queen` case reaches Lucy on the fresh game's own campaign (no badges, no
-- champion flag, VAR_DIFFICULTY at NORMAL) and KantoChampionPikeRound plays a champion's Pike
-- round that ends in an ordinary room; nobody had met a Frontier Brain in the Pike as a champion.
-- FrontierBrainSymbolAward covers the Dome's Tucker and the Palace's Spenser and says so in its
-- own header: "Frontier Brains fought and beaten for the first time outside the Battle Pike".
--
-- The Lv. 50 streak is seeded to 14 (two completed challenges' worth, with its own
-- winStreakActiveFlags bit) so the seventh room of this challenge is the Pike Queen's, exactly as
-- PikeChallengeStress's `queen` case does it. Everything after that is real input: the lobby
-- attendant, the challenge and level menus, the three entrants picked out of the party menu, the
-- walk to a door in every three-path room, and the Queen's battle itself.
--
-- On top of the driver's ending (back in the lobby with control, the party byte-identical, seven
-- rooms, the streak, the record, the total, the eleven-point award, the Pike Queen's room last and
-- her silver symbol), this asserts that the campaign, the eight badges in their own bank, the
-- empty other banks, the champion flag and HARD difficulty all survive a Frontier Brain battle.
--
-- PW_REGION picks the campaign: kanto (default), johto or hoenn. Hoenn is the control that tells a
-- region bug from ordinary Pike behaviour.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PikeChampionQueen.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path

local C = require("frontier_champion")
local R = C.R
local SUITE = os.getenv("PW_CASE_NAME") or "PikeChampionQueen"

local before = {}

local function pre(F, S, tag)
  before = { region = C.campaign(F, S), badges = C.ownBadges(F, S),
             others = C.otherBadges(F, S), diff = C.difficulty(F, S),
             champion = C.flagGet(F, S, R.champion) }
  F.L(string.format("  %s: entering as a %s champion, badges %d, difficulty %d", tag, R.name,
    before.badges, before.diff))
  F.check(tag .. ": enters in the " .. R.name .. " campaign", before.region == R.id,
    "currentRegion=" .. before.region)
  F.check(tag .. ": enters with eight " .. R.name .. " badges", before.badges == 8,
    "badges=" .. before.badges)
  F.check(tag .. ": enters with the champion flag", before.champion)
  F.check(tag .. ": enters on HARD difficulty", before.diff == C.DIFFICULTY_HARD,
    "VAR_DIFFICULTY=" .. before.diff)
end

local function after(F, S, tag)
  F.shot(tag .. "_lobby_after_queen")
  F.check(tag .. ": the campaign survived the Pike Queen", C.campaign(F, S) == R.id,
    "currentRegion=" .. C.campaign(F, S))
  F.check(tag .. ": the eight " .. R.name .. " badges survived", C.ownBadges(F, S) == 8,
    "badges=" .. C.ownBadges(F, S))
  F.check(tag .. ": no other region's badge was lit", C.otherBadges(F, S) == 0,
    "others=" .. C.otherBadges(F, S))
  F.check(tag .. ": the champion flag survived", C.flagGet(F, S, R.champion))
  F.check(tag .. ": still HARD difficulty", C.difficulty(F, S) == C.DIFFICULTY_HARD,
    "VAR_DIFFICULTY=" .. C.difficulty(F, S))
end

require("pike_challenge")(SUITE, {
  { name = "champion_queen", streak = 14, pre = pre, after = after },
}, { setup = function(F, S) return C.setup(F, S, { clearParty = true }) end })
