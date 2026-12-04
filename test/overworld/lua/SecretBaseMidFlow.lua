-- Leaving the secret base decoration flow at every prompt, with real input in the Route 118 red
-- cave base. B at the PC's top menu, at PACK UP's question, at the DECORATION actions, at the
-- DECORATE categories and items lists; B while placing ("Cancel decorating?" NO, then YES); NO at
-- "Place it here?"; the cursor on the exit mat with a SMALL DESK and with a 3x3 SURF MAT held over
-- it; a placement for real; B while putting away ("Stop putting away?" NO, then YES) and NO at
-- "Return this decoration to the PC?"; B through TOSS. Each exit must give control back on the
-- field with nothing placed, lost or doubled. Then the player walks out over the exit mat and back
-- in, saves, soft resets and continues, and the desk must still stand. A seeded mash of every
-- button through the PC flow must end with control and every placed decoration owned. Brendan
-- plays it, then May (gender switched, saved and continued) plays the menu exits again.
--
-- Setup is the debug party, Secret Power by setmonmove, decorations by adddecoration and debug
-- warps; every talk, menu choice, cursor move, YES/NO, walk, save and reset is real input.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/SecretBaseMidFlow.lua <rom> [--env PW_SBM_SEED=<n>]

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "SecretBaseMidFlow"
local F = require("lib").new(S, CASE)

local HUB = 100
local REGION_HOENN = 3
local MOVE_SECRET_POWER = 290
local DECOR_SMALL_DESK, DECOR_RED_PLANT, DECOR_SURF_MAT, DECOR_PICHU_DOLL = 1, 19, 59, 76
local CAT_DESK, CAT_MAT = 0, 4
local SECRET_BASE_GROUP = 25
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local FLAG_SYS_POKEMON_GET = 0x948
local SB_SECRET_BASES, SB_DECOR, SB_DECOR_POS = 7836, 18, 34    -- offsetof probe, calibrated on flags/berryTrees
local MAP_OFFSET = 7
local SEED = tonumber(os.getenv("PW_SBM_SEED") or "15") or 15

local RED = { group = 0, map = 33, ex = 47, ey = 14, base = 0, px = 1, py = 3, found = "DISCOVERED A SMALL CAVERN" }
local EXIT_X, EXIT_Y = 5, 7
local DESK_X, DESK_Y = 3, 5

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function scriptDone() return F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(2); if scriptDone() then break end end
  F.idle(4)
end

local function warpToCoords(grp, map, x, y, tag)
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(grp)); F.spin(d(map))
    F.press("A", 2)
    for _ = 1, 400 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, x)
      F.w16(S.sWarpDestination + 6, y)
      F.idle(1)
      local px, py = F.pos()
      if F.ow() and F.grp() == grp and F.mapn() == map and px == x and py == y then
        F.idle(120)
        return true
      end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end

local function metatileAt(x, y)
  local L = S.gBackupMapLayout
  local w = F.r32(L + S.BackupMapLayout.width)
  return F.r16(F.r32(L + S.BackupMapLayout.map) + 2 * ((x + MAP_OFFSET) + (y + MAP_OFFSET) * w)) & 0x3FF
end
local function layoutMetatileAt(x, y)
  local layout = F.r32(S.gMapHeader)
  local w = F.r32(layout)
  return F.r16(F.r32(layout + 12) + 2 * (x + y * w)) & 0x3FF
end

-- gStringVar4 as uppercase ASCII; Gen 3 A = 0xBB, a = 0xD5.
local function message()
  local s = {}
  for i = 0, 300 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    if c >= 0xBB and c <= 0xD4 then s[#s + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then s[#s + 1] = string.char(65 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then s[#s + 1] = string.char(48 + c - 0xA1)
    else s[#s + 1] = " " end
  end
  return (table.concat(s):gsub("%s+", " "))
end
local function clearMessage() F.w8(S.gStringVar4, 0xFF) end

local function taskAddr(fn)
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (fn & ~1) then return a end
  end
  return nil
end
local function taskUp(fn) return taskAddr(fn) ~= nil end
local function pcMenuUp() return taskUp(S.Task_HandleMultichoiceInput) end
local function yesNoUp() return taskUp(S.Task_HandleYesNoInput) or taskUp(S.Task_CallYesOrNoCallback) end
local function actionsUp() return taskUp(S.HandleDecorationActionsMenuInput) end
local function catsUp() return taskUp(S.HandleDecorationCategoriesMenuInput) end
local function itemsUp() return taskUp(S.HandleDecorationItemsMenuInput) end
local function selectingUp() return taskUp(S.Task_SelectLocation) end
local function cursor()
  local a = taskAddr(S.Task_SelectLocation)
  if not a then return nil, nil end
  return F.rs16(a + S.Task.data) - MAP_OFFSET, F.rs16(a + S.Task.data + 2) - MAP_OFFSET
end

local function waitFor(pred, budget)
  for _ = 1, budget or 400 do
    if pred() then F.idle(8); return true end
    F.idle(1)
  end
  return pred()
end

local function decorCount(category)
  local inv = S.gDecorationInventories + category * 8
  local items, size = F.r32(inv), F.r8(inv + 4)
  local n = 0
  for i = 0, size - 1 do if F.r8(items + i) ~= 0 then n = n + 1 end end
  return n
end
local function owned(id)
  local n = 0
  for c = 0, 7 do
    local inv = S.gDecorationInventories + c * 8
    local items, size = F.r32(inv), F.r8(inv + 4)
    for i = 0, size - 1 do if F.r8(items + i) == id then n = n + 1 end end
  end
  return n
end
local function baseDecor()
  local b = F.sb1() + SB_SECRET_BASES
  local t = {}
  for i = 0, 15 do
    local id = F.r8(b + SB_DECOR + i)
    if id ~= 0 then t[#t + 1] = { id = id, x = F.r8(b + SB_DECOR_POS + i) >> 4, y = F.r8(b + SB_DECOR_POS + i) & 15 } end
  end
  return t
end
local function decorStr()
  local o = {}
  for _, e in ipairs(baseDecor()) do o[#o + 1] = string.format("%d@%d,%d", e.id, e.x, e.y) end
  return #o == 0 and "none" or table.concat(o, " ")
end
-- Every placed decoration is owned, and no id is placed more times than it is owned.
local function placedOwned()
  local n = {}
  for _, e in ipairs(baseDecor()) do n[e.id] = (n[e.id] or 0) + 1 end
  for id, k in pairs(n) do if owned(id) < k then return false, string.format("id %d placed %d owned %d", id, k, owned(id)) end end
  return true, decorStr()
end

local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end

local function softReset()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
end

local function awaitControl(budget)
  for i = 1, budget or 600 do
    if hasControl() and scriptDone() then F.idle(10); if hasControl() then return true end end
    if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end

-- Talk, answer YES to every prompt, and read each message until the script lets go.
local function talkYes(tag)
  F.press("A", 2); F.idle(30)
  local seen = {}
  for _ = 1, 500 do
    if F.reportCrash(tag) then break end
    local m = message()
    if seen[#seen] ~= m then seen[#seen + 1] = m end
    if taskUp(S.Task_HandleYesNoInput) or taskUp(S.Task_HandleMultichoiceInput) then
      F.idle(16)
      for _ = 1, 4 do if F.mcur() == 0 then break end; F.press("Up", 2); F.idle(10) end
      F.press("A", 2); F.idle(30)
    elseif hasControl() and scriptDone() then
      F.idle(20); if hasControl() then break end
    else
      F.press("A", 2); F.idle(14)
    end
  end
  return table.concat(seen, " | ")
end

-- Each step returns false (and shoots) when the screen it waits for never comes.
local function expect(tag, what, pred, budget)
  local ok = waitFor(pred, budget)
  if not ok then F.shot(tag .. "_no_" .. what); F.L("  " .. tag .. ": no " .. what .. " at " .. where()) end
  return ok
end

local function openPc(tag)
  F.face("Up")
  F.w8(S.sMenu + 2, 0); F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
  F.press("A", 2); F.idle(20)
  for _ = 1, 40 do
    if pcMenuUp() then F.idle(20); return true end
    F.press("A", 2); F.idle(30)
  end
  F.shot(tag .. "_nopc")
  return false
end
local function down(n) for _ = 1, n do F.press("Down", 2); F.idle(14) end end
local function pcToActions(tag)
  if not openPc(tag) then return false end
  F.press("A", 2)
  return expect(tag, "actions", actionsUp)
end
local function actionsTo(tag, row, pred, what)
  down(row); F.press("A", 2)
  return expect(tag, what, pred)
end
-- B back out of every decoration screen to the field; true when control returns.
local function backOut(tag)
  for _ = 1, 12 do
    if hasControl() and scriptDone() and not pcMenuUp() then break end
    F.press("B", 2); F.idle(40)
  end
  return awaitControl(400)
end

-- Move the placing / putting-away cursor to (x, y); true when it lands there.
local function moveCursor(x, y)
  for _ = 1, 40 do
    local cx, cy = cursor()
    if not cx then return false end
    if cx == x and cy == y then F.idle(10); return true end
    local k = (cx < x and "Right") or (cx > x and "Left") or (cy < y and "Down") or "Up"
    F.press(k, 2); F.idle(22)
  end
  local cx, cy = cursor()
  return cx == x and cy == y
end

-- DECORATE > category > first item, at the placing cursor.
local function startPlacing(tag, cat)
  if not pcToActions(tag) then return false end
  if not actionsTo(tag, 0, catsUp, "categories") then return false end
  down(cat); F.press("A", 2)
  if not expect(tag, "items", itemsUp) then return false end
  F.press("A", 2)
  return expect(tag, "cursor", selectingUp, 600)
end
-- Press A (or B) and wait for a message; returns it.
local function pressFor(btn, tag, pred)
  clearMessage()
  F.press(btn, 2)
  local ok = expect(tag, "prompt", pred or yesNoUp, 400)
  F.idle(10)
  return ok, message()
end

-- Dismiss a refusal ("It can't be placed here.") once its text is done: A only while the cursor
-- is not back, so no press can reach the cursor as a placement.
local function stillPlacing(tag)
  for _ = 1, 12 do
    if waitFor(selectingUp, 30) then return true end
    F.press("A", 2)
  end
  return expect(tag, "cursor_again", selectingUp, 60)
end

-- Walk to (tx, ty) by a breadth-first path over the live map grid's collision bits, so placed
-- decorations are walked around.
local function blocked(x, y)
  local L = S.gBackupMapLayout
  local w = F.r32(L + S.BackupMapLayout.width)
  return (F.r16(F.r32(L + S.BackupMapLayout.map) + 2 * ((x + MAP_OFFSET) + (y + MAP_OFFSET) * w)) & 0xC00) ~= 0
end
local function goTo(tx, ty, tag)
  local sx, sy = F.pos()
  local prev, q, seen = {}, { { sx, sy } }, { [sx * 64 + sy] = true }
  local i = 1
  while q[i] do
    local x, y = q[i][1], q[i][2]; i = i + 1
    if x == tx and y == ty then break end
    for _, dxy in ipairs({ { 1, 0, "Right" }, { -1, 0, "Left" }, { 0, 1, "Down" }, { 0, -1, "Up" } }) do
      local nx, ny = x + dxy[1], y + dxy[2]
      local k = nx * 64 + ny
      if nx >= 0 and ny >= 0 and nx < 11 and ny < 9 and not seen[k] and not blocked(nx, ny) then
        seen[k] = true; prev[k] = { x, y, dxy[3] }; q[#q + 1] = { nx, ny }
      end
    end
  end
  local path, k = {}, tx * 64 + ty
  while prev[k] do path[#path + 1] = prev[k][3]; k = prev[k][1] * 64 + prev[k][2] end
  for j = #path, 1, -1 do
    if not F.step(path[j]) then F.L("  " .. tag .. ": blocked " .. path[j] .. " at " .. where()); break end
  end
  local x, y = F.pos()
  return x == tx and y == ty
end
local function toPc(tag) return goTo(RED.px, RED.py, tag) end

local function walkable(tag)
  return F.step("Down") and F.step("Up")
end

local function flow(tag, full)
  local deskLayout = layoutMetatileAt(DESK_X, DESK_Y)
  local start = decorStr()
  local function same(step) return F.check(tag .. ": " .. step .. ": nothing placed or lost", decorStr() == start and owned(DECOR_SMALL_DESK) == 1, decorStr()) end

  -- 1. B at the PC's top menu.
  F.check(tag .. ": the base PC opens", openPc(tag .. "_pc"))
  F.shot(tag .. "_pc_menu")
  F.press("B", 2)
  F.check(tag .. ": B at the PC menu gives control back", awaitControl(400) and walkable(tag), where())

  -- 2. PACK UP, then B at its question.
  if openPc(tag .. "_pack") then
    down(1)
    clearMessage()
    F.press("A", 2); F.idle(30)
    -- B pages through the question and answers NO at its YES/NO.
    local asked = false
    for _ = 1, 30 do
      if yesNoUp() and not asked then asked = message(); F.shot(tag .. "_pack_question") end
      if pcMenuUp() and not yesNoUp() then break end
      F.press("B", 2); F.idle(30)
    end
    local m = asked or "no YES/NO"
    F.check(tag .. ": PACK UP asks about the decorations", asked and m:find("YOUR PC") ~= nil, m)
    F.check(tag .. ": B at PACK UP returns to the PC menu", expect(tag .. "_pack", "pcmenu", pcMenuUp), where())
    F.check(tag .. ": the base is still the player's", F.r16(F.sb1() + SB_SECRET_BASES) ~= 0)
  end
  F.check(tag .. ": control after PACK UP's B", backOut(tag .. "_pack") and walkable(tag), where())
  same("pack up")

  -- 3. B at the DECORATION actions, 4. at the categories, 5. at the items list.
  if pcToActions(tag .. "_act") then
    F.shot(tag .. "_actions")
    F.press("B", 2)
    F.check(tag .. ": B at the actions returns to the PC menu", expect(tag .. "_act", "pcmenu", pcMenuUp), where())
  end
  F.check(tag .. ": control after the actions' B", backOut(tag .. "_act"), where())
  if pcToActions(tag .. "_cat") and actionsTo(tag .. "_cat", 0, catsUp, "categories") then
    F.shot(tag .. "_categories")
    F.press("B", 2)
    F.check(tag .. ": B at the categories returns to the actions", expect(tag .. "_cat", "actions", actionsUp), where())
  end
  F.check(tag .. ": control after the categories' B", backOut(tag .. "_cat"), where())
  if pcToActions(tag .. "_items") and actionsTo(tag .. "_items", 0, catsUp, "categories") then
    F.press("A", 2)
    if expect(tag .. "_items", "items", itemsUp) then
      F.shot(tag .. "_items")
      F.press("B", 2)
      F.check(tag .. ": B at the items list returns to the categories", expect(tag .. "_items", "categories", catsUp), where())
    end
  end
  F.check(tag .. ": control after the items' B", backOut(tag .. "_items") and walkable(tag), where())
  same("menu exits")

  if not full then return end

  -- 6. B while placing: NO keeps placing, YES returns to the items list.
  if startPlacing(tag .. "_cancel", CAT_DESK) then
    F.shot(tag .. "_placing")
    local ok, m = pressFor("B", tag .. "_cancel")
    F.check(tag .. ": B while placing asks to cancel", ok and m:find("CANCEL DECORATING") ~= nil, m)
    F.press("B", 2)
    F.check(tag .. ": NO to cancelling keeps the cursor", stillPlacing(tag .. "_cancel"), where())
    ok = pressFor("B", tag .. "_cancel2")
    F.press("A", 2)
    F.check(tag .. ": YES to cancelling returns to the items list", expect(tag .. "_cancel", "items", itemsUp, 900), where())
    F.shot(tag .. "_cancel_items")
  end
  F.check(tag .. ": control after cancelling", backOut(tag .. "_cancel") and walkable(tag), where())
  same("cancel decorating")

  -- 7. The exit mat: a SMALL DESK on it, then a 3x3 SURF MAT over it.
  if startPlacing(tag .. "_exit", CAT_DESK) then
    F.check(tag .. ": cursor onto the exit mat", moveCursor(EXIT_X, EXIT_Y), string.format("%s,%s", cursor()))
    F.shot(tag .. "_exit_desk")
    local ok, m = pressFor("A", tag .. "_exit", function() return message():find("PLACED") ~= nil end)
    F.check(tag .. ": a desk on the exit mat cannot be placed", ok and m:find("CAN T BE PLACED HERE") ~= nil, m)
    F.check(tag .. ": the cursor comes back after the refusal", stillPlacing(tag .. "_exit"), where())
    pressFor("B", tag .. "_exit_b"); F.press("A", 2)
    expect(tag .. "_exit", "items", itemsUp, 900)
  end
  backOut(tag .. "_exit")
  if startPlacing(tag .. "_mat", CAT_MAT) then
    F.check(tag .. ": cursor with the SURF MAT over the exit", moveCursor(EXIT_X - 1, EXIT_Y), string.format("%s,%s", cursor()))
    F.shot(tag .. "_exit_mat")
    local ok, m = pressFor("A", tag .. "_mat", function() return message():find("PLACE") ~= nil end)
    F.check(tag .. ": a mat over the exit cannot be placed", ok and m:find("CAN T BE PLACED HERE") ~= nil, m)
    stillPlacing(tag .. "_mat")
    pressFor("B", tag .. "_mat_b"); F.press("A", 2)
    expect(tag .. "_mat", "items", itemsUp, 900)
  end
  F.check(tag .. ": control after the exit-mat refusals", backOut(tag .. "_mat") and walkable(tag), where())
  F.check(tag .. ": the exit mat is the layout's", metatileAt(EXIT_X, EXIT_Y) == layoutMetatileAt(EXIT_X, EXIT_Y),
    string.format("0x%03X", metatileAt(EXIT_X, EXIT_Y)))
  same("exit mat")

  -- 8. NO at "Place it here?".
  if startPlacing(tag .. "_no", CAT_DESK) then
    moveCursor(DESK_X, DESK_Y)
    local ok, m = pressFor("A", tag .. "_no")
    F.check(tag .. ": the desk asks to be placed", ok and m:find("PLACE IT HERE") ~= nil, m)
    F.shot(tag .. "_place_prompt")
    F.press("B", 2)
    F.check(tag .. ": NO keeps the cursor", stillPlacing(tag .. "_no"), where())
    pressFor("B", tag .. "_no_b"); F.press("A", 2)
    expect(tag .. "_no", "items", itemsUp, 900)
  end
  F.check(tag .. ": control after NO", backOut(tag .. "_no") and walkable(tag), where())
  F.check(tag .. ": NO placed nothing", metatileAt(DESK_X, DESK_Y) == deskLayout, string.format("0x%03X", metatileAt(DESK_X, DESK_Y)))
  same("place no")

  -- 9. Place it for real.
  if startPlacing(tag .. "_yes", CAT_DESK) then
    moveCursor(DESK_X, DESK_Y)
    pressFor("A", tag .. "_yes")
    F.press("A", 2)
    F.check(tag .. ": YES returns to the items list", expect(tag .. "_yes", "items", itemsUp, 900), where())
    F.shot(tag .. "_placed_items")
  end
  F.check(tag .. ": control after placing", backOut(tag .. "_yes") and walkable(tag), where())
  local desk = metatileAt(DESK_X, DESK_Y)
  F.check(tag .. ": the desk is drawn", desk ~= deskLayout, string.format("0x%03X", desk))
  F.check(tag .. ": the base records one desk where it stands", decorStr() == string.format("%d@%d,%d", DECOR_SMALL_DESK, DESK_X, DESK_Y), decorStr())
  local placed = decorStr()

  -- 10. PUT AWAY: B (NO), NO at "Return this decoration?", B (YES).
  if pcToActions(tag .. "_pa") and actionsTo(tag .. "_pa", 1, selectingUp, "putaway_cursor") then
    F.shot(tag .. "_putaway")
    local ok, m = pressFor("B", tag .. "_pa")
    F.check(tag .. ": B while putting away asks to stop", ok and m:find("STOP PUTTING AWAY") ~= nil, m)
    F.press("B", 2)
    F.check(tag .. ": NO keeps the put-away cursor", stillPlacing(tag .. "_pa"), where())
    moveCursor(DESK_X, DESK_Y)
    ok, m = pressFor("A", tag .. "_pa_desk")
    F.check(tag .. ": the desk asks to go back", ok and m:find("RETURN THIS DECORATION") ~= nil, m)
    F.press("B", 2)
    F.check(tag .. ": NO keeps the put-away cursor on the desk", stillPlacing(tag .. "_pa_desk"), where())
    -- The PC square stops it too ("Stop putting away?").
    moveCursor(RED.px, RED.py - 1)
    ok, m = pressFor("A", tag .. "_pa_pc")
    F.check(tag .. ": A on the PC asks to stop", ok and m:find("STOP PUTTING AWAY") ~= nil, m)
    F.press("A", 2)
    F.check(tag .. ": YES returns to the actions", expect(tag .. "_pa", "actions", actionsUp, 900), where())
  end
  F.check(tag .. ": control after putting away nothing", backOut(tag .. "_pa") and walkable(tag), where())
  F.check(tag .. ": the desk still stands", decorStr() == placed and metatileAt(DESK_X, DESK_Y) == desk, decorStr())

  -- 11. TOSS: B at its items list and its categories.
  if pcToActions(tag .. "_toss") and actionsTo(tag .. "_toss", 2, catsUp, "categories") then
    F.press("A", 2)
    if expect(tag .. "_toss", "items", itemsUp) then
      F.shot(tag .. "_toss_items")
      F.press("B", 2)
      F.check(tag .. ": B at TOSS's items returns to the categories", expect(tag .. "_toss", "categories", catsUp), where())
    end
  end
  F.check(tag .. ": control after TOSS's B", backOut(tag .. "_toss"), where())
  F.check(tag .. ": TOSS's B kept the desk", owned(DECOR_SMALL_DESK) == 1 and decorStr() == placed, decorStr())
  -- TOSS > MAT > SURF MAT, then NO at "will be discarded".
  if pcToActions(tag .. "_tossno") and actionsTo(tag .. "_tossno", 2, catsUp, "categories") then
    down(CAT_MAT); F.press("A", 2)
    if expect(tag .. "_tossno", "items", itemsUp) then
      local ok, m = pressFor("A", tag .. "_tossno")
      F.shot(tag .. "_toss_question")
      F.check(tag .. ": TOSS asks before discarding the mat", ok and m:find("SURF MAT WILL BE DISCARDED") ~= nil, m)
      F.press("B", 2)
      F.check(tag .. ": NO returns to TOSS's items", expect(tag .. "_tossno", "items", itemsUp, 600), where())
    end
  end
  F.check(tag .. ": control after NO to discarding", backOut(tag .. "_tossno"), where())
  F.check(tag .. ": NO kept the mat", owned(DECOR_SURF_MAT) == 1, "mats=" .. owned(DECOR_SURF_MAT))

  -- 12. Walk out over the exit mat and back in.
  goTo(EXIT_X, EXIT_Y - 1, tag .. "_to_exit")
  F.step("Down")
  F.idle(20)
  -- The exit mat is a south arrow warp: Down again on it.
  for _ = 1, 300 do
    if hasControl() and F.grp() ~= SECRET_BASE_GROUP then break end
    if F.grp() == SECRET_BASE_GROUP and hasControl() then joypad.set({ Down = true }); emu.frameadvance() else F.idle(2) end
  end
  F.check(tag .. ": the exit mat leads out below the entrance",
    F.grp() == RED.group and F.mapn() == RED.map, where())
  F.shot(tag .. "_outside")
  F.face("Up"); F.step("Up")
  for _ = 1, 300 do if hasControl() and F.grp() == SECRET_BASE_GROUP then break end; F.idle(2) end
  F.idle(60)
  F.check(tag .. ": walking into the entrance re-enters the base", F.grp() == SECRET_BASE_GROUP and F.mapn() == RED.base, where())
  awaitControl(600)
  F.check(tag .. ": the desk stands after re-entering", metatileAt(DESK_X, DESK_Y) == desk and decorStr() == placed, decorStr())
  F.shot(tag .. "_reentered")

  -- 13. Save, reset, Continue.
  toPc(tag .. "_to_pc")
  F.check(tag .. ": save in the base", driveSave() == "done")
  softReset(); F.idle(60)
  F.check(tag .. ": continued after the reset", F.boot(nil, true) and awaitControl(600), where())
  F.check(tag .. ": the desk stands after Continue", metatileAt(DESK_X, DESK_Y) == desk and decorStr() == placed, decorStr())

end

-- A seeded mash of every button through the base PC's menus, reopening the PC whenever control
-- comes back. Outcomes are free (it may place, put away, toss or pack up); what must hold is control
-- on the field, no crash, and every placed decoration owned.
local function mashes(tag)
  math.randomseed(SEED)
  local keys = { "A", "A", "A", "B", "B", "Up", "Down", "Left", "Right", "Select", "Start", "L", "R" }
  for round = 1, 3 do
    toPc(tag .. "_mash" .. round)
    openPc(tag .. "_mash" .. round)
    local n = 0
    for _ = 1, 700 do
      local k = keys[math.random(#keys)]
      F.press(k, 2); F.idle(math.random(2, 12)); n = n + 1
      if F.reportCrash(tag .. "_mash" .. round) then break end
      if hasControl() and scriptDone() and F.r8(S.sLockFieldControls) == 0 then
        -- Back on the field: return to the PC and open it again, so the mash stays in its menus.
        if F.grp() ~= SECRET_BASE_GROUP then break end
        local x, y = F.pos()
        if x ~= RED.px or y ~= RED.py then toPc(tag .. "_mash") end
        F.face("Up"); F.press("A", 2); F.idle(20)
      end
    end
    -- Settle: YES on any YES/NO (cancel decorating, stop putting away, or the mash's own choice),
    -- B on everything else.
    for _ = 1, 80 do
      if hasControl() and scriptDone() and not pcMenuUp() then break end
      if yesNoUp() then F.idle(10); F.press("A", 2) else F.press("B", 2) end
      F.idle(30)
    end
    F.shot(tag .. "_mash" .. round .. "_end")
    local ok, det = placedOwned()
    F.check(tag .. ": mash " .. round .. " (seed " .. SEED .. "): control returns", awaitControl(900), where())
    F.check(tag .. ": mash " .. round .. ": every placed decoration is owned", ok, det)
    F.check(tag .. ": mash " .. round .. ": walkable", F.ensureFree(), where())
    if F.grp() ~= SECRET_BASE_GROUP then F.L("  mash " .. round .. " left the base (PACK UP or the exit)"); break end
  end
  F.check(tag .. ": no crash after the mashes", not F.crashScreen())
end

local function giveDecor(id) runScript({ 0x4B, id & 0xFF, id >> 8, 0x02 }) end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  F.dbg(); F.sel(2); F.sel(9); F.idle(120); F.bOut(3)    -- Party > Set Party: the debug team
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_HOENN)
  F.w32(S.gCurrentRegion, REGION_HOENN)
  runScript({ 0x7B, 0, 3, MOVE_SECRET_POWER & 0xFF, MOVE_SECRET_POWER >> 8, 0x02 })            -- setmonmove 0, 3
  for _, id in ipairs({ DECOR_SMALL_DESK, DECOR_SURF_MAT, DECOR_RED_PLANT, DECOR_PICHU_DOLL }) do giveDecor(id) end
  local fa = F.sb1() + S.SaveBlock1.flags + FLAG_SYS_POKEMON_GET // 8
  F.w8(fa, F.r8(fa) | (1 << (FLAG_SYS_POKEMON_GET % 8)))
  F.check("setup: a desk, a mat, a plant and a doll in the PC",
    decorCount(0) == 1 and decorCount(CAT_MAT) == 1 and owned(DECOR_RED_PLANT) == 1 and owned(DECOR_PICHU_DOLL) == 1)

  if not F.check("reach the red cave entrance", warpToCoords(RED.group, RED.map, RED.ex, RED.ey + 1, "red")) then F.finish(); return end
  F.face("Up")
  local text = talkYes("red")
  F.idle(60)
  F.check("Secret Power opens the red cave base", text:find(RED.found) ~= nil and F.grp() == SECRET_BASE_GROUP and F.mapn() == RED.base, text)
  awaitControl(600)
  F.route({ { RED.px, RED.py } }, "to_pc")

  flow("brendan", true)

  -- May: switch the gender, save and soft reset so Continue builds her player object.
  toPc("may_to_pc")
  F.w8(F.sb2() + S.SaveBlock2.playerGender, 1)
  F.check("may: save before switching", driveSave() == "done")
  softReset(); F.idle(60)
  F.check("may: continued as May", F.boot(nil, true) and awaitControl(600) and F.grp() == SECRET_BASE_GROUP, where())
  toPc("may_pc")
  flow("may", false)
  -- May's placing cursor over the exit mat, shot for her palette.
  if startPlacing("may_exit", CAT_MAT) then
    moveCursor(EXIT_X - 1, EXIT_Y)
    F.shot("may_exit_desk")
    pressFor("B", "may_exit_b"); F.press("A", 2)
    expect("may_exit", "items", itemsUp, 900)
  end
  F.check("may: control after placing-cursor exit", backOut("may_exit") and walkable("may"), where())
  toPc("mash_to_pc")
  mashes("may")

  F.check("no crash", not F.crashScreen())
  F.L(string.format("  frames used: %d", emu.framecount()))
  F.finish()
end)
