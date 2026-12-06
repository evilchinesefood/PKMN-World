-- The Trick House's badge gates for puzzles 3 to 7, for a Kanto and a Johto campaign player (stress
-- pass 19, lane trickhouse2). TrickHouseCampaignGates covers puzzles 2 and 8.
--
-- Each case crosses into its region through the hub attendant with real input, takes that region's
-- eight badges, its title and FLAG_SYS_GAME_CLEAR, and crosses into Hoenn. Then for each finished
-- level L from 2 to 6 the player holds Hoenn's badges 1 to L+1 only, with the challenge marked
-- complete (VAR_TRICK_HOUSE_LEVEL L, entrance state 5). Walked in from Route 110, the Trick Master
-- must wait by the scroll still devising (state 3): the other region's eight badges must not stand in
-- for Hoenn badge L+2. With that badge added, out and back in, he must be hiding again (state 0).
--
-- Debug setup only reaches scenes: the badges, titles and Trick House vars, a party Pokemon, and
-- warp scripts to the hub crest and Route 110. The crossings, walks, talks and doors are real input.
-- PW_GATES_SEED seeds the talk mash.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/TrickHouseGates3to7.lua pokemonworld.gba
--        --out _pwtest/gates --timeout 1800

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "TrickHouseGates3to7"
local F = require("lib").new(S, CASE)

local SEED = tonumber(os.getenv("PW_GATES_SEED") or "") or 19114

local HUB = { g = 100, m = 0 }
local ROUTE110 = { g = 0, m = 25 }
local ENTRANCE = { g = 29, m = 0 }
local VAR_LEVEL, VAR_ENTRANCE, VAR_PRIZE = 0x4044, 0x40A7, 0x40C1
local VAR_REPEL_STEP_COUNT = 0x4021
local SYS = 0x948
local FLAG_SYS_POKEMON_GET, FLAG_SYS_GAME_CLEAR = SYS, SYS + 4
local FLAG_HOENN_BADGE1 = SYS + 7
local REGIONS = {
  kanto = { tag = "kanto", id = 1, x = 11, badge0 = 0xA4B, champion = 0xA48 },
  johto = { tag = "johto", id = 2, x = 16, badge0 = 0x63F8, champion = 0xA49 },
  hoenn = { tag = "hoenn", id = 3, x = 21, badge0 = FLAG_HOENN_BADGE1, champion = 0xA4A },
}
local SPECIES_MACHOP, MOVE_KARATE_CHOP = 66, 2

local W = require("livewalk").new(S, F, SEED)
local varGet, varSet, flagGet, where, mapIs = W.varGet, W.varSet, W.flagGet, W.where, W.mapIs
local hasControl, awaitControl, go, warpScript, walkable = W.hasControl, W.awaitControl, W.go, W.warpScript, W.walkable

local function campaign() return F.r8(F.sb2() + S.SaveBlock2.currentRegion) end
local function vars() return string.format("level=%d entrance=%d prize=%d", varGet(VAR_LEVEL), varGet(VAR_ENTRANCE), varGet(VAR_PRIZE)) end
-- setflag/clearflag by script: Johto's flags live in SaveBlock3.
local function flags(first, n, on)
  local b = {}
  for i = 0, n - 1 do b[#b + 1] = on and 0x29 or 0x2A; W.le16(b, first + i) end
  b[#b + 1] = 0x02
  W.runScript(b)
end
local function hoennBadges(n)
  flags(FLAG_HOENN_BADGE1, 8, false)
  if n > 0 then flags(FLAG_HOENN_BADGE1, n, true) end
  awaitControl(300)
end

-- The hub attendant for region r, YES with A, and the crossing.
local function cross(r)
  if not F.check(r.tag .. ": on the hub crest", warpScript(HUB, 16, 4), where()) then return false end
  if not F.check(r.tag .. ": walked to the attendant", go(r.x, 3, r.tag .. "_attendant"), where()) then return false end
  F.face("Up")
  F.press("A", 2)
  local asked = false
  for i = 1, 1200 do
    if F.grp() ~= HUB.g then break end
    if not asked and F.taskLive(S.Task_HandleYesNoInput) then
      asked = true; F.idle(10); F.press("A", 2)
    elseif i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  for _ = 1, 600 do if F.grp() ~= HUB.g then break end; F.idle(5) end
  F.check(r.tag .. ": the attendant sent the player across", asked and F.grp() ~= HUB.g, where())
  F.check(r.tag .. ": control after the crossing", awaitControl(6000))
  return F.check(r.tag .. ": the crossing set the campaign region", campaign() == r.id, "currentRegion=" .. campaign())
end

local function enterFromRoute110(tag)
  if not warpScript(ROUTE110, 11, 67) then return false end
  local ok = W.through(11, 66, ENTRANCE, tag .. "_in", "Up")
  awaitControl(3000)
  return ok
end
local function leaveToRoute110(tag) return W.through(5, 7, ROUTE110, tag .. "_out", "Down") end
local function revisit(tag)
  local ok = leaveToRoute110(tag) and enterFromRoute110(tag)
  F.check(tag .. ": out to Route 110 and back in", ok, where())
  return ok
end

local function campaignCase(key)
  local r = REGIONS[key]
  F.L("== campaign " .. key)
  for _, x in pairs(REGIONS) do flags(x.badge0, 8, false); flags(x.champion, 1, false) end
  flags(FLAG_SYS_GAME_CLEAR, 1, false)
  if not cross(r) then return end
  flags(r.badge0, 8, true); flags(r.champion, 1, true); flags(FLAG_SYS_GAME_CLEAR, 1, true)
  awaitControl(300)
  if not cross(REGIONS.hoenn) then return end
  if F.r8(S.gPartiesCount) == 0 then W.createMon(SPECIES_MACHOP, 40, { MOVE_KARATE_CHOP }) end
  F.check(key .. ": a party for Hoenn", F.r8(S.gPartiesCount) > 0)
  varSet(VAR_PRIZE, 0)
  varSet(VAR_REPEL_STEP_COUNT, 999)
  if not F.check(key .. ": walked into the Trick House", enterFromRoute110(key .. "_first"), where()) then return end

  for level = 2, 6 do
    local tag = string.format("%s puzzle %d", key, level + 1)
    hoennBadges(level + 1)
    varSet(VAR_LEVEL, level); varSet(VAR_ENTRANCE, 5)
    if not revisit(tag:gsub(" ", "_")) then return end
    F.shot(tag:gsub(" ", "_") .. "_devising")
    F.check(tag .. ": " .. key .. "'s badges do not stand in for Hoenn badge " .. (level + 2) .. " (state 3)",
      varGet(VAR_ENTRANCE) == 3, vars())
    F.check(tag .. ": the Trick Master stands by the scroll", W.objTiles()["5,2"] ~= nil)
    local p = W.talk(4, 2, "Right", tag:gsub(" ", "_") .. "_talk")
    F.check(tag .. ": he is still devising", W.said(p, "devising new tricky") and varGet(VAR_ENTRANCE) == 3,
      vars() .. " :: " .. table.concat(p, " // "))
    hoennBadges(level + 2)
    if not revisit(tag:gsub(" ", "_") .. "_badge") then return end
    F.check(tag .. ": with Hoenn badge " .. (level + 2) .. " he is hiding (state 0)", varGet(VAR_ENTRANCE) == 0, vars())
    F.check(tag .. ": control and walkable inside", go(5, 5, tag:gsub(" ", "_") .. "_inside") and hasControl()
      and walkable(tag:gsub(" ", "_")), where())
  end
  F.check(key .. ": the campaign region is still Hoenn", campaign() == REGIONS.hoenn.id, "currentRegion=" .. campaign())
end

F.run(function()
  F.L(string.format("case=%s seed=%d", CASE, SEED))
  if not F.boot(HUB.g) then F.check("boot to the hub", false); F.finish(); return end
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
  flags(FLAG_SYS_POKEMON_GET, 2, true)
  local b = { 0x23 }; W.le32(b, S.EnableNationalPokedex | 1); b[#b + 1] = 0x02; W.runScript(b)
  W.createMon(SPECIES_MACHOP, 40, { MOVE_KARATE_CHOP })
  awaitControl(300)
  for _, k in ipairs({ "kanto", "johto" }) do campaignCase(k) end
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)
