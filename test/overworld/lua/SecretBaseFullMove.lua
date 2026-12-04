-- A full secret base, then the base moved with everything in it, with real input. In the Route 118
-- red cave base sixteen decorations are placed through PC > DECORATION > DECORATE: a HEAVY DESK with
-- a PICHU DOLL and a PIKA CUSHION on it, two small desks, nine chairs and two TVs. A seventeenth must
-- be refused with the limit named ("The most that can be placed are 16."). The base is saved, reset
-- and continued with all sixteen standing. Then, as May, Secret Power on the Route 114 brown cave:
-- the move must name ROUTE 118, warn that the decorations go back to the PC, and land in an empty
-- base: no decorations listed, no doll objects, every decoration flag free, and all seventeen
-- decorations still owned. A SMALL DESK placed in the new base must be accepted. After a save,
-- reset and Continue, the old red cave entrance must be closed and Secret Power there answered NO
-- must leave the brown cave base where it is.
--
-- Setup is the debug party, Secret Power by setmonmove, decorations by adddecoration and debug
-- warps; every talk, YES/NO, menu choice, cursor move, save and reset is real input.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/SecretBaseFullMove.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "SecretBaseFullMove"
local F = require("lib").new(S, CASE)

local HUB = 100
local REGION_HOENN = 3
local MOVE_SECRET_POWER = 290
local CAT_DESK, CAT_CHAIR, CAT_ORNAMENT, CAT_DOLL, CAT_CUSHION = 0, 1, 3, 6, 7
local SECRET_BASE_GROUP = 25
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_DECORATION_1, NUM_DECORATION_FLAGS = 0xAE, 14
local SB_SECRET_BASES, SB_DECOR, SB_DECOR_POS = 7836, 18, 34    -- offsetof probe, calibrated on flags/berryTrees
local MAP_OFFSET = 7

local RED = { group = 0, map = 33, ex = 47, ey = 14, base = 0, px = 1, py = 3, found = "DISCOVERED A SMALL CAVERN" }
local BROWN = { group = 0, map = 29, ex = 9, ey = 47, base = 1, px = 2, py = 3 }
local GIVEN = { 1, 2, 3, 10, 11, 12, 13, 14, 15, 16, 17, 18, 45, 46, 47, 76, 101 }
local PLACE = {
  { CAT_DESK, 2, 2, 2 }, { CAT_DOLL, 0, 2, 1 }, { CAT_CUSHION, 0, 4, 1 },
  { CAT_DESK, 0, 2, 6 }, { CAT_DESK, 1, 3, 6 },
  { CAT_CHAIR, 0, 5, 1 }, { CAT_CHAIR, 1, 6, 1 }, { CAT_CHAIR, 2, 7, 1 }, { CAT_CHAIR, 3, 8, 1 },
  { CAT_CHAIR, 4, 5, 2 }, { CAT_CHAIR, 5, 6, 2 }, { CAT_CHAIR, 6, 7, 2 }, { CAT_CHAIR, 7, 8, 2 },
  { CAT_CHAIR, 8, 8, 3 }, { CAT_ORNAMENT, 0, 8, 4 }, { CAT_ORNAMENT, 1, 4, 6 },
}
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

local function ownsAll()
  for _, id in ipairs(GIVEN) do if owned(id) ~= 1 then return false, "id " .. id .. " owned " .. owned(id) end end
  return true, "all 17 owned"
end
local function drawnCount()
  local n = 0
  for _, p in ipairs(PLACE) do
    if p[1] ~= CAT_DOLL and p[1] ~= CAT_CUSHION and metatileAt(p[3], p[4]) ~= layoutMetatileAt(p[3], p[4]) then n = n + 1 end
  end
  return n
end

local function saveReset(tag, base)
  goTo(base.px, base.py, tag .. "_to_pc")
  F.check(tag .. ": saved", driveSave() == "done")
  local before = decorStr()
  softReset(); F.idle(60)
  F.check(tag .. ": continued", F.boot(nil, true) and awaitControl(600), where())
  F.check(tag .. ": the base list is unchanged after Continue", decorStr() == before, decorStr())
end

local function secretPowerAt(sp, answerYes, tag)
  if not warpToCoords(sp.group, sp.map, sp.ex, sp.ey + 1, tag) then return nil end
  F.face("Up")
  if answerYes then return talkYes(tag) end
  -- Answer NO at the move question.
  F.press("A", 2); F.idle(30)
  local seen = {}
  for _ = 1, 500 do
    local m = message()
    if seen[#seen] ~= m then seen[#seen + 1] = m end
    if taskUp(S.Task_HandleYesNoInput) then F.idle(16); F.press("B", 2); F.idle(30)
    elseif hasControl() and scriptDone() then F.idle(20); if hasControl() then break end
    else F.press("A", 2); F.idle(14) end
  end
  return table.concat(seen, " | ")
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  F.dbg(); F.sel(2); F.sel(9); F.idle(120); F.bOut(3)    -- Party > Set Party: the debug team
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_HOENN)
  F.w32(S.gCurrentRegion, REGION_HOENN)
  runScript({ 0x7B, 0, 3, MOVE_SECRET_POWER & 0xFF, MOVE_SECRET_POWER >> 8, 0x02 })            -- setmonmove 0, 3
  for _, id in ipairs(GIVEN) do giveDecor(id) end
  local fa = F.sb1() + S.SaveBlock1.flags + FLAG_SYS_POKEMON_GET // 8
  F.w8(fa, F.r8(fa) | (1 << (FLAG_SYS_POKEMON_GET % 8)))
  F.check("setup: seventeen decorations owned", ownsAll())

  if not F.check("reach the red cave entrance", warpToCoords(RED.group, RED.map, RED.ex, RED.ey + 1, "red")) then F.finish(); return end
  F.face("Up")
  local text = talkYes("red")
  F.idle(60)
  F.check("Secret Power opens the red cave base", text:find(RED.found) ~= nil and F.grp() == SECRET_BASE_GROUP and F.mapn() == RED.base, text)
  awaitControl(600)

  for i, p in ipairs(PLACE) do
    goTo(RED.px, RED.py, "pc" .. i)
    local v = place("item" .. i, p[1], p[2], p[3], p[4])
    F.check(string.format("full: decoration %d (cat %d row %d) placed at %d,%d", i, p[1], p[2], p[3], p[4]), v == "placed" and #baseDecor() == i, v .. " / " .. #baseDecor())
  end
  F.shot("full_base")
  F.check("full: sixteen listed, fourteen drawn, two dolls standing", #baseDecor() == 16 and drawnCount() == 14 and dollObjects() == 2,
    string.format("listed=%d drawn=%d dolls=%d", #baseDecor(), drawnCount(), dollObjects()))

  -- The seventeenth.
  goTo(RED.px, RED.py, "pc17")
  if pcToActions("seventeenth") and actionsTo("seventeenth", 0, catsUp, "categories") then
    down(CAT_ORNAMENT); F.press("A", 2)
    if expect("seventeenth", "items", itemsUp) then
      down(2); clearMessage(); F.press("A", 2)
      waitFor(function() return message():find("NO MORE") ~= nil end, 300)
      F.idle(60)
      local m = message()
      F.shot("seventeenth")
      F.check("full: a seventeenth decoration is refused and the limit is 16", m:find("NO MORE DECORATIONS CAN BE PLACED") ~= nil and m:find("16") ~= nil, m)
      F.check("full: no cursor opened for it", not selectingUp())
    end
  end
  F.check("full: control after the refusal", backOut("seventeenth") and walkable("full"), where())
  F.check("full: still sixteen", #baseDecor() == 16, decorStr())
  saveReset("full", RED)
  F.check("full: sixteen drawn after Continue", drawnCount() == 14 and dollObjects() == 2, string.format("drawn=%d dolls=%d", drawnCount(), dollObjects()))

  -- May moves it.
  F.w8(F.sb2() + S.SaveBlock2.playerGender, 1)
  saveReset("may", RED)
  local said = secretPowerAt(BROWN, true, "move")
  F.idle(60)
  awaitControl(600)
  F.L("  move: " .. said)
  F.check("move: the question names the old base's route", said:find("NEAR ROUTE 118") ~= nil, said)
  F.check("move: the decorations are said to go to the PC", said:find("WILL BE SENT TO YOUR PC") ~= nil, said)
  F.check("move: May lands in the brown cave base", F.grp() == SECRET_BASE_GROUP and F.mapn() == BROWN.base, where())
  F.shot("moved")
  F.check("move: the new base lists nothing", #baseDecor() == 0, decorStr())
  F.check("move: no doll objects and every decoration flag free", dollObjects() == 0 and freeDecorFlags() == NUM_DECORATION_FLAGS,
    string.format("dolls=%d free=%d", dollObjects(), freeDecorFlags()))
  F.check("move: all seventeen decorations still owned", ownsAll())
  F.check("move: the base is the brown cave's", F.r16(F.sb1() + SB_SECRET_BASES) ~= 0)

  -- A desk in the new base.
  goTo(BROWN.px, BROWN.py, "brown_pc")
  local v = place("brown_desk", CAT_DESK, 0, 4, 4)
  F.check("move: a SMALL DESK is accepted in the new base", v == "placed" and decorStr() == "1@4,4", v .. " / " .. decorStr())
  saveReset("moved", BROWN)

  -- The old entrance is closed, and NO there keeps the new base.
  said = secretPowerAt(RED, false, "back")
  F.L("  back at the red cave: " .. said)
  F.check("back: the red cave offers a move from ROUTE 114", said:find("NEAR ROUTE 114") ~= nil, said)
  F.check("back: NO keeps May outside and the brown cave base intact", F.grp() == RED.group and F.mapn() == RED.map and decorStr() == "1@4,4", where() .. " " .. decorStr())
  F.check("back: control and a walk", awaitControl(600) and F.ensureFree(), where())
  F.check("no crash", not F.crashScreen())
  F.L(string.format("  frames used: %d", emu.framecount()))
  F.finish()
end)
