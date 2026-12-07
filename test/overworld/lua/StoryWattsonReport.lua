-- Story's "where / who" line for reporting to Wattson, followed literally. With New Mauville's
-- generator off (stage hoenn.new_mauville_reward) and Wattson moved out of his Gym the way Norman's
-- badge moves him, Story is opened by real input and its Hoenn optional page is read. The player is
-- then put at the door of the Mauville building that line names, and Wattson must be on screen from
-- there. Then the player walks to Wattson, talks to him by real input, takes Thunderbolt, and Story's
-- Hoenn optional page must be empty.
-- Oracles: the page shows hoenn.new_mauville_reward; its where line names a Mauville building;
-- standing at that building's door, Wattson is within the 15x9 tiles around the player; Wattson
-- hands over Thunderbolt; afterwards Story offers no Hoenn optional step.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/StoryWattsonReport.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. here .. "../story-progress/?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "StoryWattsonReport")
local STAGES = require("stages")

local HUB = { 100, 0 }
local MAUVILLE = { 0, 2 }
local WATTSON_LOCAL_ID = 8
local FLAG_HIDE_MAUVILLE_CITY_WATTSON, FLAG_HIDE_MAUVILLE_GYM_WATTSON = 0x390, 0x391
local FLAG_GOT_TM_THUNDERBOLT_FROM_WATTSON = 0xD1
local USM_ICO_QUESTS = 6
local OP_END, OP_SETVAR, OP_SETFLAG, OP_CLEARFLAG, OP_ADDITEM = 0x02, 0x16, 0x29, 0x2A, 0x44
local OBJECTIVE_WHERE = 16
-- Mauville's buildings by the name Story would use, with their warp id (map.json order) and door.
local LANDMARKS = {
  { name = "Gym", warp = 0, door = { 8, 5 } },
  { name = "Pokémon Center", warp = 1, door = { 22, 5 } },
  { name = "Bike Shop", warp = 2, door = { 35, 5 } },
  { name = "Mart", warp = 3, door = { 23, 14 } },
  { name = "Game Corner", warp = 5, door = { 8, 13 } },
}

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function mapIs(m) return F.grp() == m[1] and F.mapn() == m[2] end
local function flag(id) return (F.r8(F.sb1() + S.SaveBlock1.flags + (id >> 3)) >> (id & 7)) & 1 == 1 end
local function scriptMenuActive()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    local fn = F.r32(a + S.Task.func) & 0xFFFFFFFE
    if F.r8(a + S.Task.isActive) ~= 0 and (fn == S.Task_HandleYesNoInput or fn == S.Task_HandleMultichoiceInput
      or fn == S.Task_CallYesOrNoCallback) then return true end
  end
  return false
end
local function hasControl() return F.ow() and not scriptMenuActive() and F.r8(S.sLockFieldControls) == 0 end
local function settle(tag)
  local held = 0
  for _ = 1, 400 do
    if F.reportCrash(tag) then return false end
    if hasControl() then held = held + 1 else held = 0 end
    if held >= 20 then return true end
    F.press("B", 2); F.idle(8)
  end
  return false
end

-- Run a byte script on the global context and wait for its end (StoryTrackerScreens.lua).
local function runScript(bytes)
  local buf = S.gStringVar4
  for i, v in ipairs(bytes) do F.w8(buf + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 120 do
    F.idle(1)
    if F.r8(S.sGlobalScriptContextStatus) == 2 then return true end
  end
  return false
end
local function u16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = v >> 8 end
local function cmd(t, op, ...) t[#t + 1] = op; for _, v in ipairs({ ... }) do u16(t, v) end end
local function setup()
  for _, st in ipairs(STAGES) do
    if st.id == "hoenn.new_mauville_reward" then
      local t = {}
      for _, f in ipairs(st.flags) do cmd(t, OP_SETFLAG, f) end
      for _, kv in ipairs(st.vars) do cmd(t, OP_SETVAR, kv[1], kv[2]) end
      for _, i in ipairs(st.items) do if F.itemCount(i) == 0 then cmd(t, OP_ADDITEM, i, 1) end end
      -- Norman's badge moves Wattson from his Gym into town (PetalburgCity_Gym/scripts.inc).
      cmd(t, OP_CLEARFLAG, FLAG_HIDE_MAUVILLE_CITY_WATTSON)
      cmd(t, OP_SETFLAG, FLAG_HIDE_MAUVILLE_GYM_WATTSON)
      t[#t + 1] = OP_END
      return runScript(t)
    end
  end
  return false
end

local function ascii(p)
  local t = {}
  for i = 0, 63 do local c = F.r8(p + i); if c == 0 then break end; t[#t + 1] = string.char(c) end
  return table.concat(t)
end
local GLYPHS = {}
for i = 0, 25 do GLYPHS[0xBB + i] = string.char(65 + i); GLYPHS[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do GLYPHS[0xA1 + i] = string.char(48 + i) end
GLYPHS[0x00] = " "; GLYPHS[0xAD] = "."; GLYPHS[0xB8] = ","; GLYPHS[0xB4] = "'"; GLYPHS[0x1B] = "é"; GLYPHS[0xFE] = "/"
local function text(p)
  local t = {}
  for i = 0, 127 do
    local c = F.r8(p + i)
    if c == 0xFF then break end
    t[#t + 1] = GLYPHS[c] or string.format("<%02X>", c)
  end
  return table.concat(t)
end

local function inStory() return (F.cb2() & ~1) == (S.CB2_Story & ~1) end
-- Open Story by real input on Hoenn's optional page; return its objective id and where line.
local function readHoennOptional(tag)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_QUESTS) then F.press("B", 2); F.idle(60); return nil end
  F.press("A", 2)
  for _ = 1, 200 do if inStory() then break end; F.idle(1) end
  F.idle(80)
  if not inStory() then return nil end
  local seen = { id = "none", where = "" }
  local objective = F.r32(S.sStoryProgress + 2 * 16 + 4)
  if objective ~= 0 then
    seen.id, seen.where = ascii(F.r32(objective)), text(F.r32(objective + OBJECTIVE_WHERE))
    for _ = 1, (2 - F.r8(S.sStoryRegion)) % 3 do F.press("Down", 2); F.idle(30) end
    F.press("A", 2); F.idle(40)
    for _ = 1, 3 do F.press("Right", 2); F.idle(30) end
  end
  F.shot(tag .. "_story")
  for _ = 1, 3 do F.press("B", 2); F.idle(50) end
  for _ = 1, 60 do if F.ow() and not inStory() then break end; F.idle(5) end
  F.L(string.format("  STORY %s hoenn optional=%s where=%q", tag, seen.id, seen.where))
  seen.back = settle(tag .. "_close")
  return seen
end

-- Wattson's live object in Mauville, or nil: active, not invisible, map coordinates.
local function wattson()
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if F.r8(b) & 1 == 1 and F.r8(b + S.ObjectEvent.localId) == WATTSON_LOCAL_ID
      and F.r8(b + S.ObjectEvent.flags1) & 0x20 == 0 then
      return F.r16(b + S.ObjectEvent.x) - 7, F.r16(b + S.ObjectEvent.y) - 7
    end
  end
  return nil
end

F.run(function()
  if not F.check("boots to the hub", F.boot(HUB[1])) then F.finish(); return end
  if not setup() then F.check("setup: state script ran", false); F.finish(); return end

  local before = readHoennOptional("report")
  if not F.check("Story opens on Hoenn's optional page", before ~= nil and before.back) then F.finish(); return end
  F.check("Story asks for the report to Wattson", before.id == "hoenn.new_mauville_reward", before.id)
  local mark
  for _, l in ipairs(LANDMARKS) do
    if before.where:find(l.name, 1, true) then mark = l; break end
  end
  if not F.check("the where line names a Mauville building", mark ~= nil, before.where) then F.finish(); return end

  local ok = F.warpTo(0, 0, 0, 0, 0, MAUVILLE[2], 0, 0, mark.warp, MAUVILLE[1], MAUVILLE[2], "landmark")
    and settle("landmark_arrive")
  F.check("arrives at the " .. mark.name .. " door", ok and mapIs(MAUVILLE), where())
  F.shot("at_" .. mark.name:gsub("%W", "_"))
  -- Objects spawn only near the camera, so a Wattson out of view is not loaded at all.
  local px, py = F.pos()
  local wx, wy = wattson()
  local seen = wx and string.format("(%d,%d)", wx, wy) or "not loaded"
  F.L(string.format("  LANDMARK %s door (%d,%d) player (%d,%d) Wattson %s", mark.name, mark.door[1], mark.door[2],
    px, py, seen))
  F.check("from the " .. mark.name .. " door Wattson is on screen",
    wx ~= nil and math.abs(wx - px) <= 7 and math.abs(wy - py) <= 4, string.format("player (%d,%d) Wattson %s", px, py, seen))

  -- Row 8 crosses Mauville from wall to wall and Wattson stands on row 9: walk it east, then west,
  -- until he is in view, then stand above him.
  ok = F.route({ { px, 8 } }, "to_row")
  for _, tx in ipairs({ 39, 0 }) do
    while ok and wx == nil and select(1, F.pos()) ~= tx do
      ok = F.leg(select(1, F.pos()) + (tx > px and 1 or -1), 8)
      wx, wy = wattson()
    end
  end
  ok = ok and wx ~= nil and F.route({ { wx, 8 } }, "to_wattson")
  if ok then
    F.face("Down"); F.press("A", 3)
    for _ = 1, 200 do
      if flag(FLAG_GOT_TM_THUNDERBOLT_FROM_WATTSON) and hasControl() then break end
      F.press("A", 2); F.idle(20)
    end
    ok = settle("wattson_done")
  end
  F.shot("wattson_after")
  F.check("Wattson hands over Thunderbolt by real input", ok and flag(FLAG_GOT_TM_THUNDERBOLT_FROM_WATTSON), where())
  local after = readHoennOptional("after")
  F.check("Story offers no Hoenn optional step afterwards", after ~= nil and after.id == "none",
    after and after.id or "no Story")
  F.finish()
end)
