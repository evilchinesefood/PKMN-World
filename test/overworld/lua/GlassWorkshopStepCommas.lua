-- The Route 113 glass worker quotes the steps still to walk with a comma from 1,000 (#1267).
--
-- Pass 22 settled that numbers get a comma from 1,000 in every line but battle lines, TV lines and
-- Mom's digit picker. The glass worker prices the PRETTY CHAIR at 6,000 and the PRETTY DESK at 8,000
-- steps of ash, and when the Soot Sack holds less he says how many steps are left. That count went
-- through `buffernumberstring`, so a player with the 250 steps a BLUE FLUTE needs read
-- "7750 is the number of steps".
--
-- Setup gives the Soot Sack, sets the workshop past its introduction and puts 250 steps of ash in the
-- sack, then warps in front of the worker. Each case is a fresh talk with real input: A through his
-- lines, Down to the row on his list, A, and B to leave the list. Oracle: the line he expands into
-- gStringVar4 for that row.
--   desk    PRETTY DESK at 250 steps: "7,750 is the number of steps".
--   chair   PRETTY CHAIR at 250 steps: "5,750 is the number of steps".
--   flute   White Flute at 250 steps: "750 is the number of steps" (under 1,000, no comma).
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "GlassWorkshopStepCommas")

local WORKSHOP_G, WORKSHOP_M = 30, 0
local ITEM_SOOT_SACK = 723
local VAR_ASH_GATHER_COUNT, VAR_GLASS_WORKSHOP_STATE = 0x4048, 0x40BE
local CONTEXT_RUNNING = 0

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function taskLive(fn)
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (fn & ~1) then return true end
  end
  return false
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(20)
end
local function lo(v) return v & 0xFF end
local function hi(v) return v >> 8 end
local function setVar(id, v) runScript({ 0x16, lo(id), hi(id), lo(v), hi(v), 0x02 }) end

local CH = { [0x00] = " ", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-", [0xB0] = "...",
             [0xB8] = ",", [0xB4] = "'", [0xFE] = " ", [0xFA] = " ", [0xFB] = " " }
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
local function shownText()
  local t = {}
  for i = 0, 400 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    t[#t + 1] = CH[c] or "#"
  end
  return (table.concat(t):gsub("%s+", " "))
end

-- Talk to the worker, open his list, pick `row`, page his answer, then B out of the list.
-- Returns every distinct line he expanded.
local function ask(tag, row)
  F.check(tag .. ": stand before the worker",
    F.warpTo(0, 3, 0, 0, 0, 0, 0, 0, 0, WORKSHOP_G, WORKSHOP_M, tag) and F.route({ { 3, 4 }, { 2, 4 } }, tag .. "_walk"),
    where())
  instantText()
  F.face("Up")
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  local seen, last, picked, left = {}, nil, false, false
  for i = 1, 400 do
    if F.reportCrash(tag) then break end
    F.idle(20)
    local t = shownText()
    if t ~= last and t ~= "" then seen[#seen + 1] = t; last = t end
    if hasControl() then break end
    if taskLive(S.ScrollableMultichoice_ProcessInput) then
      F.idle(10)
      if not picked then
        for _ = 1, row do F.press("Down", 2); F.idle(10) end
        F.shot(tag .. "_list")
        F.press("A", 2)
        picked = true
      else
        F.press("B", 2)
        left = true
      end
    else
      if picked and not left and i % 2 == 0 then F.shot(string.format("%s_p%02d", tag, i)) end
      F.press("A", 2)
    end
  end
  F.check(tag .. ": control returns", hasControl(), where())
  return seen
end
local function said(seen, needle)
  for _, t in ipairs(seen) do if t:find(needle, 1, true) then return true end end
  return false
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  runScript({ 0x44, lo(ITEM_SOOT_SACK), hi(ITEM_SOOT_SACK), 1, 0, 0x02 })
  setVar(VAR_GLASS_WORKSHOP_STATE, 2)
  setVar(VAR_ASH_GATHER_COUNT, 250)
  F.check("setup: the Soot Sack is in the bag", F.itemCount(ITEM_SOOT_SACK) == 1)

  local CASES = {
    { "desk", 6, "PRETTY DESK", "7,750 is the number of steps" },
    { "chair", 5, "PRETTY CHAIR", "5,750 is the number of steps" },
    { "flute", 3, "White Flute", "750 is the number of steps" },
  }
  for _, c in ipairs(CASES) do
    local tag, row, item, want = table.unpack(c)
    local seen = ask(tag, row)
    local line = "(none)"
    for _, t in ipairs(seen) do if t:find("number of steps", 1, true) then line = t end end
    F.check(tag .. ": he names the " .. item, said(seen, "A " .. item .. ", huff-puff?"), line)
    F.check(tag .. ": the steps left read \"" .. want .. "\"", said(seen, "see... " .. want), line)
  end
  F.check("no crash", not F.crashScreen())
  F.finish()
end)
