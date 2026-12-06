-- A Battle Pike challenge LOST for real, as a League champion.
--
-- Nothing had ever lost a Pike challenge. PikeChallengeStress and KantoChampionPikeRound win every
-- room (the driver held every foe at 1 HP), PikeChallengeStress's `reset_in_room` case leaves a
-- challenge by the four-button reset rather than by losing it, and FrontierEscapeAttempts loses a
-- Battle DOME challenge, not a Pike one. The Pike is the facility where the challenge walks real
-- maps between battles, so its loss path is the one that has to put the player back through a
-- warp rather than end a battle screen.
--
-- The driver's `lose` steering is frontier_facility.lua's, mirrored into pike_challenge.lua: the
-- room's foes are held at full HP and the player's battlers at 1, so the three entrants faint to
-- real attacks and the challenge is lost in the first room that has a battle. Everything else is
-- real input: the lobby attendant, the challenge and level menus, the three entrants picked out of
-- the party menu, the walk to a door, and the forced switch each faint opens.
--
-- What it asserts on top of the driver's own ending (back in the lobby with control, the party
-- byte-identical to the one that walked in, the frontier status cleared, the follower behind the
-- player again, no win streak, the record and total unchanged, no Battle Points):
--
--   * the loss ends in the Battle Pike LOBBY, not at a Pokemon Center. A facility loss is not a
--     whiteout, and the Pike's rooms are real maps, so a respawn warp would land somewhere else.
--   * the loss moves NO MONEY. Cmd_getmoneyreward's whiteout charge reads the campaign's badge
--     count out of sWhiteOutBadgeMoney (src/battle_script_commands.c) and a champion's eight
--     badges sit in that table's top bracket, so a Pike loss that reached the whiteout path would
--     be loudest for exactly this player. This is why the case is fought as a champion.
--   * the campaign, the eight badges in their own bank, the empty other banks, the champion flag
--     and HARD difficulty all survive the loss.
--
-- PW_REGION picks the campaign: kanto (default), johto or hoenn. Hoenn is the control that tells a
-- region bug from ordinary Pike behaviour.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/PikeChampionLoss.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path

local S = require("symbols")
local C = require("frontier_champion")
local R = C.R
local SUITE = os.getenv("PW_CASE_NAME") or "PikeChampionLoss"

local FRONTIER, LOBBY = 26, 34

local before = {}

local function money(F)
  return F.r32(F.sb1() + S.SaveBlock1.money) ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey)
end

local function pre(F, S, tag)
  before = { region = C.campaign(F, S), badges = C.ownBadges(F, S),
             others = C.otherBadges(F, S), diff = C.difficulty(F, S),
             champion = C.flagGet(F, S, R.champion), money = money(F) }
  F.L(string.format("  %s: entering as a %s champion, badges %d, difficulty %d, money %d", tag,
    R.name, before.badges, before.diff, before.money))
  F.check(tag .. ": enters in the " .. R.name .. " campaign", before.region == R.id,
    "currentRegion=" .. before.region)
  F.check(tag .. ": enters with eight " .. R.name .. " badges", before.badges == 8,
    "badges=" .. before.badges)
  F.check(tag .. ": enters with the champion flag", before.champion)
  F.check(tag .. ": enters on HARD difficulty", before.diff == C.DIFFICULTY_HARD,
    "VAR_DIFFICULTY=" .. before.diff)
end

local function after(F, S, tag)
  local x, y = F.pos()
  F.shot(tag .. "_lobby_after_loss")
  F.check(tag .. ": the loss put the player back in the Battle Pike lobby",
    F.grp() == FRONTIER and F.mapn() == LOBBY,
    string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y))
  F.check(tag .. ": the loss moved no money", money(F) == before.money,
    string.format("%d -> %d", before.money, money(F)))
  F.check(tag .. ": the campaign survived the loss", C.campaign(F, S) == R.id,
    "currentRegion=" .. C.campaign(F, S))
  F.check(tag .. ": the eight " .. R.name .. " badges survived the loss", C.ownBadges(F, S) == 8,
    "badges=" .. C.ownBadges(F, S))
  F.check(tag .. ": no other region's badge was lit", C.otherBadges(F, S) == 0,
    "others=" .. C.otherBadges(F, S))
  F.check(tag .. ": the champion flag survived the loss", C.flagGet(F, S, R.champion))
  F.check(tag .. ": still HARD difficulty after the loss",
    C.difficulty(F, S) == C.DIFFICULTY_HARD, "VAR_DIFFICULTY=" .. C.difficulty(F, S))
end

require("pike_challenge")(SUITE, {
  { name = "champion_lv50_loss", lose = true, pre = pre, after = after },
}, { setup = function(F, S) return C.setup(F, S, { clearParty = true }) end })
