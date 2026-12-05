-- A whole Battle Pike challenge fought as a League champion.
--
-- PikeChallengeStress plays the Pike on the fresh game's own campaign: no badges, no champion
-- flag, VAR_DIFFICULTY at NORMAL. This runs the same seven rooms with the player a real champion
-- of the campaign PW_REGION names (Kanto by default) -- eight badges in that region's own bank,
-- the champion flag, a Hall of Fame record and HARD difficulty, all reached by play through
-- frontier_champion.lua. The Pike is the one facility where the challenge walks real maps between
-- battles, so it is also where a campaign state could leak into the rooms.
--
-- The driver's own ending checks still apply (the lobby with control, the party byte-identical,
-- seven rooms, the streak, the record, the Battle Points, the follower). This file adds the
-- champion reads before and after: the campaign, the eight badges in their own bank, no badge in
-- anyone else's, the champion flag and HARD difficulty, all unchanged by the challenge.
--
-- PW_REGION: kanto (default), johto or hoenn.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/KantoChampionPikeRound.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path

local C = require("frontier_champion")
local R = C.R
local SUITE = os.getenv("PW_CASE_NAME") or "KantoChampionPikeRound"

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
  F.check(tag .. ": the campaign survived the challenge", C.campaign(F, S) == R.id,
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
  { name = "champion_lv50_doors", pre = pre, after = after },
}, { setup = function(F, S) return C.setup(F, S, { clearParty = true }) end })
