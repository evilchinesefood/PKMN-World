-- Story's "where / who" line for the Radio Tower Director after Team Rocket leaves. Archer's scene ends
-- with the Director walking off "to my OFFICE" and sets Goldenrod state 10; Story then says where to
-- speak to him. The state is written as that scene leaves it, Story is opened by real input on the
-- studio side of 5F, and its Johto page is read.
-- Oracles: the page shows johto.radio-director; no Director is loaded in the studio; he is loaded in
-- the office on the other side of 5F and answers there; so the line must name the fifth floor office.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/StoryDirectorOffice.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. here .. "../story-progress/?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "StoryDirectorOffice")
local STAGES = require("stages")

local HUB, TOWER5F = { 100, 0 }, { 84, 22 }
local OFFICE_LOCAL_ID, STUDIO_LOCAL_ID = 1, 5
-- Archer's scene: the Rockets, Petrel and the studio's Director are gone, the office's Director is back.
local HIDDEN, SHOWN = { 24797, 24796, 24795 }, { 24794 }
local USM_ICO_QUESTS = 6
local OP_END, OP_SETVAR, OP_SETFLAG, OP_CLEARFLAG, OP_WARP, OP_ADDITEM = 0x02, 0x16, 0x29, 0x2A, 0x39, 0x44
local OBJECTIVE_WHERE = 16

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
    if st.id == "johto.radio-director" then
      local t = {}
      for _, f in ipairs(st.flags) do cmd(t, OP_SETFLAG, f) end
      for _, f in ipairs(HIDDEN) do cmd(t, OP_SETFLAG, f) end
      for _, f in ipairs(SHOWN) do cmd(t, OP_CLEARFLAG, f) end
      for _, kv in ipairs(st.vars) do cmd(t, OP_SETVAR, kv[1], kv[2]) end
      for _, i in ipairs(st.items) do if F.itemCount(i) == 0 then cmd(t, OP_ADDITEM, i, 1) end end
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
GLYPHS[0xAE] = "-"; GLYPHS[0xB4] = "'"; GLYPHS[0x1B] = "e"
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
-- Open Story by real input on Johto's page 1; return its objective id and where line.
local function readJohto()
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_QUESTS) then return nil end
  F.press("A", 2)
  for _ = 1, 200 do if inStory() then break end; F.idle(1) end
  F.idle(80)
  if not inStory() then return nil end
  local objective = F.r32(S.sStoryProgress + 16)
  for _ = 1, (1 - F.r8(S.sStoryRegion)) % 3 do F.press("Down", 2); F.idle(30) end
  F.press("A", 2); F.idle(40); F.press("Right", 2); F.idle(30)
  F.shot("story_where")
  for _ = 1, 3 do F.press("B", 2); F.idle(50) end
  F.dismiss(20)
  return { id = ascii(F.r32(objective)), where = text(F.r32(objective + OBJECTIVE_WHERE)) }
end

local function objectAt(id)
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if F.r8(b) & 1 == 1 and F.r8(b + S.ObjectEvent.localId) == id then
      return F.r16(b + S.ObjectEvent.x) - 7, F.r16(b + S.ObjectEvent.y) - 7
    end
  end
  return nil
end

F.run(function()
  if not F.check("boots to the hub", F.boot(HUB[1])) then F.finish(); return end
  if not F.check("setup: state script ran", setup()) then F.finish(); return end
  if not F.check("setup: in the 5F studio", warp(TOWER5F, 25, 13), where()) then F.finish(); return end
  F.shot("studio")
  F.check("the Director is not in the studio", objectAt(OFFICE_LOCAL_ID) == nil and objectAt(STUDIO_LOCAL_ID) == nil)

  local seen = readJohto()
  if not F.check("Story opens on Johto's page", seen ~= nil) then F.finish(); return end
  F.L(string.format("  STORY %s where=%q", seen.id, seen.where))
  F.check("Story asks for the Director", seen.id == "johto.radio-director", seen.id)

  if not F.check("setup: in the 5F office", warp(TOWER5F, 11, 10), where()) then F.finish(); return end
  local x, y = objectAt(OFFICE_LOCAL_ID)
  F.check("the Director is in his office", x == 11 and y == 9)
  F.face("Up"); F.press("A", 3); F.idle(120)
  F.shot("office")
  local said = text(S.gStringVar4)
  F.L("  SAID " .. said:sub(1, 40))
  F.check("he answers there", F.r8(S.sLockFieldControls) ~= 0 and said:find("DIRECTOR", 1, true) ~= nil, said:sub(1, 40))
  F.check("the where line names the fifth floor office",
    seen.where:find("fifth floor", 1, true) ~= nil and seen.where:find("office", 1, true) ~= nil, seen.where)
  F.finish()
end)
