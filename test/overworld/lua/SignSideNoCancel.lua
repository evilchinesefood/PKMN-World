-- A north-only sign faced from the side must not leave the next script cancelable (#1247).
--
-- GetInteractedBackgroundEventScript armed the sign walk-away (gMsgBoxIsCancelable and its 6-frame
-- timer) for any bg event on a signpost tile before it checked the event's facing. Pressing A at a
-- BG_EVENT_PLAYER_FACING_NORTH sign from its side runs no script, so nothing released the flag, and the
-- next script the player started could be cut off by a D-pad press or Start. Once #1244 tagged the
-- Hoenn Pokemon Center and Mart signs as signposts, 59 such signs could do this.
--
-- In Oldale Town: the Mart sign (16,6) is read from below with A and Down closes it (the walk-away the
-- tag is for). Then the player stands at its east side (17,6), faces it and presses A: no box opens,
-- and the walk-away must not be armed. The player walks to the Mart employee (at (13,14) until he has
-- given his Potion), talks to him from below and presses Down while his first line is up. **Oracle:** the line stays up (the script is not
-- cancelled), and paging on, the employee walks the player to the Mart and gives the Potion
-- (FLAG_RECEIVED_POTION_OLDALE, set after the giveitem). Cancelled, the script ended after
-- setting FLAG_TEMP_1 and starting the follow-me music, so he kept the Potion until the map reloaded.
--
-- Setup is debug-side: the warp and clearing the Potion flag. A, Down, the walk and the paging are
-- real input.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "SignSideNoCancel")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local HUB = 100
local OLDALE_G, OLDALE_N = 0, 10
local FLAG_RECEIVED_POTION_OLDALE = 0x84
local FLAG_TEMP_1 = 0x1
local DIR_NORTH, DIR_EAST, DIR_WEST = 2, 4, 3

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function playerObj() return S.gObjectEvents + F.r8(S.gPlayerAvatar + 5) * S.ObjectEvent.stride end
local function facing() return F.r8(playerObj() + S.ObjectEvent.facing) & 0xF end
local function flagSet(id) return F.r8(F.sb1() + S.SaveBlock1.flags + id // 8) & (1 << (id % 8)) ~= 0 end
local function cancelable() return F.r8(S.gMsgBoxIsCancelable) ~= 0 end

-- ---- setup only ---------------------------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function runScript(bytes)
  for i = 1, 3000 do
    if hasControl() then break end
    if i % 20 == 0 then F.press("B", 2) else F.idle(1) end
  end
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 300 do F.idle(1); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then break end end
end
local function clearflag(id) local b = { 0x2A }; le16(b, id); b[#b + 1] = 0x02; runScript(b) end
-- B until the field has been free for 60 frames (pages any message on the way).
local function calm(limit)
  local c = 0
  for i = 1, limit or 3000 do
    if hasControl() then c = c + 1 else c = 0 end
    if c >= 60 then return true end
    if not hasControl() and i % 20 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return false
end
local function warpXY(g, n, x, y)
  for _ = 1, 2 do
    local b = { 0x39, g, n, 0xFF }
    le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
    runScript(b)
    calm()
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then return true end
  end
  return false
end

local function waitOpen(n) for _ = 1, n do F.idle(1); if not hasControl() then return true end end return false end
local function waitClosed(n) for _ = 1, n do F.idle(1); if hasControl() then return true end end return false end
local function faceTo(dir, want)
  for _ = 1, 3 do
    F.face(dir); F.idle(10)
    if not hasControl() then calm() end
    if facing() == want then return true end
  end
  return false
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end

  -- The Mart sign still reads from below and closes on Down.
  local ok = warpXY(OLDALE_G, OLDALE_N, 16, 7) and faceTo("Up", DIR_NORTH)
  F.check("below the Oldale Mart sign, facing it", ok, where())
  F.press("A", 2)
  local open = waitOpen(90)
  F.idle(30)
  F.shot("mart_sign_open")
  F.press("Down", 2)
  local closed = waitClosed(120)
  F.idle(10)
  F.check("the Mart sign read from below closes on Down", open and closed and not cancelable(), where())
  calm()

  -- From its side: A runs nothing and must not arm the walk-away.
  clearflag(FLAG_RECEIVED_POTION_OLDALE)
  ok = warpXY(OLDALE_G, OLDALE_N, 17, 6) and faceTo("Left", DIR_WEST)
  F.check("east of the Oldale Mart sign, facing it", ok, where())
  F.press("A", 2)
  local opened = waitOpen(60)
  F.shot("mart_sign_side")
  F.check("A at the north-only sign from its side opens nothing", not opened, where())
  F.check("and leaves the sign walk-away unarmed", not cancelable(), "gMsgBoxIsCancelable=" .. F.r8(S.gMsgBoxIsCancelable))

  -- The next script: the Mart employee's walk to the Mart.
  ok = F.route({ { 17, 10 }, { 12, 10 }, { 12, 15 }, { 13, 15 } }, "to_employee") and faceTo("Up", DIR_NORTH)
  F.check("walked below the Mart employee, facing him", ok, where())
  F.press("A", 2)
  local talking = waitOpen(60)
  F.idle(40)
  F.shot("employee_line")
  F.press("Down", 2)
  F.idle(60)
  F.shot("employee_after_down")
  F.check("Down while the employee's first line is up leaves it up",
    talking and not hasControl() and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN,
    string.format("%s ctx=%d temp1=%s", where(), F.r8(S.sGlobalScriptContextStatus), tostring(flagSet(FLAG_TEMP_1))))
  calm(4000)
  F.shot("employee_done")
  F.check("the employee walks the player to the Mart and gives the Potion", flagSet(FLAG_RECEIVED_POTION_OLDALE),
    string.format("%s potion flag=%s temp1=%s", where(), tostring(flagSet(FLAG_RECEIVED_POTION_OLDALE)), tostring(flagSet(FLAG_TEMP_1))))

  F.check("no crash screen", not F.crashScreen())
  F.L(string.format("frames=%d", emu.framecount()))
  F.finish()
end)
