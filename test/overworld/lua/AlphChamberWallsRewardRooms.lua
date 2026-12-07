-- The Ruins of Alph chamber walls and the item rooms behind them, with real input.
--
-- Each chamber's wall has an ancient sensor that opens a door for one species in the lead: Ho-Oh,
-- Omanyte or Aerodactyl here (AlphSlidingPuzzles covers Kabuto). For each, the sensor must refuse
-- a Lapras lead and keep the door shut, react to the right lead and open the door, then say "The
-- way is open." on the next read; the door must lead into the item room. Ho-Oh's room is played
-- with the Items pocket full: the Max Revive ball must refuse and stay, then go into the bag once
-- a slot is free, and the Charcoal ball must refuse while the pocket is full again. The Words room
-- door must lead in, and the room's hole down to B1F. Last, a save before the Omanyte door and a
-- Continue must keep the door open and walkable.
--
-- The party (Lapras, then Ho-Oh, Omanyte, Aerodactyl from the debug menu) and the lead swap are
-- setup; the sensor reads, door walks, item pickups, save and Continue are real input.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/AlphChamberWallsRewardRooms.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "AlphChamberWallsRewardRooms")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local USM_ICO_SAVE, SENTINEL = 7, 0xFFFF
local G, CHAMBERS = 79, 5
local METATILE_DOOR_OPEN = 0x308
local ITEM_POTION, ITEM_MAX_REVIVE, ITEM_CHARCOAL = 28, 34, 426
local FLAG_ITEM_MAX_REVIVE_1, FLAG_ITEM_CHARCOAL = 0x605D, 0x6056
local BUF = S.gStringVar4 + 900
local MON = S.Pokemon.size
-- sensor sign (x, 1 or 18), door one tile right, the item room it opens onto
local WALLS = {
  { name = "ho_oh", slot = 1, sx = 4, sy = 1, flag = 0x6032, roomY = 43, words = 6 },
  { name = "omanyte", slot = 2, sx = 4, sy = 18, flag = 0x6034, roomY = 60, words = 8 },
  { name = "aerodactyl", slot = 3, sx = 20, sy = 18, flag = 0x6031, roomY = 60, words = 7 },
}

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function runScript(bytes)
  for i, v in ipairs(bytes) do F.w8(BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function warp(g, n, x, y)
  runScript({ 0x39, g, n, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(30); return true end
  end
  return false
end
local function johtoFlag(id)
  return (F.r8(F.sb3() + S.SaveBlock3.johtoFlags + ((id - 0x6000) // 8)) & (1 << (id % 8))) ~= 0
end
local function awaitControl(tries)
  for _ = 1, tries or 60 do
    if hasControl() then F.idle(10); return true end
    F.press("B", 2); F.idle(20)
  end
  return hasControl()
end
local function at() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function tileAt(x, y)
  local w = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  local p = F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  if p < 0x02000000 or w <= 0 then return -1 end
  return F.r16(p + 2 * ((x + 7) + (y + 7) * w)) & 0x3FF
end

local CH = {}
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
CH[0x00] = " "; CH[0xAD] = "."; CH[0xAB] = "!"
local function shownText()
  local s = {}
  for i = 0, 199 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    s[#s + 1] = CH[c] or " "
  end
  return table.concat(s)
end
-- A on what the player faces; returns every message it showed, joined, once control is back.
local function read()
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  local seen, last = {}, nil
  for i = 1, 900 do
    F.idle(1)
    local t = shownText()
    if t ~= "" and t ~= last then
      if last and t:sub(1, #last) == last then seen[#seen] = t else seen[#seen + 1] = t end
      last = t
    end
    if i > 30 and hasControl() then break end
    if i % 45 == 0 then F.press("B", 2) end
  end
  awaitControl(40)
  return table.concat(seen, " / ")
end

local function givePokemon(sh, st, so)
  F.dbg(); F.idle(60)
  for _ = 1, 3 do F.press("Down", 3); F.idle(16) end
  F.press("A", 3); F.idle(60)
  F.press("Down", 3); F.idle(16)
  F.press("A", 3); F.idle(60)
  F.spin(sh, st, so)
  F.spin(0, 0, 9)
  F.idle(90)
  F.bOut(4); F.idle(60)
end
local function swapLead(k)
  local a, b = S.gParties, S.gParties + k * MON
  for i = 0, MON - 1, 4 do local t = F.r32(a + i); F.w32(a + i, F.r32(b + i)); F.w32(b + i, t) end
end

local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function qtyKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function fillItems(id)
  local ptr, cap = pocketPtr(0), F.pocketCap(0)
  for s = 0, cap - 1 do
    local cur = F.r16(ptr + s * 4)
    if cur ~= ITEM_MAX_REVIVE then
      if cur == 0 or cur == ITEM_CHARCOAL then F.w16(ptr + s * 4, id); F.w16(ptr + s * 4 + 2, 1 ~ qtyKey()) end
    end
  end
end
local function freeSlot()
  local ptr, cap = pocketPtr(0), F.pocketCap(0)
  for s = cap - 1, 0, -1 do
    if F.r16(ptr + s * 4) == ITEM_POTION then F.w16(ptr + s * 4, 0); F.w16(ptr + s * 4 + 2, 0 ~ qtyKey()); return true end
  end
  return false
end

local function openStart()
  for _ = 1, 60 do
    F.press("Start", 1); F.idle(1)
    if F.r8(S.sLockFieldControls) ~= 0 then F.idle(60); return true end
  end
  return false
end
local function save()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  if not openStart() then return "nomenu" end
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end

local function wall(w)
  local tag = w.name
  local door = { x = w.sx + 1, y = w.sy }
  if not F.check(tag .. ": stand before the sensor", warp(G, CHAMBERS, w.sx, w.sy + 1), at()) then return end
  F.face("Up")
  local said = read()
  F.check(tag .. ": a Lapras lead is refused", said:find("ancient sensor", 1, true) ~= nil and not johtoFlag(w.flag), said)
  F.check(tag .. ": the door stays shut", tileAt(door.x, door.y) ~= METATILE_DOOR_OPEN, string.format("%03X", tileAt(door.x, door.y)))
  swapLead(w.slot)
  said = read()
  F.check(tag .. ": the chamber reacts to its own lead", said:find("chamber reacts", 1, true) ~= nil and johtoFlag(w.flag), said)
  F.check(tag .. ": the door opens", tileAt(door.x, door.y) == METATILE_DOOR_OPEN, string.format("%03X", tileAt(door.x, door.y)))
  F.shot(tag .. "_open")
  swapLead(w.slot)
  said = read()
  F.check(tag .. ": a second read says the way is open", said:find("^The way is open%.") ~= nil and not said:find("reacts"), said)
  F.step("Right"); F.step("Up")
  local inside = false
  for _ = 1, 200 do F.idle(2); if hasControl() and F.mapn() == CHAMBERS and select(2, F.pos()) == w.roomY then inside = true; break end end
  F.check(tag .. ": the door leads into the item room", inside, at())
  F.idle(30); F.shot(tag .. "_room")
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  givePokemon(1, 3, 0)   -- Lapras
  givePokemon(2, 4, 9)   -- Ho-Oh
  givePokemon(1, 3, 7)   -- Omanyte
  givePokemon(1, 4, 1)   -- Aerodactyl

  wall(WALLS[1])
  if F.mapn() == CHAMBERS and select(2, F.pos()) == 43 then
    -- Ho-Oh's item room with a full Items pocket: Max Revive at (3,41), Charcoal at (6,38).
    fillItems(ITEM_POTION)
    F.check("full: stand below the Max Revive", F.leg(4, 42) and F.leg(3, 42), at())
    F.face("Up")
    local said = read()
    F.check("full: the Max Revive is refused", F.itemCount(ITEM_MAX_REVIVE) == 0 and not johtoFlag(FLAG_ITEM_MAX_REVIVE_1), said)
    F.check("full: the refusal names a full pocket", said:find("full", 1, true) ~= nil, said)
    F.shot("full_refused")
    freeSlot()
    said = read()
    F.check("full: with a slot free the Max Revive goes into the bag",
      F.itemCount(ITEM_MAX_REVIVE) == 1 and johtoFlag(FLAG_ITEM_MAX_REVIVE_1), said)
    F.check("full: the ball is gone", F.step("Up") and select(2, F.pos()) == 41, at())
    F.check("full: walk to the Charcoal", F.leg(3, 39) and F.leg(5, 39) and F.leg(6, 39), at())
    F.face("Up")
    said = read()
    F.check("full: the Charcoal is refused while the pocket is full", F.itemCount(ITEM_CHARCOAL) == 0
      and not johtoFlag(FLAG_ITEM_CHARCOAL), said)
    -- Words room door at (4,36)/(5,36).
    F.check("words: walk to the Words room door", F.leg(5, 37), at())
    F.step("Up")
    local into = false
    for _ = 1, 200 do F.idle(2); if hasControl() and F.mapn() == WALLS[1].words then into = true; break end end
    F.check("words: the door leads into the Words room", into, at())
    F.idle(30); F.shot("words_room")
    -- The Words room has no way back up: its only exit is a hole down to B1F, as in pokemonHnS.
    F.check("words: walk to the hole", F.leg(17, 13), at())
    F.step("Down")
    local fell = false
    for _ = 1, 300 do F.idle(2); if hasControl() and F.mapn() == 4 then fell = true; break end end
    F.check("words: the hole drops to B1F", fell, at())
  end

  wall(WALLS[2])
  local om = WALLS[2]
  if F.check("continue: stand before the opened Omanyte door", warp(G, CHAMBERS, om.sx + 1, om.sy + 1), at()) then
    F.check("continue: saved", save() == "done")
    for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
    joypad.set({}); F.idle(60)
    F.check("continue: Continue reaches the field", F.boot(G, true), at())
    F.check("continue: control returns", awaitControl(40), at())
    F.check("continue: the door is still open", tileAt(om.sx + 1, om.sy) == METATILE_DOOR_OPEN and johtoFlag(om.flag),
      string.format("%03X", tileAt(om.sx + 1, om.sy)))
    F.step("Up")
    local inside = false
    for _ = 1, 200 do F.idle(2); if hasControl() and select(2, F.pos()) == om.roomY then inside = true; break end end
    F.check("continue: the door still leads into the item room", inside, at())
  end

  wall(WALLS[3])
  F.check("no crash", not F.reportCrash("end"))
  F.finish()
end)
