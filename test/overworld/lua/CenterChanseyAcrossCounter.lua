-- The Chansey beside the nurse in every Pokemon Center answers when the player talks to it across
-- the counter, as the nurse does.
--
-- The Chansey attendant (EventScript_PkmnCenterChansey) stands behind the counter at (8,2), so the
-- player can only reach it from (8,4), across the counter cell (8,3). Talking across a counter needs
-- that cell's metatile to carry MB_COUNTER. The FRLG and Johto center counters carry it on every
-- cell; the Emerald counter (LAYOUT_POKEMON_CENTER_1F and the Lavaridge layout) carries it only in
-- front of the nurse, so in Hoenn A at the Chansey did nothing.
--
-- Every Hoenn center with the attendant (16 maps on the shared layout and Lavaridge's), with Viridian
-- (Kanto), Cherrygrove (Johto) and the Hub as controls. A warp puts the player on the spot; the turn
-- and the A press are real input. Oracle: the box opens with "CHANSEY: Chaan! Sii!", the cry plays,
-- and control comes back after the box closes.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "CenterChanseyAcrossCounter")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end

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
-- warp G N 0xFF X Y; waitstate; end
local function warpXY(g, n, x, y)
  local b = { 0x39, g, n, 0xFF }
  le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 900 do
    F.idle(2)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(30); return true end
  end
  return false
end

-- "CHANSEY: Chaan! Sii!" in the game's charmap.
local function enc(s)
  local t = {}
  for i = 1, #s do
    local c = s:sub(i, i)
    if c:match("%u") then t[#t + 1] = 0xBB + c:byte() - 65
    elseif c:match("%l") then t[#t + 1] = 0xD5 + c:byte() - 97
    elseif c == " " then t[#t + 1] = 0x00
    elseif c == ":" then t[#t + 1] = 0xF0
    elseif c == "!" then t[#t + 1] = 0xAB end
  end
  return t
end
local CRY_LINE = enc("CHANSEY: Chaan! Sii!")
local function showsCryLine()
  for i, b in ipairs(CRY_LINE) do if F.r8(S.gStringVar4 + i - 1) ~= b then return false end end
  return F.r8(S.gStringVar4 + #CRY_LINE) == 0xFF
end
-- A cry or any sound effect on the SE players.
local function sePlaying()
  for _, p in ipairs({ S.gMPlayInfo_SE1, S.gMPlayInfo_SE2 }) do
    if (F.r32(p + 4) & 0xFFFF) ~= 0 and F.r32(p) ~= 0 then return true end
  end
  return false
end

local CENTERS = {
  { "oldale", 2, 2 }, { "dewford", 3, 1 }, { "lavaridge", 4, 5 }, { "fallarbor", 5, 4 },
  { "verdanturf", 6, 4 }, { "pacifidlog", 7, 0 }, { "petalburg", 8, 4 }, { "slateport", 9, 11 },
  { "mauville", 10, 5 }, { "rustboro", 11, 5 }, { "fortree", 12, 2 }, { "lilycove", 13, 6 },
  { "mossdeep", 14, 3 }, { "sootopolis", 15, 2 }, { "evergrande", 16, 12 }, { "frontier", 26, 53 },
  { "viridian", 39, 4 }, { "cherrygrove", 77, 0 },
  { "hub", 100, 0, 14, 12 },
}

local function talk(c)
  local tag, g, n, x, y = c[1], c[2], c[3], c[4] or 8, c[5] or 4
  if not F.check(tag .. ": stand two below the Chansey", warpXY(g, n, x, y), where()) then return end
  F.face("Up"); F.idle(20)
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  local opened, line, cry = false, false, false
  for _ = 1, 240 do
    F.idle(1)
    if not hasControl() then opened = true end
    if showsCryLine() then line = true end
    if sePlaying() then cry = true end
    if line and cry then break end
  end
  F.idle(30)
  F.shot(tag)
  F.check(tag .. ": A across the counter opens the Chansey's box", opened and line, string.format("opened=%s line=%s %s", tostring(opened), tostring(line), where()))
  F.check(tag .. ": the cry plays", cry, "")
  for _ = 1, 60 do if hasControl() then break end F.press("A", 2); F.idle(30) end
  F.check(tag .. ": control returns", hasControl(), where())
end

F.boot(100)
for _, c in ipairs(CENTERS) do talk(c) end
F.L(string.format("frames=%d", emu.framecount()))
F.finish()
