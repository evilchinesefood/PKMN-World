-- The buried-item detector must answer to one name everywhere the player can read it.
--
-- ITEM_ITEMFINDER is only an alias (include/constants/items.h: "Pre-Gen IV name") for
-- ITEM_DOWSING_MACHINE, and src/data/items.h names that item "Dowsing Machine". So the Bag, the
-- obtain message and every bufferitemname say Dowsing Machine, while the hand-written text said
-- ITEMFINDER -- a name that appears nowhere in the game's own item table. Prof. Oak's aide on
-- Route 11 handed the item over and then told the player to "Use the ITEMFINDER", and using it
-- printed "The ITEMFINDER's responding!".
--
-- This suite plays the whole chain with real input:
--   1. Route 11 East Entrance 2F: talk to the aide with the Kanto dex filled, answer YES, take the
--      item through the real `giveitem` and read the aide's follow-up lecture.
--   2. Two Island Cape Brink: register the item the player just received, stand on the Rare Candy
--      hidden item and press Select (the "shaking wildly" branch), then step one tile west and
--      press Select again (the "responding" branch).
-- Oracle: every message read out of gStringVar4, where the game expands it, names the item the way
-- the Bag names it, and no message anywhere in the chain says ITEMFINDER.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/DowsingMachineNameAgreement.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "DowsingMachineNameAgreement")

local HUB_GROUP = 100
local AIDE_GROUP, AIDE_MAP, AIDE_X, AIDE_Y = 56, 1, 2, 7       -- MAP_ROUTE11_EAST_ENTRANCE_2F, below the aide
local BRINK_GROUP, BRINK_MAP = 37, 47                          -- MAP_TWO_ISLAND_CAPE_BRINK
local CANDY_X, CANDY_Y = 15, 13                                -- the non-underfoot Rare Candy cell
local ITEM_DOWSING_MACHINE = 712
local CONTEXT_SHUTDOWN = 2
local DEBUG_ROOT_FLAGSVARS, DEBUG_FLAGVARS_DEXALL = 7, 2

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end

-- The same decoder BadgeSpeechRules uses: the charmap's letter, digit and punctuation runs.
local function decode(addr, max)
  local out = {}
  for i = 0, (max or 500) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAC then out[#out + 1] = "?"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xAE then out[#out + 1] = "-"
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    else out[#out + 1] = "~" end
  end
  return table.concat(out)
end

-- Press `key` every `gap` frames, keeping each new gStringVar4 expansion in order.
local function record(tag, frames, key, gap, seen, stop)
  seen = seen or {}
  for i = 1, frames do
    if i % 8 == 0 and F.reportCrash(tag) then break end
    local t = decode(S.gStringVar4)
    if t ~= "" and not seen[t] then
      seen[t] = true; seen[#seen + 1] = t; F.L("  " .. tag .. ": " .. t)
    end
    if stop and stop(t) then break end
    joypad.set((key and i % gap < 2) and { [key] = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  return seen
end

local function anySays(seen, needle)
  for _, t in ipairs(seen) do if t:find(needle, 1, true) then return t end end
  return nil
end

-- Warp by map, then pin the arrival cell, the way UnderfootHiddenItem reaches a bg-event tile.
local function warpToCoords(grp, map, x, y, tag)
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(grp)); F.spin(d(map))
    F.press("A", 2)
    for _ = 1, 400 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, x)
      F.w16(S.sWarpDestination + 6, y)
      F.idle(1)
      local px, py = F.pos()
      if F.ow() and F.grp() == grp and F.mapn() == map and px == x and py == y then
        F.idle(120)
        F.L(string.format("  WARP %s ok (%d,%d)", tag, px, py))
        return true
      end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end

-- Fill the Kanto dex so the aide's `goto_if_lt VAR_0x8006, REQUIRED_CAUGHT_MONS` passes.
local function fillPokedex()
  F.dbg(); F.idle(30); F.bOut(4)
  F.dbg(); F.sel(DEBUG_ROOT_FLAGSVARS); F.sel(DEBUG_FLAGVARS_DEXALL); F.idle(90)
  F.bOut(4)
  F.idle(60)
end

-- Select-press the registered key item and page its messages until one matches `want`.
local function dowse(tag, want)
  F.press("Select", 2)
  local seen = record(tag, 900, nil, 0, nil, function(t) return t:find(want, 1, true) ~= nil end)
  F.idle(30)
  F.shot(tag)
  return seen
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  fillPokedex()

  -- 1. The Route 11 aide: the real reward script, start to finish.
  if not F.check("warp to the Route 11 aide", warpToCoords(AIDE_GROUP, AIDE_MAP, AIDE_X, AIDE_Y, "aide"), where()) then
    F.finish(); return
  end
  instantText()
  F.check("no item yet", F.itemCount(ITEM_DOWSING_MACHINE) == 0, "slots=" .. F.itemCount(ITEM_DOWSING_MACHINE))
  F.face("Up")
  F.press("A", 2)
  -- A answers the Yes/No with YES (the cursor opens on YES) and pages the rest of the scene.
  local aide = record("aide", 2400, "A", 40, nil, function(t)
    return t:find("search the suspect area", 1, true) ~= nil
  end)
  F.idle(60)
  F.shot("aide_lecture")
  -- Talk again for the lecture on its own, a page at a time, so the name is on a screenshot.
  for page = 1, 4 do
    F.press("A", 2); F.idle(60)
    F.shot("lecture_page" .. page)
  end
  for _ = 1, 20 do if hasControl() then break end F.press("B", 2); F.idle(20) end

  F.check("the aide handed the item over", F.itemCount(ITEM_DOWSING_MACHINE) == 1,
    "slots=" .. F.itemCount(ITEM_DOWSING_MACHINE))
  F.check("the obtain message names the Bag's item", anySays(aide, "DOWSING MACHINE") ~= nil
    or anySays(aide, "Dowsing Machine") ~= nil, table.concat(aide, " | "):sub(1, 300))
  local lecture = anySays(aide, "to detect any") or anySays(aide, "to detect")
  F.check("the aide's lecture was read", lecture ~= nil, table.concat(aide, " | "):sub(1, 300))
  F.check("the aide's lecture names the Dowsing Machine",
    lecture ~= nil and lecture:find("DOWSING MACHINE", 1, true) ~= nil, lecture or "")
  F.check("no message in the aide scene says ITEMFINDER", anySays(aide, "ITEMFINDER") == nil,
    anySays(aide, "ITEMFINDER") or "")

  -- 2. Use it on a buried item, both branches, through the registered-item Select press.
  if not F.check("warp onto the Cape Brink Rare Candy cell",
    warpToCoords(BRINK_GROUP, BRINK_MAP, CANDY_X, CANDY_Y, "brink"), where()) then
    F.finish(); return
  end
  instantText()
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_DOWSING_MACHINE)

  local onTop = dowse("on_top", "wildly")
  local onTopText = anySays(onTop, "wildly")
  F.check("standing on the buried item gives the shaking message", onTopText ~= nil,
    table.concat(onTop, " | "):sub(1, 300))
  F.check("the shaking message names the Dowsing Machine",
    onTopText ~= nil and onTopText:find("DOWSING MACHINE", 1, true) ~= nil, onTopText or "")
  F.check("the shaking message does not say ITEMFINDER", anySays(onTop, "ITEMFINDER") == nil,
    anySays(onTop, "ITEMFINDER") or "")
  for _ = 1, 20 do if hasControl() then break end F.press("A", 2); F.idle(40) end
  F.check("control returned after the shaking message", hasControl(),
    "lock=" .. F.r8(S.sLockFieldControls) .. " ctx=" .. F.r8(S.sGlobalScriptContextStatus))

  F.check("step one tile west of the buried item", F.step("Left"), where())
  local nearby = dowse("nearby", "responding")
  local nearbyText = anySays(nearby, "responding")
  F.check("a buried item one tile away gives the responding message", nearbyText ~= nil,
    table.concat(nearby, " | "):sub(1, 300))
  F.check("the responding message names the Dowsing Machine",
    nearbyText ~= nil and nearbyText:find("DOWSING MACHINE", 1, true) ~= nil, nearbyText or "")
  F.check("the responding message does not say ITEMFINDER", anySays(nearby, "ITEMFINDER") == nil,
    anySays(nearby, "ITEMFINDER") or "")
  F.press("A", 2); F.idle(60)
  for _ = 1, 20 do if hasControl() then break end F.press("B", 2); F.idle(30) end
  F.shot("after_dowsing")
  F.check("control returned after the responding message", hasControl(),
    "lock=" .. F.r8(S.sLockFieldControls) .. " ctx=" .. F.r8(S.sGlobalScriptContextStatus))
  F.check("the field is still walkable", F.ensureFree(), where())
  F.check("no crash screen", not F.crashScreen(), F.crashScreen() or "")
  F.finish()
end)
