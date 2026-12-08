-- Options' Nicknames row reads Off | On, as every other On/Off row does (#1193).
--
-- Auto Run, Autosave, Shared Exp and Foe HP % draw Off on the left and On on the right; Nicknames drew
-- On | Off. Each row draws its stored value 0 on the left, and Nicknames stores 0 for On
-- (OPTIONS_NICKNAMES_ON, include/constants/global.h), so the order followed the data. The owner chose
-- Off | On on every row with the saved settings untouched: Nicknames now draws Off on the left and On
-- on the right while optionsNicknames keeps 0 = On, 1 = Off, so a save from before the change keeps
-- its setting, and the highlighted word must be the stored one.
--
-- The row is read from the Options window's own pixel buffer (gWindows[].tileData). The Auto Run row
-- on the same page is the reference: Nicknames' left word must have the exact ink of Auto Run's left
-- word (Off) and its right word that of Auto Run's right word (On). The highlighted word is the one
-- drawn in TEXT_COLOR_RED and the other in TEXT_COLOR_GREEN (DrawOptionMenuChoice).
--
--   fresh  - a new game (stored On): On is highlighted on the right. Right, Left and Right with real
--            input toggle the highlight to Off on the left, back, and to Off again; B stores Off. A
--            Master Ball catch then asks no nickname. Saved through the Start menu and continued
--            after a reset: still Off, highlighted on the left.
--   master - two saves made on the frozen master ROM with Nicknames set in its Options by real input
--            and saved through its Start menu (fixtures/nicknames_on_master.srm and
--            nicknames_off_master.srm) are continued: each keeps its stored value, its Options row
--            highlights that word on its new side, and a catch asks for a nickname only with On.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/OptionsNicknamesOffOn.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "OptionsNicknamesOffOn")

local OUT = os.getenv("PW_OUT") or "./"
local USM_ICO_SAVE, USM_ICO_OPTIONS = 7, 9
local MENUITEM_AUTORUN, MENUITEM_NICKNAMES = 4, 8
local NICKNAMES_ON, NICKNAMES_OFF = 0, 1
local TASK_NICKNAMES, TASK_SCROLL = 15, 7          -- tNicknames and tScrollOffset (src/option_menu.c)
local WINDOW_SIZE = 12
local WHITE, RED, GREEN = 1, 4, 6
local LEFT_X, SPLIT_X, RIGHT_X = 100, 150, 207    -- Off/On words: x 104 and right-aligned to 198
local TEXT_SPEED_INSTANT = 3
local SAVE_SENTINEL = 0xFFFF
local POCKET_BALLS, ITEM_MASTER_BALL = 1, 4
local SPECIES_MEWTWO, SPECIES_RATTATA = 150, 19
local B_OUTCOME_CAUGHT = 7

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == 2
end
local function awaitControl(budget)
  for i = 1, budget or 900 do
    if hasControl() then F.idle(10); if hasControl() then return true end end
    if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end
local function stored() return (F.r16(F.sb2() + S.SaveBlock2.ratesU16) >> 5) & 1 end
local function word(v) return v == NICKNAMES_OFF and "Off" or "On" end

-- ---- scripts, the party and the bag -------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 880
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function giveMon(species, lv)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, lv); le32(b, 0)
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
end
local function addItem(id, qty)
  local b = { 0x44 }; le16(b, id); le16(b, qty); b[#b + 1] = 0x02
  runScript(b); F.idle(10)
end

-- ---- the Options row ----------------------------------------------------------------------------
local function optionsTask()
  for i = 0, S.Task.count - 1 do
    local t = S.gTasks + i * S.Task.stride
    if F.r8(t + S.Task.isActive) ~= 0 and (F.r32(t + S.Task.func) & ~1) == (S.Task_OptionMenuProcessInput & ~1) then
      return t
    end
  end
  return nil
end
local function taskData(t, i) return F.r16(t + S.Task.data + i * 2) end
local function findWindow(bg, left, top, width)
  for i = 0, 31 do
    local w = S.gWindows + i * WINDOW_SIZE
    if F.r8(w) == bg and F.r8(w + 1) == left and F.r8(w + 2) == top and F.r8(w + 3) == width
      and F.r32(w + 8) ~= 0 then return w end
  end
  return nil
end
local function pix(w, x, y)
  local b = F.r8(F.r32(w + 8) + ((y // 8) * F.r8(w + 3) + (x // 8)) * 32 + (y % 8) * 4 + (x % 8) // 2)
  if x % 2 == 0 then return b & 0xF end
  return b >> 4
end
-- One choice word: its ink as offsets from its first inked column, where that column is, and how
-- many pixels are the highlight's red and the plain green.
local function readWord(w, y0, x0, x1)
  local first, pts, red, green = nil, {}, 0, 0
  for x = x0, x1 do
    for y = y0, y0 + 13 do
      local p = pix(w, x, y)
      if p ~= WHITE then
        first = first or x
        pts[#pts + 1] = (x - first) .. "," .. (y - y0)
        if p == RED then red = red + 1 elseif p == GREEN then green = green + 1 end
      end
    end
  end
  return { shape = table.concat(pts, ";"), x = first or -1, red = red, green = green }
end
local function readRow(w, item, scroll)
  local y0 = (item - scroll) * 16 + 1
  return { left = readWord(w, y0, LEFT_X, SPLIT_X), right = readWord(w, y0, SPLIT_X + 1, RIGHT_X) }
end
local function lit(wd) return wd.red > 0 and wd.green == 0 end
local function plain(wd) return wd.green > 0 and wd.red == 0 end

local function openOptions(tag)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_OPTIONS) then return nil end
  F.press("A", 2)
  for _ = 1, 300 do F.idle(1); if optionsTask() then break end end
  F.idle(30)
  local t = optionsTask()
  if not t then return nil end
  for _ = 1, MENUITEM_NICKNAMES do F.press("Down", 2); F.idle(14) end
  F.idle(10)
  return t
end
-- The row as drawn now: Off | On against Auto Run, and the highlight on the task's value.
local function checkRow(tag, t)
  local w = findWindow(0, 2, 3, 26)
  if not F.check(tag .. ": the Options window is up", w ~= nil and t ~= nil) then return end
  local scroll, value = taskData(t, TASK_SCROLL), taskData(t, TASK_NICKNAMES)
  local auto, nick = readRow(w, MENUITEM_AUTORUN, scroll), readRow(w, MENUITEM_NICKNAMES, scroll)
  F.L(string.format("  %s: value %d, Nicknames left x%d red %d green %d, right x%d red %d green %d", tag, value,
    nick.left.x, nick.left.red, nick.left.green, nick.right.x, nick.right.red, nick.right.green))
  F.check(tag .. ": Nicknames reads Off | On, as Auto Run does",
    auto.left.shape ~= auto.right.shape and nick.left.shape == auto.left.shape and nick.right.shape == auto.right.shape
      and nick.left.x == auto.left.x,
    string.format("left word %s Auto Run's Off, right word %s Auto Run's On",
      nick.left.shape == auto.left.shape and "matches" or "differs from", nick.right.shape == auto.right.shape and "matches" or "differs from"))
  local litWord
  if lit(nick.left) and plain(nick.right) then litWord = nick.left
  elseif lit(nick.right) and plain(nick.left) then litWord = nick.right end
  local want = value == NICKNAMES_OFF and auto.left.shape or auto.right.shape
  F.check(string.format("%s: one word is highlighted and it is the value, %s", tag, word(value)),
    litWord ~= nil and litWord.shape == want,
    string.format("left red %d green %d, right red %d green %d", nick.left.red, nick.left.green, nick.right.red, nick.right.green))
  F.shot(tag)
end
local function closeOptions()
  F.press("B", 2)
  for _ = 1, 300 do F.idle(1); if not optionsTask() and F.ow() then break end end
  return awaitControl(600)
end

-- ---- a Master Ball catch, reading whether a nickname is asked ----------------------------------
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function ctl() return F.r32(S.gBattlerControllerFuncs) & ~1 end
local function actionReady()
  for _, p in ipairs(S.ActionInputFunctions) do if ctl() == (p & ~1) then return true end end
  return false
end
local function inBag() local c = F.cb2(); return c == (S.CB2_Bag & ~1) or c == (S.CB2_BagMenuRun & ~1) end
local nickOp
local function atNicknameQuestion()
  if not nickOp then
    for op = 0, 255 do
      if (F.r32(S.gBattleScriptingCommandsTable + op * 4) & ~1) == (S.Cmd_trygivecaughtmonnick & ~1) then nickOp = op end
    end
  end
  local instr = F.r32(S.gBattlescriptCurrInstr)
  return instr >= 0x08000000 and instr < 0x0A000000 and F.r8(instr) == nickOp and F.r8(S.gBattleCommunication) == 1
end
local CH = { [0x00] = " ", [0x1B] = "e", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xB4] = "'", [0xFE] = " ", [0xFA] = " ", [0xFB] = " " }
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
local function battleText()
  local t = {}
  for i = 0, 300 do
    local c = F.r8(S.gDisplayedStringBattle + i)
    if c == 0xFF then break end
    t[#t + 1] = CH[c] or ""
  end
  return table.concat(t)
end
local function actionKey(want)
  local cur = F.r8(S.gActionSelectionCursor)
  if cur == want then return "A" end
  if ((cur ~ want) & 1) ~= 0 then return (want & 1) ~= 0 and "Right" or "Left" end
  return (want & 2) ~= 0 and "Down" or "Up"
end
local function catch(tag)
  local before = F.r8(S.gPartiesCount)
  local b = { 0xB6 }; le16(b, SPECIES_RATTATA); b[#b + 1] = 5; le16(b, 0); le16(b, 0); b[#b + 1] = 0; le16(b, 0)
  b[#b + 1] = 0xB7; b[#b + 1] = 0x02
  runScript(b)
  local r = { asked = false, mentioned = false, field = false }
  local saw, wasBag, bagNext, bagStage, pending, last = false, false, 0, 0, nil, ""
  for i = 1, 30000 do
    local inB = inBattle()
    if inB then
      saw = true
      local t = battleText()
      if t ~= last then last = t; if t:find("nickname", 1, true) then r.mentioned = true end end
    end
    if saw and not inB and hasControl() then r.field = true; break end
    local bag = inBag()
    if bag and not wasBag then bagNext = i + 90; bagStage = 0 end
    wasBag = bag
    if i % 10 == 0 then
      local key
      if not saw then
        key = nil
      elseif bag then
        if i >= bagNext then
          if bagStage >= 2 then key = "B"
          elseif F.r8(S.gBagPosition + 5) ~= POCKET_BALLS then key = "Right"
          else key = "A"; bagStage = bagStage + 1 end
          bagNext = i + 40
        end
      elseif not inB then
        key = "A"                                          -- the Pokedex page
      elseif actionReady() then
        key = actionKey(1)                                 -- Bag
      elseif atNicknameQuestion() then
        r.asked = true
        key = "B"                                          -- No
      else
        key = "B"
      end
      pending = key
    end
    if pending and i % 10 < 2 then joypad.set({ [pending] = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  joypad.set({})
  awaitControl(600)
  r.caught = F.outcome() == B_OUTCOME_CAUGHT and F.r8(S.gPartiesCount) == before + 1
  F.L(string.format("  %s catch: caught=%s asked=%s mentioned=%s field=%s", tag, tostring(r.caught), tostring(r.asked),
    tostring(r.mentioned), tostring(r.field)))
  return r
end
local function checkCatch(tag, value)
  giveMon(SPECIES_MEWTWO, 100)
  addItem(ITEM_MASTER_BALL, 1)
  local r = catch(tag)
  F.check(tag .. ": the Master Ball catch lands and the field comes back", r.caught and r.field)
  if value == NICKNAMES_ON then
    F.check(tag .. ": with On the catch asks for a nickname", r.asked and r.mentioned)
  else
    F.check(tag .. ": with Off the catch asks no nickname", not r.asked and not r.mentioned)
  end
end

-- ---- save, reset, continue ----------------------------------------------------------------------
local function save()
  F.w16(S.gSaveAttemptStatus, SAVE_SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then awaitControl(600); return false end
  F.press("A", 2); F.idle(150)
  for i = 1, 2000 do
    if F.r16(S.gSaveAttemptStatus) ~= SAVE_SENTINEL then break end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  joypad.set({})
  F.idle(30)
  awaitControl(900)
  return F.r16(S.gSaveAttemptStatus) == 1
end
local framesBeforeReset = 0
local function continueGame()
  framesBeforeReset = framesBeforeReset + emu.framecount()
  client.reboot_core()
  F.idle(60)
  if not F.boot(nil, true) then return false end
  return awaitControl(900)
end
local function continueFixture(name)
  local f = io.open(here .. "fixtures/" .. name .. ".srm", "rb")
  if not f then return false end
  local img = f:read("a"); f:close()
  local p = OUT .. name .. ".sav"
  f = assert(io.open(p, "wb")); f:write(img:sub(1, 0x20000)); f:close()
  client.loadsave(p)
  return continueGame()
end

-- ---- the scenarios ------------------------------------------------------------------------------
local function fresh()
  local tag = "fresh"
  F.check(tag .. ": a new game stores On", stored() == NICKNAMES_ON, "stored " .. stored())
  local t = openOptions(tag)
  if not F.check(tag .. ": Options opens on the Nicknames row", t ~= nil) then return end
  checkRow(tag .. "_on", t)
  local want = NICKNAMES_ON
  for i, key in ipairs({ "Right", "Left", "Right" }) do
    F.press(key, 2); F.idle(20)
    want = want ~ 1
    F.check(string.format("%s: %s toggles the value to %s", tag, key, word(want)), taskData(t, TASK_NICKNAMES) == want,
      "value " .. taskData(t, TASK_NICKNAMES))
    checkRow(string.format("%s_%d_%s", tag, i, key:lower()), t)
  end
  F.check(tag .. ": B gives the field back", closeOptions())
  F.check(tag .. ": B stores Off", stored() == NICKNAMES_OFF, "stored " .. stored())
  checkCatch(tag, NICKNAMES_OFF)
  F.check(tag .. ": saved through the Start menu", save())
  F.check(tag .. ": continued after a reset", continueGame())
  F.check(tag .. ": the continued game stores Off", stored() == NICKNAMES_OFF, "stored " .. stored())
  t = openOptions(tag)
  if F.check(tag .. ": Options opens after Continue", t ~= nil) then
    checkRow(tag .. "_continued", t)
    closeOptions()
  end
end

local function fromMaster(name, value)
  local tag = name
  if not F.check(tag .. ": the master save continues", continueFixture(name)) then return end
  F.check(string.format("%s: it still stores %s", tag, word(value)), stored() == value, "stored " .. stored())
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | TEXT_SPEED_INSTANT)
  local t = openOptions(tag)
  if F.check(tag .. ": Options opens on the Nicknames row", t ~= nil) then
    F.check(tag .. ": Options starts on the stored value", taskData(t, TASK_NICKNAMES) == value)
    checkRow(tag, t)
    F.check(tag .. ": B gives the field back", closeOptions())
  end
  F.check(string.format("%s: closing Options keeps %s", tag, word(value)), stored() == value, "stored " .. stored())
  checkCatch(tag, value)
end

F.run(function()
  if not F.boot(100) then F.finish(); return end
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | TEXT_SPEED_INSTANT)
  F.ensureFree()
  fresh()
  fromMaster("nicknames_on_master", NICKNAMES_ON)
  fromMaster("nicknames_off_master", NICKNAMES_OFF)
  F.check("no crash", not F.crashScreen())
  F.L(string.format("  %d frames", framesBeforeReset + emu.framecount()))
  F.finish()
end)
