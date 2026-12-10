-- The party menu's Follow in places where a follower walks unusually or not at all, played with real
-- input. The Follow line ("X will walk with you!") names a lasting choice, so wherever the row is
-- offered the chosen Pokemon must be the one that walks as soon as a follower can show.
--
--   pyramid  A real Lv. 50 Battle Pyramid challenge. On the first floor the lead walks behind the
--            player once the player steps (the follower spawns hidden under the player on arrival,
--            which is what an early screenshot shows). Follow on the second Pokemon: the line names it
--            and it walks. Retire: in the lobby the same Pokemon walks and followerSlot names it in
--            the real party.
--   gym      Fortree Gym sets FLAG_TEMP_HIDE_FOLLOWER: no follower in the gym, Follow still offered,
--            and the chosen Pokemon walks once the player leaves.
--   bike     Riding hides the follower; Follow on the bike, then getting off shows the chosen one.
--   surf     Surfing hides the follower; Follow while surfing sets the choice for when the player lands.
--   safari   The Safari Zone shows a follower; Follow on the chosen one again gives the lead back.
--
-- Setup (party, items, the registered bike, warps) uses the debug menu and script writes; every Follow,
-- Retire, step, mount and door is real input.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FollowChoiceHiddenPlaces.lua <rom>
-- `--env PW_CASE=<text>` runs the parts whose name contains the text.

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "FollowChoiceHiddenPlaces")

local HUB_GROUP = 100
local FRONTIER, LOBBY, FLOOR = 26, 25, 26
local USM_ICO_PARTY, USM_ICO_RETIRE = 1, 10
local FOLLOWER = 0xFE
local OBJ_EVENT_MON = 0x4000
local CONTEXT_RUNNING = 0
local AVATAR_MACH_BIKE, AVATAR_SURFING = 1 << 1, 1 << 3
local ITEM_MACH_BIKE, ITEM_SURF_TOOL = 707, 876
local PYRAMID_TRAINER_FLAGS = 0xE2A     -- SaveBlock2.frontier.pyramidTrainerFlags, one bit each
local LEAD_LINE = "Your lead Pokemon will walk|with you again."

local CH = { [0x00] = " ", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xB4] = "'", [0xB8] = ",",
             [0xFE] = "|", [0xAE] = "-", [0x1B] = "e" }
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
-- The message up to gText_PauseUntilPress (FC 09), which the party menu appends.
local function message()
  local t = {}
  for i = 0, 200 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF or c == 0xFC then break end
    t[#t + 1] = CH[c] or string.format("<%02X>", c)
  end
  return table.concat(t)
end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function followerSlot() return F.r8(F.sb2() + S.SaveBlock2.followerSlot) end
local function count() return F.r8(S.gPartiesCount) end
local function avatar() return F.r8(S.gPlayerAvatar) end
local function mon(i) return S.gParties + i * S.Pokemon.size end
local function species(i)
  local a = mon(i)
  local pers = F.r32(a)
  local s0 = F.r8(S.sSubstructOffsets + pers % 24) * 3
  return (F.r32(a + 32 + s0 * 4) ~ pers ~ F.r32(a + 4)) & 0x7FF
end
local function partyList()
  local t = {}
  for i = 0, count() - 1 do t[#t + 1] = tostring(species(i)) end
  return table.concat(t, ",")
end
local NICK = { [2] = "Ivysaur", [5] = "Charmeleon", [8] = "Wartortle", [26] = "Raichu", [153] = "Bayleef",
               [259] = "Marshtomp" }

-- The follower object: shown (active and not invisible) and its species, or nil.
local function follower()
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == FOLLOWER then
      local gfx = F.r16(b + S.ObjectEvent.graphicsId)
      return { shown = (F.r8(b + S.ObjectEvent.flags1) & 0x20) == 0,
               species = (gfx & OBJ_EVENT_MON ~= 0) and (gfx & 0x0FFF) or -1 }
    end
  end
  return nil
end
local function fdesc()
  local f = follower()
  if not f then return "no follower, slot=" .. followerSlot() end
  return string.format("follower %d shown=%s, slot=%d", f.species, tostring(f.shown), followerSlot())
end
local function walking(sp) local f = follower(); return f ~= nil and f.shown and f.species == sp end
local function noneShown() local f = follower(); return f == nil or not f.shown end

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
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function additem(id) local b = { 0x44 }; le16(b, id); le16(b, 1); b[#b + 1] = 0x02; runScript(b) end
-- The debug Give spinner hands over species n + 1 (its id field starts at 1).
local function giveMon(n)
  F.dbg(); F.sel(3); F.sel(1); F.idle(20)
  F.spin(n // 100, (n // 10) % 10, n % 10); F.idle(20); F.spin(0, 3, 0); F.idle(60); F.bOut(4)
end
local function warp(g, m, w, tag)
  return F.warpTo(g // 100, (g // 10) % 10, g % 10, m // 100, (m // 10) % 10, m % 10,
    w // 100, (w // 10) % 10, w % 10, g, m, tag)
end

local function waitFor(pred, budget)
  for _ = 1, budget or 400 do
    if pred() then return true end
    F.idle(1)
  end
  return pred()
end
local function scriptMenuActive()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    local fn = F.r32(a + S.Task.func) & 0xFFFFFFFE
    if F.r8(a + S.Task.isActive) ~= 0
      and (fn == S.Task_HandleYesNoInput or fn == S.Task_HandleMultichoiceInput or fn == S.Task_CallYesOrNoCallback) then
      return true
    end
  end
  return false
end
local function menu(want, tag)
  for _ = 1, 80 do
    if scriptMenuActive() then
      F.idle(12)
      for _ = 1, 10 do
        local c = F.mcur()
        if c == want then F.press("A", 2); F.idle(40); return true end
        F.press(c > want and "Up" or "Down", 2); F.idle(12)
      end
      return false
    end
    F.press("A", 2); F.idle(25)
  end
  F.L("  menu " .. tag .. ": never opened")
  return false
end
local function inPartyMenu()
  local c = F.cb2()
  return c == (S.CB2_UpdatePartyMenu & ~1) or c == (S.CB2_InitPartyMenu & ~1)
end
local function idleChooser() return inPartyMenu() and F.taskLive(S.Task_HandleChooseMonInput) end
local function slotId() return F.rs8(S.gPartyMenu + 9) end
local function menuMax() return F.rs8(S.sMenu + S.Menu.maxCursorPos) end

local function openParty()
  for _ = 1, 3 do
    F.press("Start", 2); F.idle(60)
    if F.selectStartIcon(USM_ICO_PARTY) then break end
    F.press("B", 2); F.idle(40)
  end
  F.press("A", 2)
  return waitFor(idleChooser, 600)
end
local function closeParty()
  for _ = 1, 6 do
    if not inPartyMenu() then break end
    F.press("B", 2); F.idle(60)
  end
  for _ = 1, 20 do if hasControl() then break end; F.press("B", 2); F.idle(30) end
  return hasControl()
end

-- Choose Follow on party slot `slot` with real input. The field action list ends Follow,
-- Nickname, Cancel (src/swsh_party_menu.c); the message proves which row ran. Returns the line.
local function follow(slot, tag)
  if not openParty() then F.L("  " .. tag .. ": the party menu did not open"); return "" end
  F.idle(30)
  for _ = 1, 8 do
    if slotId() == slot then break end
    F.press(slotId() > slot and "Up" or "Down", 2); F.idle(16)
  end
  F.press("A", 2); F.idle(50)
  for _ = 1, menuMax() - 2 do F.press("Down", 2); F.idle(12) end
  F.shot(tag .. "_row")
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  waitFor(function() return F.r32(S.sFirstTextPrinter) ~= 0 end, 200)
  waitFor(function() return F.r32(S.sFirstTextPrinter) == 0 end, 400)
  F.idle(20)
  F.shot(tag .. "_line")
  local t = message()
  F.L("  " .. tag .. ": \"" .. t .. "\"")
  F.press("A", 2); F.idle(40)
  closeParty()
  return t
end
local function walkLine(sp) return (NICK[sp] or "?") .. " will walk with you!" end

-- Walk n tiles, trying each direction in turn (a Pyramid floor's walls are random).
local function stepAny(n)
  local dirs = { "Up", "Right", "Down", "Left" }
  local moved = 0
  for i = 1, n * 4 do
    if F.step(dirs[(i - 1) % 4 + 1]) then moved = moved + 1 end
    if moved >= n then break end
  end
  return moved
end

-- One step out and one back, in the first direction that is open.
local function outAndBack()
  for _, d in ipairs({ { "Up", "Down" }, { "Right", "Left" }, { "Down", "Up" }, { "Left", "Right" } }) do
    if F.step(d[1]) then F.step(d[2]); F.idle(20); return true end
  end
  return false
end

local PARTS = {}

-- The first party slot after the lead that is not the current choice.
local function otherSlot()
  for s = 1, count() - 1 do if s + 1 ~= followerSlot() then return s end end
  return 1
end

PARTS.pyramid = function()
  if not warp(FRONTIER, LOBBY, 0, "pyramid lobby") then F.check("pyramid: warped to the lobby", false); return end
  if not F.ensureFree() then F.dismiss(10) end
  F.check("pyramid: walked to the attendant", F.route({ { 7, 14 }, { 7, 13 } }, "attendant"), where())
  F.face("Up")
  F.press("A", 2); F.idle(40)
  local took = menu(0, "take_challenge") and menu(0, "level_50")
  F.check("pyramid: took the Lv. 50 challenge", took)
  local chose = false
  if took then
    for _ = 1, 300 do if inPartyMenu() then break end; F.press("A", 2); F.idle(20) end
    F.idle(60)
    for i = 1, 3 do
      F.press("A", 2); F.idle(30); F.press("A", 2); F.idle(40)
      if i < 3 then F.press("Down", 2); F.idle(20) end
    end
    F.press("Start", 2); F.idle(40)
    for _ = 1, 8 do if not inPartyMenu() then break end; F.press("A", 2); F.idle(60) end
    chose = not inPartyMenu()
  end
  F.check("pyramid: entered three Pokemon and saved", chose and menu(0, "save_before"))
  local arrived = false
  for i = 1, 8000 do
    if F.grp() == FRONTIER and F.mapn() == FLOOR and i % 60 == 0 and hasControl() then F.idle(60); arrived = true; break end
    if i % 40 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  if not F.check("pyramid: reached the first floor in control", arrived, where()) then return end
  local lead, second = species(0), species(1)
  F.L("  pyramid: arrival " .. fdesc() .. " party=" .. partyList())
  -- Setup: the floor's trainers count as beaten and wild Pokemon stay away, so a step cannot start
  -- a battle (the floor's layout and the encounter roll are random).
  F.w8(F.sb2() + PYRAMID_TRAINER_FLAGS, 0xFF)
  if S.sWildEncountersDisabled then F.w8(S.sWildEncountersDisabled, 1) end
  outAndBack()
  F.shot("pyramid_floor")
  F.check("pyramid: on the floor the lead walks behind the player", walking(lead), fdesc())

  local line = follow(1, "pyramid_follow")
  F.check("pyramid: Follow on the second Pokemon names it", line == walkLine(second), line)
  outAndBack()
  F.shot("pyramid_after_follow")
  F.check("pyramid: the chosen Pokemon walks on the floor", walking(second) and followerSlot() == 2, fdesc())

  -- Retire with real input: Start, Retire, YES, then the attendant's lines.
  local retired = false
  for _ = 1, 3 do
    F.press("Start", 2); F.idle(60)
    if F.selectStartIcon(USM_ICO_RETIRE) then retired = true; break end
    F.press("B", 2); F.idle(40)
  end
  F.check("pyramid: the floor's Start menu offers Retire", retired)
  F.press("A", 2)
  -- The save dialog's YES/NO: its window is up, owns sMenu, and the question has printed.
  local function yesNoUp()
    local win = F.r8(S.sYesNoWindowId)
    return F.r32(S.sFirstTextPrinter) == 0 and F.r8(S.gWindows + win * S.Window.stride + S.Window.bg) ~= 0xFF
      and F.r8(S.sMenu + S.Menu.windowId) == win and F.rs8(S.sMenu + S.Menu.maxCursorPos) == 1
  end
  F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
  F.check("pyramid: Retire asks YES/NO", waitFor(yesNoUp, 600))
  F.idle(20)
  F.press("Up", 2); F.idle(20)
  F.check("pyramid: YES selected", F.mcur() == 0, "cursor=" .. F.mcur())
  F.press("A", 2); F.idle(60)
  local back = false
  for i = 1, 6000 do
    if F.grp() == FRONTIER and F.mapn() == LOBBY and i % 60 == 0 and hasControl() then back = true; break end
    if i % 40 == 1 then joypad.set({ B = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  if not F.check("pyramid: Retire ends in the lobby with control", back, where()) then return end
  stepAny(2)
  F.shot("pyramid_lobby")
  local real = -1
  for i = 0, count() - 1 do if species(i) == second then real = i + 1 end end
  F.check("pyramid: after Retire the Pokemon chosen on the floor walks in the lobby",
    count() == 6 and walking(second) and followerSlot() == real, fdesc() .. " party=" .. partyList())
end

PARTS.gym = function()
  if not warp(12, 1, 0, "fortree gym") then F.check("gym: warped to Fortree Gym", false); return end
  F.dismiss(6)
  F.step("Up"); F.step("Up")
  F.shot("gym_inside")
  F.check("gym: Fortree Gym shows no follower", noneShown(), fdesc())
  local want = otherSlot()
  local line = follow(want, "gym_follow")
  F.check("gym: Follow is offered in the gym and names the Pokemon", line == walkLine(species(want)), line)
  F.step("Up"); F.step("Down")
  F.check("gym: still no follower in the gym", noneShown() and followerSlot() == want + 1, fdesc())
  F.route({ { 15, 23 } }, "gymdoor"); F.step("Down")
  for _ = 1, 600 do if F.grp() == 0 and hasControl() then break end; F.idle(1) end
  F.idle(60)
  for _ = 1, 6 do
    local _, y = F.pos()
    if F.grp() == 0 and y >= 13 then break end
    F.step("Down"); F.idle(20)
  end
  F.shot("gym_left")
  F.check("gym: outside, the chosen Pokemon walks", F.grp() == 0 and walking(species(want)), where() .. " " .. fdesc())
end

PARTS.bike = function()
  if not warp(0, 4, 0, "fortree city") then F.check("bike: warped to Fortree City", false); return end
  F.dismiss(6)
  additem(ITEM_MACH_BIKE)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_MACH_BIKE)
  F.step("Down"); F.step("Down")
  for _ = 1, 4 do
    if (avatar() & AVATAR_MACH_BIKE) ~= 0 then break end
    F.press("Select", 2); F.idle(90)
  end
  F.step("Right"); F.step("Left")
  if not F.check("bike: on the Mach Bike, no follower shows", (avatar() & AVATAR_MACH_BIKE) ~= 0 and noneShown(),
    string.format("avatar=%02X %s", avatar(), fdesc())) then return end
  local want = otherSlot()
  local line = follow(want, "bike_follow")
  F.check("bike: Follow on the bike names the Pokemon", line == walkLine(species(want)), line)
  F.step("Right"); F.step("Left")
  F.check("bike: still riding, still no follower", (avatar() & AVATAR_MACH_BIKE) ~= 0 and noneShown(), fdesc())
  for _ = 1, 4 do
    if (avatar() & AVATAR_MACH_BIKE) == 0 then break end
    F.press("Select", 2); F.idle(90)
  end
  F.step("Right"); F.step("Left")
  F.shot("bike_off")
  F.check("bike: off the bike, the chosen Pokemon walks", (avatar() & AVATAR_MACH_BIKE) == 0
    and walking(species(want)) and followerSlot() == want + 1, fdesc())
end

PARTS.surf = function()
  additem(ITEM_SURF_TOOL)
  local g = count() - 1
  if g + 1 == followerSlot() then g = otherSlot() end
  if not warp(87, 2, 4, "route41") then F.check("surf: warped onto Route 41's water", false); return end
  F.step("Down"); F.step("Down")
  if not F.check("surf: surfing, no follower shows", (avatar() & AVATAR_SURFING) ~= 0 and noneShown(),
    string.format("avatar=%02X %s", avatar(), fdesc())) then return end
  F.shot("surf_before")
  local line = follow(g, "surf_follow")
  F.check("surf: Follow while surfing names the Pokemon", line == walkLine(species(g)), line)
  F.step("Down"); F.step("Up")
  F.shot("surf_after")
  F.check("surf: still surfing, the choice is kept for the shore", (avatar() & AVATAR_SURFING) ~= 0 and noneShown()
    and followerSlot() == g + 1, fdesc())
end

PARTS.safari = function()
  if not warp(26, 3, 0, "safari south") then F.check("safari: warped to the Safari Zone", false); return end
  F.dismiss(6)
  stepAny(3)
  local chosen = followerSlot()
  if chosen == 0 then
    local first = follow(1, "safari_choose")
    F.check("safari: Follow on the second Pokemon names it", first == walkLine(species(1)), first)
    stepAny(2)
    chosen = followerSlot()
  end
  F.shot("safari_walk")
  F.check("safari: the chosen Pokemon walks in the Safari Zone", chosen > 0 and walking(species(chosen - 1)), fdesc())
  local line = follow(chosen - 1, "safari_follow")
  F.check("safari: Follow on the chosen Pokemon again gives the lead back", line == LEAD_LINE, line)
  stepAny(3)
  F.check("safari: the lead walks again", walking(species(0)) and followerSlot() == 0, fdesc())
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  for _, n in ipairs({ 1, 4, 7, 25, 152, 258 }) do giveMon(n) end
  if not F.check("six Pokemon in the party", count() == 6, "party=" .. partyList()) then F.finish(); return end
  local only = os.getenv("PW_CASE")
  for _, name in ipairs({ "pyramid", "gym", "bike", "surf", "safari" }) do
    if not only or name:find(only, 1, true) then
      F.L("== " .. name .. " ==")
      PARTS[name]()
      F.check(name .. ": no crash screen", not F.crashScreen())
    end
  end
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)
