-- NO or B at a question the graphical Start menu's Save or Rest asked must give the Start menu back with
-- the cursor on the item that asked, as Retire's NO does and as the classic menu's Save NO does (#1232,
-- the owner's option 2). A completed save still closes the menu, a refused save (flying) still closes
-- it, and the next Start after either opens on the first icon.
--
-- Three cases, each its own runner row; StartMenuSaveNoRegions.lua and StartMenuRestNoKeepsMenu.lua run
-- this file under their own case name, which picks the case:
--   StartMenuSaveNoKeepsMenu  the hub: NO with A and B at "Would you like to save the game?", NO then
--                             walk, NO then Options, NO then YES (the first save), NO with A and B at
--                             the overwrite question and at the different-file warning (its box starts
--                             on NO, so a plain A answers), and seeded A/B mashes through the question.
--   StartMenuSaveNoRegions    Hoenn, Kanto and Johto, outdoors and in a Pokemon Center: B at the
--                             question, then Save again, YES, YES, a soft reset and Continue on the same
--                             tile. In Oldale Town also the flying refusal, which closes the menu; in
--                             Pallet Town Start while a walked-into sign's box is up opens the graphical
--                             menu (#1246), and the classic Start menu's Save NO, the classic menu opened
--                             as a link room opens it, comes back on SAVE, as pokeemerald's SaveCallback does.
--   StartMenuRestNoKeepsMenu  a real Lv. 50 Battle Pyramid challenge: NO with A and B at Rest's
--                             question, B at the overwrite question after it, then Rest again and YES,
--                             which quits to the title; Continue resumes on the floor.
--
-- Each answer is checked 150 frames later: the field is up, the Start menu is open on the item that
-- asked, the player is held, the question is not asked again (the reopened menu did not read the key
-- that answered) and nothing was saved.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/StartMenuSaveNoKeepsMenu.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "StartMenuSaveNoKeepsMenu"
local F = require("lib").new(S, CASE)

local HUB_GROUP = 100
local FRONTIER, LOBBY, FLOOR = 26, 25, 26
local USM_ICO_SAVE, USM_ICO_REST, USM_ICO_OPTIONS = 7, 8, 9
local CONTEXT_RUNNING = 0
local SENTINEL = 0xBEEF
local ITEM_SKY_CHARM = 891
local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_HOENN_FEATHER_BADGE = 0x948 + 0xC
local SPECIES = { 1, 4, 7, 25, 152, 258 }

local Q_SAVE = "Would you like to save the game?"
local Q_OVERWRITE = "There is already a saved file. Is it okay to overwrite it?"
local Q_DIFFERENT = "Are you sure you want to save now and overwrite the other save file?"
local Q_REST = "Your BATTLE PYRAMID quest will be saved so that you may quit for now. Is that okay?"
local FLYING_REFUSAL = "Let's land somewhere safe before saving!"

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end

local CH = { [0x00] = " ", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xB4] = "'", [0xB8] = ",",
             [0xFE] = " ", [0xFA] = " ", [0xFB] = " " }
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
local function text()
  local t = {}
  for i = 0, 300 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    t[#t + 1] = CH[c] or "#"
  end
  return table.concat(t)
end
local function endsWith(s, tail) return s:sub(-#tail) == tail end

-- The graphical Start menu's live state (src/unbound_start_menu.c struct Usm_State).
local function usm()
  local p = F.r32(S.sUsmState)
  if F.r32(S.sUsmMemory) == 0 or p < 0x02000000 or p >= 0x02040000 then return nil end
  return p
end
local function usmSelected()
  local p = usm()
  if not p then return nil end
  return F.r8(p + 11 + F.r8(p + 10) + F.r8(p + 5))
end
local function usmCursor()
  local p = usm()
  if not p then return nil end
  return F.r8(p + 10) + F.r8(p + 5)
end
local function activeTasks()
  local n = 0
  for i = 0, S.Task.count - 1 do
    if F.r8(S.gTasks + i * S.Task.stride + S.Task.isActive) ~= 0 then n = n + 1 end
  end
  return n
end

-- A YES/NO box asked by the save dialog runs without a task: it is up once the question has printed,
-- the YES/NO window exists and sMenu drives it.
local function yesNoUp()
  local win = F.r8(S.sYesNoWindowId)
  return F.r32(S.sFirstTextPrinter) == 0
    and F.r8(S.gWindows + win * S.Window.stride + S.Window.bg) ~= 0xFF
    and F.r8(S.sMenu + S.Menu.windowId) == win and F.rs8(S.sMenu + S.Menu.maxCursorPos) == 1
end
-- These questions run past the two-line box and wait for a key at each prompt.
local PAGED = { [Q_DIFFERENT] = true, [Q_REST] = true }
-- Wait for the question ending in `q` to print and its box to come up, paging a long message with A.
-- The last question's window and sMenu stay behind, so the box counts only once the text has printed.
local function awaitQuestion(q)
  local printed = false
  for i = 1, 1200 do
    if F.r32(S.sFirstTextPrinter) ~= 0 and endsWith(text(), q) then printed = true end
    if printed and yesNoUp() then F.idle(20); return true end
    if PAGED[q] and F.r32(S.sFirstTextPrinter) ~= 0 and i % 40 == 20 then F.press("A", 2) end
    F.idle(1)
  end
  return false
end

local function openStart()
  for _ = 1, 4 do
    F.press("Start", 2); F.idle(60)
    if usm() then return true end
    for _ = 1, 4 do F.press("B", 2); F.idle(20) end
  end
  return false
end
local function pickIcon(icon)
  if not openStart() then return false end
  if not F.selectStartIcon(icon) then return false end
  F.idle(20)
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  return true
end

-- Answer the box: "no_a" moves to NO when needed and presses A, "a" presses A where the box starts,
-- "b" presses B, "yes" picks YES.
local function answer(how)
  if how == "b" or how == "a" then F.press(how == "b" and "B" or "A", 2); return end
  local want = how == "yes" and 0 or 1
  for _ = 1, 4 do
    if F.mcur() == want then break end
    F.press(want == 1 and "Down" or "Up", 2); F.idle(12)
  end
  F.press("A", 2)
end

-- After a NO: the menu is back on `icon`, on the field, with the player held, and nothing was saved.
local function menuBack(tag, icon, before)
  F.idle(150)
  F.shot(tag .. "_after_no")
  local sel = usmSelected()
  local x0, y0 = F.pos()
  F.L(string.format("  %s: menu=%s selected=%s cursor=%s field=%s lock=%d save=%04X text=%s", tag,
    tostring(usm() ~= nil), tostring(sel), tostring(usmCursor()), tostring(F.ow()), F.r8(S.sLockFieldControls),
    F.r16(S.gSaveAttemptStatus), text()))
  F.check(tag .. ": NO keeps the field up", F.ow(), string.format("cb2=%08X", F.cb2()))
  F.check(tag .. ": NO gives the Start menu back", usm() ~= nil)
  F.check(tag .. ": the reopened menu is on the item that asked", sel == icon, "selected=" .. tostring(sel))
  F.check(tag .. ": nothing was saved", F.r16(S.gSaveAttemptStatus) == SENTINEL and F.r32(S.gSaveCounter) == before,
    string.format("status=%04X counter=%d before=%d", F.r16(S.gSaveAttemptStatus), F.r32(S.gSaveCounter), before))
  F.check(tag .. ": the player is held under the menu", F.r8(S.sLockFieldControls) ~= 0, where())
end

local function closeMenu()
  for _ = 1, 12 do
    if not usm() and hasControl() then break end
    F.press("B", 2); F.idle(40)
  end
  return not usm() and hasControl()
end
-- A step away and back, ending on the same tile facing Down where the floor allows it, so a later A
-- press talks to nobody (the hub's attendants stand above the start tile).
local function stepBack()
  for _, pair in ipairs({ { "Up", "Down" }, { "Down", "Up" }, { "Left", "Right" }, { "Right", "Left" } }) do
    if F.step(pair[1]) then F.step(pair[2]); return true end
  end
  return false
end

-- One NO round: pick `icon`, wait for `questions` in turn (YES to all but the last), answer the last
-- with `how`, then check the menu came back.
local function noRound(tag, icon, questions, how)
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  local before = F.r32(S.gSaveCounter)
  if not F.check(tag .. ": the Start menu offers the item", pickIcon(icon)) then return false end
  for i, q in ipairs(questions) do
    local up = awaitQuestion(q)
    if i == #questions then F.shot(tag .. "_question") end
    if not F.check(tag .. ": asks \"" .. q .. "\"", up, text()) then closeMenu(); return false end
    if i < #questions then
      answer("yes")
    else
      if how == "a" then F.check(tag .. ": the box starts on NO", F.mcur() == 1, "cursor=" .. F.mcur()) end
      answer(how)
    end
  end
  menuBack(tag, icon, before)
  return true
end

-- After Save was picked: YES to every question until the save status says it is done, then the
-- menu closes. The caller writes SENTINEL to gSaveAttemptStatus first.
local function finishSave()
  for _ = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then break end
    if yesNoUp() and F.mcur() ~= 0 then F.press("Up", 2); F.idle(10) end
    if yesNoUp() then F.press("A", 2); F.idle(20) else F.idle(1) end
  end
  if F.r16(S.gSaveAttemptStatus) == SENTINEL then return "timeout" end
  F.idle(120)
  for _ = 1, 6 do if hasControl() then break end; F.press("B", 2); F.idle(20) end
  return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
end

-- The next Start after a menu that closed for good opens on the first icon.
local function opensOnFirstIcon(tag)
  local opened = openStart()
  local p = usm()
  local first = p and F.r8(p + 10) == 0 and F.r8(p + 5) == 0
  F.check(tag .. ": the next Start opens on the first icon", opened and first,
    p and string.format("offset=%d visible=%d", F.r8(p + 10), F.r8(p + 5)) or "no menu")
  closeMenu()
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
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function setFlag(id) local b = { 0x29 }; le16(b, id); b[#b + 1] = 0x02; runScript(b) end
local function addItem(id) local b = { 0x44 }; le16(b, id); le16(b, 1); b[#b + 1] = 0x02; runScript(b) end

local function giveMon(species)
  local h, t, o = species // 100, (species // 10) % 10, species % 10
  F.dbg(); F.sel(3); F.sel(1); F.idle(20)
  F.spin(h, t, o); F.idle(20); F.spin(0, 3, 0); F.idle(60); F.bOut(4)
end

local function softResetContinue(tag)
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
  F.idle(60)
  local booted = F.boot(nil, true)
  F.check(tag .. ": Continue reaches the field", booted)
  for i = 1, 600 do
    if hasControl() then break end
    if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return booted
end

-- A seeded mash of A and B from the moment Save is picked; afterwards the game must settle with B to a
-- free field with no task left behind, and any save it made must have succeeded.
local function mash(seed)
  local tag = "mash_" .. seed
  local tasks = activeTasks()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  if not F.check(tag .. ": the Start menu offers Save", pickIcon(USM_ICO_SAVE)) then return end
  local s = seed * 7919 + 17
  local function rnd(n) s = (s * 1103515245 + 12345) & 0x7FFFFFFF; return s % n end
  -- Only while the question or the menu is up: a free field ends the mash, so A talks to nobody.
  for _ = 1, 90 do
    if hasControl() and not usm() then break end
    local k = rnd(3) == 0 and "A" or "B"
    F.press(k, 1 + rnd(3))
    F.idle(rnd(24))
    if F.crashScreen() then break end
  end
  F.idle(60)
  local status = F.r16(S.gSaveAttemptStatus)
  F.L(string.format("  %s: after the mash menu=%s selected=%s field=%s lock=%d save=%04X", tag, tostring(usm() ~= nil),
    tostring(usmSelected()), tostring(F.ow()), F.r8(S.sLockFieldControls), status))
  F.check(tag .. ": no crash screen", not F.crashScreen())
  for _ = 1, 30 do
    if not usm() and hasControl() and not yesNoUp() then break end
    F.press("B", 2); F.idle(40)
  end
  F.check(tag .. ": B settles to a free field", not usm() and hasControl(), where())
  F.check(tag .. ": any save it made succeeded", status == SENTINEL or status == 1, string.format("%04X", status))
  F.check(tag .. ": no task is left behind", activeTasks() == tasks, activeTasks() .. " vs " .. tasks)
  F.check(tag .. ": the player walks", stepBack(), where())
end

local function newGameOverSave()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
  F.idle(60)
  for f = 1, 3000 do
    if F.taskLive(S.Task_HandleMainMenuInput) then break end
    if f % 40 < 2 then joypad.set({ Start = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  if not F.taskLive(S.Task_HandleMainMenuInput) then return false end
  F.idle(40)
  F.press("Down", 2); F.idle(30)
  F.shot("different_main_menu")
  return F.boot(HUB_GROUP)
end

local function hubCase()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); return end
  F.face("Down")
  F.shot("hub_field")
  -- For the sheet: the menu Start opens, with the cursor moved to Save.
  if openStart() and F.selectStartIcon(USM_ICO_SAVE) then F.idle(150); F.shot("fresh_on_save") end
  closeMenu()

  if noRound("save_no_a", USM_ICO_SAVE, { Q_SAVE }, "no_a") then
    F.check("save_no_a: B closes the menu", closeMenu(), where())
    F.shot("save_no_a_closed")
    F.check("save_no_a: the player walks", stepBack(), where())
  end

  if noRound("save_b", USM_ICO_SAVE, { Q_SAVE }, "b") then
    F.check("save_b: Options picked from the reopened menu", F.selectStartIcon(USM_ICO_OPTIONS))
    F.press("A", 2)
    local left = false
    for _ = 1, 300 do if not F.ow() then left = true; break end; F.idle(2) end
    F.idle(60)
    F.shot("save_b_options")
    F.press("B", 2)
    local back = false
    for _ = 1, 600 do if F.ow() and usm() then back = true; break end; F.idle(2) end
    F.idle(60)
    F.check("save_b: Options opens and B brings the Start menu back on Options", left and back and usmSelected() == USM_ICO_OPTIONS,
      string.format("left=%s back=%s selected=%s", tostring(left), tostring(back), tostring(usmSelected())))
    F.check("save_b: B closes the menu", closeMenu(), where())
  end

  if noRound("no_then_yes", USM_ICO_SAVE, { Q_SAVE }, "no_a") then
    F.w8(S.gStringVar4, 0xFF)
    F.press("A", 2)
    local asked = awaitQuestion(Q_SAVE)
    F.check("no_then_yes: A on the reopened Save asks again", asked, text())
    answer("yes")
    local saved = false
    for _ = 1, 1500 do if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then saved = true; break end; F.idle(1) end
    F.idle(120)
    for _ = 1, 6 do if hasControl() then break end; F.press("B", 2); F.idle(20) end
    F.shot("no_then_yes_saved")
    F.check("no_then_yes: YES saves", saved and F.r16(S.gSaveAttemptStatus) == 1, string.format("%04X", F.r16(S.gSaveAttemptStatus)))
    F.check("no_then_yes: a completed save closes the menu", not usm() and hasControl(), where())
    opensOnFirstIcon("no_then_yes")
  end

  if noRound("overwrite_no_a", USM_ICO_SAVE, { Q_SAVE, Q_OVERWRITE }, "no_a") then closeMenu() end
  if noRound("overwrite_b", USM_ICO_SAVE, { Q_SAVE, Q_OVERWRITE }, "b") then closeMenu() end

  for seed = 1, 6 do mash(seed) end

  -- The different-file warning: soft reset, NEW GAME over the saved file, and Save in the new game.
  F.check("different: NEW GAME started over the saved file", newGameOverSave() and F.r8(S.gDifferentSaveFile) == 1,
    "latch=" .. F.r8(S.gDifferentSaveFile))
  F.face("Down")
  if noRound("different_a", USM_ICO_SAVE, { Q_SAVE, Q_DIFFERENT }, "a") then closeMenu() end
  if noRound("different_b", USM_ICO_SAVE, { Q_SAVE, Q_DIFFERENT }, "b") then closeMenu() end
  F.check("no crash screen", not F.crashScreen())
end

local REGION_MAPS = {
  { "hoenn_out", { 0, 0, 0 }, { 0, 1, 0 }, { 0, 0, 2 }, 0, 10, 3 },
  { "hoenn_in", { 0, 0, 2 }, { 0, 0, 2 }, { 0, 0, 0 }, 2, 2, 3 },
  { "kanto_out", { 0, 3, 7 }, { 0, 0, 0 }, { 0, 0, 0 }, 37, 0, 1 },
  { "kanto_in", { 0, 3, 9 }, { 0, 0, 4 }, { 0, 0, 0 }, 39, 4, 1 },
  { "johto_out", { 0, 7, 5 }, { 0, 0, 1 }, { 0, 0, 0 }, 75, 1, 2 },
  { "johto_in", { 0, 7, 7 }, { 0, 0, 0 }, { 0, 0, 0 }, 77, 0, 2 },
}

local function setRegion(r)
  F.w32(S.gCurrentRegion, r)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, r)
end

-- Start while Pallet Town's sign is up (a sign read by walking into it) opens the graphical menu, as
-- Start in the field does (#1246). The classic menu, opened as the link rooms open it, takes Save's
-- NO back to itself on SAVE (pokeemerald start_menu.c SaveCallback, SAVE_CANCELED).
local function classicSaveNo()
  local tag = "classic"
  F.check(tag .. ": walked below the town sign", F.route({ { 6, 10 }, { 10, 10 }, { 10, 12 }, { 9, 12 } }, "sign"), where())
  local sign = false
  for _ = 1, 3 do
    F.press("Up", 6)
    for _ = 1, 90 do if F.r8(S.gMsgBoxIsCancelable) ~= 0 then sign = true; break end; F.idle(1) end
    if sign then break end
  end
  F.idle(40)
  F.press("Start", 2)
  local graphical = false
  for _ = 1, 240 do if usm() then graphical = true; break end; F.idle(1) end
  F.idle(40)
  F.shot(tag .. "_sign_start")
  F.check(tag .. ": Start over the sign opens the graphical Start menu, as in the field", sign and graphical,
    string.format("sign=%s graphical=%s", tostring(sign), tostring(graphical)))
  for _ = 1, 8 do if hasControl() and not usm() then break end; F.press("B", 2); F.idle(30) end
  F.w8(S.sNumStartMenuActions, 0)
  F.check(tag .. ": the classic menu opens as in a link room", F.openClassicStartMenu(), where())
  local n = 0
  for _ = 1, 240 do n = F.r8(S.sNumStartMenuActions); if n > 0 then break end; F.idle(1) end
  F.idle(40)
  local saveAt
  for i = 0, n - 1 do
    if F.r32(S.sStartMenuItems + F.r8(S.sCurrentStartMenuActions + i) * 8) == S.gText_MenuSave then saveAt = i end
  end
  if not F.check(tag .. ": the classic menu lists SAVE", saveAt ~= nil,
    string.format("rows=%d save=%s", n, tostring(saveAt))) then closeMenu(); return end
  for _ = 1, 12 do if F.r8(S.sStartMenuCursorPos) == saveAt then break end; F.press("Down", 2); F.idle(12) end
  F.w8(S.gStringVar4, 0xFF)
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("A", 2)
  local up = awaitQuestion(Q_SAVE)
  F.shot(tag .. "_question")
  F.check(tag .. ": SAVE asks \"" .. Q_SAVE .. "\"", up, text())
  answer("no_a")
  F.idle(90)
  F.shot(tag .. "_after_no")
  local rows, cur = F.r8(S.sNumStartMenuActions), F.r8(S.sStartMenuCursorPos)
  F.check(tag .. ": NO goes back to the classic menu on SAVE, as pokeemerald does",
    rows == n and cur == saveAt and not usm() and F.r16(S.gSaveAttemptStatus) == SENTINEL,
    string.format("rows=%d cursor=%d save=%s usm=%s", rows, cur, tostring(saveAt), tostring(usm() ~= nil)))
  for _ = 1, 8 do if hasControl() then break end; F.press("B", 2); F.idle(30) end
  F.check(tag .. ": B closes the classic menu", hasControl(), where())
end

-- On the Sky Charm the save is refused; the refusal closes the menu, as it did before #1232.
local function flyingRefusal()
  local tag = "flying"
  F.press("Select", 2); F.idle(150)
  for _ = 1, 10 do if hasControl() then break end; F.press("B", 2); F.idle(40) end
  if not F.check(tag .. ": took off on the Sky Charm", F.r8(S.sFlightActive) ~= 0, where()) then return end
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  if not F.check(tag .. ": the Start menu offers Save", pickIcon(USM_ICO_SAVE)) then return end
  local said = false
  for _ = 1, 400 do if text() == FLYING_REFUSAL and F.r32(S.sFirstTextPrinter) == 0 then said = true; break end; F.idle(1) end
  F.idle(20)
  F.shot(tag .. "_refused")
  F.check(tag .. ": Save is refused in the air", said, text())
  F.press("A", 2); F.idle(150)
  F.shot(tag .. "_after")
  F.check(tag .. ": the refusal closes the menu and frees the field", not usm() and hasControl() and F.r8(S.sFlightActive) ~= 0,
    string.format("menu=%s control=%s", tostring(usm() ~= nil), tostring(hasControl())))
  F.check(tag .. ": nothing was saved", F.r16(S.gSaveAttemptStatus) == SENTINEL)
  opensOnFirstIcon(tag)
  F.press("Select", 2); F.idle(150)
  for _ = 1, 10 do if hasControl() then break end; F.press("B", 2); F.idle(40) end
  F.check(tag .. ": landed again", F.r8(S.sFlightActive) == 0, where())
end

local function regionsCase()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); return end
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.check("first save in the hub", pickIcon(USM_ICO_SAVE) and finishSave() == "done")
  for _, m in ipairs(REGION_MAPS) do
    local tag = m[1]
    if not F.warpTo(m[2][1], m[2][2], m[2][3], m[3][1], m[3][2], m[3][3], m[4][1], m[4][2], m[4][3], m[5], m[6], tag) then
      F.check(tag .. ": warped", false)
    else
      setRegion(m[7])
      for i = 1, 600 do if hasControl() then break end; if i % 30 == 0 then F.press("B", 2) else F.idle(1) end end
      F.idle(30)
      F.L(string.format("  %s: at %s", tag, where()))
      if tag == "kanto_out" then classicSaveNo() end
      if tag == "hoenn_out" then
        setFlag(FLAG_SYS_POKEMON_GET); setFlag(FLAG_HOENN_FEATHER_BADGE); addItem(ITEM_SKY_CHARM)
        F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_SKY_CHARM)
        flyingRefusal()
      end
      if noRound(tag .. "_b", USM_ICO_SAVE, { Q_SAVE }, "b") then
        F.idle(20)
        local x, y = F.pos()
        local g, n = F.grp(), F.mapn()
        F.w16(S.gSaveAttemptStatus, SENTINEL)
        F.w8(S.gStringVar4, 0xFF)
        F.press("A", 2)
        local done = finishSave()
        F.shot(tag .. "_saved")
        F.check(tag .. ": Save again from the reopened menu saves, then the menu closes",
          done == "done" and not usm() and hasControl(), done .. " " .. where())
        if softResetContinue(tag) then
          local x1, y1 = F.pos()
          F.check(tag .. ": Continue is on the saved tile", F.grp() == g and F.mapn() == n and x1 == x and y1 == y,
            string.format("%s want %d/%d (%d,%d)", where(), g, n, x, y))
          F.check(tag .. ": control returns", hasControl(), where())
          F.check(tag .. ": the Start menu opens and closes", openStart() and closeMenu(), where())
        end
      end
    end
  end
  F.check("no crash screen", not F.crashScreen())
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
        if F.mcur() == want then F.press("A", 2); F.idle(40); return true end
        F.press(F.mcur() > want and "Up" or "Down", 2); F.idle(12)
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
local function choose(n)
  for _ = 1, 300 do
    if inPartyMenu() then break end
    F.press("A", 2); F.idle(20)
  end
  if not inPartyMenu() then return false end
  F.idle(60)
  for i = 1, n do
    F.press("A", 2); F.idle(30)
    F.press("A", 2); F.idle(40)
    if i < n then F.press("Down", 2); F.idle(20) end
  end
  F.press("Start", 2); F.idle(40)
  for _ = 1, 8 do
    if not inPartyMenu() then break end
    F.press("A", 2); F.idle(60)
  end
  return not inPartyMenu()
end
local function onFloor() return F.grp() == FRONTIER and F.mapn() == FLOOR end

local function pyramidCase()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); return end
  for _, sp in ipairs(SPECIES) do giveMon(sp) end
  F.check("six Pokemon in the party", F.r8(S.gPartiesCount) == 6, "n=" .. F.r8(S.gPartiesCount))
  if not F.warpTo(0, 2, 6, 0, 2, 5, 0, 0, 0, FRONTIER, LOBBY, "pyramid lobby") then
    F.check("warped to the Pyramid lobby", false); return
  end
  if not F.ensureFree() then F.dismiss(10) end
  F.check("walked to the Pyramid attendant", F.route({ { 7, 14 }, { 7, 13 } }, "attendant"), where())
  F.face("Up")
  F.press("A", 2); F.idle(40)
  local took = menu(0, "take_challenge") and menu(0, "level_50")
  F.check("took the Lv. 50 Pyramid challenge", took)
  local chose = took and choose(3)
  F.check("chose three Pokemon", chose)
  F.check("agreed to save before the challenge", chose and menu(0, "save_before"))
  local arrived = false
  for i = 1, 8000 do
    if onFloor() and i % 60 == 0 and hasControl() then F.idle(60); arrived = true; break end
    if i % 40 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  F.check("reached the first Pyramid floor in control", arrived, where())
  if not arrived then return end

  for _, r in ipairs({ { "rest_no_a", { Q_REST }, "no_a" }, { "rest_b", { Q_REST }, "b" },
                       { "rest_overwrite_b", { Q_REST, Q_OVERWRITE }, "b" } }) do
    local tag = r[1]
    if noRound(tag, USM_ICO_REST, r[2], r[3]) then
      F.check(tag .. ": B closes the menu and the challenge goes on",
        closeMenu() and onFloor() and F.r8(S.gPartiesCount) == 3, where() .. " party=" .. F.r8(S.gPartiesCount))
    end
  end

  -- NO, then Rest again from the reopened menu and YES: the challenge pauses and the game quits to the
  -- title, as before.
  if noRound("rest_no_then_yes", USM_ICO_REST, { Q_REST }, "no_a") then
    local x, y = F.pos()
    F.w8(S.gStringVar4, 0xFF)
    F.press("A", 2)
    F.check("rest_no_then_yes: A on the reopened Rest asks again", awaitQuestion(Q_REST), text())
    answer("yes")
    -- YES, then YES at the overwrite question, then the save and the quit.
    local left = false
    for i = 1, 4000 do
      if not F.ow() then left = true; break end
      if i % 30 == 1 and yesNoUp() then F.press("A", 2) else F.idle(1) end
    end
    F.check("rest_no_then_yes: YES quits to the title", left, string.format("cb2=%08X", F.cb2()))
    F.idle(120)
    local booted = F.boot(nil, true)
    for i = 1, 600 do if hasControl() then break end; if i % 30 == 0 then F.press("B", 2) else F.idle(1) end end
    local x1, y1 = F.pos()
    F.check("rest_no_then_yes: Continue resumes on the floor with three Pokemon",
      booted and onFloor() and x1 == x and y1 == y and F.r8(S.gPartiesCount) == 3, where() .. " party=" .. F.r8(S.gPartiesCount))
  end
  F.check("no crash screen", not F.crashScreen())
end

F.run(function()
  if CASE == "StartMenuSaveNoRegions" then regionsCase()
  elseif CASE == "StartMenuRestNoKeepsMenu" then pyramidCase()
  else hubCase() end
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)
