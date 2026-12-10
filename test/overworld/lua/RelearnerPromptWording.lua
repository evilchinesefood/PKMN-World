-- RelearnerPromptWording.lua -- stress pass 22, lane teach: the Move Relearner's prompt names the move
-- category the same way its header does, in every category.
--
-- The relearner screen draws a header ("Level-up moves", "Egg moves", "TM moves", "Tutor moves", from the
-- category labels in src/move_relearner.c) and, under the list, "Teach which <category> move to <name>?"
-- (gText_TeachWhichMoveToPkmn with the category's text from data/text/move_relearner.inc). On master the
-- header said "Level-up moves" while the prompt under it said "Teach which level up move to ...?".
--
-- Setup: a level 50 Charizard with three moves (`createmon`) and one TM Dragon Claw in the Bag, so all four
-- categories have a move to teach. Everything after is real input: the Start menu, the party, the summary,
-- the moves page, Start into the relearner, Select through the categories, B and Yes to leave. Both texts
-- pass through gStringVar4 (the header is built there before it is printed), which is sampled on every
-- frame; the header's label is also read from the relearner's category table, since the header and the
-- prompt can share one frame. Oracle: in each category the prompt reads "Teach which <c> move to Charizard?" where <c> is the
-- header's own word for the category, compared without case (the header starts a line, the prompt does not).

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "RelearnerPromptWording")

local HUB = 100
local SPECIES_CHARIZARD = 6
local ITEM_TM_DRAGON_CLAW = 583
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local SCRIPT_BUF = S.gStringVar4 + 960
local NAMES = { [0] = "Level-up", "Egg", "TM", "Tutor" }

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(b)
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(30)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function addItem(id, n) runScript({ 0x44, id & 0xFF, id >> 8, n, 0, 0x02 }) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end

-- ---------------------------------------------------------------- gStringVar4 sampler

local CHARS = { [0x00] = " ", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-", [0xB0] = "...",
                [0xB3] = "'", [0xB4] = "'", [0xB8] = ",", [0xBA] = "/", [0xF0] = ":", [0xFE] = " ", [0xFA] = " " }
local EXT_ARGS = { [0x01] = 1, [0x02] = 1, [0x03] = 1, [0x04] = 3, [0x05] = 1, [0x06] = 1, [0x08] = 1,
                   [0x0B] = 2, [0x0C] = 1, [0x0D] = 1, [0x0E] = 1, [0x10] = 2, [0x11] = 1, [0x12] = 1,
                   [0x13] = 1, [0x14] = 1, [0x19] = 1 }
local function decode(addr)
  local txt, i = {}, 0
  while i < 200 do
    local b = F.r8(addr + i)
    if b == 0xFF then break end
    if b == 0xFC then i = i + 2 + (EXT_ARGS[F.r8(addr + i + 1)] or 0)
    elseif b == 0xFD or b == 0xF7 or b == 0xF8 or b == 0xF9 then i = i + 2
    else
      if b >= 0xA1 and b <= 0xAA then txt[#txt + 1] = string.char(48 + b - 0xA1)
      elseif b >= 0xBB and b <= 0xD4 then txt[#txt + 1] = string.char(65 + b - 0xBB)
      elseif b >= 0xD5 and b <= 0xEE then txt[#txt + 1] = string.char(97 + b - 0xD5)
      elseif CHARS[b] then txt[#txt + 1] = CHARS[b] end
      i = i + 1
    end
  end
  return (table.concat(txt):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

-- The header is "<label> moves", the label from the category's entry in sRelearnTypes (five pointers:
-- isActive, hasMoveToRelearn, getMoves, moveText, label). The header and the prompt can both pass through
-- gStringVar4 in one frame, so the label is read where the header reads it.
local RELEARN_TYPE_SIZE, LABEL = 20, 16
local function label(s) return decode(F.r32(S.sRelearnTypes + s * RELEARN_TYPE_SIZE + LABEL)) end

local header, prompt = {}, {}            -- per relearner category: the last header and prompt seen
local lastText
local function sample()
  local t = decode(S.gStringVar4)
  if t == lastText then return end
  lastText = t
  local s = F.r8(S.gMoveRelearnerState)
  local h = t:match("^(.-) moves$")
  if h then header[s] = h end
  local p = t:match("^Teach which (.-) move to .-%?$")
  if p then prompt[s] = { word = p, text = t } end
end
local advance = emu.frameadvance
emu.frameadvance = function() advance(); sample() end

-- ---------------------------------------------------------------- relearner input

local function taskBase(i) return S.gTasks + i * S.Task.stride end
local function relearner() local p = F.r32(S.sMoveRelearnerStruct); if p < 0x02000000 or p >= 0x02040000 then return nil end; return p end
local function mainTask() local p = relearner(); if not p then return nil end; return taskBase(F.r8(p + S.MoveRelearner.numMenuChoices - 1)) end
local function taskIs(fn)
  local t = mainTask()
  return t ~= nil and F.cb2() == S.CB2_MoveRelearnerMain and (F.r32(t + S.Task.func) & ~1) == fn
end
local function onList() return taskIs(S.Task_MoveRelearner_HandleInput) end
local function waitFor(pred, n) for _ = 1, n do if pred() then return true end; F.idle(1) end; return pred() end
local function state() return F.r8(S.gMoveRelearnerState) end

local function openRelearner()
  F.press("Start", 2); F.idle(200)
  if not F.selectStartIcon(1) then F.shot("no_party_icon") end
  F.idle(30)
  F.press("A", 2); F.idle(360)
  F.press("A", 2); F.idle(360); F.press("A", 2); F.idle(360)
  F.press("Right", 2); F.idle(360); F.press("Right", 2); F.idle(360)
  F.press("Start", 2)
  local ok = waitFor(onList, 600)
  F.idle(60)
  return ok
end
local function backToField()
  for _ = 1, 150 do
    if hasControl() then return true end
    if taskIs(S.Task_MoveRelearner_Giveup_Answer) then F.press("A", 2) else F.press("B", 2) end
    F.idle(40)
  end
  return hasControl()
end

local function checkCategory(s)
  local name = NAMES[s] or tostring(s)
  local h, p = label(s), prompt[s]
  F.check(name .. ": the header names the category", h == NAMES[s] and (header[s] == nil or header[s] == h),
    string.format("label %s, header seen %s", h, tostring(header[s])))
  if not F.check(name .. ": the prompt was printed", p ~= nil) then return end
  F.L(string.format("  %s: header \"%s moves\", prompt \"%s\"", name, tostring(h), p.text))
  F.check(name .. ": the prompt names the category as the header does", h ~= nil and p.word:lower() == h:lower(),
    string.format("header \"%s moves\", prompt \"%s\"", tostring(h), p.text))
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  for _ = 1, 600 do if hasControl() then break end; F.idle(1) end
  local fa = F.sb1() + S.SaveBlock1.flags + (0x948 // 8)
  F.w8(fa, F.r8(fa) | (1 << (0x948 % 8))) -- FLAG_SYS_POKEMON_GET: the Start menu's party icon
  for off = 0, 6 * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
  createMon(SPECIES_CHARIZARD, 50, { 10, 52, 108 })
  addItem(ITEM_TM_DRAGON_CLAW, 1)
  F.check("setup: one Charizard and the TM", F.r8(S.gPartiesCount) == 1 and F.itemCount(ITEM_TM_DRAGON_CLAW) == 1)

  if F.check("the relearner opens on Level-up", openRelearner() and state() == 0, tostring(state())) then
    F.shot("level_up")
    local visited = { [state()] = true }
    for _ = 1, 4 do
      F.press("Select", 2); F.idle(80); waitFor(onList, 300); F.idle(40)
      if visited[state()] then break end
      visited[state()] = true
      F.shot(NAMES[state()] or tostring(state()))
    end
    for s = 0, 3 do
      F.check((NAMES[s] or s) .. ": Select reached the category", visited[s] == true)
      checkCategory(s)
    end
  end
  F.check("leaving returns control", backToField())
  F.check("the field is walkable", F.ensureFree())
  F.check("no crash screen", not F.reportCrash("end"))
  F.L(string.format("  %d frames", emu.framecount()))
  F.finish()
end)
