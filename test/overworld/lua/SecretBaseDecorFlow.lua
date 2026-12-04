-- Secret base decorating beyond a single placement, with real input in the Route 118 red cave base:
-- a SMALL DESK is placed and drawn; TOSS on it must refuse ("in use") and keep it; the game is saved,
-- then a SMALL CHAIR is taken through DECORATE to its "place it here?" prompt and the console is
-- soft reset there. On Continue the chair must not be drawn or marked as placed, the desk must still
-- be drawn, both must still be in the PC, and the player must have control in the base. The desk is
-- then put away through PUT AWAY: its tile must go back to the layout's and the desk stays in the PC,
-- and a second PUT AWAY must say no decorations are in use.
-- Brendan plays it first; then the gender is switched, the game saved and reset, and May plays it again.
--
-- Setup is the debug party, Secret Power written with setmonmove, decorations given by script and
-- debug warps; every talk, YES, menu choice, cursor move, save and the reset are real input.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/SecretBaseDecorFlow.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "SecretBaseDecorFlow"
local F = require("lib").new(S, CASE)

local HUB = 100
local REGION_HOENN = 3
local MOVE_SECRET_POWER = 290
local DECOR_SMALL_DESK, DECOR_SMALL_CHAIR = 1, 10
local SECRET_BASE_GROUP = 25
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local FLAG_SYS_POKEMON_GET = 0x948

local RED = { group = 0, map = 33, ex = 47, ey = 14, base = 0, px = 1, py = 3, found = "DISCOVERED A SMALL CAVERN" }
local DESK_X, DESK_Y = 1, 5

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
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
  for _ = 1, 200 do F.idle(2); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then break end end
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
  return F.r16(F.r32(L + S.BackupMapLayout.map) + 2 * ((x + 7) + (y + 7) * w)) & 0x3FF
end
-- The current layout's own block at (x, y): gMapHeader.mapLayout (+0) -> MapLayout {width, height,
-- border, map}. Route 111 swaps its layout on transition; setmaplayoutindex updates this pointer.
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

local function taskUp(fn) return F.taskLive(fn) end
local function scriptMenuUp() return taskUp(S.Task_HandleYesNoInput) or taskUp(S.Task_HandleMultichoiceInput) end

-- Talk, answer YES to every prompt, and read each message until the script lets go.
local function talkYes(tag)
  F.press("A", 2); F.idle(30)
  local seen = {}
  for _ = 1, 500 do
    if F.reportCrash(tag) then break end
    local m = message()
    if seen[#seen] ~= m then seen[#seen + 1] = m end
    if scriptMenuUp() then
      F.idle(16)
      for _ = 1, 4 do if F.mcur() == 0 then break end; F.press("Up", 2); F.idle(10) end
      F.press("A", 2); F.idle(30)
    elseif hasControl() and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then
      F.idle(20); if hasControl() then break end
    else
      F.press("A", 2); F.idle(14)
    end
  end
  return table.concat(seen, " | ")
end



local function decorCount(category)
  local inv = S.gDecorationInventories + category * 8
  local items, size = F.r32(inv), F.r8(inv + 4)
  local n = 0
  for i = 0, size - 1 do if F.r8(items + i) ~= 0 then n = n + 1 end end
  return n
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
    if hasControl() then return true end
    if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end

-- Open the PC in front of the player and wait for its top multichoice.
local function openPc(tag)
  F.face("Up")
  F.press("A", 2); F.idle(20)
  for _ = 1, 40 do
    if taskUp(S.Task_HandleMultichoiceInput) then F.idle(20); return true end
    F.press("A", 2); F.idle(30)
  end
  F.shot(tag .. "_nopc")
  return false
end


local function yesNoUp() return taskUp(S.Task_HandleYesNoInput) or taskUp(S.Task_CallYesOrNoCallback) end

-- Settle back to the field: YES on any Yes/No (each one asks whether to stop or confirm), B on
-- everything else. Returns every message seen.
local function settle(tag)
  local seen = {}
  for _ = 1, 80 do
    if F.reportCrash(tag) then break end
    local m = message()
    if seen[#seen] ~= m then seen[#seen + 1] = m end
    if hasControl() and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then
      F.idle(20); if hasControl() then break end
    elseif yesNoUp() then
      F.idle(10)
      for _ = 1, 4 do if F.mcur() == 0 then break end; F.press("Up", 2); F.idle(8) end
      F.press("A", 2); F.idle(40)
    else
      F.press("B", 2); F.idle(30)
    end
  end
  return table.concat(seen, " | ")
end

-- PC > DECORATION, then the row of the decoration actions (0 DECORATE, 1 PUT AWAY, 2 TOSS).
local function decorAction(tag, row)
  if not openPc(tag) then return false end
  F.press("A", 2); F.idle(60)
  for _ = 1, row do F.press("Down", 2); F.idle(15) end
  F.shot(tag .. "_action")
  F.press("A", 2); F.idle(80)
  return true
end

-- DECORATE > category row > first item > cursor moves > A; returns at the Yes/No.
local function startPlacing(tag, catRow, moves)
  if not decorAction(tag, 0) then return false end
  for _ = 1, catRow do F.press("Down", 2); F.idle(15) end
  F.press("A", 2); F.idle(60)
  F.press("A", 2); F.idle(120)
  for _, k in ipairs(moves) do F.press(k, 2); F.idle(20) end
  F.shot(tag .. "_cursor")
  F.press("A", 2); F.idle(40)
  for _ = 1, 30 do if yesNoUp() then break end; F.idle(10) end
  F.shot(tag .. "_prompt")
  return yesNoUp()
end

local CHAIR_X, CHAIR_Y = 2, 5

-- Everything from standing in the base with nothing placed, the desk and the chair in the PC.
local function flow(tag)
  local red = RED
  -- Place the desk two tiles below the cursor's start.
  local deskLayout = layoutMetatileAt(DESK_X, DESK_Y)
  local chairLayout = layoutMetatileAt(CHAIR_X, CHAIR_Y)
  if startPlacing(tag .. "_desk", 0, { "Down", "Down" }) then
    F.press("A", 2); F.idle(200)
  end
  F.L("  desk: " .. settle(tag .. "_desk"))
  local desk = metatileAt(DESK_X, DESK_Y)
  F.check(tag .. ": the SMALL DESK is drawn where it was placed", desk ~= deskLayout,
    string.format("metatile 0x%03X layout 0x%03X", desk, deskLayout))
  F.check(tag .. ": control after placing", awaitControl(600), where())

  -- TOSS > DESK > SMALL DESK while it stands in the base.
  if decorAction(tag .. "_toss", 2) then
    F.press("A", 2); F.idle(60)                -- DESK
    F.shot(tag .. "_toss_list")
    F.press("A", 2); F.idle(60)                -- SMALL DESK
    local m = message()
    F.shot(tag .. "_toss_inuse")
    local rest = settle(tag .. "_toss")
    F.L("  toss: " .. m .. " / " .. rest)
    F.check(tag .. ": tossing the placed desk is refused as in use", (m .. rest):find("IN USE") ~= nil, m .. " / " .. rest)
    F.check(tag .. ": the desk is still in the PC and still drawn", decorCount(0) == 1 and metatileAt(DESK_X, DESK_Y) == desk,
      string.format("desks=%d metatile 0x%03X", decorCount(0), metatileAt(DESK_X, DESK_Y)))
  end
  F.check(tag .. ": control after the toss refusal", awaitControl(600), where())

  -- Save, then reset at the chair's "place it here?" prompt.
  F.route({ { red.px, red.py } }, tag .. "_to_pc")
  local sx, sy = F.pos()
  F.check(tag .. ": save in the base", driveSave() == "done")
  local prompt = startPlacing(tag .. "_chair", 1, { "Down", "Down", "Right" })
  F.check(tag .. ": the chair reaches its placement prompt", prompt, where())
  F.shot(tag .. "_placing_sprite")
  softReset()
  F.idle(60)
  F.check(tag .. ": continued to the field after the reset", F.boot(nil, true))
  F.idle(30)
  local cx, cy = F.pos()
  F.check(tag .. ": continue in the base on the saved tile",
    F.grp() == SECRET_BASE_GROUP and F.mapn() == red.base and cx == sx and cy == sy, where())
  F.check(tag .. ": control after Continue", awaitControl(600), where())
  F.shot(tag .. "_continued")
  F.check(tag .. ": the desk is still drawn after Continue", metatileAt(DESK_X, DESK_Y) == desk,
    string.format("metatile 0x%03X want 0x%03X", metatileAt(DESK_X, DESK_Y), desk))
  F.check(tag .. ": the chair placement was not kept", metatileAt(CHAIR_X, CHAIR_Y) == chairLayout,
    string.format("metatile 0x%03X layout 0x%03X", metatileAt(CHAIR_X, CHAIR_Y), chairLayout))
  F.check(tag .. ": both decorations are still in the PC", decorCount(0) == 1 and decorCount(1) == 1,
    string.format("desks=%d chairs=%d", decorCount(0), decorCount(1)))
  F.check(tag .. ": the player can walk after Continue", F.step("Down") and F.step("Up"), where())

  -- PUT AWAY the desk: the cursor starts on the player, the desk is two tiles down.
  if decorAction(tag .. "_putaway", 1) then
    for _ = 1, 120 do F.idle(2); if not taskUp(S.Task_HandleMultichoiceInput) then break end end
    F.idle(60)
    F.press("Down", 2); F.idle(20); F.press("Down", 2); F.idle(20)
    F.shot(tag .. "_putaway_cursor")
    F.press("A", 2); F.idle(60)
    local said = settle(tag .. "_putaway")
    F.L("  put away: " .. said)
    F.check(tag .. ": the desk is returned to the PC", said:find("RETURNED TO THE PC") ~= nil, said)
  end
  F.check(tag .. ": control after putting away", awaitControl(600), where())
  F.check(tag .. ": the desk's tile is the layout's again", metatileAt(DESK_X, DESK_Y) == deskLayout,
    string.format("metatile 0x%03X layout 0x%03X", metatileAt(DESK_X, DESK_Y), deskLayout))
  F.check(tag .. ": the desk is still owned", decorCount(0) == 1, "desks=" .. decorCount(0))
  if decorAction(tag .. "_putaway_none", 1) then
    local m = message()
    local rest = settle(tag .. "_putaway_none")
    F.check(tag .. ": PUT AWAY with nothing placed says so", (m .. rest):find("NO DECORATIONS IN USE") ~= nil, m .. " / " .. rest)
  end
  F.check(tag .. ": control at the end", awaitControl(600), where())
  F.check(tag .. ": the player can walk at the end", F.step("Down") and F.step("Up"), where())
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  F.dbg(); F.sel(2); F.sel(9); F.idle(120); F.bOut(3)    -- Party > Set Party: the debug team
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_HOENN)
  F.w32(S.gCurrentRegion, REGION_HOENN)
  runScript({ 0x7B, 0, 3, MOVE_SECRET_POWER & 0xFF, MOVE_SECRET_POWER >> 8, 0x02 })            -- setmonmove 0, 3
  runScript({ 0x4B, DECOR_SMALL_DESK, 0, 0x02 })                                                 -- adddecoration
  runScript({ 0x4B, DECOR_SMALL_CHAIR, 0, 0x02 })
  local fa = F.sb1() + S.SaveBlock1.flags + FLAG_SYS_POKEMON_GET // 8
  F.w8(fa, F.r8(fa) | (1 << (FLAG_SYS_POKEMON_GET % 8)))
  F.check("setup: a SMALL DESK and a SMALL CHAIR in the PC", decorCount(0) == 1 and decorCount(1) == 1,
    string.format("desks=%d chairs=%d", decorCount(0), decorCount(1)))

  if not F.check("reach the red cave entrance", warpToCoords(RED.group, RED.map, RED.ex, RED.ey + 1, "red")) then F.finish(); return end
  F.face("Up")
  local text = talkYes("red")
  F.idle(60)
  F.check("Secret Power opens the red cave base", text:find(RED.found) ~= nil and F.grp() == SECRET_BASE_GROUP and F.mapn() == RED.base, text)
  awaitControl(600)

  flow("brendan")
  -- May: switch the gender, save and soft reset so Continue builds her player object, then again.
  F.w8(F.sb2() + S.SaveBlock2.playerGender, 1)
  F.check("may: save before switching", driveSave() == "done")
  softReset()
  F.idle(60)
  F.check("may: continued as May", F.boot(nil, true) and awaitControl(600) and F.grp() == SECRET_BASE_GROUP, where())
  flow("may")

  F.check("no crash", not F.crashScreen())
  F.L(string.format("  frames used: %d", emu.framecount()))
  F.finish()
end)
