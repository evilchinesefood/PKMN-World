-- Closing Pallet Town's Trainer Tips sign early still counts as reading it (#1248).
--
-- The sign's script printed its message and only then set VAR_MAP_SCENE_PALLET_TOWN_SIGN_LADY to 1.
-- A Kanto sign closes when the player walks away or presses Start, which replaces the script with
-- EventScript_CancelMessageBox, so the setvar was skipped: the sign lady kept asking the player to read
-- it, and on the next visit she stood in front of it again.
--
-- Each case puts the lady back in front of the sign (the var at 0 and
-- FLAG_PALLET_LADY_NOT_BLOCKING_SIGN clear, then a warp so the map script places her at (5,15)), reads
-- the sign with A from its west side (4,14) and then: `full` pages it to the end with A, `down` presses
-- Down and `start` presses Start while it prints (the Start menu that opens is closed with B). The box
-- must close each time, as a Kanto sign does. Then the player steps to (4,15) and talks to the lady.
-- **Oracle:** she says "Signs are useful, aren't they?", her line once the sign has been read.
--
-- Setup is debug-side: the var, the flag and the warp. A, Down, Start, B and the walk are real input.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "PalletTrainerTipsWalkAway")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local HUB = 100
local PALLET_G, PALLET_N = 37, 0
local VAR_MAP_SCENE_PALLET_TOWN_SIGN_LADY = 0xA000 + 0x49
local FLAG_PALLET_LADY_NOT_BLOCKING_SIGN = 0xA40 + 0x291
local DIR_EAST = 4
local READ = "Signs are useful, aren't they?"

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function playerObj() return S.gObjectEvents + F.r8(S.gPlayerAvatar + 5) * S.ObjectEvent.stride end
local function facing() return F.r8(playerObj() + S.ObjectEvent.facing) & 0xF end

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
local function calm()
  local c = 0
  for i = 1, 3000 do
    if hasControl() then c = c + 1 else c = 0 end
    if c >= 60 then return true end
    if not hasControl() and i % 20 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return false
end
-- The lady back in front of the sign, and the player warped to its west side.
local function reset()
  local b = { 0x16 }; le16(b, VAR_MAP_SCENE_PALLET_TOWN_SIGN_LADY); le16(b, 0)   -- setvar
  b[#b + 1] = 0x2A; le16(b, FLAG_PALLET_LADY_NOT_BLOCKING_SIGN)                    -- clearflag
  b[#b + 1] = 0x39; b[#b + 1] = PALLET_G; b[#b + 1] = PALLET_N; b[#b + 1] = 0xFF   -- warp
  le16(b, 4); le16(b, 14); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  for _ = 1, 2 do
    runScript(b)
    calm()
    local x, y = F.pos()
    if F.grp() == PALLET_G and F.mapn() == PALLET_N and x == 4 and y == 14 and hasControl() then return true end
  end
  return false
end

local function waitOpen(n) for _ = 1, n do F.idle(1); if not hasControl() then return true end end return false end
local function waitClosed(n) for _ = 1, n do F.idle(1); if hasControl() then return true end end return false end
local function faceRight()
  for _ = 1, 3 do
    F.face("Right"); F.idle(10)
    if not hasControl() then calm() end
    if facing() == DIR_EAST then return true end
  end
  return false
end
local function ladyAt(x, y)
  for _, o in ipairs(F.objdump()) do if o.x == x and o.y == y then return true end end
  return false
end

local function readSign(tag, how)
  if not F.check(tag .. ": west of the Trainer Tips sign, the lady in front of it",
    reset() and faceRight() and ladyAt(5, 15), where()) then return end
  F.press("A", 2)
  local open = waitOpen(90)
  F.idle(20)
  F.shot(tag .. "_sign")
  local closed
  if how == "full" then
    for _ = 1, 30 do
      if hasControl() then break end
      F.press("A", 2); F.idle(20)
    end
    closed = waitClosed(60)
  elseif how == "down" then
    F.press("Down", 2)
    closed = waitClosed(120)
    F.idle(10)
    F.shot(tag .. "_closed")
  else
    -- Start closes the box and opens the Start menu; the cancel script has ended once the context
    -- shuts down with the walk-away disarmed. B then closes the menu.
    F.press("Start", 2)
    closed = false
    for _ = 1, 120 do
      F.idle(1)
      if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN and F.r8(S.gMsgBoxIsCancelable) == 0 then closed = true; break end
    end
    F.idle(40)
    F.shot(tag .. "_closed")
    calm()
  end
  F.check(tag .. ": the sign opens and closes" .. (how == "full" and " after its last page" or " on " .. how),
    open and closed, where())
  if not F.check(tag .. ": stepped beside the lady, facing her",
    F.route({ { 4, 15 } }, tag .. "_to_lady") and faceRight(), where()) then return end
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  local said = ""
  for _ = 1, 240 do
    F.idle(1)
    local t = text()
    if t ~= "" then said = t end
    if said ~= "" and F.r32(S.sFirstTextPrinter) == 0 then break end
  end
  F.shot(tag .. "_lady")
  F.check(tag .. ": the lady says \"" .. READ .. "\"", said == READ, said)
  calm()
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  readSign("full", "full")
  readSign("down", "down")
  readSign("start", "start")
  F.check("no crash screen", not F.crashScreen())
  F.L(string.format("frames=%d", emu.framecount()))
  F.finish()
end)
