-- Dolls, cushions and plants on every desk, then the desk put away with them on it, with real input
-- in the Route 118 red cave base. Each of the nine desks is placed through PC > DECORATION >
-- DECORATE; on a desk with a top (HEAVY, RAGGED, COMFORT: one row; PRETTY, BRICK, CAMP, HARD: two)
-- a PICHU DOLL goes on its left square, a PIKA CUSHION on its right and a SNORLAX DOLL (1x2) on its
-- middle; on the SMALL and POKEMON DESK (no top) the doll must be refused. A RED PLANT on a desk
-- top must be refused. Then PUT AWAY on the desk's bottom row must return the desk and everything
-- on it in one answer: the base's decoration list empties, the doll objects are gone and their
-- flags set again, the desk's squares are the layout's again, and every decoration is still owned.
-- The base is saved, soft reset and continued after the 3x2 desks and again at the end.
--
-- Setup is the debug party, Secret Power by setmonmove, decorations by adddecoration and debug
-- warps; every talk, menu choice, cursor move, YES, save and reset is real input.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/SecretBaseDeskLoad.lua <rom> [--env PW_SBD_ONLY=<desk id>]

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "SecretBaseDeskLoad"
local F = require("lib").new(S, CASE)

local HUB = 100
local REGION_HOENN = 3
local MOVE_SECRET_POWER = 290
local DECOR_RED_PLANT, DECOR_PICHU_DOLL, DECOR_PIKA_CUSHION, DECOR_SNORLAX_DOLL = 19, 76, 101, 111
local CAT_DESK, CAT_PLANT, CAT_DOLL, CAT_CUSHION = 0, 2, 6, 7
local SECRET_BASE_GROUP = 25
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_DECORATION_1, NUM_DECORATION_FLAGS = 0xAE, 14
local SB_SECRET_BASES, SB_DECOR, SB_DECOR_POS = 7836, 18, 34    -- offsetof probe, calibrated on flags/berryTrees
local MAP_OFFSET = 7
local ONLY = tonumber(os.getenv("PW_SBD_ONLY") or "")

local RED = { group = 0, map = 33, ex = 47, ey = 14, base = 0, px = 1, py = 3, found = "DISCOVERED A SMALL CAVERN" }
-- Desks: id, list row, width, height (rows that hold dolls are the top rows above the bottom one).
local DESKS = {
  { id = 1, name = "SMALL DESK", w = 1, h = 1 }, { id = 2, name = "POKEMON DESK", w = 1, h = 1 },
  { id = 3, name = "HEAVY DESK", w = 3, h = 2 }, { id = 4, name = "RAGGED DESK", w = 3, h = 2 },
  { id = 5, name = "COMFORT DESK", w = 3, h = 2 }, { id = 6, name = "PRETTY DESK", w = 3, h = 3 },
  { id = 7, name = "BRICK DESK", w = 3, h = 3 }, { id = 8, name = "CAMP DESK", w = 3, h = 3 },
  { id = 9, name = "HARD DESK", w = 3, h = 3 },
}
local AX, AY = 3, 5      -- every desk's bottom-left square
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

local function giveDecor(id) runScript({ 0x4B, id & 0xFF, id >> 8, 0x02 }) end

local function flagSet(id) return (F.r8(F.sb1() + S.SaveBlock1.flags + id // 8) >> (id % 8)) & 1 == 1 end
local function freeDecorFlags()
  local n = 0
  for i = 0, NUM_DECORATION_FLAGS - 1 do if flagSet(FLAG_DECORATION_1 + i) then n = n + 1 end end
  return n
end
-- Visible decoration objects (template localIds 2..15; the player and the follower have 0xFF/0xFE).
local function dollObjects()
  local n = 0
  for i = 0, 15 do
    local a = S.gObjectEvents + i * S.ObjectEvent.stride
    local lid = F.r8(a + S.ObjectEvent.localId)
    if (F.r8(a) & 1) == 1 and (F.r8(a + S.ObjectEvent.flags1) & 0x20) == 0 and lid >= 2 and lid <= 15 then n = n + 1 end
  end
  return n
end

local function startPlacingRow(tag, cat, row)
  if not pcToActions(tag) then return false end
  if not actionsTo(tag, 0, catsUp, "categories") then return false end
  down(cat); F.press("A", 2)
  if not expect(tag, "items", itemsUp) then return false end
  down(row); F.press("A", 2)
  return expect(tag, "cursor", selectingUp, 600)
end

-- Place the chosen item at (x, y); returns "placed", "refused" or a failure tag.
local function place(tag, cat, row, x, y)
  if not startPlacingRow(tag, cat, row) then return "nocursor" end
  if not moveCursor(x, y) then F.shot(tag .. "_nomove"); pressFor("B", tag .. "_nm"); F.press("A", 2); backOut(tag); return "nomove" end
  local ok, m = pressFor("A", tag, function() return yesNoUp() or message():find("PLACED") ~= nil end)
  local verdict
  if m:find("CAN T BE PLACED") then
    F.shot(tag .. "_refused")
    stillPlacing(tag)
    pressFor("B", tag .. "_b"); F.press("A", 2)
    verdict = "refused"
  elseif ok and m:find("PLACE IT HERE") then
    F.press("A", 2)
    verdict = "placed"
  else
    verdict = "noprompt:" .. m
  end
  expect(tag, "items", itemsUp, 900)
  if not backOut(tag) then return "nocontrol" end
  return verdict
end

local function deskSquaresLayout(desk)
  for j = 0, desk.h - 1 do
    for i = 0, desk.w - 1 do
      if metatileAt(AX + i, AY - j) ~= layoutMetatileAt(AX + i, AY - j) then return false end
    end
  end
  return true
end

local function putAwayDesk(tag)
  if not (pcToActions(tag) and actionsTo(tag, 1, selectingUp, "putaway_cursor")) then return "nocursor" end
  moveCursor(AX, AY)
  F.shot(tag .. "_cursor")
  local ok, m = pressFor("A", tag)
  if not (ok and m:find("RETURN THIS DECORATION")) then backOut(tag); return "noprompt:" .. m end
  clearMessage()
  F.press("A", 2)
  waitFor(function() return message():find("RETURNED TO THE PC") ~= nil end, 900)
  local said = message()
  F.idle(30); F.shot(tag .. "_returned")
  F.press("A", 2)
  stillPlacing(tag .. "_after")
  local pc = { RED.px, RED.py - 1 }
  moveCursor(pc[1], pc[2])
  pressFor("A", tag .. "_stop"); F.press("A", 2)
  expect(tag, "actions", actionsUp, 900)
  backOut(tag)
  return said
end

local function owns()
  local o = {}
  for _, id in ipairs({ DECOR_RED_PLANT, DECOR_PICHU_DOLL, DECOR_PIKA_CUSHION, DECOR_SNORLAX_DOLL }) do o[#o + 1] = owned(id) end
  for _, dk in ipairs(DESKS) do o[#o + 1] = owned(dk.id) end
  return table.concat(o, ",")
end

local function deskCase(desk, row, allOwned)
  local tag = desk.name:gsub(" ", "_"):lower()
  F.L("== " .. desk.name)
  local v = place(tag .. "_desk", CAT_DESK, row, AX, AY)
  F.check(tag .. ": the desk is placed", v == "placed" and #baseDecor() == 1, v .. " / " .. decorStr())
  local deskTile = metatileAt(AX, AY)
  F.check(tag .. ": the desk is drawn", deskTile ~= layoutMetatileAt(AX, AY), string.format("0x%03X", deskTile))
  local topY = AY - 1
  if desk.h == 1 then topY = AY end
  -- A plant on the desk top.
  v = place(tag .. "_plant", CAT_PLANT, 0, AX, topY)
  F.check(tag .. ": a plant on the desk is refused", v == "refused", v)
  local want = 1
  if desk.h == 1 then
    v = place(tag .. "_doll", CAT_DOLL, 0, AX, AY)
    F.check(tag .. ": a doll on a desk with no top is refused", v == "refused", v)
  else
    local dollY = AY - desk.h + 1                      -- the top row
    v = place(tag .. "_doll", CAT_DOLL, 0, AX, dollY)
    F.check(tag .. ": the PICHU DOLL sits on the desk's left", v == "placed", v)
    v = place(tag .. "_cushion", CAT_CUSHION, 0, AX + 2, AY - 1)
    F.check(tag .. ": the PIKA CUSHION sits on the desk's right", v == "placed", v)
    v = place(tag .. "_snorlax", CAT_DOLL, 1, AX + 1, AY - 1)
    F.check(tag .. ": the SNORLAX DOLL sits on the desk's middle", v == "placed", v)
    want = 4
    F.shot(tag .. "_loaded")
    F.check(tag .. ": the base lists the desk and three on it", #baseDecor() == want, decorStr())
    F.check(tag .. ": three doll objects stand on the desk", dollObjects() == 3 and freeDecorFlags() == NUM_DECORATION_FLAGS - 3,
      string.format("objects=%d free flags=%d", dollObjects(), freeDecorFlags()))
  end
  F.check(tag .. ": walkable with the desk out", walkable(tag), where())
  local said = putAwayDesk(tag .. "_putaway")
  F.L("  put away: " .. said)
  F.check(tag .. ": PUT AWAY returns the desk", said:find("RETURNED TO THE PC") ~= nil, said)
  F.check(tag .. ": control after putting the desk away", awaitControl(600) and walkable(tag), where())
  F.check(tag .. ": nothing is left in the base", #baseDecor() == 0, decorStr())
  F.check(tag .. ": the doll objects are gone and their flags free", dollObjects() == 0 and freeDecorFlags() == NUM_DECORATION_FLAGS,
    string.format("objects=%d free flags=%d", dollObjects(), freeDecorFlags()))
  F.check(tag .. ": the desk's squares are the layout's again", deskSquaresLayout(desk), string.format("0x%03X", metatileAt(AX, AY)))
  F.check(tag .. ": every decoration still owned", owns() == allOwned, owns())
end

local function saveReset(tag)
  F.route({ { RED.px, RED.py } }, tag .. "_to_pc")
  F.check(tag .. ": saved", driveSave() == "done")
  local before = decorStr()
  softReset(); F.idle(60)
  F.check(tag .. ": continued in the base", F.boot(nil, true) and awaitControl(600) and F.grp() == SECRET_BASE_GROUP, where())
  F.check(tag .. ": the base is unchanged after Continue", decorStr() == before and dollObjects() == 0, decorStr())
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  F.dbg(); F.sel(2); F.sel(9); F.idle(120); F.bOut(3)    -- Party > Set Party: the debug team
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_HOENN)
  F.w32(S.gCurrentRegion, REGION_HOENN)
  runScript({ 0x7B, 0, 3, MOVE_SECRET_POWER & 0xFF, MOVE_SECRET_POWER >> 8, 0x02 })            -- setmonmove 0, 3
  for _, dk in ipairs(DESKS) do giveDecor(dk.id) end
  for _, id in ipairs({ DECOR_RED_PLANT, DECOR_PICHU_DOLL, DECOR_SNORLAX_DOLL, DECOR_PIKA_CUSHION }) do giveDecor(id) end
  local fa = F.sb1() + S.SaveBlock1.flags + FLAG_SYS_POKEMON_GET // 8
  F.w8(fa, F.r8(fa) | (1 << (FLAG_SYS_POKEMON_GET % 8)))
  local allOwned = owns()
  F.check("setup: nine desks, a plant, two dolls and a cushion", allOwned == "1,1,1,1,1,1,1,1,1,1,1,1,1" and decorCount(CAT_DESK) == 9, allOwned)

  if not F.check("reach the red cave entrance", warpToCoords(RED.group, RED.map, RED.ex, RED.ey + 1, "red")) then F.finish(); return end
  F.face("Up")
  local text = talkYes("red")
  F.idle(60)
  F.check("Secret Power opens the red cave base", text:find(RED.found) ~= nil and F.grp() == SECRET_BASE_GROUP and F.mapn() == RED.base, text)
  awaitControl(600)
  F.route({ { RED.px, RED.py } }, "to_pc")

  for row, desk in ipairs(DESKS) do
    if not ONLY or ONLY == desk.id then
      F.route({ { RED.px, RED.py } }, "pc_" .. desk.id)
      deskCase(desk, row - 1, allOwned)
      if desk.id == 5 then saveReset("after_3x2") end
    end
  end
  saveReset("end")

  F.check("no crash", not F.crashScreen())
  F.L(string.format("  frames used: %d", emu.framecount()))
  F.finish()
end)
