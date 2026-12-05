-- The Options screen played adversarially: seeded button mashes, resets and a real save round trip.
--
-- Every stored option is a narrow bitfield and several of the screen's draw helpers index a
-- fixed-size table with the stored value (`sRunShortcutValuePos[selection]`, `styles[selection]`),
-- so a value the screen can leave out of range is a real hazard. After every mash this suite reads
-- the whole option word back and checks each field against its own range, that the Options task is
-- gone, that the field is walkable, and that nothing crashed. The scrolling list (16 rows in a
-- 7-row window) is walked past both ends, and the screen is entered and left from the Start menu
-- repeatedly during its own fade, then saved for real and read back across a soft reset.
--
-- PW_OSM_SEED=<n> reseeds the mashes, PW_OSM_CYCLES=<n> sets the mash count,
-- PW_OSM_ONLY=<text> picks the scenarios.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "OptionsScreenMashStress")

local SEED = tonumber(os.getenv("PW_OSM_SEED") or "") or 20161
local CYCLES = tonumber(os.getenv("PW_OSM_CYCLES") or "") or 10
local ONLY = os.getenv and os.getenv("PW_OSM_ONLY") or nil

local CONTEXT_RUNNING = 0
local ICON_OPTIONS = 9
local MENUITEM_COUNT, MENUITEM_CANCEL, NUM_VISIBLE = 16, 15, 7
local BUTTONS = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
local CHORDS = { { "A", "R" }, { "A", "L" }, { "L", "R" }, { "Left", "Right" }, { "Up", "Down" },
  { "Start", "Select" }, { "A", "B" } }

local rngState = SEED
local function rnd(n)
  rngState = (rngState * 1103515245 + 12345) & 0x7FFFFFFF
  return rngState % n
end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function optWord() return F.r16(F.sb2() + S.SaveBlock2.optionsU16) end
local function rateWord() return F.r16(F.sb2() + S.SaveBlock2.ratesU16) end
local function buttonMode() return F.r8(F.sb2() + 0x13) end

-- Every field of the two option words, with the range the menu may leave it in.
local function fields()
  local o, r = optWord(), rateWord()
  return {
    { "text speed", o & 7, 3 },
    { "frame type", (o >> 3) & 31, 19 },
    { "sound", (o >> 8) & 1, 1 },
    { "battle style", (o >> 9) & 1, 1 },
    { "battle scene off", (o >> 10) & 1, 1 },
    { "region map zoom", (o >> 11) & 1, 1 },
    { "auto run", (o >> 12) & 1, 1 },
    { "autosave", (o >> 13) & 1, 1 },
    { "run shortcut", (o >> 14) & 3, 2 },
    { "exp rate", r & 3, 3 },
    { "catch rate", (r >> 2) & 3, 3 },
    { "nicknames", (r >> 5) & 1, 1 },
    { "encounter rate", (r >> 6) & 3, 3 },
    { "money loss", (r >> 8) & 3, 3 },
    { "button mode", buttonMode(), 2 },
  }
end

local function checkRanges(tag)
  local bad = {}
  for _, f in ipairs(fields()) do
    if f[2] > f[3] then bad[#bad + 1] = string.format("%s=%d>%d", f[1], f[2], f[3]) end
  end
  return F.check(tag .. ": every stored option stays in its menu's range", #bad == 0, table.concat(bad, " "))
end

local function dump()
  local t = {}
  for _, f in ipairs(fields()) do t[#t + 1] = string.format("%s=%d", f[1], f[2]) end
  return table.concat(t, " ")
end

local function optionTask()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == S.Task_OptionMenuProcessInput then return a end
  end
end
local function taskWord(a, n) return F.r16(a + S.Task.data + n * 2) end

local function openOptions()
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(ICON_OPTIONS) then return nil end
  F.press("A", 2)
  for _ = 1, 200 do
    local a = optionTask()
    if a then return a end
    F.idle(4)
  end
  return nil
end

-- A+B+Start+Select, held until the main loop leaves the overworld.
local function softReset()
  for _ = 1, 240 do
    joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance()
    if not F.ow() then break end
  end
  for _ = 1, 20 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
  return not F.ow()
end

local function backToField(tag)
  for _ = 1, 120 do
    if hasControl() then F.idle(10); return true end
    if F.reportCrash(tag .. "_leave") then return false end
    F.press("B", 2); F.idle(16)
  end
  return hasControl()
end

local function scenario(tag, body)
  if ONLY and not tag:find(ONLY, 1, true) then return end
  F.L("== " .. tag)
  local ok, err = pcall(body)
  if not ok then F.check(tag .. ": scenario ran", false, tostring(err)) end
  F.check(tag .. ": no crash screen", not F.reportCrash(tag))
  F.check(tag .. ": control returns to the field", backToField(tag))
end

-- ---- scenarios -----------------------------------------------------------------------------------
-- A mash that lasts long enough to leave and re-enter the screen several times.
local function mashCycle(n)
  local tag = string.format("mash%d", n)
  local a = openOptions()
  if not F.check(tag .. ": Options opens", a ~= nil) then return end
  local reopened, sawScroll = 0, false
  for i = 1, 260 do
    local live = optionTask()
    if live then
      if taskWord(live, 7) > 0 then sawScroll = true end
      if rnd(6) == 0 then
        local c = CHORDS[rnd(#CHORDS) + 1]
        for _ = 1, 2 + rnd(3) do joypad.set({ [c[1]] = true, [c[2]] = true }); emu.frameadvance() end
      else
        local b = BUTTONS[rnd(#BUTTONS) + 1]
        for _ = 1, 1 + rnd(4) do joypad.set({ [b] = true }); emu.frameadvance() end
      end
      F.idle(rnd(4))
    else
      -- The mash answered CANCEL or pressed B. Leave the Start menu with B only (a stray A on
      -- SAVE would write the cart), then walk back in and keep going.
      for _ = 1, 40 do if hasControl() then break end F.press("B", 2); F.idle(10) end
      if not hasControl() then break end
      a = openOptions()
      if not a then break end
      reopened = reopened + 1
    end
    if i % 60 == 0 and F.reportCrash(tag) then break end
  end
  F.L(string.format("  %s: reopened %d times, scrolled=%s, %s", tag, reopened, tostring(sawScroll), dump()))
  checkRanges(tag)
  F.check(tag .. ": back on the field", backToField(tag))
  F.check(tag .. ": the field is walkable", F.ensureFree())
end

-- Hold Down and Up past both ends of the 16-row list in a 7-row window.
local function walkTheList()
  local a = openOptions()
  if not F.check("list: Options opens", a ~= nil) then return end
  local seen = {}
  for _ = 1, MENUITEM_COUNT * 2 + 4 do
    local row, off = taskWord(a, 0), taskWord(a, 7)
    seen[row] = true
    if row < off or row > off + NUM_VISIBLE - 1 then
      F.check("list: the cursor stays on the visible page", false, string.format("row=%d offset=%d", row, off))
      break
    end
    if off > MENUITEM_COUNT - NUM_VISIBLE then
      F.check("list: the scroll offset stays in range", false, string.format("offset=%d", off))
      break
    end
    F.press("Down", 2); F.idle(8)
  end
  local n = 0
  for _ in pairs(seen) do n = n + 1 end
  F.check("list: Down reaches every row", n == MENUITEM_COUNT, string.format("saw %d of %d", n, MENUITEM_COUNT))
  F.shot("list_bottom")
  for _ = 1, MENUITEM_COUNT + 3 do
    local row, off = taskWord(a, 0), taskWord(a, 7)
    if row < off or row > off + NUM_VISIBLE - 1 or off < 0 or off > MENUITEM_COUNT - NUM_VISIBLE then
      F.check("list: Up keeps the cursor on the visible page", false, string.format("row=%d offset=%d", row, off))
      break
    end
    F.press("Up", 2); F.idle(8)
  end
  F.shot("list_wrapped")
  F.check("list: the cursor is still on a real row", taskWord(a, 0) < MENUITEM_COUNT,
    string.format("row=%d", taskWord(a, 0)))
  checkRanges("list")
  F.press("B", 2)
end

-- Move every row off its default, leave, save the game, soft reset, Continue, reopen.
local function saveRoundTrip()
  local a = openOptions()
  if not F.check("roundtrip: Options opens", a ~= nil) then return end
  for row = 0, MENUITEM_CANCEL - 1 do
    for _ = 1, 20 do
      if taskWord(a, 0) == row then break end
      F.press("Down", 2); F.idle(8)
    end
    F.press("Right", 2); F.idle(10)
  end
  F.idle(20)
  F.shot("roundtrip_before")
  local want = optWord()
  local wantRates, wantButton
  F.press("B", 2)
  for _ = 1, 200 do if F.ow() then break end F.idle(4) end
  for _ = 1, 60 do if hasControl() then break end F.press("B", 2); F.idle(12) end
  want, wantRates, wantButton = optWord(), rateWord(), buttonMode()
  F.L("  roundtrip: " .. dump())
  checkRanges("roundtrip")

  -- A real save through the Start menu, then a soft reset and Continue.
  F.press("Start", 2); F.idle(60)
  if not F.check("roundtrip: SAVE is on the wheel", F.selectStartIcon(7)) then return end
  F.press("A", 2); F.idle(90)
  for _ = 1, 60 do
    F.press("A", 2); F.idle(30)
    if hasControl() then break end
  end
  F.check("roundtrip: the save finished and control came back", hasControl())
  F.check("roundtrip: the soft reset fired", softReset())
  if not F.check("roundtrip: Continue boots", F.boot(nil, true)) then return end
  F.check("roundtrip: the saved options survive a reset", optWord() == want and rateWord() == wantRates
    and buttonMode() == wantButton,
    string.format("want %04X/%04X/%d got %04X/%04X/%d", want, wantRates, wantButton, optWord(), rateWord(), buttonMode()))
  checkRanges("roundtrip_after")
  local a2 = openOptions()
  if F.check("roundtrip: Options reopens after the reset", a2 ~= nil) then
    F.idle(30)
    F.shot("roundtrip_after")
    F.check("roundtrip: the screen shows the saved frame type", taskWord(a2, 6) == ((want >> 3) & 31),
      string.format("row=%d saved=%d", taskWord(a2, 6), (want >> 3) & 31))
    F.press("B", 2)
  end
end

-- B on the frame the fade starts, over and over.
local function openCloseRace()
  for i = 1, 25 do
    F.press("Start", 2); F.idle(50)
    if not F.selectStartIcon(ICON_OPTIONS) then
      F.check("race: the Options icon is on the wheel", false); return
    end
    F.press("A", 2)
    F.idle(i % 5)
    for _ = 1, 3 do F.press("B", 2); F.idle(2) end
    for _ = 1, 80 do if hasControl() then break end F.press("B", 2); F.idle(10) end
    if F.reportCrash("race" .. i) then F.check("race: no crash screen", false); return end
  end
  F.check("race: control returns after 25 fast open and close rounds", backToField("race"))
  checkRanges("race")
  F.check("race: the field is walkable", F.ensureFree())
end

F.run(function()
  if not F.boot(100) then F.finish(); return end
  F.ensureFree()
  F.L("  start: " .. dump())
  checkRanges("start")

  scenario("list", walkTheList)
  for n = 1, CYCLES do
    scenario(string.format("mash%d", n), function() mashCycle(n) end)
  end
  scenario("race", openCloseRace)
  scenario("roundtrip", saveRoundTrip)

  F.finish()
end)
