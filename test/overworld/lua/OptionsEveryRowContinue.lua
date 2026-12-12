-- Every Options row changed from the main menu before Continue, then kept through Continue, the
-- Start menu's Options screen, a Start-menu save and a soft reset.
--
-- A new game saves once from the Start menu. After a reboot the main menu's Options moves every row
-- off its default with real Right presses (Text Speed Instant, Battle Style Set, Button Mode LR,
-- Frame 5, Auto Run On, Autosave On, Run Shortcut Instant, Ride Music Area, Nicknames Off, each
-- rate one column right, Shared Exp On, Foe HP % On) and B stores them. Shared Exp and Foe HP % are
-- event flags written at once; the rest are SaveBlock2 bits. Each stage reads every stored value:
-- after B on the main menu, after Continue, on the Start menu's Options screen (its staged values),
-- and after a Start-menu save, a soft reset and Continue. Each page of both Options screens is shot.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/OptionsEveryRowContinue.lua pokemonworld.gba

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "OptionsEveryRowContinue")

local FLAG_QOL_SHARED_EXP, FLAG_QOL_FOE_HP_PERCENT = 0x21, 0x2F
local USM_ICO_SAVE, USM_ICO_OPTIONS = 7, 9

local function tap(key) F.press(key, 2); F.idle(12) end
local function w(off) return F.r16(F.sb2() + S.SaveBlock2.optionsU16 + off) end
local function flag(id) return (F.r8(F.sb1() + S.SaveBlock1.flags + id // 8) >> (id % 8)) & 1 end

-- Each row: its task slot (nil for the flag rows), the Right presses that move it off the default,
-- and how to read the stored value.
local ROWS = {
  { "Text Speed", 1, 2, function() return w(0) & 7 end, 3 },
  { "Battle Style", 3, 1, function() return (w(0) >> 9) & 1 end, 1 },
  { "Button Mode", 5, 1, function() return F.r8(F.sb2() + 0x13) end, 1 },
  { "Frame", 6, 4, function() return (w(0) >> 3) & 31 end, 4 },
  { "Auto Run", 9, 1, function() return (w(0) >> 12) & 1 end, 1 },
  { "Autosave", 10, 1, function() return (w(0) >> 13) & 1 end, 1 },
  { "Run Shortcut", 11, 1, function() return (w(0) >> 14) & 3 end, 2 },
  { "Ride Music", 12, 1, function() return (w(2) >> 10) & 1 end, 1 },
  { "Nicknames", 15, 1, function() return (w(2) >> 5) & 1 end, 1 },
  { "Exp Rate", 13, 1, function() return w(2) & 3 end, 2 },
  { "Catch Rate", 14, 1, function() return (w(2) >> 2) & 3 end, 1 },
  { "Encounter Rate", 2, 1, function() return (w(2) >> 6) & 3 end, 2 },
  { "Money Loss", 4, 1, function() return (w(2) >> 8) & 3 end, 2 },
  { "Shared Exp", nil, 1, function() return flag(FLAG_QOL_SHARED_EXP) end, 1 },
  { "Foe HP %", nil, 1, function() return flag(FLAG_QOL_FOE_HP_PERCENT) end, 1 },
}

local function optionTask()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == S.Task_OptionMenuProcessInput then return a end
  end
end
local function staged(slot) local t = optionTask(); return t and F.r16(t + S.Task.data + slot * 2) or -1 end
local function selectRow(row)
  for _ = 1, 30 do
    local c = staged(0)
    if c < 0 then return false end
    if c == row then return true end
    tap(c > row and "Up" or "Down")
  end
  return false
end
local function awaitOptions()
  for _ = 1, 150 do
    if optionTask() then F.idle(20); return true end
    if F.reportCrash("options_open") then return false end
    F.idle(4)
  end
  return false
end
local function closeOptions()
  tap("B")
  for _ = 1, 200 do if not optionTask() then break end; F.idle(2) end
  F.idle(60)
end
-- Shoot the three pages: the top, then the cursor on rows 7 and 15 scrolls the list.
local function shootPages(tag)
  selectRow(0); F.idle(10); F.shot(tag .. "_page1")
  selectRow(8); F.idle(10); F.shot(tag .. "_page2")
  selectRow(15); F.idle(10); F.shot(tag .. "_page3")
  selectRow(0)
end

local function verify(tag)
  local ok, bad = true, {}
  for _, r in ipairs(ROWS) do
    local v = r[4]()
    if v ~= r[5] then ok = false; bad[#bad + 1] = string.format("%s=%d (want %d)", r[1], v, r[5]) end
  end
  F.check(tag .. ": every row keeps its new value", ok, table.concat(bad, ", "))
end

F.run(function()
  if not F.boot(100) then F.finish(); return end
  F.idle(60)
  local same = {}
  for _, r in ipairs(ROWS) do if r[4]() == r[5] then same[#same + 1] = r[1] end end
  F.check("control: no row starts on its target value", #same == 0, table.concat(same, ", "))
  tap("Start"); F.idle(50)
  F.check("Save icon present", F.selectStartIcon(USM_ICO_SAVE))
  for _ = 1, 8 do tap("A"); F.idle(90) end
  F.idle(300); tap("B"); F.idle(30)

  client.reboot_core(); F.idle(240)
  for _ = 1, 600 do
    if F.cb2() == S.CB2_MainMenu then break end
    F.press("Start", 2); F.idle(20)
  end
  if not F.check("main menu reached", F.cb2() == S.CB2_MainMenu) then F.finish(); return end
  F.idle(60)
  tap("Down"); F.idle(10); tap("Down"); F.idle(10); tap("A")
  if not F.check("Options opens from the main menu", awaitOptions()) then F.finish(); return end
  for row, r in ipairs(ROWS) do
    if F.check("main menu: cursor reaches " .. r[1], selectRow(row - 1)) then
      for _ = 1, r[3] do tap("Right") end
      if r[2] then F.check("main menu: " .. r[1] .. " staged", staged(r[2]) == r[5], "staged=" .. staged(r[2])) end
    end
  end
  shootPages("mainmenu")
  closeOptions()
  F.check("main menu returns after Options", F.cb2() == S.CB2_MainMenu)
  verify("main menu Options stored")
  F.idle(120)
  tap("Up"); F.idle(30); tap("Up"); F.idle(30)

  local id0 = F.r32(F.sb2() + 0x0A)
  F.check("Continue", F.boot(nil, true))
  F.check("Continue loaded the saved game, not a new one", F.r32(F.sb2() + 0x0A) == id0,
    string.format("trainer id %08X -> %08X", id0, F.r32(F.sb2() + 0x0A)))
  verify("after Continue")

  F.ensureFree()
  tap("Start"); F.idle(50)
  if F.check("Options icon present", F.selectStartIcon(USM_ICO_OPTIONS)) then
    tap("A")
    if F.check("Options opens from the Start menu", awaitOptions()) then
      local bad = {}
      for _, r in ipairs(ROWS) do
        if r[2] and staged(r[2]) ~= r[4]() then bad[#bad + 1] = r[1] .. "=" .. staged(r[2]) end
      end
      F.check("Start menu Options shows every stored value", #bad == 0, table.concat(bad, ", "))
      shootPages("startmenu")
      closeOptions()
    end
  end
  for _ = 1, 10 do if F.ow() and F.r8(S.sLockFieldControls) == 0 then break end; tap("B"); F.idle(30) end
  verify("after the Start menu's Options")

  tap("Start"); F.idle(50)
  F.check("Save icon present again", F.selectStartIcon(USM_ICO_SAVE))
  for _ = 1, 8 do tap("A"); F.idle(90) end
  F.idle(300); tap("B"); F.idle(30)
  for _ = 1, 4 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  F.idle(240)
  for _ = 1, 600 do
    if F.cb2() == S.CB2_MainMenu then break end
    F.press("Start", 2); F.idle(20)
  end
  F.check("soft reset reaches the main menu", F.cb2() == S.CB2_MainMenu)
  F.idle(120)
  F.check("Continue after the soft reset", F.boot(nil, true))
  F.check("the soft reset continued the same game", F.r32(F.sb2() + 0x0A) == id0)
  verify("after save, soft reset and Continue")
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
