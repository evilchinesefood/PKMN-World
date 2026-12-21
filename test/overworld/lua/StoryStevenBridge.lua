-- Story's "where / who" line for meeting Steven at the hidden bridge, followed literally from
-- Fortree. At stage hoenn.devon_scope Story is opened by real input and its Hoenn page is read. The
-- player is put in Fortree and walks out of the town the way the line says ("Bridge <side> of
-- Fortree"), by real input, to the last tile on that side and one step past it. That step must reach
-- Route 120, and the walk must go on to Steven on his bridge.
-- Oracles: the page shows hoenn.devon_scope; its where line names a side of Fortree; one step past
-- Fortree's edge on that side is Route 120; Steven is loaded beside the bridge and answers.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/StoryStevenBridge.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. here .. "../story-progress/?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "StoryStevenBridge")
local STAGES = require("stages")

local HUB, FORTREE, ROUTE120 = { 100, 0 }, { 0, 4 }, { 0, 35 }
local STEVEN_LOCAL_ID = 31
local TRAINER_CLARISSA = 435 -- watches row 8 of Route 120; beaten, so the walk is not a battle
local USM_ICO_QUESTS = 6
local OP_END, OP_SETVAR, OP_SETFLAG, OP_WARP, OP_ADDITEM, OP_SETTRAINERFLAG = 0x02, 0x16, 0x29, 0x39, 0x44, 0x61
local OBJECTIVE_WHERE = 16
-- Fortree's sides: the walk from (33,8) to the last open tile there, then the step past it.
local SIDES = {
  east = { path = { { 39, 8 } }, step = "Right" },
  south = { path = { { 33, 17 }, { 35, 17 }, { 35, 19 } }, step = "Down" },
  north = { path = { { 32, 8 }, { 32, 3 } }, step = "Up" },
  west = { path = { { 32, 8 } }, step = "Left" },
}

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function mapIs(m) return F.grp() == m[1] and F.mapn() == m[2] end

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
    if st.id == "hoenn.devon_scope" then
      local t = {}
      for _, f in ipairs(st.flags) do cmd(t, OP_SETFLAG, f) end
      for _, kv in ipairs(st.vars) do cmd(t, OP_SETVAR, kv[1], kv[2]) end
      for _, i in ipairs(st.items) do if F.itemCount(i) == 0 then cmd(t, OP_ADDITEM, i, 1) end end
      cmd(t, OP_SETTRAINERFLAG, TRAINER_CLARISSA)
      t[#t + 1] = OP_END
      return runScript(t)
    end
  end
  return false
end
local function warp(m, x, y)
  runScript({ OP_WARP, m[1], m[2], 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, OP_END })
  for _ = 1, 400 do
    F.idle(4)
    if mapIs(m) and F.ow() then F.dismiss(20); return true end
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
GLYPHS[0x00] = " "; GLYPHS[0xAD] = "."; GLYPHS[0xB8] = ","; GLYPHS[0xFE] = "/"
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
-- Open Story by real input on Hoenn's page 2; return its objective id and where line.
local function readHoenn()
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_QUESTS) then return nil end
  F.press("A", 2)
  for _ = 1, 200 do if inStory() then break end; F.idle(1) end
  F.idle(80)
  if not inStory() then return nil end
  local objective = F.r32(S.sStoryProgress + 2 * 16)
  for _ = 1, (2 - F.r8(S.sStoryRegion)) % 3 do F.press("Down", 2); F.idle(30) end
  F.press("A", 2); F.idle(40); F.press("Right", 2); F.idle(30)
  F.shot("story_where")
  for _ = 1, 3 do F.press("B", 2); F.idle(50) end
  F.dismiss(20)
  return { id = ascii(F.r32(objective)), where = text(F.r32(objective + OBJECTIVE_WHERE)) }
end

local function stevenAt()
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if F.r8(b) & 1 == 1 and F.r8(b + S.ObjectEvent.localId) == STEVEN_LOCAL_ID then
      return F.r16(b + S.ObjectEvent.x) - 7, F.r16(b + S.ObjectEvent.y) - 7
    end
  end
  return nil
end

F.run(function()
  if not F.check("boots to the hub", F.boot(HUB[1])) then F.finish(); return end
  if not F.check("setup: state script ran", setup()) then F.finish(); return end
  if not F.check("setup: in Fortree", warp(FORTREE, 33, 8), where()) then F.finish(); return end

  local seen = readHoenn()
  if not F.check("Story opens on Hoenn's page", seen ~= nil) then F.finish(); return end
  F.L(string.format("  STORY %s where=%q", seen.id, seen.where))
  F.check("Story asks for Steven", seen.id == "hoenn.devon_scope", seen.id)
  local name = seen.where:match("(%a+) of Fortree")
  local side = SIDES[name or ""]
  if not F.check("the where line names a side of Fortree", side ~= nil, seen.where) then F.finish(); return end

  -- A girl wanders the path to the south side, so a blocked walk gets another try.
  local ok = false
  for _, p in ipairs(side.path) do
    for _ = 1, 20 do
      ok = F.leg(p[1], p[2])
      if ok then break end
      F.idle(60)
    end
  end
  F.L("  EDGE " .. name .. " side " .. where())
  F.shot("edge_" .. name)
  F.step(side.step); F.idle(30)
  F.check("one step past Fortree's " .. name .. " side is Route 120", ok and mapIs(ROUTE120), where())
  if not mapIs(ROUTE120) then F.finish(); return end

  ok = F.route({ { 30, 8 }, { 30, 15 }, { 14, 15 } }, "to_steven")
  local sx, sy = stevenAt()
  F.check("the walk ends beside Steven on his bridge", ok and sx == 13 and sy == 15, where())
  F.face("Left"); F.press("A", 3); F.idle(120)
  F.shot("steven")
  F.check("Steven answers", F.r8(S.sLockFieldControls) ~= 0, where())
  F.finish()
end)
