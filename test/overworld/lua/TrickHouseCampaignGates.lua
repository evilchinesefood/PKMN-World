-- The Trick House for a Kanto, a Johto and a Hoenn campaign player (stress pass 19, lane
-- trickhouse).
--
-- Each case crosses into its campaign region through the hub attendant with real input. Kanto
-- and Johto take that region's eight badges, its championship and FLAG_SYS_GAME_CLEAR, then cross
-- into Hoenn through the Hoenn attendant (the campaign region becomes Hoenn) holding no Hoenn
-- badge; the Hoenn player holds badges 1 to 3. From Route 110 the player walks in, finds the
-- Trick Master under a seeded mash of every button, opens the scroll door, puzzle 1's scroll and
-- its password door under an A/B mash, takes the stairs, claims the Rare Candy and walks out
-- through the corridor (entrance state 5). On the next visit puzzle 2 needs Hoenn's third badge:
-- another region's eight badges must not count, so the Kanto and Johto players meet the Trick
-- Master by the scroll, devising new challenges (state 3), and with Hoenn's third badge set they
-- find him hiding at the tree (state 0), as the Hoenn player does at once. Then, with seven
-- puzzles done and all eight Hoenn badges, the last puzzle waits for the Hoenn title: another
-- region's Hall of Fame keeps him devising, and the Hoenn champion finds him hiding.
--
-- Debug setup only reaches scenes: flags, VAR_TRICK_HOUSE_LEVEL, the party, items, warp scripts.
-- The three cases run in one boot. Each starts with every region's badges, titles and
-- FLAG_SYS_GAME_CLEAR cleared; otherwise a later Hoenn crossing meets the regional travel menus
-- (Hoenn's opening counts as complete once a Hoenn badge is set) instead of the first-visit YES/NO.
-- PW_TRICK_TEXT=0..3 sets the text speed (default 3); PW_TRICK_SEED seeds the mashes.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/TrickHouseCampaignGates.lua pokemonworld.gba
--        --out _pwtest/thgates --timeout 1800

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "TrickHouseCampaignGates"
local F = require("lib").new(S, CASE)

local SEED = tonumber(os.getenv("PW_TRICK_SEED") or "") or 1909
local TEXT_SPEED = tonumber(os.getenv("PW_TRICK_TEXT") or "") or 3

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local MAIN_VBLANK_COUNTER1 = 0x20
local HUB = 100
local VAR_LEVEL, VAR_ENTRANCE, VAR_PRIZE = 0x4044, 0x40A7, 0x40C1
local VAR_PUZZLE1, VAR_PUZZLE2, VAR_PUZZLE8 = 0x40AB, 0x40AC, 0x40B2
local VAR_FROM_CORRIDOR = 0x40B5
local VAR_REPEL_STEP_COUNT = 0x4021
local SYS = 0x948
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET, FLAG_SYS_GAME_CLEAR = SYS, SYS + 1, SYS + 4
local FLAG_HOENN_BADGE1 = SYS + 7
local FLAG_KANTO_CHAMPION, FLAG_JOHTO_CHAMPION, FLAG_HOENN_CHAMPION = 0xA48, 0xA49, 0xA4A
local TRAINER_FLAG = 0x500
local PUZZLE_TRAINERS = { 611, 332, 612, 274, 275, 281 }   -- Sally, Eddie, Robin; Ted, Paul, Georgia
local GRP = 29
local MAP_ENTRANCE, MAP_END, MAP_CORRIDOR = 0, 1, 2
local function puzzleMap(level) return 3 + level end
local ROUTE110 = { 0, 25 }
local ITEM_RARE_CANDY, ITEM_HUB_RETURN, ITEM_SKY_CHARM = 102, 893, 891
local SPECIES_MACHOP, MOVE_KARATE_CHOP = 66, 2

local REGIONS = {
  kanto = { tag = "kanto", id = 1, x = 11, badge0 = 0xA4B, champion = FLAG_KANTO_CHAMPION },
  johto = { tag = "johto", id = 2, x = 16, badge0 = 0x63F8, champion = FLAG_JOHTO_CHAMPION },
  hoenn = { tag = "hoenn", id = 3, x = 21, badge0 = FLAG_HOENN_BADGE1, champion = FLAG_HOENN_CHAMPION },
}

-- hiding spot -> tile to stand on and the facing that looks at it
local HIDE = {
  [0] = { 7, 3, "Left" },  { 10, 5, "Right" }, { 9, 2, "Up" },  { 3, 2, "Up" },
  { 1, 5, "Left" },  { 11, 2, "Up" },  { 8, 2, "Up" },  { 4, 5, "Up" },
}

local rng = SEED
local function rand(n)
  rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF
  return (rng >> 8) % n
end

local function vblank() return F.r32(S.gMain + MAIN_VBLANK_COUNTER1) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function flagAddr(id) return F.sb1() + S.SaveBlock1.flags + (id // 8) end
local function flagGet(id) return (F.r8(flagAddr(id)) & (1 << (id % 8))) ~= 0 end
local function varGet(id) return F.r16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2) end
local function varSet(id, v) F.w16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2, v) end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function vars()
  return string.format("level=%d state=%d prize=%d p1=%d p2=%d corridor=%d", varGet(VAR_LEVEL), varGet(VAR_ENTRANCE),
    varGet(VAR_PRIZE), varGet(VAR_PUZZLE1), varGet(VAR_PUZZLE2), varGet(VAR_FROM_CORRIDOR))
end
local function campaign() return F.r8(F.sb2() + S.SaveBlock2.currentRegion) end

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(2); if hasControl() then break end end
  F.idle(10)
end
local function setFlags(first, n)
  local b = {}
  for i = 0, n - 1 do b[#b + 1] = 0x29; le16(b, first + i) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function clearFlags(first, n)
  local b = {}
  for i = 0, n - 1 do b[#b + 1] = 0x2A; le16(b, first + i) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function callnative(fn) local b = { 0x23 }; le32(b, fn | 1); b[#b + 1] = 0x02; runScript(b) end
local function addItem(id, qty) local b = { 0x44 }; le16(b, id); le16(b, qty); b[#b + 1] = 0x02; runScript(b) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
  return F.r8(S.gPartiesCount)
end
local function textSpeed(v)
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | v)
end

-- text: field messages are expanded into gStringVar4
local function decode(addr, max)
  local out = {}
  for i = 0, (max or 240) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 or c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xAC then out[#out + 1] = "?"
    elseif c == 0xF0 then out[#out + 1] = ":"
    else out[#out + 1] = "~" end
  end
  return (table.concat(out):gsub("%s+", " "))
end
local Said = {}
Said.__index = Said
local function newSaid() F.w8(S.gStringVar4, 0xFF); return setmetatable({ list = {}, last = "" }, Said) end
function Said:note()
  local t = decode(S.gStringVar4)
  if t ~= "" and t ~= self.last then self.list[#self.list + 1] = t; self.last = t end
end
function Said:has(s) for _, t in ipairs(self.list) do if t:find(s, 1, true) then return true end end return false end
function Said:all() return table.concat(self.list, " | ") end

-- Press keys until control comes back (or a frame budget runs out). Returns ok, detail.
local function mash(tag, budget, keys, said)
  local frames, calm, lastVb, stalls, i = 0, 0, vblank(), 0, 0
  while frames < (budget or 6000) do
    if F.reportCrash(tag) then return false, "crash screen" end
    if said then said:note() end
    local vb = vblank()
    if vb == lastVb then stalls = stalls + 1 else stalls = 0 end
    lastVb = vb
    if stalls > 30 then return false, "vblank counter stopped" end
    if hasControl() then
      calm = calm + 1
      if calm >= 3 then return true, "frames=" .. frames end
      F.idle(10); frames = frames + 10
    else
      calm = 0
      i = i + 1
      F.press(keys and keys[(i % #keys) + 1] or "A", 2); F.idle(12); frames = frames + 14
    end
  end
  return false, string.format("no control after %d frames at %s", frames, where())
end

-- Seeded mash of the given keys while a script holds the field; Start and Select only while a
-- script runs, so neither can open a menu once control is back.
local function mashSeeded(tag, keys, budget, said, untilFn)
  local frames, calm, lastVb, stalls, presses = 0, 0, vblank(), 0, 0
  while frames < (budget or 9000) do
    if F.reportCrash(tag) then return false, "crash screen" end
    if said then said:note() end
    if untilFn and untilFn() then return true, string.format("frames=%d presses=%d", frames, presses) end
    local vb = vblank()
    if vb == lastVb then stalls = stalls + 1 else stalls = 0 end
    lastVb = vb
    if stalls > 30 then return false, "vblank counter stopped" end
    if not untilFn and hasControl() then
      calm = calm + 1
      if calm >= 3 then return true, string.format("frames=%d presses=%d", frames, presses) end
      F.idle(10); frames = frames + 10
    else
      calm = 0
      local scripted = F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN
      local k = keys[rand(#keys) + 1]
      if not scripted and (k == "Start" or k == "Select") then k = "B" end
      local hold = 1 + rand(3)
      F.press(k, hold); presses = presses + 1
      local gap = rand(9)
      F.idle(gap); frames = frames + hold + gap
    end
  end
  return false, string.format("no end after %d frames at %s", frames, where())
end
local MASH_ALL = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
local MASH_AB = { "A", "B" }

local function awaitControl(budget)
  local calm = 0
  for i = 1, budget or 600 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 10 then return true end
    if calm == 0 and i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end

local function warpScript(g, n, x, y)
  local b = { 0x39, g, n, 0xFF }
  le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 400 do
    F.idle(4)
    if F.reportCrash("warp") then return false end
    if F.grp() == g and F.mapn() == n and F.ow() then return mash("warp_arrival", 3000, { "B" }) end
  end
  F.L("  warp to " .. g .. "." .. n .. " failed at " .. where())
  return false
end

local function waitMap(g, n, budget)
  for _ = 1, budget or 600 do
    if F.grp() == g and F.mapn() == n and F.ow() then return true end
    F.idle(4)
  end
  return false
end

local function walk(pts, tag)
  for _, p in ipairs(pts) do
    local ok = false
    for _ = 1, 4 do
      if F.leg(p[1], p[2]) then ok = true; break end
      mash(tag .. "_interrupt", 3000, { "B" })
    end
    if not ok then
      F.L(string.format("  %s: stuck at %s heading (%d,%d)", tag, where(), p[1], p[2]))
      F.shot(tag .. "_stuck")
      return false
    end
  end
  return true
end

local function objByLocal(id)
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r8(o + 8) == id then return o end
  end
end
local function objAt(x, y)
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    local id = F.r8(o + 8)
    if (F.r8(o) & 1) ~= 0 and id ~= 0xFE and id ~= 0xFF and F.rs16(o + 0x10) == x + 7 and F.rs16(o + 0x12) == y + 7
      and ((F.r8(o + 1) >> 5) & 1) == 0 then return o end
  end
end
local function playerInvisible()
  local o = objByLocal(0xFF)
  return o ~= nil and ((F.r8(o + 1) >> 5) & 1) == 1
end

-- the live metatile id at a map cell (carries every setmetatile made since the map loaded)
local function metatileAt(x, y)
  local L = S.gBackupMapLayout
  local w, off = F.r32(L + S.BackupMapLayout.width), S.BackupMapLayout.mapOffset
  local map = F.r32(L + S.BackupMapLayout.map)
  return F.r16(map + 2 * ((x + off) + (y + off) * w)) & 0x3FF
end

-- A YES/NO box found by moving its cursor (the item-message boxes run no script task); A pages
-- any message ahead of it.
local function yesNo(want, tag)
  for _ = 1, 24 do
    if F.reportCrash("yesno_" .. tag) then return false end
    local c0 = F.mcur()
    F.press("Down", 2); F.idle(12)
    local live = F.mcur() ~= c0
    if not live then c0 = F.mcur(); F.press("Up", 2); F.idle(12); live = F.mcur() ~= c0 end
    if live then
      for _ = 1, 6 do
        if F.mcur() == want then F.press("A", 2); F.idle(60); return true end
        F.press(F.mcur() > want and "Up" or "Down", 2); F.idle(12)
      end
      return false
    end
    F.press("A", 2); F.idle(35)
  end
  return false
end

------------------------------------------------------------------------------------------------
-- hub
local function toHub(tag)
  local ok = F.check(tag .. ": on the hub crest", warpScript(HUB, 0, 16, 4))
  awaitControl(600)
  return ok
end
local function cross(r)
  if not toHub(r.tag .. "_go") then return false end
  if not F.check(r.tag .. ": walked to the attendant", F.leg(r.x, 3)) then return false end
  F.face("Up")
  F.press("A", 2)
  local asked = false
  for i = 1, 1200 do
    if F.grp() ~= HUB then break end
    if not asked and F.taskLive(S.Task_HandleYesNoInput) then
      asked = true; F.idle(10); F.press("A", 2)
    elseif i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.check(r.tag .. ": the attendant asked to board", asked)
  for _ = 1, 600 do if F.grp() ~= HUB then break end; F.idle(5) end
  if not F.check(r.tag .. ": the attendant sent the player across", F.grp() ~= HUB, where()) then return false end
  F.check(r.tag .. ": control after the crossing", awaitControl(6000))
  F.L(string.format("  %s: landed at %s", r.tag, where()))
  return F.check(r.tag .. ": the crossing set the campaign region", campaign() == r.id, "currentRegion=" .. campaign())
end

local function ensureParty()
  if F.r8(S.gPartiesCount) == 0 then createMon(SPECIES_MACHOP, 40, { MOVE_KARATE_CHOP }) end
  return F.r8(S.gPartiesCount) > 0
end

------------------------------------------------------------------------------------------------
-- Trick House
local function enterFromRoute110(tag)
  if not warpScript(ROUTE110[1], ROUTE110[2], 11, 67) then return false end
  F.step("Up")
  if not waitMap(GRP, MAP_ENTRANCE, 600) then return false end
  return mash(tag .. "_enter", 4000, { "B" })
end
local function leaveToRoute110(tag)
  if not walk({ { 4, 2 }, { 4, 6 }, { 5, 6 } }, tag .. "_out") then return false end
  F.step("Down"); F.step("Down")
  return waitMap(ROUTE110[1], ROUTE110[2], 600) and mash(tag .. "_outside", 2000, { "B" })
end

local function findMaster(lvl, tag)
  local spot = HIDE[lvl]
  if not walk({ { 5, 5 }, { spot[1], 5 }, { spot[1], spot[2] } }, tag .. "_tospot") then
    walk({ { 4, 5 }, { 4, 2 }, { spot[1], 2 }, { spot[1], spot[2] } }, tag .. "_tospot2")
  end
  F.face(spot[3])
  F.press("A", 2); F.idle(20)
  local said = newSaid()
  local ok, detail = mashSeeded(tag .. "_found", MASH_ALL, 9000, said)
  F.L("  " .. tag .. " found said: " .. said:all())
  return F.check(tag .. ": found him under a mash; he left for the puzzle (state 1)", ok and varGet(VAR_ENTRANCE) == 1,
    detail .. " " .. vars())
end

-- From the entrance, open the scroll door under an A/B mash until the puzzle room loads.
local function scrollDoor(lvl, tag)
  if not walk({ { 4, 2 }, { 5, 2 } }, tag .. "_todoor") then return false end
  local said = newSaid()
  local tries = 0
  for _ = 1, 12 do
    if F.grp() == GRP and F.mapn() == puzzleMap(lvl) then break end
    awaitControl(300)
    if F.grp() == GRP and F.mapn() == MAP_ENTRANCE then
      F.face("Up"); tries = tries + 1
      mashSeeded(tag .. "_scroll", MASH_AB, 900, said, function()
        return (F.grp() == GRP and F.mapn() == puzzleMap(lvl)) or (hasControl() and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN and false)
      end)
    end
  end
  local ok = waitMap(GRP, puzzleMap(lvl), 300)
  awaitControl(600)
  F.L(string.format("  %s scroll door tries=%d said: %s", tag, tries, said:all()))
  return F.check(tag .. ": entered puzzle room " .. (lvl + 1) .. " through the scroll under an A/B mash", ok, where())
end

-- A sign or the door, read under an A/B mash: press A to start, then mash until control returns.
local function readMashed(tag, said)
  F.press("A", 2); F.idle(4)
  return mashSeeded(tag, MASH_AB, 6000, said)
end

local function toMasterEnd(tag)
  if not walk({ { 10, 3 }, { 4, 3 }, { 4, 4 } }, tag .. "_tomaster") then
    walk({ { 10, 6 }, { 4, 6 } }, tag .. "_tomaster2")
  end
  local _, y = F.pos()
  F.face(y == 4 and "Down" or "Up")
end

local function corridorOut(tag)
  if not walk({ { 4, 3 }, { 2, 3 }, { 2, 2 } }, tag .. "_tocorridor") then return false end
  F.step("Up")
  if not F.check(tag .. ": corridor", waitMap(GRP, MAP_CORRIDOR, 600)) then return false end
  mash(tag .. "_corridor", 2000, { "B" })
  if not walk({ { 4, 3 }, { 4, 10 }, { 2, 10 }, { 2, 22 }, { 4, 22 } }, tag .. "_corridor_walk") then return false end
  F.step("Down"); F.step("Down")
  local ok = waitMap(GRP, MAP_ENTRANCE, 600)
  mash(tag .. "_back", 3000, { "B" })
  return F.check(tag .. ": back in the entrance from the corridor", ok, where())
end

-- Puzzle 1 by its scroll and door (warped beside each), then the stairs into the end room.
local function puzzle1ToEnd(tag)
  if not warpScript(GRP, puzzleMap(0), 3, 17) then return F.check(tag .. ": beside puzzle 1's scroll", false) end
  F.face("Up")
  local said = newSaid()
  local ok, d = readMashed(tag .. "_p1scroll", said)
  F.L("  " .. tag .. " scroll said: " .. said:all())
  F.check(tag .. ": puzzle 1 scroll read under an A/B mash (state 1)", ok and varGet(VAR_PUZZLE1) == 1, d .. " " .. vars())
  if not warpScript(GRP, puzzleMap(0), 13, 2) then return F.check(tag .. ": below puzzle 1's door", false) end
  F.face("Up")
  said = newSaid()
  ok, d = readMashed(tag .. "_p1door", said)
  F.L("  " .. tag .. " door said: " .. said:all())
  F.check(tag .. ": puzzle 1 door opened under an A/B mash (state 2)", ok and varGet(VAR_PUZZLE1) == 2, d .. " " .. vars())
  F.check(tag .. ": the door is now stairs", metatileAt(13, 1) == 0x20B, string.format("0x%03X", metatileAt(13, 1)))
  F.press("Up", 16)
  local arrived = waitMap(GRP, MAP_END, 400)
  awaitControl(900)
  return F.check(tag .. ": end room through puzzle 1's stairs", arrived, where())
end

local function claimReward(tag, lvl)
  toMasterEnd(tag)
  local candy = F.itemCount(ITEM_RARE_CANDY)
  local said = newSaid()
  F.press("A", 2); F.idle(30)
  local ok, d = mash(tag .. "_reward", 12000, nil, said)
  F.L("  " .. tag .. " end room said: " .. said:all())
  F.check(tag .. ": reward scene returns control", ok, d)
  F.check(tag .. ": level " .. (lvl + 1) .. " recorded", varGet(VAR_LEVEL) == lvl + 1, vars())
  if lvl == 0 then
    F.check(tag .. ": Rare Candy given", F.itemCount(ITEM_RARE_CANDY) == candy + 1, candy .. "->" .. F.itemCount(ITEM_RARE_CANDY))
  end
end

local function talkMasterAtDoor(tag)
  walk({ { 4, 5 }, { 4, 2 } }, tag .. "_todoorside")
  F.face("Right")
  local said = newSaid()
  F.press("A", 2); F.idle(20)
  local ok, d = mash(tag .. "_talk", 9000, nil, said)
  F.L("  " .. tag .. " Trick Master said: " .. said:all())
  return ok, d, said
end

local function setupTrickHouse()
  varSet(VAR_LEVEL, 0); varSet(VAR_ENTRANCE, 0); varSet(VAR_PRIZE, 0)
  varSet(VAR_PUZZLE1, 0); varSet(VAR_PUZZLE2, 0)
  varSet(VAR_REPEL_STEP_COUNT, 250)
  local b = {}
  for _, t in ipairs(PUZZLE_TRAINERS) do b[#b + 1] = 0x29; le16(b, TRAINER_FLAG + t) end
  b[#b + 1] = 0x02
  runScript(b)
end

------------------------------------------------------------------------------------------------
-- Each case starts from no badge and no title in any region, so the Hoenn crossing is the
-- first-visit YES/NO again (RegionalTravel_IsOpeningComplete reads the badges and the title).
local function clearCampaignFlags()
  for _, r in pairs(REGIONS) do clearFlags(r.badge0, 8); clearFlags(r.champion, 1) end
  clearFlags(FLAG_SYS_GAME_CLEAR, 1)
  -- F.itemCount counts bag slots, so the last case's Rare Candy goes (a second one would stack).
  for _ = 1, 9 do
    if F.itemCount(ITEM_RARE_CANDY) == 0 then break end
    local s = { 0x45 }; le16(s, ITEM_RARE_CANDY); le16(s, 1); s[#s + 1] = 0x02; runScript(s)
  end
  awaitControl(300)
end

local function campaignCase(key)
  local r = REGIONS[key]
  F.L("== campaign " .. key)
  clearCampaignFlags()
  if key ~= "hoenn" then
    if not cross(r) then return end
    setFlags(r.badge0, 8)
    setFlags(r.champion, 1)
    setFlags(FLAG_SYS_GAME_CLEAR, 1)
    awaitControl(300)
  end
  if not cross(REGIONS.hoenn) then return end
  F.check(key .. ": party for Hoenn", ensureParty())
  if key == "hoenn" then setFlags(FLAG_HOENN_BADGE1, 3) end
  setupTrickHouse()
  awaitControl(300)
  local hoennBadges = 0
  for i = 0, 7 do if flagGet(FLAG_HOENN_BADGE1 + i) then hoennBadges = hoennBadges + 1 end end
  F.L(string.format("  %s: Hoenn badges %d, campaign %d, game clear %s", key, hoennBadges, campaign(),
    tostring(flagGet(FLAG_SYS_GAME_CLEAR))))

  local tag = key .. "_L1"
  if not F.check(tag .. ": walked in from Route 110", enterFromRoute110(tag)) then return end
  F.check(tag .. ": Trick Master hiding (state 0)", varGet(VAR_ENTRANCE) == 0, vars())
  F.shot(tag .. "_entrance")
  if not findMaster(0, tag) then return end
  if not scrollDoor(0, tag) then return end
  F.shot(tag .. "_puzzle1")
  if not puzzle1ToEnd(tag) then return end
  claimReward(tag, 0)
  if not corridorOut(tag) then return end
  F.shot(tag .. "_after_corridor")
  F.check(tag .. ": the corridor marks the challenge complete (state 5)", varGet(VAR_ENTRANCE) == 5, vars())
  F.check(tag .. ": nobody by the scroll yet", objAt(5, 2) == nil)
  if not leaveToRoute110(tag) then return end
  if not enterFromRoute110(tag .. "_next") then return end
  local state = varGet(VAR_ENTRANCE)
  F.shot(tag .. "_next_entrance")
  if key == "hoenn" then
    F.check(tag .. ": with Hoenn's third badge he is hiding again (state 0)", state == 0, vars())
  else
    F.check(tag .. ": " .. key .. "'s eight badges do not open puzzle 2 (state 3)", state == 3, vars())
    F.check(tag .. ": the Trick Master stands by the scroll", objAt(5, 2) ~= nil)
    local ok, d, said = talkMasterAtDoor(tag)
    F.check(tag .. ": talk returns control", ok, d)
    F.check(tag .. ": he is still devising the next puzzle", said:has("devising new tricky"), said:all())
    F.check(tag .. ": state stays 3 after the talk", varGet(VAR_ENTRANCE) == 3, vars())
    F.check(tag .. ": the scroll stays shut", objAt(5, 2) ~= nil and metatileAt(5, 1) ~= 0x20B)
    if not leaveToRoute110(tag) then return end
    if not enterFromRoute110(tag .. "_again") then return end
    F.check(tag .. ": re-entered, still devising (state 3)", varGet(VAR_ENTRANCE) == 3, vars())
    setFlags(FLAG_HOENN_BADGE1 + 2, 1)
    awaitControl(300)
    if not leaveToRoute110(tag .. "_b3") then return end
    if not enterFromRoute110(tag .. "_b3") then return end
    F.check(tag .. ": with Hoenn's third badge he hides at the tree (state 0)", varGet(VAR_ENTRANCE) == 0, vars())
    F.shot(tag .. "_b3_entrance")
  end

  -- The last puzzle waits for the Hoenn championship. Seven puzzles done and all eight Hoenn
  -- badges: another region's Hall of Fame (game clear) must not open it.
  tag = key .. "_L8"
  setFlags(FLAG_HOENN_BADGE1, 8)
  varSet(VAR_LEVEL, 7); varSet(VAR_ENTRANCE, 5)
  awaitControl(300)
  if not leaveToRoute110(tag) then return end
  if not enterFromRoute110(tag) then return end
  F.shot(tag .. "_entrance")
  F.check(tag .. ": eight Hoenn badges without the Hoenn title: still devising (state 3)", varGet(VAR_ENTRANCE) == 3, vars())
  local ok, d, said = talkMasterAtDoor(tag)
  F.check(tag .. ": he is devising the last puzzle", ok and said:has("devising new tricky"), said:all())
  setFlags(FLAG_HOENN_CHAMPION, 1)
  awaitControl(300)
  if not leaveToRoute110(tag .. "_champ") then return end
  if not enterFromRoute110(tag .. "_champ") then return end
  F.check(tag .. ": the Hoenn champion finds him hiding for puzzle 8 (state 0)", varGet(VAR_ENTRANCE) == 0, vars())
  F.check(tag .. ": the campaign region is still Hoenn", campaign() == REGIONS.hoenn.id, "currentRegion=" .. campaign())
end

------------------------------------------------------------------------------------------------
F.run(function()
  if not F.check("boots to the hub", F.boot(HUB)) then F.finish(); return end
  textSpeed(TEXT_SPEED)
  setFlags(FLAG_SYS_POKEMON_GET, 2)
  callnative(S.EnableNationalPokedex)
  createMon(SPECIES_MACHOP, 40, { MOVE_KARATE_CHOP })
  awaitControl(300)

  for _, k in ipairs({ "kanto", "johto", "hoenn" }) do campaignCase(k) end
  F.check("no crash screen at the end", not F.crashScreen())
  F.L("frames " .. emu.framecount())
  F.finish()
end)
