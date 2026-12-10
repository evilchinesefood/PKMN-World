-- Start pressed on a sign's box opens the same Start menu as Start in the field (#1246).
--
-- Closing a sign with Start used to open the old list menu through its own task, while Start in the
-- field opens the graphical menu (PW_GRAPHICAL_START_MENU) and sets FLAG_OPENED_START_MENU. At the
-- town sign of Viridian City (Kanto), Oldale Town (Hoenn) and Cherrygrove City (Johto): Start in the
-- field, facing the sign, opens a menu, which is recorded (graphical or list, and its entries) and
-- closed with B. Then the sign is read with A and Start pressed while its text prints, and in Kanto
-- the sign is also walked into before Start. **Oracle:** the sign's box is gone, the menu that opens
-- is the field's kind with the same entries, FLAG_OPENED_START_MENU (cleared first) is set, and B
-- closes the menu back to the field. The check compares with whatever the field opens, so it holds
-- with the graphical menu configured on or off.
--
-- Setup is debug-side: scripted warps and clearing the flag. Start, A, B and the walk are real input.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "StartFromSignMenu")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local HUB = 100
local FLAG_OPENED_START_MENU = 0xDC7
local DIR_NORTH = 2

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function playerObj() return S.gObjectEvents + F.r8(S.gPlayerAvatar + 5) * S.ObjectEvent.stride end
local function facing() return F.r8(playerObj() + S.ObjectEvent.facing) & 0xF end
local function flagSet(id) return F.r8(F.sb1() + S.SaveBlock1.flags + id // 8) & (1 << (id % 8)) ~= 0 end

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
local function calm()
  local c = 0
  for i = 1, 3000 do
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

-- ---- the menus ----------------------------------------------------------------------------------
local function clear()
  for _ = 1, 200 do if hasControl() then break end F.press("B", 2); F.idle(20) end
  F.idle(10)
end
-- Face the sign; holding Up into it reads it, so a box that opens on the turn is closed first.
local function faceSign()
  for _ = 1, 3 do
    F.face("Up"); F.idle(10)
    if not hasControl() then clear() end
    if facing() == DIR_NORTH then return true end
  end
  return false
end
-- The open Start menu: "graphical" or "list" with its entries, or nil.
local function menu()
  local p = F.r32(S.sUsmState)
  if S.sUsmMemory ~= 0 and F.r32(S.sUsmMemory) ~= 0 and p >= 0x02000000 and p < 0x02040000 then
    local n, ids = F.r8(p + 23), {}
    for i = 0, n - 1 do ids[#ids + 1] = F.r8(p + 11 + i) end
    return "graphical " .. table.concat(ids, ",")
  end
  if F.taskLive(S.StartMenuTask) or F.taskLive(S.Task_ShowStartMenu) then
    local n, ids = F.r8(S.sNumStartMenuActions), {}
    for i = 0, n - 1 do ids[#ids + 1] = F.r8(S.sCurrentStartMenuActions + i) end
    return "list " .. table.concat(ids, ",")
  end
  return nil
end
local function waitMenu(n)
  for _ = 1, n do F.idle(1); if menu() then F.idle(30); return menu() end end
  return nil
end
local function closeMenu()
  for _ = 1, 20 do
    if not menu() and hasControl() then return true end
    F.press("B", 2); F.idle(30)
  end
  return not menu() and hasControl()
end

local function signStart(tag, region, g, n, x, y, how)
  if not F.check(tag .. ": below the " .. region .. " sign, facing it", warpXY(g, n, x, y) and faceSign(), where()) then return end
  F.press("Start", 2)
  local field = waitMenu(120)
  F.shot(tag .. "_field_menu")
  F.check(tag .. ": Start in the field opens a menu", field ~= nil, tostring(field))
  F.check(tag .. ": B closes it", closeMenu(), where())
  clearflag(FLAG_OPENED_START_MENU)
  if how == "walk" then
    F.face("Down"); F.idle(10); clear()
    F.press("Up", 40)
  else
    F.press("A", 2)
  end
  local open = false
  for _ = 1, 120 do F.idle(1); if not hasControl() then open = true; break end end
  F.idle(30)
  F.shot(tag .. "_sign")
  F.press("Start", 2)
  local fromSign = waitMenu(180)
  F.shot(tag .. "_sign_menu")
  F.check(tag .. ": " .. (how == "walk" and "walked into" or "read with A") .. ", Start on the " .. region
    .. " sign's box opens the field's Start menu", open and field ~= nil and fromSign == field
    and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN and F.r8(S.gMsgBoxIsCancelable) == 0,
    string.format("open=%s field=%s sign=%s", tostring(open), tostring(field), tostring(fromSign)))
  F.check(tag .. ": and counts as opening the Start menu", flagSet(FLAG_OPENED_START_MENU), where())
  F.check(tag .. ": B closes it back to the field", closeMenu(), where())
  clear()
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  signStart("k_sign", "Kanto", 37, 1, 20, 17, "A")
  signStart("k_walk", "Kanto", 37, 1, 20, 17, "walk")
  signStart("h_sign", "Hoenn", 0, 10, 11, 10, "A")
  signStart("j_sign", "Johto", 75, 1, 51, 13, "A")
  F.check("no crash screen", not F.crashScreen())
  F.L(string.format("frames=%d", emu.framecount()))
  F.finish()
end)
