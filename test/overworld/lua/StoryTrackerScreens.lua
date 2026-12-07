-- Every Story objective drawn on the real screen, main and optional, 164 in all.
--
-- For each objective the save holds exactly the flags, vars, items and intro bits of the first
-- story-progress host-test case that reaches it (test/overworld/story-progress/stages.lua, written
-- by stages.py), set through the game's own setflag/setvar/additem commands from a fresh hub save.
-- Story is then opened from the Start menu with real input, the region is picked with Down and
-- every detail page is turned with Right.
-- Oracles: the real ROM resolves the stage to that objective; on every page no drawn text pixel
-- touches the body window's last pixel row or right edge, or the footer's right edge (text past
-- them is cut off); control returns to the field. Every page is screenshot.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/StoryTrackerScreens.lua <rom.gba>
-- PW_STAGE_ONLY=<text> reads only the stages whose objective ID contains it.

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. (os.getenv("PW_STAGE_DIR") or (here .. "../story-progress")) .. "/?.lua;"
  .. package.path
local S = require("symbols")
local F = require("lib").new(S, "StoryTrackerScreens")
local STAGES = require(os.getenv("PW_STAGE_TABLE") or "stages")

local USM_ICO_QUESTS = 6
local OP_END, OP_SETVAR, OP_SETFLAG, OP_CLEARFLAG, OP_ADDITEM, OP_REMOVEITEM = 0x02, 0x16, 0x29, 0x2A, 0x44, 0x45
local WIN_BODY, WIN_FOOTER = 1, 2
local BG_PIXEL = 1

local function inStory() return (F.cb2() & ~1) == (S.CB2_Story & ~1) end
local function tap(k) F.press(k, 2); F.idle(40) end
local function ascii(p)
  local t = {}
  for i = 0, 63 do local c = F.r8(p + i); if c == 0 then break end; t[#t + 1] = string.char(c) end
  return table.concat(t)
end
local function shownId(row, optional)
  local objective = F.r32(S.sStoryProgress + row * 16 + (optional and 4 or 0))
  if objective == 0 then return "none" end
  return ascii(F.r32(objective))
end

-- Run a byte script on the global context and wait for its end.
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

local current = { flags = {}, vars = {}, items = {} }
local function setState(stage)
  local chunks, t = {}, {}
  local function flush() if #t > 0 then t[#t + 1] = OP_END; chunks[#chunks + 1] = t; t = {} end end
  local function room() if #t > 900 then flush() end end
  local want = { flags = {}, vars = {}, items = {} }
  for _, f in ipairs(stage.flags) do want.flags[f] = true end
  for _, kv in ipairs(stage.vars) do want.vars[kv[1]] = kv[2] end
  for _, i in ipairs(stage.items) do want.items[i] = true end
  for f in pairs(current.flags) do if not want.flags[f] then cmd(t, OP_CLEARFLAG, f); room() end end
  for f in pairs(want.flags) do cmd(t, OP_SETFLAG, f); room() end
  for v in pairs(current.vars) do if want.vars[v] == nil then cmd(t, OP_SETVAR, v, 0); room() end end
  for v, n in pairs(want.vars) do cmd(t, OP_SETVAR, v, n); room() end
  for i in pairs(current.items) do if not want.items[i] then cmd(t, OP_REMOVEITEM, i, 1); room() end end
  for i in pairs(want.items) do if not current.items[i] then cmd(t, OP_ADDITEM, i, 1); room() end end
  flush()
  for _, c in ipairs(chunks) do if not runScript(c) then return false end end
  current = want
  local bits = (stage.intro[1] ~= 0 and 1 or 0) | (stage.intro[2] ~= 0 and 2 or 0) | (stage.intro[3] ~= 0 and 4 or 0)
  local a = F.sb2() + S.SaveBlock2.introDoneBits
  F.w8(a, (F.r8(a) & ~7) | bits)
  return true
end

-- Window pixel (4bpp) from the window's own buffer.
local function pixel(win, x, y)
  local w = S.gWindows + win * S.Window.stride
  local width = F.r8(w + S.Window.width)
  local data = F.r32(w + S.Window.tileData)
  local tile = (y // 8) * width + (x // 8)
  local b = F.r8(data + tile * 32 + (y % 8) * 4 + (x % 8) // 2)
  return (x % 2 == 0) and (b & 0xF) or (b >> 4)
end
local function edgeInk(win)
  local w = S.gWindows + win * S.Window.stride
  local width, height = F.r8(w + S.Window.width) * 8, F.r8(w + S.Window.height) * 8
  local bottom, right = 0, 0
  for x = 0, width - 1 do if pixel(win, x, height - 1) ~= BG_PIXEL then bottom = bottom + 1 end end
  for y = 2, height - 1 do -- rows 0-1 hold the footer's rounded top corners
    if pixel(win, width - 1, y) ~= BG_PIXEL or pixel(win, width - 2, y) ~= BG_PIXEL then right = right + 1 end
  end
  return bottom, right
end

local function openStory()
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_QUESTS) then F.press("B", 2); F.idle(60); return false end
  F.press("A", 2); F.idle(100)
  return inStory()
end
local function closeStory()
  for _ = 1, 3 do F.press("B", 2); F.idle(50) end
  for _ = 1, 60 do if F.ow() and not inStory() then break end; F.idle(5) end
  return F.dismiss(20)
end

local clipped, wrong, pages = 0, 0, 0
local function readStage(stage)
  local tag = stage.id .. (stage.optional == 1 and "_opt" or "")
  if not setState(stage) then F.check(tag .. ": state script ran", false); return end
  if not F.check(tag .. ": Story opens", openStory()) then return end
  local row = stage.region - 1
  for _ = 1, (row - F.r8(S.sStoryRegion)) % 3 do tap("Down") end
  local id = shownId(row, stage.optional == 1)
  if id ~= stage.id then wrong = wrong + 1; F.check(tag .. ": resolver shows it", false, id) end
  F.shot(tag .. "_overview")
  tap("A")
  local count = (shownId(row, true) ~= "none") and 5 or 3
  for k = 0, count - 1 do
    if k > 0 then tap("Right") end
    local page = F.r8(S.sStoryPage)
    if page ~= k then F.check(string.format("%s: Right turns to page %d", tag, k + 1), false, "page=" .. page) end
    pages = pages + 1
    local bottom, right = edgeInk(WIN_BODY)
    local fb, fr = edgeInk(WIN_FOOTER)
    if bottom > 0 or right > 0 or fr > 0 then
      clipped = clipped + 1
      F.check(string.format("%s page %d: text inside its window", tag, page + 1), false,
        string.format("bottom=%d right=%d footerRight=%d", bottom, right, fr))
    end
    F.shot(string.format("%s_p%d", tag, page + 1))
  end
  F.check(tag .. ": back on the field", closeStory())
end

F.run(function()
  if not F.check("boots to the hub", F.boot(100)) then F.finish(); return end
  local only = os.getenv("PW_STAGE_ONLY")
  for _, stage in ipairs(STAGES) do
    if not only or stage.id:find(only, 1, true) then readStage(stage) end
    if F.reportCrash(stage.id) then break end
  end
  F.check(string.format("%d pages drawn, all inside their windows", pages), clipped == 0, "clipped=" .. clipped)
  F.check("every stage resolved to its objective", wrong == 0, "wrong=" .. wrong)
  F.finish()
end)
