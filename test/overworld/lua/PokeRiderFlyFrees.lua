-- Flying with R from the TOWN MAP screen and from the PokeNav's region map must leave through each
-- screen's own exit and free it.
--
-- OW_FLAG_POKE_RIDER (include/config/overworld.h) turns on an R-to-Fly shortcut on both maps. It is
-- 0 in the shipped game, so FlagGet(0) is FALSE and the shortcut never runs. Its two paths jumped
-- straight to ReturnToFieldFromFlyMapSelect with no fade and no frees: the TOWN MAP kept its
-- handler, window buffers and icon sprites, and the PokeNav kept gPokenavResources and its
-- substructs. The Fly's map load resets the heap (MoveSaveBlocks_ResetHeap), so nothing stays
-- allocated, but sFieldRegionMapHandler and gPokenavResources were left pointing into the old heap.
-- Both now fade out and free as the Fly map does, and both pointers come back NULL.
--
-- Manual, because it needs a ROM built with the shortcut on. Build with OW_FLAG_POKE_RIDER set to
-- a spare flag (FLAG_UNUSED_0x030 = 0x30), then run with PW_RIDER_FLAG=0x30 (the default):
--   test/overworld/mgba-run.sh test/overworld/lua/PokeRiderFlyFrees.lua <rom> --env PW_RIDER_FLAG=0x30
--
-- With real input it: stands in Littleroot and Oldale to record each field's heap at rest; from
-- Oldale opens the TOWN MAP (registered from the Bag, opened with Select), moves the cursor to
-- LITTLEROOT TOWN and presses R; then in Littleroot opens the PokeNav's map, moves to OLDALE TOWN and
-- presses R. After each flight it checks the player landed in the chosen town, the field is live,
-- the screen's pointer is NULL, and the heap holds what that town's field held before. Control: the
-- same screens closed with B free everything and leave both pointers NULL.

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "PokeRiderFlyFrees")

local RIDER_FLAG = tonumber(os.getenv("PW_RIDER_FLAG") or "") or 0x30
local ITEM_TOWN_MAP = 713
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKENAV_GET, FLAG_OPENED_START_MENU = 0x948, 0x94A, 0xDC7
local FLAG_VISITED_LITTLEROOT, FLAG_VISITED_OLDALE = 0x957, 0x958
local USM_ICO_BAG, USM_POKENAV = 2, 3
local RM_SEC_NAME, RM_CURSOR_X, RM_CURSOR_Y = 0x04, 0x54, 0x56
local LITTLEROOT = { warp = { 0, 0, 0, 0, 0, 9, 0, 9 }, grp = 0, num = 9, name = "LITTLEROOT TOWN" }
local OLDALE = { warp = { 0, 0, 0, 0, 1, 0, 0, 10 }, grp = 0, num = 10, name = "OLDALE TOWN" }

local function flag(id)
  local a = F.sb1() + S.SaveBlock1.flags + id // 8
  F.w8(a, F.r8(a) | (1 << (id % 8)))
end

local function heap()
  local p, total = S.gHeap, 0
  for _ = 1, 1024 do
    assert(p >= S.gHeap and p < S.gHeap + 0x1c500, "heap link outside arena")
    assert(F.r16(p + 2) == 0xa3a3, "heap guard corrupted")
    if F.r16(p) & 1 ~= 0 then total = total + (F.r32(p + 4) & 0x3ffff) end
    p = F.r32(p + 12); if p == S.gHeap then return total end
  end
  error("heap chain does not terminate")
end

-- The allocated blocks as "size@addr", for the log when a total differs.
local function heapBlocks()
  local p, out = S.gHeap, {}
  for _ = 1, 1024 do
    if F.r16(p) & 1 ~= 0 then out[#out + 1] = string.format("%d@%08X", F.r32(p + 4) & 0x3ffff, p) end
    p = F.r32(p + 12); if p == S.gHeap then break end
  end
  return table.concat(out, " ")
end

local function rmap()
  if F.ow() then return nil end
  local p = F.r32(S.sRegionMap)
  if p < 0x02000000 or p >= 0x02040000 then return nil end
  local x, y = F.r16(p + RM_CURSOR_X), F.r16(p + RM_CURSOR_Y)
  if x < 1 or x > 28 or y < 2 or y > 16 then return nil end
  return p
end

local function secName()
  local p = rmap(); if not p then return "?" end
  local out = {}
  for i = 0, 19 do
    local c = F.r8(p + RM_SEC_NAME + i)
    if c == 0xFF then break end
    out[#out + 1] = (c >= 0xBB and c <= 0xD4) and string.char(65 + c - 0xBB) or (c == 0x00 and " ") or "."
  end
  return (table.concat(out):gsub("%s+$", ""))
end

local function settled()
  return F.ow() and F.r8(S.sGlobalScriptContextStatus) == 2 and F.r32(S.sUsmMemory) == 0
end

-- Wait for the field with no input (a flight must run on its own), then let it rest.
local function waitField(tag, frames)
  for _ = 1, frames do
    if F.reportCrash(tag) then return false end
    if settled() then F.idle(90); if settled() then return true end end
    F.idle(1)
  end
  F.shot(tag .. "_nofield")
  return false
end

local function closeToField(tag)
  for _ = 1, 50 do
    if F.reportCrash(tag) then return false end
    if settled() then F.idle(30); if settled() then return true end end
    F.press("B", 2); F.idle(30)
  end
  F.shot(tag .. "_nofield")
  return false
end

local function waitMap(tag, tries, pressA)
  for _ = 1, tries do
    if rmap() then F.idle(40); return true end
    if F.reportCrash(tag) then return false end
    if pressA and F.ow() then F.press("A", 2) end
    F.idle(4)
  end
  F.shot(tag .. "_nomap")
  return false
end

-- Register the TOWN MAP once from the Bag (Key Items, then Use | Register), so every open after
-- is the field's Select: the Bag reopens on the pocket it closed on, so blind pocket counts drift.
local function registerTownMap()
  local slot = F.keyItemSlot(ITEM_TOWN_MAP)
  if slot < 0 then return false end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_BAG) then return false end
  F.press("A", 2); F.idle(120)
  F.press("Left", 2); F.idle(40)            -- Items -> Key Items (pockets wrap)
  for _ = 1, slot do F.press("Down", 2); F.idle(14) end
  F.press("A", 2); F.idle(50)
  F.press("Right", 2); F.idle(14)            -- Use -> Register
  F.press("A", 2); F.idle(50)
  return closeToField("register")
end

local function openTownMap(tag)
  F.press("Select", 2)
  -- EventScript_RegionMap prints a line first; A answers it while the field owns the screen.
  return waitMap(tag, 200, true)
end

local function openPokenavMap(tag)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_POKENAV) then return false end
  F.press("A", 2); F.idle(150)
  F.press("A", 2)
  return waitMap(tag, 200, false)
end

-- Walk the cursor to a town by name, trying each direction in turn.
local function cursorTo(name)
  if secName() == name then return true end
  for _, dir in ipairs({ "Down", "Up", "Left", "Right" }) do
    for _ = 1, 3 do
      F.press(dir, 2); F.idle(24)
      if secName() == name then return true end
    end
    local back = ({ Down = "Up", Up = "Down", Left = "Right", Right = "Left" })[dir]
    for _ = 1, 3 do F.press(back, 2); F.idle(24) end
  end
  return false
end

local function warp(town, tag)
  local w = town.warp
  local ok = F.warpTo(w[1], w[2], w[3], w[4], w[5], w[6], 0, 0, 0, w[7], w[8], tag)
  return ok and closeToField(tag .. "_arrive")
end

local function at(town) return F.grp() == town.grp and F.mapn() == town.num end

-- Open a map screen, pick a town, press R; check the landing and the heap.
local function freed(tag, sym, name)
  local p = F.r32(sym)
  F.check(string.format("%s: %s is freed (NULL)", tag, name), p == 0, string.format("%08X", p))
end

local function fly(tag, open, dest, restHeap, sym, name)
  if not F.check(tag .. ": the map opens", open(tag)) then closeToField(tag .. "_open"); return end
  F.check(tag .. ": the cursor reaches " .. dest.name, cursorTo(dest.name), secName())
  F.shot(tag .. "_cursor")
  F.press("R", 2)
  -- The take-off runs on a live field with no script, so wait for the destination map itself.
  local arrived = false
  for _ = 1, 2400 do
    if F.reportCrash(tag .. "_fly") then break end
    if at(dest) and settled() then arrived = true; break end
    F.idle(1)
  end
  F.check(tag .. ": R flies and the field comes back", arrived and waitField(tag .. "_fly", 600))
  F.check(tag .. ": landed in " .. dest.name, at(dest), string.format("map %d.%d", F.grp(), F.mapn()))
  F.shot(tag .. "_landed")
  freed(tag, sym, name)
  -- The landing shows the town's name pop-up, whose window holds heap until it slides away.
  local h = heap()
  for _ = 1, 40 do
    if h == restHeap then break end
    F.idle(15); h = heap()
  end
  if h ~= restHeap then F.L("  " .. tag .. " heap blocks: " .. heapBlocks()) end
  F.check(tag .. ": the heap holds what " .. dest.name .. "'s field held", h == restHeap,
    string.format("%d, want %d (%+d)", h, restHeap, h - restHeap))
end

-- Control: the same screen closed with B gives back everything it took.
local function closeWithB(tag, open, sym, name)
  local before = heap()
  if not F.check(tag .. ": the map opens", open(tag)) then closeToField(tag .. "_open"); return end
  F.press("B", 2)
  F.check(tag .. ": B returns to the field", closeToField(tag .. "_close"))
  F.check(tag .. ": B leaves the heap as it found it", heap() == before, string.format("%d -> %d", before, heap()))
  freed(tag, sym, name)
end

F.run(function()
  assert(F.boot(100), "Fresh game did not boot")
  for _, id in ipairs({ FLAG_OPENED_START_MENU, FLAG_SYS_POKEMON_GET, FLAG_SYS_POKENAV_GET,
                        FLAG_VISITED_LITTLEROOT, FLAG_VISITED_OLDALE, RIDER_FLAG }) do flag(id) end
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, F.r8(F.sb2() + S.SaveBlock2.introDoneBits) | 7)
  -- Give item 713, the TOWN MAP (debug Give X -> Give item XYZ; the spinner starts at 1).
  F.dbg(); F.sel(3); F.sel(0); F.idle(20)
  F.spin(7, 1, 2); F.idle(20); F.press("A", 2); F.idle(60)
  F.bOut(5)
  for _ = 1, 10 do if F.ensureFree() then break end F.press("B", 3); F.idle(30) end
  F.check("setup: the TOWN MAP is in the Key Items pocket", F.keyItemSlot(ITEM_TOWN_MAP) >= 0)
  F.check("setup: the TOWN MAP is registered from the Bag", registerTownMap())

  if not F.check("setup: Littleroot reached", warp(LITTLEROOT, "littleroot")) then F.finish(); return end
  local littlerootHeap = heap()
  if not F.check("setup: Oldale reached", warp(OLDALE, "oldale")) then F.finish(); return end
  local oldaleHeap = heap()
  F.L(string.format("  field heap at rest: Littleroot %d, Oldale %d", littlerootHeap, oldaleHeap))
  F.L("  Oldale heap blocks: " .. heapBlocks())

  local TM, PN = S.sFieldRegionMapHandler, S.gPokenavResources
  closeWithB("control townmap", openTownMap, TM, "sFieldRegionMapHandler")
  closeWithB("control pokenav", openPokenavMap, PN, "gPokenavResources")

  fly("townmap R", openTownMap, LITTLEROOT, littlerootHeap, TM, "sFieldRegionMapHandler")
  if at(LITTLEROOT) then fly("pokenav R", openPokenavMap, OLDALE, oldaleHeap, PN, "gPokenavResources") end

  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
