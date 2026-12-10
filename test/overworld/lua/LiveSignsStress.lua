-- Stress pass 12: the state-dependent signs and markers of PRs #873 to #968, read in play.
-- Hoenn, Kanto and Johto Safari trail boards against the live step counter in sessions entered
-- through the real gates, all 11 Hoenn Pokeblock feeders loaded from the case, a feeder seen and
-- crossed from the neighbouring area and run down to its last step, the harvest marks of Berry Forest
-- and Mt. Moon B1F across regrowth and pickup, the Goldenrod salon notice across dusk, midnight and
-- morning, the Shoal Cave expert's tide advice, every Silph Co. warp pad label against where the pad
-- leads, the Kanto Route 23 badge plaques against their guards, the gift CASTFORM with the party and
-- every box full, the National Park contest mats, the Olivine Lighthouse beacon before and after
-- AMPHY's cure, the Union Cave Friday clue on each weekday, the Ilex Forest FARFETCH'D prints across
-- every run and a Continue, the Sprout Tower 3F painting and statues, and the Johto Route 23 signs.
-- Setup (party, items, money, flags a story beat leaves, clock, warps to the spot) is written
-- directly; every read, talk, pickup, haircut, Pokeblock, battle and step is real input.
-- PW_SIGNS_ONLY=<section> runs one section (hoenn, feeders, kanto, johto, harvest, salon, shoal,
-- silph, route23, castform, contest, beacon, union, ilex, sprout, johto23). PW_SIGNS_ROUNDS sets the
-- regrowth rounds (default 4).
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "LiveSignsStress")
local C = (function()
  local C = {}
  function C.scriptLive()
    local p = F.r32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr)
    return F.r8(S.sGlobalScriptContextStatus) ~= 2 and p >= 0x08000000 and p < 0x0A000000
  end
  function C.free() return F.ow() and not C.scriptLive() and F.r8(S.sLockFieldControls) == 0 end
  function C.settle(btn, n)
    local calm = 0
    for _ = 1, n or 200 do
      if C.free() then calm = calm + 1; if calm >= 4 then return true end; F.idle(20)
      else calm = 0; F.press(btn, 2); F.idle(18) end
    end
    return false
  end
  local SCRIPT_BUF = S.gStringVar4 + 960
  local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
  local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
  C.le16, C.le32 = le16, le32
  function C.runScript(bytes)
    for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
    F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1); F.w32(S.sGlobalScriptContext + 4, 0)
    F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
    F.w8(S.sGlobalScriptContextStatus, 0)
    F.idle(20)
  end
  function C.giveMon(species, level, moves)
    local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
    b[#b + 1] = 0; b[#b + 1] = 6
    le16(b, species); le16(b, level)
    le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
    for k = 1, 4 do le16(b, moves[k] or 0) end
    b[#b + 1] = 0x02
    C.runScript(b)
  end
  function C.addItem(id, qty) C.runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }) end
  function C.setFlag(id) C.runScript({ 0x29, id & 0xFF, id >> 8, 0x02 }) end
  function C.clearFlag(id) C.runScript({ 0x2A, id & 0xFF, id >> 8, 0x02 }) end
  function C.setVar(id, v) C.runScript({ 0x16, id & 0xFF, id >> 8, v & 0xFF, v >> 8, 0x02 }) end
  function C.swarp(g, m, x, y)
    C.runScript({ 0x39, g, m, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
    for _ = 1, 900 do
      F.idle(2)
      local px, py = F.pos()
      if F.grp() == g and F.mapn() == m and px == x and py == y and C.free() then break end
    end
    F.idle(40)
    local px, py = F.pos()
    local ok = F.grp() == g and F.mapn() == m and px == x and py == y
    if not ok then F.L(string.format("  SWARP FAIL want %d/%d (%d,%d) at %d/%d (%d,%d)", g, m, x, y, F.grp(), F.mapn(), px, py)) end
    return ok
  end
  function C.tile(x, y)
    local w = F.r32(S.gBackupMapLayout)
    local map = F.r32(S.gBackupMapLayout + 8)
    return F.r16(map + 2 * ((x + 7) + w * (y + 7))) & 0x3FF
  end
  function C.decode(addr, max)
    local out = {}
    for i = 0, (max or 500) - 1 do
      local c = F.r8(addr + i)
      if c == 0xFF then break end
      if c == 0x00 then out[#out + 1] = " "
      elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
      elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
      elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
      elseif c == 0xF0 then out[#out + 1] = ":"
      elseif c == 0xAB then out[#out + 1] = "!"
      elseif c == 0xAC then out[#out + 1] = "?"
      elseif c == 0xAD then out[#out + 1] = "."
      elseif c == 0xB8 then out[#out + 1] = ","
      elseif c == 0xB4 then out[#out + 1] = "'"
      elseif c == 0xB7 then out[#out + 1] = "$"
      elseif c == 0x1B then out[#out + 1] = "e"
      elseif c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = "|"
      else out[#out + 1] = string.format("<%02X>", c) end
    end
    return table.concat(out)
  end
  -- Press A on what the player faces and page with A until control returns; returns the texts shown.
  function C.readAll(tag, shotEach, btn, started)
    local seen, last = {}, nil
    if not started then
      F.w8(S.gStringVar4, 0xFF)
      F.press("A", 2)
    end
    local calm = 0
    for f = 1, 2500 do
      F.idle(1)
      local t = C.decode(S.gStringVar4)
      if t ~= "" and t ~= last then
        seen[#seen + 1] = t; last = t
        if shotEach then F.idle(70); F.shot(tag .. "_p" .. #seen) end
      end
      if C.free() then calm = calm + 1; if calm > 30 then break end else calm = 0; if f % 24 == 0 then F.press(btn or "A", 2) end end
      if F.reportCrash(tag) then break end
    end
    F.L("  " .. tag .. ": " .. table.concat(seen, " // "))
    return seen
  end
  -- True once a box opened by walking into a signpost is up (within 20 frames of the turn).
  function C.walkedIn()
    for _ = 1, 20 do if not C.free() then return true end; F.idle(1) end
    return false
  end
  function C.clock()
    return F.rs16(S.gLocalTime + S.Time.days), F.rs8(S.gLocalTime + S.Time.hours), F.rs8(S.gLocalTime + S.Time.minutes)
  end
  function C.tick() F.w16(S.gTimeUpdateCounter, 0); F.idle(8) end
  function C.advance(n)
    local off = F.sb2() + S.SaveBlock2.localTimeOffset
    local total = F.rs16(off + S.Time.days) * 1440 + F.rs8(off + S.Time.hours) * 60 + F.rs8(off + S.Time.minutes) - n
    local d = total // 1440
    local r = total - d * 1440
    F.w16(off + S.Time.days, d & 0xFFFF); F.w8(off + S.Time.hours, r // 60); F.w8(off + S.Time.minutes, r % 60)
    C.tick()
  end
  function C.setTime(h, m)
    C.tick()
    local _, ch, cm = C.clock()
    C.advance(((h * 60 + m) - (ch * 60 + cm)) % 1440)
  end
  function C.clockSet()
    C.setFlag(2429)
    C.setVar(0x4040, (C.clock()) & 0xFFFF)
  end
  function C.where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
  return C
end)()

local FLAG_SYS_SAFARI_MODE = 0x974
local ITEM_POKEBLOCK_CASE = 722
local VAR_RENEWABLE_ITEM_STEP_COUNTER = 0xA064
local function steps() return F.r16(S.gSafariZoneStepCounter) end
local function flag(id)
  local a = F.sb1() + S.SaveBlock1.flags + (id // 8)
  return (F.r8(a) & (1 << (id % 8))) ~= 0
end
local function addMoney(n) local b = { 0x90 }; C.le32(b, n); b[#b + 1] = 0; b[#b + 1] = 0x02; C.runScript(b) end
local function coll(x, y)
  local w = F.r32(S.gBackupMapLayout)
  local map = F.r32(S.gBackupMapLayout + 8)
  return (F.r16(map + 2 * ((x + 7) + w * (y + 7))) >> 10) & 3
end
local function last(t) return t[#t] or "none" end
local function alive(tag)
  F.check(tag .. ": no crash and the field is free", not F.crashScreen() and C.settle("B", 60), C.where())
end
-- Walk the gate script with A until the Safari map loads.
local function enter(g, m, tag, want)
  for _ = 1, 500 do F.press("A", 2); F.idle(18); if F.grp() == g and F.mapn() == m and F.ow() then break end end
  C.settle("B", 60)
  F.check(tag .. ": the gate opens a session with " .. want .. " steps", F.grp() == g and F.mapn() == m and steps() == want and flag(FLAG_SYS_SAFARI_MODE),
    C.where() .. " steps=" .. steps())
end
local function board(tag, counts)
  local s0 = steps()
  local t = C.readAll(tag .. "_live", true)
  F.check(tag .. ": the board shows the live count " .. s0, last(t):find("Steps left: " .. s0 .. "$") ~= nil, last(t))
  for _, n in ipairs(counts) do
    F.w16(S.gSafariZoneStepCounter, n)
    t = C.readAll(tag .. "_" .. n, n == 1)
    F.check(tag .. ": the board at " .. n, last(t):find("Steps left: " .. n .. "$") ~= nil, last(t))
  end
end
-- With one step left beside the board: the step ends the game, the offer refills or the decline exits.
local function lastStep(tag, dir, pay, refill, eg, em)
  F.w16(S.gSafariZoneStepCounter, 1)
  F.press(dir, 20); F.idle(60); F.shot(tag .. "_timesup")
  F.check(tag .. ": the last step raises time's up", steps() == 0 and not C.free(), "steps=" .. steps())
  if pay then
    for _ = 1, 12 do F.press("A", 2); F.idle(30) end
    C.settle("A", 40)
    F.check(tag .. ": paying refills " .. refill .. " steps in place", steps() == refill and flag(FLAG_SYS_SAFARI_MODE), "steps=" .. steps())
  else
    F.press("A", 2); F.idle(60)
    for _ = 1, 40 do F.press("B", 2); F.idle(30); if F.grp() == eg and F.mapn() == em then break end end
    C.settle("B", 80)
    F.check(tag .. ": declining returns to the gate with the session closed",
      F.grp() == eg and F.mapn() == em and not flag(FLAG_SYS_SAFARI_MODE) and steps() == 0, C.where() .. " steps=" .. steps())
  end
end


-- Helpers for the second half (Silph Co. pads onward).
local REGION_KANTO, REGION_JOHTO, REGION_HOENN = 1, 2, 3
local function setRegion(r) F.w32(S.gCurrentRegion, r); F.w8(F.sb2() + S.SaveBlock2.currentRegion, r) end
local function johtoFlag(id) return (F.r8(F.sb3() + S.SaveBlock3.johtoFlags + (id - 0x6000) // 8) & (1 << (id % 8))) ~= 0 end
local function regionVar(id) return F.r16(F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2) end
local function var(id) return F.r16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2) end
local function obj(localId)
  for i = 0, 15 do
    local a = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(a) & 1) ~= 0 and F.r8(a + S.ObjectEvent.localId) == localId then
      return { x = F.rs16(a + S.ObjectEvent.x) - 7, y = F.rs16(a + S.ObjectEvent.y) - 7,
               hidden = (F.r8(a + S.ObjectEvent.flags1) & 0x20) ~= 0, gfx = F.r16(a + S.ObjectEvent.graphicsId) }
    end
  end
end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
-- Put the highest-level party member in front.
local function leadStrongest()
  local best, lv = 0, 0
  for k = 0, F.r8(S.gPartiesCount) - 1 do
    local l = F.r8(S.gParties + k * S.Pokemon.size + S.Pokemon.level)
    if l > lv then best, lv = k, l end
  end
  if best == 0 then return end
  for k = 0, S.Pokemon.size - 1 do
    local a, b = S.gParties + k, S.gParties + best * S.Pokemon.size + k
    local va, vb = F.r8(a), F.r8(b)
    F.w8(a, vb); F.w8(b, va)
  end
end
-- A Repel under a level 100 lead keeps wild Pokemon, roaming ones included, off a long walk.
local VAR_REPEL_STEP_COUNT = 0x4021
local function repel() C.setVar(VAR_REPEL_STEP_COUNT, 30000) end
-- Every MEWTWO here knows only Swift: it never misses, no foe the suite fights is immune to it, and a
-- level 100 lead moves first, so each turn it lands on the foe held at 1 HP before the foe acts.
local MOVE_SWIFT = 129
-- A fight's lead must also obey. A Pokemon met at level 100 naps or loafs on most turns until the
-- active region's eighth badge is held, so without it the fight is won only when luck allows.
local FLAG_BADGE08_GET, FLAG_JOHTO_BADGE_8 = 0x956, 0x63FF
local function fightLead(badge)
  C.giveMon(150, 100, { MOVE_SWIFT }); leadStrongest()
  C.setFlag(badge)
end
local partyKey = F.forcedSwitchKeys()
-- Page with A through a trainer's challenge, win on the move menu with the foe at 1 HP, and return
-- once the field is free again. Returns whether the battle was fought and won.
local function fight(tag, limit)
  local fought, calm = false, 0
  local opt = F.sb2() + S.SaveBlock2.optionsU16 + 1
  F.w8(opt, F.r8(opt) | 2)   -- battle style Set, so mashing A never opens the switch prompt
  for f = 1, limit or 30000 do
    if inBattle() then
      fought, calm = true, 0
      local foe = S.gBattleMons + S.BattlePokemon.size
      if F.r16(foe + S.BattlePokemon.hp) > 1 then F.w16(foe + S.BattlePokemon.hp, 1) end
      local mine = S.gBattleMons
      local mx = F.r16(mine + S.BattlePokemon.maxHP)
      if F.r16(mine + S.BattlePokemon.hp) > 0 and mx > 0 then F.w16(mine + S.BattlePokemon.hp, mx) end
    elseif C.free() then
      calm = calm + 1
      if calm > 40 then break end
    else
      calm = 0
    end
    if f % 20 == 0 and not C.free() then
      F.press((fought and not inBattle() and not F.ow()) and partyKey() or "A", 2)   -- a forced switch opens on the fainted one
    else
      F.idle(1)
    end
    if f % 600 == 0 and F.reportCrash(tag) then break end
  end
  return fought and not inBattle() and F.outcome() == 1
end
local SENTINEL = 0xFFFF
local function saveGame()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(7) then return false end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return false
end
local function continueGame()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
  F.idle(30)
  local ok = F.boot(nil, true)
  C.settle("B", 40)
  return ok
end
-- Stand beside (x,y) on the first open side in `sides` and face it.
local SIDE = { below = { 0, 1, "Up" }, above = { 0, -1, "Down" }, left = { -1, 0, "Right" }, right = { 1, 0, "Left" } }
local function standBy(g, m, x, y, side)
  local d = SIDE[side]
  if not C.swarp(g, m, x + d[1], y + d[2]) then return false end
  F.face(d[3]); F.idle(6)
  return true
end

local SECTIONS = {}

-- Hoenn: Route 121 gate, the South board, then every feeder.
local HG = 26
local FEEDERS = {
  { map = 3, x = 24, y = 30 }, { map = 0, x = 4, y = 7 }, { map = 0, x = 33, y = 15 }, { map = 0, x = 31, y = 29 },
  { map = 1, x = 32, y = 26 }, { map = 1, x = 5, y = 34 }, { map = 2, x = 18, y = 16 },
  { map = 12, x = 5, y = 22 }, { map = 13, x = 29, y = 11 }, { map = 13, x = 25, y = 21 }, { map = 13, x = 19, y = 33 },
}
local METATILE_FEEDER, METATILE_LOADED = 0x310, 0x35F
local function setBlock(i, color)
  local a = F.sb1() + S.SaveBlock1.pokeblocks + i * 8
  local b = { color, 10, 10, 0, 0, 0, 20 }
  for k = 0, 6 do F.w8(a + k, b[k + 1]) end
end
local function blockCount()
  local n = 0
  for i = 0, 39 do if F.r8(F.sb1() + S.SaveBlock1.pokeblocks + i * 8) ~= 0 then n = n + 1 end end
  return n
end
-- Standing below a feeder: open the case from its prompt and place the first block.
local function placeBlock(fd)
  F.face("Up")
  local before, inCase = C.tile(fd.x, fd.y), false
  for _ = 1, 40 do
    F.press("A", 2)
    for _ = 1, 10 do F.idle(2); if not F.ow() then inCase = true; break end end
    if inCase then break end
  end
  F.idle(120)
  F.press("A", 2); F.idle(40)   -- the first block in the case
  F.press("A", 2)               -- place it
  for _ = 1, 400 do F.idle(2); if F.ow() then break end end
  F.idle(90)
  return before, C.tile(fd.x, fd.y), inCase
end
local function safariGate()
  for c = 1, 14 do setBlock(c - 1, c) end
  if not F.warpTo(0, 2, 3, 0, 0, 0, 0, 0, 2, 23, 0, "gate") then return false end
  C.settle("B", 30)
  F.leg(14, 4); F.leg(9, 4); F.step("Left")
  enter(HG, 3, "hoenn", 500)
  return true
end
function SECTIONS.hoenn()
  if not safariGate() then return end
  F.leg(31, 34); F.face("Left")
  board("hoenn", { 100, 10, 1 })
  F.w16(S.gSafariZoneStepCounter, 400)
  for i, fd in ipairs(FEEDERS) do
    local tag = "feeder" .. i
    if C.swarp(HG, fd.map, fd.x, fd.y + 1) then
      local before, after, inCase = placeBlock(fd)
      if i == 1 or i == 8 then F.shot(tag .. "_placed") end
      C.settle("A", 40)
      F.check(tag .. ": the block is drawn in its colour", inCase and before == METATILE_FEEDER and after == METATILE_LOADED + i - 1,
        string.format("%03X -> %03X", before, after))
    else
      F.check(tag .. ": reached", false, C.where())
    end
  end
  F.check("hoenn: 11 blocks left the case", blockCount() == 3, "left=" .. blockCount())
  for i, fd in ipairs(FEEDERS) do
    C.swarp(HG, fd.map, fd.x, fd.y + 1); F.face("Up")
    local tl = C.tile(fd.x, fd.y)
    F.check("feeder" .. i .. ": still drawn loaded after a reload", tl == METATILE_LOADED + i - 1, string.format("%03X", tl))
    local t = C.readAll("feeder" .. i .. "_read")
    F.check("feeder" .. i .. ": reports its block and steps", last(t):find("Steps remaining: 100") ~= nil, last(t))
  end
  alive("hoenn")
end

-- Feeders across area boundaries and at expiry. A block in a neighbouring area's feeder shows across
-- the boundary, survives the crossing in both directions, and is cleared the step it runs out.
local function feederLeft(tag)
  local t = last(C.readAll(tag, false))
  return tonumber(t:match("Steps remaining: (%d+)")), t
end
local function loaded(tl) return tl >= METATILE_LOADED and tl < METATILE_LOADED + 14 end
local function ensureLoaded(fd, tag)
  C.swarp(HG, fd.map, fd.x, fd.y + 1); F.face("Up")
  if C.tile(fd.x, fd.y) == METATILE_FEEDER then placeBlock(fd); C.settle("A", 40) end
  local tl = C.tile(fd.x, fd.y)
  F.check(tag .. ": holds a block", loaded(tl), string.format("%03X", tl))
  return tl
end
local function hex(v) return string.format("%03X", v) end
-- One real step in the Safari Zone. A wild encounter, from the grass or from a roaming Pokemon walking
-- into the player, is answered with Run. The roaming kind leaves its finished script parked on a
-- waitstate, so the field is judged by the lock and the callback alone here.
local fled = 0
local function fieldFree() return F.ow() and F.r8(S.sLockFieldControls) == 0 end
local function calmField()
  local calm, met = 0, false
  for f = 1, 9000 do
    F.idle(1)
    if fieldFree() then calm = calm + 1; if calm > 24 then break end else calm = 0 end
    if inBattle() then
      met = true
      if f % 45 == 0 then F.press("Right", 2); F.idle(6); F.press("Down", 2); F.idle(6); F.press("A", 2) end
    end
  end
  if met then fled = fled + 1 end
end
local function safariStep(dir)
  local moved = F.step(dir)
  calmField()
  return moved
end
-- Walk back and forth between two neighbouring cells until the feeder has `want` steps left, counted
-- on the session's own step counter, which falls with it.
local function pace(n, want, axis, a, b)
  local s0 = steps()
  for _ = 1, 400 do
    if n - (s0 - steps()) <= want then break end
    local x, y = F.pos()
    local at = axis == "y" and y or x
    if axis == "y" then safariStep(at == a and "Down" or "Up") else safariStep(at == a and "Right" or "Left") end
  end
  return n - (s0 - steps())
end
function SECTIONS.feeders()
  if not flag(FLAG_SYS_SAFARI_MODE) and not safariGate() then return end
  F.w16(S.gSafariZoneStepCounter, 600)
  local north, ne = { map = 1, x = 5, y = 34 }, { map = 12, x = 5, y = 22 }
  local wantN, wantE = ensureLoaded(north, "north feeder"), ensureLoaded(ne, "northeast feeder")

  -- North into Northeast on the row above its feeder, and back.
  C.swarp(HG, 1, 36, 17)
  F.step("Right"); F.step("Right"); F.step("Right")
  F.idle(20); F.shot("feeders_seen_from_north")
  F.check("feeders: the Northeast block shows across the boundary from North", C.tile(40 + ne.x, ne.y) == wantE,
    C.where() .. " " .. hex(C.tile(40 + ne.x, ne.y)) .. " want " .. hex(wantE))
  for _ = 1, 4 do F.step("Right"); if F.mapn() == 12 then break end end
  F.idle(30); F.shot("feeders_north_to_northeast")
  F.check("feeders: the Northeast block survives walking in from North", F.mapn() == 12 and C.tile(ne.x, ne.y) == wantE,
    C.where() .. " " .. hex(C.tile(ne.x, ne.y)) .. " want " .. hex(wantE))
  for _ = 1, 4 do F.step("Left"); if F.mapn() == 1 then break end end
  F.check("feeders: and still shows after walking back", F.mapn() == 1 and C.tile(40 + ne.x, ne.y) == wantE,
    C.where() .. " " .. hex(C.tile(40 + ne.x, ne.y)))

  -- The North feeder runs out while the player stands at it.
  C.swarp(HG, north.map, north.x, north.y + 1); F.face("Up")
  local n, text = feederLeft("feeders_north_count")
  if F.check("feeders: the North feeder reports its steps", n ~= nil and n >= 2, text) then
    if n % 2 == 0 then C.swarp(HG, north.map, north.x, north.y + 2) end
    pace(n, 1, "y", north.y + 1, north.y + 2)
    calmField(); F.face("Up")
    local s0 = steps()
    n, text = feederLeft("feeders_north_one")
    F.shot("feeders_one_left")
    F.check("feeders: after the walk the feeder reads one step left", n == 1 and C.tile(north.x, north.y) == wantN, text)
    safariStep("Down")
    local tl = C.tile(north.x, north.y)
    F.shot("feeders_ran_out")
    F.check("feeders: the last step empties the feeder at once", tl == METATILE_FEEDER and steps() == s0 - 1, hex(tl) .. " steps " .. steps())
    safariStep("Up"); F.face("Up")
    local t = C.readAll("feeders_north_empty", true, "B")
    F.check("feeders: the emptied feeder asks for a new block", last(t):find("Would you like to place", 1, true) ~= nil
      and C.tile(north.x, north.y) == METATILE_FEEDER, last(t))
  end

  -- The Northeast feeder runs out while the player watches it from North.
  wantE = ensureLoaded(ne, "northeast feeder again")
  n, text = feederLeft("feeders_ne_count")
  if F.check("feeders: the Northeast feeder reports its steps", n ~= nil and n >= 2, text) then
    C.swarp(HG, 1, 38, 17)
    pace(n, 1, "x", 38, 39)
    F.check("feeders: with one step left it still shows from North", C.tile(40 + ne.x, ne.y) == wantE, hex(C.tile(40 + ne.x, ne.y)))
    safariStep(F.pos() == 38 and "Right" or "Left")
    F.idle(10); F.shot("feeders_ne_ran_out_from_north")
    F.check("feeders: the last step clears it across the boundary", F.mapn() == 1 and C.tile(40 + ne.x, ne.y) == METATILE_FEEDER,
      C.where() .. " " .. hex(C.tile(40 + ne.x, ne.y)))
    for _ = 1, 5 do safariStep("Right"); if F.mapn() == 12 then break end end
    F.check("feeders: and it is empty on walking in", F.mapn() == 12 and C.tile(ne.x, ne.y) == METATILE_FEEDER, hex(C.tile(ne.x, ne.y)))
    C.swarp(HG, ne.map, ne.x, ne.y + 1); F.face("Up")
    local t = C.readAll("feeders_ne_empty", false, "B")
    F.check("feeders: the emptied Northeast feeder asks for a new block", last(t):find("Would you like to place", 1, true) ~= nil, last(t))
  end
  F.L("  feeders: wild encounters fled: " .. fled)
  alive("feeders")
end

function SECTIONS.kanto()
  C.swarp(45, 0, 4, 5); F.step("Up"); F.step("Up")
  enter(35, 63, "kanto", 600)
  C.swarp(35, 63, 33, 21); F.face("Up"); C.settle("B", 20)
  board("kanto", { 100, 10, 1 })
  F.w16(S.gSafariZoneStepCounter, 2); F.step("Down")
  lastStep("kanto_pay", "Up", true, 600)
  C.settle("B", 20)   -- holding Up into a Kanto signpost reads it, so only A is pressed here
  local t = C.readAll("kanto_refilled", false)
  F.check("kanto: the board follows the refill", last(t):find("Steps left: 600$") ~= nil, last(t))
  lastStep("kanto_decline", "Down", false, 0, 45, 0)
  alive("kanto")
end

function SECTIONS.johto()
  C.swarp(96, 2, 9, 4); F.step("Up"); F.step("Up")
  enter(96, 4, "johto", 500)
  for _ = 1, 30 do F.step("Up"); if F.mapn() ~= 4 then break end end
  F.check("johto: the entrance trail leads to the central area", F.grp() == 96 and F.mapn() == 6, C.where())
  C.swarp(96, 6, 20, 28); F.step("Right"); F.face("Up")
  -- Turning up into a Johto signpost reads it since #1244; the pages are read from that box.
  local walked = C.walkedIn()
  F.check("johto: holding Up into the trail board reads it", walked, C.where())
  local t = C.readAll("johto_pages", true, nil, walked)
  F.check("johto: three pages, both side trails open in a session", #t == 3 and t[2]:find("WEST: WEST AREA") and t[3]:find("EAST: EAST AREA"), table.concat(t, " // "))
  board("johto", { 100, 10, 1 })
  lastStep("johto_decline", "Left", false, 0, 96, 2)
  alive("johto")
end

-- Harvest marks. item rows: x, y, ripe metatile.
local HARVEST = {
  { g = 35, m = 109, name = "forest", door = { 43, 40 }, plain = 0x0C2, items = {
    { 31, 25, 0x2B3 }, { 15, 15, 0x2B4 }, { 25, 24, 0x2B5 }, { 11, 24, 0x2B6 }, { 37, 18, 0x2B0 }, { 14, 23, 0x2AB },
    { 47, 5, 0x2AC }, { 7, 30, 0x2AD }, { 16, 5, 0x2AE }, { 25, 6, 0x2AF }, { 46, 32, 0x2B1 }, { 43, 16, 0x2B7 }, { 8, 5, 0x2B2 } } },
  { g = 35, m = 2, name = "moon", door = { 4, 4 }, plain = 0x282, items = {
    { 46, 2, 0x32A }, { 26, 2, 0x32A }, { 39, 34, 0x32A }, { 24, 35, 0x32B }, { 6, 12, 0x32B }, { 25, 34, 0x32B } } },
}
local DIRS = { { 0, 1, "Up" }, { 0, -1, "Down" }, { -1, 0, "Right" }, { 1, 0, "Left" } }
local function scan(site, round)
  local marked = {}
  for i, it in ipairs(site.items) do
    local t = C.tile(it[1], it[2])
    if t == it[3] then marked[#marked + 1] = i
    elseif t ~= site.plain then F.check(string.format("%s r%d site %d shows plain or its own mark", site.name, round, i), false, string.format("%03X", t)) end
  end
  return marked
end
local shown = {}
local function pick(site, i, round)
  local it, key = site.items[i], site.name .. i
  for _, d in ipairs(DIRS) do
    local sx, sy = it[1] + d[1], it[2] + d[2]
    if coll(sx, sy) == 0 and C.swarp(site.g, site.m, sx, sy) then
      F.face(d[3]); F.idle(10)
      if not shown[key] then F.shot(key .. "_ripe") end
      local t = C.readAll(key .. "_r" .. round, false)
      local after = C.tile(it[1], it[2])
      if not shown[key] then F.shot(key .. "_picked"); shown[key] = true end
      F.check(string.format("%s r%d site %d: picking clears the mark", site.name, round, i), #t > 0 and t[1]:find("found one") ~= nil and after == site.plain,
        string.format("%03X %s", after, t[1] or ""))
      local again = C.readAll(key .. "_again", false)
      F.check(string.format("%s r%d site %d: nothing left to pick", site.name, round, i), #again == 0, again[1] or "")
      return
    end
  end
  F.check(key .. ": found a place to stand", false)
end
function SECTIONS.harvest()
  for _, site in ipairs(HARVEST) do
    C.swarp(site.g, site.m, site.door[1], site.door[2])
    local m = scan(site, 0)
    F.check(site.name .. ": nothing ripe before the first regrowth", #m == 0, "marked=" .. #m)
  end
  local total = 0
  for r = 1, tonumber(os.getenv("PW_SIGNS_ROUNDS") or "4") do
    C.setVar(VAR_RENEWABLE_ITEM_STEP_COUNTER, 1500)
    F.idle(r * 7)
    for _, site in ipairs(HARVEST) do
      C.swarp(site.g, site.m, site.door[1], site.door[2])
      local m = scan(site, r)
      F.L(string.format("  round %d %s: %d ripe (%s)", r, site.name, #m, table.concat(m, ",")))
      total = total + #m
      for _, i in ipairs(m) do pick(site, i, r) end
      C.swarp(site.g, site.m, site.door[1], site.door[2])
      F.check(string.format("%s r%d: no marks left after picking", site.name, r), #scan(site, r) == 0)
    end
  end
  F.check("harvest: regrowth ripened something to pick", total > 0, "ripe=" .. total)
  alive("harvest")
end

local function haircut(y, tag)
  C.swarp(84, 27, 4, y); F.face("Right")
  F.press("A", 2); F.idle(40)
  for i = 1, 60 do F.press("A", 2); F.idle(25); if C.free() and i > 8 then break end end
  C.settle("B", 60)
end
local function notice(tag, older, younger, shot)
  C.swarp(84, 27, 5, 18); F.face("Right")
  local t = C.readAll(tag, shot)
  F.check(tag .. ": older " .. older .. ", younger " .. younger, #t == 3 and t[2]:find(older, 1, true) and t[3]:find(younger, 1, true), table.concat(t, " // "))
end
function SECTIONS.salon()
  C.setTime(12, 0)
  notice("salon_day", "Open for a cut now", "Back this evening", true)
  haircut(20)
  notice("salon_day_cut", "Today's cut is done", "Back this evening", false)
  C.setTime(22, 0); F.idle(600); F.shot("salon_night")
  notice("salon_night", "Back in the morning", "Open for a cut now", true)
  haircut(16)
  notice("salon_night_cut", "Back in the morning", "Tonight's cut is done", false)
  C.advance(150); F.idle(9000)   -- past midnight and one full time-events period
  notice("salon_after_midnight", "Back in the morning", "Open for a cut now", false)
  C.setTime(10, 0); F.idle(600)
  notice("salon_morning", "Open for a cut now", "Back this evening", false)
  alive("salon")
end

function SECTIONS.shoal()
  for _, tc in ipairs({ { 9, "in" }, { 15, "out" }, { 21, "in" }, { 3, "out" }, { 8, "out" }, { 2, "in" } }) do
    C.setTime(tc[1], 5)
    C.swarp(0, 40, 22, 20); F.step("Up")
    for _ = 1, 200 do F.idle(4); if F.grp() == 24 and F.ow() then break end end
    C.settle("B", 20)
    C.swarp(24, 46, 18, 16); F.face("Up")
    local t = C.readAll("shoal" .. tc[1], tc[1] == 9 or tc[1] == 15)
    F.check("shoal at " .. tc[1] .. ":05: the tide is " .. tc[2], #t >= 2 and last(t):find("The tide's " .. tc[2] .. " right now", 1, true) ~= nil, last(t))
  end
  alive("shoal")
end

-- Sprout Tower 3F: the painting from the one tile in front of it, both statues beside Sage Li from
-- every open side, and nothing left on the cells the interactions moved off.
function SECTIONS.sprout()
  setRegion(REGION_JOHTO)
  local G, M = 78, 8
  standBy(G, M, 5, 17, "right")
  local ref = last(C.readAll("sprout_ref", true))
  F.check("sprout: the lower statue reads", ref:find("statue", 1, true) ~= nil or ref:find("STATUE", 1, true) ~= nil, ref)
  standBy(G, M, 10, 2, "below")
  local t = C.readAll("sprout_painting", true)
  F.check("sprout: the painting reads from (10,3)", #t == 1 and t[1]:find("painting of a|BELLSPROUT", 1, true) ~= nil, last(t))
  for _, c in ipairs({ { 8, 3, "below" }, { 8, 3, "left" }, { 8, 3, "right" }, { 14, 3, "below" }, { 14, 3, "left" }, { 14, 3, "right" } }) do
    local tag = string.format("sprout statue (%d,%d) from %s", c[1], c[2], c[3])
    if standBy(G, M, c[1], c[2], c[3]) then
      t = C.readAll("sprout_statue", c[3] == "below")
      F.check(tag .. ": the statue description", #t == 1 and t[1] == ref, last(t))
    else
      F.check(tag .. ": reached", false, C.where())
    end
  end
  -- Sage Li stands at (11,3); the cells the painting and statue heads used to answer from are walls.
  standBy(G, M, 9, 2, "below")
  t = C.readAll("sprout_wall", false)
  F.check("sprout: the wall beside the painting is silent", #t == 0, last(t))
  standBy(G, M, 12, 2, "below")
  t = C.readAll("sprout_wall2", false)
  F.check("sprout: the wall right of Sage Li is silent", #t == 0, last(t))
  alive("sprout")
end

-- Johto Route 23: the sign beside the Victory Road mouth, the cliff path it describes, and the
-- west path where silent sign art used to stand.
function SECTIONS.johto23()
  setRegion(REGION_JOHTO)
  local G, M = 99, 11
  standBy(G, M, 19, 21, "below")
  local walked = C.walkedIn()
  F.check("johto23: holding Up into the sign reads it", walked, C.where())
  local t = C.readAll("johto23_sign", true, nil, walked)
  F.check("johto23: the sign points to Indigo Plateau", #t == 1 and t[1]:find("INDIGO PLATEAU|Follow the cliff path north.", 1, true) ~= nil, last(t))
  F.check("johto23: the cliff path leads north to the gate row", F.route({ { 21, 22 }, { 21, 11 }, { 10, 11 }, { 10, 1 } }, "johto23_path"), C.where())
  for _ = 1, 6 do F.step("Up"); if F.mapn() ~= M then break end end
  C.settle("B", 40)
  F.check("johto23: the path crosses onto Indigo Plateau", F.grp() == G and F.mapn() ~= M, C.where())
  F.shot("johto23_plateau")
  C.swarp(G, M, 3, 24); F.face("Up")
  t = C.readAll("johto23_west", false)
  F.check("johto23: nothing answers on the west path", #t == 0, last(t))
  F.check("johto23: the old sign cell is walkable", F.step("Up") and select(2, F.pos()) == 23, C.where())
  for _, x in ipairs({ 2, 5, 18, 21 }) do
    standBy(G, M, x, 8, "below")
    t = C.readAll("johto23_statue" .. x, x == 2)
    F.check("johto23: the statue at (" .. x .. ",8) reads", #t >= 1, last(t))
  end
  alive("johto23")
end

-- Silph Co.: every warp pad on floors 2 to 11 is stepped on from the open cell beside it (rows are
-- pad x, y, standing x, y, facing). The pad's metatile names a floor, the warp must land on that
-- floor, and the pad landed on must name the floor just left.
local SILPH_PADS = {
  [2] = { { 2, 6, 2, 7, "Up" }, { 15, 6, 15, 7, "Up" }, { 7, 19, 7, 20, "Up" }, { 33, 19, 33, 20, "Up" } },
  [3] = { { 4, 6, 4, 7, "Up" }, { 13, 14, 13, 15, "Up" }, { 2, 14, 2, 15, "Up" }, { 3, 20, 3, 21, "Up" }, { 29, 14, 29, 15, "Up" }, { 32, 20, 32, 21, "Up" }, { 33, 5, 33, 6, "Up" } },
  [4] = { { 18, 6, 18, 7, "Up" }, { 12, 9, 12, 10, "Up" }, { 2, 20, 2, 21, "Up" }, { 18, 14, 18, 15, "Up" } },
  [5] = { { 15, 7, 15, 8, "Up" }, { 10, 20, 10, 21, "Up" }, { 2, 20, 2, 21, "Up" }, { 33, 5, 33, 6, "Up" } },
  [6] = { { 29, 5, 29, 6, "Up" }, { 2, 6, 2, 7, "Up" } },
  [7] = { { 5, 8, 5, 9, "Up" }, { 25, 17, 25, 18, "Up" }, { 5, 4, 5, 5, "Up" } },
  [8] = { { 11, 10, 10, 10, "Right" }, { 10, 6, 10, 7, "Up" }, { 2, 12, 2, 13, "Up" }, { 2, 17, 2, 18, "Up" } },
  [9] = { { 22, 18, 21, 18, "Right" }, { 9, 4, 9, 5, "Up" } },
  [10] = { { 10, 14, 10, 15, "Up" }, { 14, 9, 14, 10, "Up" }, { 14, 17, 14, 18, "Up" } },
  [11] = { { 2, 5, 2, 6, "Up" } },
}
local PAD_FLOOR = { [0x3FA] = 2, [0x3FB] = 3, [0x3FC] = 4, [0x3FD] = 5, [0x3FE] = 6, [0x3FF] = 7, [0x3E6] = 8, [0x3E7] = 9, [0x3E9] = 10, [0x3EA] = 11 }
local FLAG_HIDE_SILPH_ROCKETS = 0xA93
function SECTIONS.silph()
  setRegion(REGION_KANTO)
  C.setFlag(FLAG_HIDE_SILPH_ROCKETS)   -- the liberated building: no trainer walks up mid-step
  local G, shown, n = 35, {}, 0
  for f = 2, 11 do
    for _, pad in ipairs(SILPH_PADS[f]) do
      local px, py, sx, sy, dir = pad[1], pad[2], pad[3], pad[4], pad[5]
      local tag = string.format("silph %dF pad (%d,%d)", f, px, py)
      if C.swarp(G, 46 + f, sx, sy) then
        local label = PAD_FLOOR[C.tile(px, py)]
        F.face(dir); F.idle(10)
        if label and not shown[label] then shown[label] = true; F.idle(30); F.shot("silph_pad_to_" .. label) end
        F.press(dir, 20)
        for _ = 1, 400 do
          F.idle(2)
          local x, y = F.pos()
          if C.free() and (F.mapn() ~= 46 + f or ((x ~= px or y ~= py) and (x ~= sx or y ~= sy))) then break end
        end
        C.settle("B", 20)
        local x, y = F.pos()
        local back = PAD_FLOOR[C.tile(x, y)]
        n = n + 1
        F.check(tag .. ": lands on the floor it names", label ~= nil and F.grp() == G and F.mapn() == 46 + label and (x ~= px or y ~= py or label ~= f),
          string.format("label %s, at %s", tostring(label), C.where()))
        F.check(tag .. ": the arrival pad names the floor left", back == f, string.format("arrival label %s at %s", tostring(back), C.where()))
      else
        F.check(tag .. ": reached", false, C.where())
      end
    end
  end
  F.check("silph: all 34 pads were stepped on", n == 34, "n=" .. n)
  alive("silph")
end

-- National Park Bug-Catching Contest: the five judging mats exist only while the ceremony runs.
local MAT_TOP, MAT_MIDDLE, MAT_BOTTOM = 0x302, 0x303, 0x304
local FLAG_SYS_BUG_CONTEST_MODE = 0x948 + 0x21
local VAR_BUG_CONTEST_STATE = 0xA080 + 0x0E
local function matCells()
  local t = {}
  for _, x in ipairs({ 16, 18, 20, 22, 24 }) do for y = 28, 30 do t[#t + 1] = C.tile(x, y) end end
  return t
end
local function matCount(t)
  local n = 0
  for _, v in ipairs(t) do if v >= MAT_TOP and v <= MAT_BOTTOM then n = n + 1 end end
  return n
end
local function matsLaid(t)
  for i, v in ipairs(t) do if v ~= MAT_TOP + (i - 1) % 3 then return false end end
  return true
end
local function same(a, b)
  for i = 1, #a do if a[i] ~= b[i] then return false end end
  return true
end
local function enterContest()
  F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, 100, 0, "hub")
  if not F.warpTo(0, 8, 3, 0, 0, 7, 0, 0, 0, 83, 7, "parkgate") then return false end
  setRegion(REGION_JOHTO)
  C.settle("B", 30)
  F.leg(4, 2); F.face("Left"); F.press("A", 3); F.idle(40)
  for _ = 1, 400 do
    F.press("A", 2); F.idle(18)
    if F.grp() == 83 and F.mapn() == 5 and F.ow() then break end
  end
  C.settle("B", 40)
  return F.grp() == 83 and F.mapn() == 5 and flag(FLAG_SYS_BUG_CONTEST_MODE)
end
function SECTIONS.contest()
  setRegion(REGION_JOHTO)
  C.swarp(83, 4, 20, 32)
  local grass = matCells()
  F.shot("contest_park_plain")
  F.check("contest: the plain park has no mats", matCount(grass) == 0, "mats=" .. matCount(grass))
  for round = 1, 2 do
    local tag = "contest" .. round
    if not F.check(tag .. ": the gate attendant starts a contest", enterContest(), C.where()) then return end
    F.check(tag .. ": the lineup is grass while the contest runs", same(matCells(), grass), "mats=" .. matCount(matCells()))
    C.giveMon(13, 8, { 40 })
    C.swarp(83, 5, 20, 32); C.settle("B", 20)
    F.check(tag .. ": still grass after the map reloads mid-contest", same(matCells(), grass), "mats=" .. matCount(matCells()))
    if round == 1 then F.shot(tag .. "_running") end
    C.swarp(83, 5, 13, 47)
    F.step("Down"); F.step("Down")
    local judged = false
    for _ = 1, 900 do
      if F.reportCrash(tag) then break end
      local x, y = F.pos()
      if F.mapn() == 5 and regionVar(VAR_BUG_CONTEST_STATE) == 3 and x == 20 and y == 28 and F.ow() then judged = true; break end
      if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then
        F.idle(30); F.press("Down", 2); F.idle(20); F.press("A", 2); F.idle(40)
        if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then F.press("A", 2); F.idle(40) end
      else
        F.press("A", 2); F.idle(18)
      end
    end
    F.idle(40)
    local mats = matCells()
    F.shot(tag .. "_judging")
    F.check(tag .. ": the ceremony lays all five mats", judged and matsLaid(mats), "mats=" .. matCount(mats))
    for _ = 1, 900 do
      if F.grp() == 83 and F.mapn() == 7 and F.ow() and not flag(FLAG_SYS_BUG_CONTEST_MODE) then break end
      if F.reportCrash(tag .. "_end") then break end
      F.press("A", 2); F.idle(18)
    end
    C.settle("B", 60)
    F.check(tag .. ": the contest ends at the gate", F.grp() == 83 and F.mapn() == 7 and not flag(FLAG_SYS_BUG_CONTEST_MODE), C.where())
    C.swarp(83, 4, 20, 32)
    F.check(tag .. ": the park after the contest has no mats", same(matCells(), grass), "mats=" .. matCount(matCells()))
    if round == 1 then F.shot(tag .. "_after") end
    -- One contest a day: clear the daily limit the way the day change does, for the second round.
    local a = F.sb3() + S.SaveBlock3.johtoFlags + (0xC1 // 8)
    F.w8(a, F.r8(a) & ~(1 << (0xC1 % 8)) & 0xFF)
  end
  alive("contest")
end

-- Olivine Lighthouse: the beacon lens is dark while AMPHY is sick and lit from the cure onward,
-- and the city's own beacon glow at night follows the same story beat.
local LENS = { { 154, 8 }, { 155, 8 }, { 154, 9 }, { 155, 9 } }
local LENS_DARK, LENS_LIT = 0x3D8, 0x3DC
local FLAG_AMPHAROS_HEALED, FLAG_HIDE_OLIVINE_CITY_GYM_JASMINE = 0x60EB, 0x6137
local VAR_OLIVINE_CITY_STATE = 0xA0A4
local ITEM_SECRET_POTION = 888
local function lens(base)
  for i, c in ipairs(LENS) do if C.tile(c[1], c[2]) ~= base + i - 1 then return false end end
  return true
end
local function lensText() return string.format("%03X %03X %03X %03X", C.tile(154, 8), C.tile(155, 8), C.tile(154, 9), C.tile(155, 9)) end
-- The light sprite the city draws at the lighthouse top (39,38), if any.
local function cityBeacon()
  for i = 0, S.Sprite.count - 1 do
    local a = S.gSprites + i * S.Sprite.stride
    local flags = F.r8(a + 0x3E)
    if flags & 1 ~= 0 and (F.r32(a + 0x1C) & ~1) == (S.UpdateLightSprite & ~1)
      and F.rs16(a + 0x2E + 12) - 7 == 39 and F.rs16(a + 0x2E + 14) - 7 == 38 then
      return (flags >> 2) & 1 == 0
    end
  end
  return nil
end
local function cityAtNight(tag)
  C.swarp(87, 0, 32, 42); C.settle("B", 20)
  if not F.route({ { 33, 42 }, { 33, 41 } }, tag) then   -- a pop-up notice can interrupt the walk
    C.settle("B", 40); F.route({ { 33, 42 }, { 33, 41 } }, tag)
  end
  F.idle(240); C.settle("B", 40)
  F.shot(tag)
  return cityBeacon()
end
-- The top room sits past x 127, which a script warp's signed byte cannot name: arrive on its stair warp
-- and walk.
local function topRoom(x, y, face)
  local px, py = F.pos()
  if not (F.grp() == 88 and F.mapn() == 5 and px >= 148) then
    C.runScript({ 0x39, 88, 5, 14, 0xFF, 0xFF, 0xFF, 0xFF, 0x27, 0x02 })
    for _ = 1, 900 do
      F.idle(2)
      px = F.pos()
      if F.grp() == 88 and F.mapn() == 5 and px >= 148 and C.free() then break end
    end
    F.idle(40)
  end
  local cx, cy = F.pos()
  local path = {}
  if cy > 10 then path[#path + 1] = { 156, 10 } elseif cy < 10 then path[#path + 1] = { cx, 10 } end
  if x ~= 156 then path[#path + 1] = { x, 10 } end
  path[#path + 1] = { x, y }
  F.route(path, "beacon_walk")
  F.face(face); F.idle(6)
end
function SECTIONS.beacon()
  setRegion(REGION_JOHTO)
  C.setTime(22, 30)
  C.setFlag(FLAG_HIDE_OLIVINE_CITY_GYM_JASMINE)   -- Jasmine is away at the lighthouse, as the city's arrival trigger leaves it
  C.setVar(VAR_OLIVINE_CITY_STATE, 4)             -- the medicine has been fetched
  C.addItem(ITEM_SECRET_POTION, 1)
  local lit = cityAtNight("beacon_city_sick")
  F.check("beacon: the city shows no beacon glow at night while AMPHY is sick", lit == nil, tostring(lit))
  topRoom(156, 10, "Up")
  F.shot("beacon_top_sick")
  F.check("beacon: the lens is dark while AMPHY is sick", lens(LENS_DARK), lensText())
  topRoom(157, 8, "Left")
  local t = C.readAll("beacon_amphy_sick", false)
  F.check("beacon: AMPHY is still sick", #t >= 1 and lens(LENS_DARK), table.concat(t, " // "))
  -- Decline first: nothing may change.
  topRoom(156, 10, "Up")
  t = C.readAll("beacon_decline", false, "B")
  F.check("beacon: declining keeps the medicine and the dark lens", lens(LENS_DARK) and F.itemCount(ITEM_SECRET_POTION) == 1
    and not johtoFlag(FLAG_AMPHAROS_HEALED), lensText())
  -- The cure, sampled while the scene still runs.
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  local litDuringScene, shot = false, false
  for f = 1, 6000 do
    F.idle(1)
    if not C.free() and lens(LENS_LIT) then
      litDuringScene = true
      if not shot and not johtoFlag(FLAG_AMPHAROS_HEALED) and f % 30 == 0 then
        local pal = F.r16(0x05000000)
        if pal ~= 0x7FFF and pal ~= 0 then shot = true; F.shot("beacon_lit_in_scene") end
      end
    end
    if C.free() and f > 200 then break end
    if f % 24 == 0 then F.press("A", 2) end
  end
  C.settle("B", 40)
  F.shot("beacon_top_cured")
  F.check("beacon: the cure lights the lens before control returns", litDuringScene and lens(LENS_LIT), lensText())
  F.check("beacon: the cure took the medicine and set the story state", F.itemCount(ITEM_SECRET_POTION) == 0
    and johtoFlag(FLAG_AMPHAROS_HEALED) and regionVar(VAR_OLIVINE_CITY_STATE) == 5 and obj(12) == nil,
    string.format("potion=%d state=%d", F.itemCount(ITEM_SECRET_POTION), regionVar(VAR_OLIVINE_CITY_STATE)))
  topRoom(157, 8, "Left")
  t = C.readAll("beacon_amphy_well", false)
  F.check("beacon: AMPHY's flash leaves the lens lit", lens(LENS_LIT), lensText())
  F.check("beacon: a save in the lit room succeeds", saveGame())
  F.check("beacon: Continue in the top room", continueGame() and F.grp() == 88 and F.mapn() == 5, C.where())
  F.shot("beacon_continue")
  F.check("beacon: the lens is lit after Continue", lens(LENS_LIT), lensText())
  C.swarp(87, 0, 32, 42); topRoom(156, 10, "Up")
  F.check("beacon: the lens is lit on a later visit", lens(LENS_LIT), lensText())
  lit = cityAtNight("beacon_city_cured")
  F.check("beacon: the city shows the beacon glow at night after the cure", lit == true, tostring(lit))
  alive("beacon")
end

-- Union Cave: Firebreather Bill's clue against the day LAPRAS really waits on B2F, on seven
-- consecutive days, then after the catch.
local FLAG_CAUGHT_UNION_CAVE_LAPRAS = 0x6039
local function billSays(tag, shot)
  standBy(82, 2, 27, 30, "right")
  local t = C.readAll(tag, shot)
  return last(t)
end
function SECTIONS.union()
  setRegion(REGION_JOHTO)
  fightLead(FLAG_JOHTO_BADGE_8)
  C.setTime(12, 0)
  standBy(82, 2, 27, 30, "right")
  F.press("A", 2)
  F.check("union: Bill battles on the first talk and is beaten", fight("union_bill"), C.where())
  C.settle("B", 40)
  local fridays = 0
  for day = 1, 7 do
    local clue = billSays("union_day" .. day, false)
    local bill = obj(5)
    local hears = clue:find("Hear that low cry", 1, true) ~= nil
    local hint = clue:find("On Fridays, I hear a cry", 1, true) ~= nil
    C.swarp(82, 4, 15, 37); C.settle("B", 20)
    local lapras = obj(6)
    local there = lapras ~= nil and not lapras.hidden
    if there then fridays = fridays + 1 end
    if there or day == 1 then F.shot("union_b2f_day" .. day) end
    F.check("union day " .. day .. ": Bill's clue matches LAPRAS on B2F", (hears and there) or (hint and not there),
      string.format("lapras=%s clue=%s", tostring(there), clue))
    F.check("union day " .. day .. ": Bill faces the water after speaking", bill ~= nil, "no Bill")
    C.advance(1440)
  end
  F.check("union: exactly one day of the week has the cry", fridays == 1, "days=" .. fridays)
  C.setFlag(FLAG_CAUGHT_UNION_CAVE_LAPRAS)   -- the catch itself is a battle outcome; its flag is what Bill reads
  for day = 1, 7 do
    local clue = billSays("union_caught" .. day, day == 1)
    if not clue:find("dripping water", 1, true) then
      F.check("union: after the catch Bill hears only dripping water (day " .. day .. ")", false, clue)
    end
    C.advance(1440)
  end
  F.check("union: after the catch Bill hears only dripping water all week", true)
  alive("union")
end

-- Weather Institute 2F: Shelly's defeat with the party and every box full. CASTFORM must wait beside
-- the scientist, visibly, until there is room, and leave the floor when it is handed over.
local VAR_WEATHER_INSTITUTE_STATE, FLAG_RECEIVED_CASTFORM = 0x40B3, 0x97
local SPECIES_CASTFORM = 351
local BOXES, PER_BOX = 14, 30
local function boxSlot(i) return F.r32(S.gPokemonStoragePtr) + 4 + i * S.BoxPokemon.size end
local function boxCount()
  local n = 0
  for i = 0, BOXES * PER_BOX - 1 do if F.r32(boxSlot(i)) ~= 0 or F.r32(boxSlot(i) + 4) ~= 0 then n = n + 1 end end
  return n
end
local function castform() local o = obj(9); return o ~= nil and not o.hidden, o end
-- Kanto Route 23: at each gate the plaque names the badge its guard asks for, with one badge too few
-- and then with the badge, going north through it and back south. Every gate is met on its step
-- trigger; at the two water gates the arrival warp sets the player down in the lane below it.
local FLAG_KANTO_BADGE_1, VAR_MAP_SCENE_ROUTE23 = 0xA4B, 0xA038
local GATES = {
  { n = 2, name = "CASCADE BADGE", step = { 13, 150 }, guard = { 15, 150 }, plaques = { { 12, 150 }, { 16, 150 } } },
  { n = 3, name = "THUNDER BADGE", step = { 6, 141 }, guard = { 8, 141 }, plaques = { { 5, 141 }, { 9, 141 } } },
  { n = 4, name = "RAINBOW BADGE", step = { 12, 124 }, guard = { 14, 124 }, plaques = { { 11, 124 }, { 15, 124 } } },
  { n = 5, name = "SOUL BADGE", step = { 13, 113 }, plaques = { { 11, 112, "Right" } } },
  { n = 6, name = "MARSH BADGE", step = { 7, 95 }, plaques = { { 6, 95 } } },
  { n = 7, name = "VOLCANO BADGE", step = { 12, 62 }, guard = { 14, 62 }, plaques = { { 11, 62 }, { 15, 62 } } },
  { n = 8, name = "EARTH BADGE", step = { 4, 36 }, guard = { 6, 36 }, plaques = { { 3, 36 }, { 7, 36 } } },
}
-- The two southern gates lie past y 127, which a script warp's signed byte cannot name: arrive by the
-- Route 22 gatehouse door and walk. Row 150 fronts the Cascade gate, row 141 the Thunder gate, and
-- column 13 joins them through the opened Cascade gate.
local function at23(x, y)
  if y <= 127 then return C.swarp(37, 42, x, y) end
  local cx, cy = F.pos()
  if not (F.grp() == 37 and F.mapn() == 42 and cy >= 136) then
    C.runScript({ 0x39, 37, 42, 2, 0xFF, 0xFF, 0xFF, 0xFF, 0x27, 0x02 })
    for _ = 1, 900 do
      F.idle(2)
      cx, cy = F.pos()
      if F.grp() == 37 and F.mapn() == 42 and cy >= 136 and C.free() then break end
    end
    F.idle(40)
    cx, cy = F.pos()
  end
  local path = {}
  if cy > 151 then path[#path + 1] = { cx, 150 }; cy = 150 end
  if cy < 141 then path[#path + 1] = { cx, 141 }; cy = 141 end
  if (cy >= 149) ~= (y >= 149) then
    path[#path + 1] = { 13, cy }
    path[#path + 1] = { 13, y }
  end
  path[#path + 1] = { x, y }
  F.route(path, "route23_walk")
  cx, cy = F.pos()
  return cx == x and cy == y
end
local function plaques(g, tag, shot)
  local ok, got = true, {}
  for i, p in ipairs(g.plaques) do
    at23(p[1], p[2]); F.face(p[3] or "Up")
    local t = last(C.readAll(tag .. "_plaque" .. i, shot and i == 1))
    got[#got + 1] = t
    if t:match("of the ([%u ]+)%.") ~= g.name then ok = false end
  end
  return ok, table.concat(got, " // ")
end
function SECTIONS.route23()
  setRegion(REGION_KANTO)
  C.setTime(12, 0)
  C.giveMon(150, 100, { MOVE_SWIFT }); leadStrongest()
  C.setFlag(FLAG_KANTO_BADGE_1)
  C.setVar(VAR_MAP_SCENE_ROUTE23, 1)   -- the Route 22 guard has seen the BOULDERBADGE
  for _, g in ipairs(GATES) do
    local tag = "route23_" .. (g.name:lower():gsub(" ", ""))
    local at = g.step
    repel()
    local ok, text = plaques(g, tag .. "_before", true)
    F.check(tag .. ": every plaque names the " .. g.name .. " with " .. (g.n - 1) .. " badges", ok, text)
    at23(at[1], at[2]); C.settle("B", 10)
    -- One badge too few.
    F.w8(S.gStringVar4, 0xFF)
    F.step("Up")
    local t = C.readAll(tag .. "_refused", false, "A", true)
    local x, y = F.pos()
    F.shot(tag .. "_refused")
    F.check(tag .. ": the guard refuses and names the plaque's badge", table.concat(t, " "):find("t have the " .. g.name, 1, true) ~= nil
      and x == at[1] and y == at[2] and regionVar(VAR_MAP_SCENE_ROUTE23) == g.n - 1, C.where() .. " " .. table.concat(t, " // "))
    -- With the badge.
    C.setFlag(FLAG_KANTO_BADGE_1 + g.n - 1)
    F.w8(S.gStringVar4, 0xFF)
    F.step("Up")
    t = C.readAll(tag .. "_passed", false, "A", true)
    F.check(tag .. ": the guard recognises the same badge", table.concat(t, " "):find("That is the " .. g.name, 1, true) ~= nil
      and regionVar(VAR_MAP_SCENE_ROUTE23) == g.n, table.concat(t, " // "))
    -- North through the gate, then back south and north again: no second challenge.
    local quiet = true
    for _, ty in ipairs({ at[2] - 3, at[2], at[2] - 2 }) do
      F.leg(at[1], ty); F.idle(8)
      if not C.free() then
        quiet = false
        F.L(string.format("  %s: stopped at %s ptr=%08X lock=%d", tag, C.where(), F.r32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr), F.r8(S.sLockFieldControls)))
        F.shot(tag .. "_stopped")
        C.settle("B", 40)
      end
    end
    x, y = F.pos()
    F.check(tag .. ": the opened gate is crossed both ways unchallenged", quiet and x == at[1] and y <= at[2] - 2, C.where())
    ok, text = plaques(g, tag .. "_after", false)
    F.check(tag .. ": the plaques read the same with " .. g.n .. " badges", ok, text)
  end
  -- All eight held: every land guard, spoken to, still names his own plaque's badge.
  for _, g in ipairs(GATES) do
    if g.guard then
      at23(g.guard[1], g.guard[2]); F.face("Up")
      local t = C.readAll("route23_all_" .. (g.name:lower():gsub(" ", "")), false)
      F.check("route23: with all badges the " .. g.name .. " guard still names it", table.concat(t, " "):find("That is the " .. g.name, 1, true) ~= nil, table.concat(t, " // "))
    end
  end
  alive("route23")
end

-- Ilex Forest: the charcoal maker's FARFETCH'D. Each run is watched cell by cell and the prints left
-- behind must mark exactly the cells it ran over, pointing the way it went, with every other cell of
-- the clearing untouched; across a save and Continue mid-chase; and gone once it is herded home.
local VAR_ILEX_FOREST_FARFETCHD, VAR_ILEX_TRACKS = 0xA08D, 0x4083
local TRACKS, IX0, IY0, IX1, IY1 = 0x2BB, 26, 30, 72, 56
local DIRIDX = { ["0,-1"] = 0, ["0,1"] = 1, ["-1,0"] = 2, ["1,0"] = 3 }
local function ilexGrid()
  local g = {}
  for y = IY0, IY1 do for x = IX0, IX1 do g[y * 256 + x] = C.tile(x, y) end end
  return g
end
local function isTrack(t) return t >= TRACKS and t < TRACKS + 12 end
-- Compare the clearing with the pristine grid plus the prints a watched path should have left.
local function tracksMatch(pristine, path)
  local want, marks = {}, 0
  for i = 1, #path - 1 do
    local a, b = path[i], path[i + 1]
    want[a[2] * 256 + a[1]] = DIRIDX[(b[1] - a[1]) .. "," .. (b[2] - a[2])]
  end
  for y = IY0, IY1 do
    for x = IX0, IX1 do
      local k = y * 256 + x
      local t, dir = C.tile(x, y), want[k]
      if dir == nil then
        if t ~= pristine[k] then return false, string.format("stray %03X at (%d,%d), floor %03X", t, x, y, pristine[k]) end
      elseif isTrack(t) then
        marks = marks + 1
        if (t - TRACKS) % 4 ~= dir then return false, string.format("print %03X at (%d,%d) points the wrong way", t, x, y) end
      elseif t ~= pristine[k] then
        return false, string.format("%03X at (%d,%d) is neither a print nor its floor %03X", t, x, y, pristine[k])
      end
    end
  end
  return true, marks .. " prints over " .. (#path - 1) .. " cells"
end
-- Talk to the bird with local id `id` from `side` and watch where it runs.
local SPOT = { [3] = { 42, 47 }, [13] = { 42, 39 }, [15] = { 64, 40 }, [14] = { 61, 49 } }
local function chase(id, side, tag)
  local at = SPOT[id]
  if id == 3 and regionVar(VAR_ILEX_FOREST_FARFETCHD) == 1 then at = { 33, 51 } end
  if not standBy(80, 3, at[1], at[2], side) then F.check(tag .. ": reached the bird's spot", false, C.where()); return nil end
  local o = obj(id)
  if not o or o.hidden or o.x ~= at[1] or o.y ~= at[2] then
    F.shot(tag .. "_missing")
    F.check(tag .. ": the bird waits here", false, "local id " .. id .. (o and string.format(" at (%d,%d)", o.x, o.y) or " absent")); return nil
  end
  local path = { { o.x, o.y } }
  F.press("A", 2)
  local calm = 0
  for f = 1, 3000 do
    F.idle(1)
    local n = obj(id)
    if n and (n.x ~= path[#path][1] or n.y ~= path[#path][2]) and C.scriptLive() then path[#path + 1] = { n.x, n.y } end
    if C.free() then calm = calm + 1; if calm > 30 then break end else calm = 0; if f % 24 == 0 then F.press("A", 2) end end
  end
  return path
end
function SECTIONS.ilex()
  setRegion(REGION_JOHTO)
  C.setTime(12, 0)
  repel()
  C.clearFlag(0x607F); C.clearFlag(0x6080)   -- as Bugsy's defeat leaves them: the apprentice and the first bird are out
  C.swarp(80, 3, 42, 50); C.settle("B", 20)
  local pristine = ilexGrid()
  local clean = true
  for _, t in pairs(pristine) do if isTrack(t) then clean = false end end
  F.check("ilex: no prints before the chase", clean and regionVar(VAR_ILEX_FOREST_FARFETCHD) == 0 and var(VAR_ILEX_TRACKS) == 0,
    "tracks var " .. var(VAR_ILEX_TRACKS))
  local F1, F2, F3, F4 = 3, 13, 15, 14
  local RUNS = {
    { F1, "below", 6 }, { "continue" }, { F2, "above", 6 }, { F1, "below", 6 }, { F2, "below", 9 }, { F3, "above", 6 },
    { F4, "below", 9 }, { F3, "below", 9 }, { F2, "below", 9 }, { F3, "above", 6 }, { F4, "above", 9 },
    { F1, "above", 13 }, { "continue" }, { F1, "left", 13 }, { F1, "above", 13 },
  }
  local path
  for i, r in ipairs(RUNS) do
    local tag = "ilex_run" .. i
    if r[1] == "continue" then
      local saved = saveGame()
      local back = continueGame() and F.grp() == 80 and F.mapn() == 3
      local ok, why = tracksMatch(pristine, path or {})
      F.shot(tag .. "_continue")
      F.check(tag .. ": the prints are the same after a save and Continue", saved and back and ok, tostring(why))
    else
      path = chase(r[1], r[2], tag)
      if not path then break end
      local ok, why = tracksMatch(pristine, path)
      if i <= 3 or not ok then
        C.swarp(80, 3, path[1][1] + ((r[2] == "left") and -1 or 0), path[1][2] + ((r[2] == "above") and -1 or (r[2] == "below") and 1 or 0))
        F.shot(tag)
      end
      F.check(tag .. ": the bird ran " .. r[3] .. " cells", #path - 1 == r[3], (#path - 1) .. " cells from (" .. path[1][1] .. "," .. path[1][2] .. ")")
      F.check(tag .. ": the prints mark exactly its run", ok and var(VAR_ILEX_TRACKS) ~= 0, tostring(why))
    end
  end
  -- Herded home: from below at the apprentice's side it leaves, and the prints go with it.
  path = chase(F1, "below", "ilex_home")
  local ok, why = tracksMatch(pristine, {})
  F.shot("ilex_home")
  F.check("ilex: herded home, every print is gone", path ~= nil and ok and var(VAR_ILEX_TRACKS) == 0 and regionVar(VAR_ILEX_FOREST_FARFETCHD) == 2, tostring(why))
  C.swarp(80, 3, 42, 50); C.swarp(80, 3, 33, 50)
  ok, why = tracksMatch(pristine, {})
  F.check("ilex: and none return on a later visit", ok, tostring(why))
  alive("ilex")
end

function SECTIONS.castform()
  setRegion(REGION_HOENN)
  fightLead(FLAG_BADGE08_GET)
  while F.r8(S.gPartiesCount) < 6 do C.giveMon(263, 5, { 33 }) end
  F.dbg(); F.idle(60)
  for i, row in ipairs({ 1, 1, 0 }) do
    for _ = 1, row do F.press("Down", 3); F.idle(16) end
    F.press("A", 3); F.idle(i == 3 and 240 or 60)
  end
  C.settle("B", 40)
  local total = BOXES * PER_BOX
  if not F.check("castform: setup: party and boxes are full", F.r8(S.gPartiesCount) == 6 and boxCount() == total,
    string.format("party=%d boxes=%d", F.r8(S.gPartiesCount), boxCount())) then return end
  C.swarp(32, 1, 5, 6); C.settle("B", 10)
  local vis = castform()
  F.check("castform: hidden while Team Aqua holds the floor", not vis and var(VAR_WEATHER_INSTITUTE_STATE) == 0, "state=" .. var(VAR_WEATHER_INSTITUTE_STATE))
  F.shot("castform_aqua")
  F.face("Left"); F.press("A", 2)
  F.check("castform: Shelly battles and is beaten", fight("castform_shelly"), C.where())
  C.settle("B", 60)
  local o
  vis, o = castform()
  F.shot("castform_full")
  F.check("castform: with no room it stays beside the scientist", vis and not flag(FLAG_RECEIVED_CASTFORM) and var(VAR_WEATHER_INSTITUTE_STATE) == 1
    and boxCount() == total and F.r8(S.gPartiesCount) == 6, o and string.format("(%d,%d)", o.x, o.y) or "no object")
  if o then
    local sci = obj(5)
    F.check("castform: it floats next to the scientist", sci ~= nil and math.abs(sci.x - o.x) + math.abs(sci.y - o.y) <= 2,
      sci and string.format("scientist (%d,%d) castform (%d,%d)", sci.x, sci.y, o.x, o.y) or "no scientist")
    standBy(32, 1, o.x, o.y, "below")
    vis = castform()
    local t = C.readAll("castform_talk", true)
    F.check("castform: it is still there on re-entry and answers", vis and last(t):find("bobs in the air", 1, true) ~= nil, last(t))
  end
  local sci = obj(5)
  if sci then
    standBy(32, 1, sci.x, sci.y, "right")
    local t = C.readAll("castform_refused", false)
    vis = castform()
    F.check("castform: the scientist's offer with no room changes nothing", vis and not flag(FLAG_RECEIVED_CASTFORM) and boxCount() == total, last(t))
    -- Make room the way a release does, then take it.
    for k = 0, S.BoxPokemon.size - 1 do F.w8(boxSlot(total - 1) + k, 0) end
    standBy(32, 1, sci.x, sci.y, "right")
    t = C.readAll("castform_given", false, "B")
    vis = castform()
    F.shot("castform_given")
    F.check("castform: handed over to the freed box slot, it leaves the floor", not vis and flag(FLAG_RECEIVED_CASTFORM) and boxCount() == total,
      string.format("visible=%s boxes=%d %s", tostring(vis), boxCount(), table.concat(t, " // ")))
    C.swarp(32, 1, 10, 6); C.settle("B", 10)
    F.check("castform: gone on the next visit", not castform())
  else
    F.check("castform: the scientist is on the floor", false)
  end
  alive("castform")
end

-- CASTFORM runs last: it leaves the party and every box full.
local ORDER = { "hoenn", "feeders", "kanto", "johto", "harvest", "salon", "shoal", "silph", "contest", "sprout", "johto23",
  "ilex", "beacon", "route23", "union", "castform" }
F.run(function()
  if not F.boot(nil) then return F.finish() end
  C.giveMon(263, 20, { 33 })
  C.addItem(ITEM_POKEBLOCK_CASE, 1)
  addMoney(9000)
  C.setTime(12, 0); C.clockSet()
  F.dbg(); F.idle(30); F.bOut(3)
  local only = os.getenv("PW_SIGNS_ONLY")
  for _, name in ipairs(ORDER) do
    if not only or only == name then
      F.L("== " .. name)
      if SECTIONS[name] then SECTIONS[name]() end
      if F.reportCrash(name) then break end
    end
  end
  F.finish()
end)
