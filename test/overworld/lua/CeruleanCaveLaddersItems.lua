-- Every Cerulean Cave ladder both ways, every item ball and the way out, on real input. The player
-- enters by the front door, then for each of the seven ladders (six 1F to 2F, one 1F to B1F)
-- stands beside it, steps on, must land on the paired ladder on the far floor, steps off and back
-- on and must return to the ladder it left. Each of the eight item balls is picked up by talk:
-- its FLAG_KANTO slice flag must set and the found-item text must name it. The front door then
-- leads back out below the cave mouth and the ledge walk continues.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "CeruleanCaveLaddersItems")

local HUB = 100
local KANTO = 37
local CERULEAN = 3
local G = 35
local F1, F2, B1 = 72, 73, 74
local NAMES = { [F1] = "1F", [F2] = "2F", [B1] = "B1F" }
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local REGION_KANTO = 1
local FLAG_KANTO_BASE = 0xA40
local FLAG_HIDE_GUARD = 0xA40 + 0x5C
local VAR_REPEL_STEP_COUNT = 0x4021
local OPP = { Up = "Down", Down = "Up", Left = "Right", Right = "Left" }

-- { from map, ladder x, y, approach dir (from the free tile beside it), to map, landing x, y,
--   free side of the landing ladder }
local LADDERS = {
  { F1, 34, 2, "Up", F2, 33, 4, "Left" },
  { F1, 10, 2, "Right", F2, 13, 4, "Left" },
  { F1, 5, 15, "Left", F2, 7, 14, "Left" },
  { F1, 30, 10, "Up", F2, 26, 9, "Left" },
  { F1, 24, 11, "Up", F2, 23, 10, "Left" },
  { F1, 2, 4, "Up", F2, 5, 6, "Left" },
  { F1, 1, 7, "Left", B1, 5, 7, "Right" },
}
-- { map, item x, y, stand x, y, face, flag }
local ITEMS = {
  { F1, 7, 3, 7, 4, "Up", 0x1B2, "Nugget" },
  { F1, 11, 16, 10, 16, "Right", 0x1B3, "Full Restore" },
  { F1, 25, 5, 25, 6, "Up", 0x1B1, "Max Elixir" },
  { F2, 9, 18, 8, 18, "Right", 0x1B5, "PP Up" },
  { F2, 29, 16, 29, 15, "Down", 0x1B6, "Ultra Ball" },
  { F2, 33, 12, 33, 11, "Down", 0x1B4, "Full Restore" },
  { B1, 31, 9, 31, 8, "Down", 0x1B8, "Ultra Ball" },
  { B1, 32, 2, 33, 2, "Left", 0x1B7, "Max Revive" },
}
local DELTA = { Up = { 0, -1 }, Down = { 0, 1 }, Left = { -1, 0 }, Right = { 1, 0 } }

local SCRIPT_BUF = S.gStringVar4 + 960
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function setFlag(n, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + n // 8, 1 << (n % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function getFlag(n) return (F.r8(F.sb1() + S.SaveBlock1.flags + n // 8) & (1 << (n % 8))) ~= 0 end
local function setVar(id, v) F.w16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2, v) end
local function setKanto()
  F.w32(S.gCurrentRegion, REGION_KANTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_KANTO)
  for i = 0, 7 do setFlag(FLAG_KANTO_BASE + 0x0B + i, true) end
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function onMap(g, m) return F.grp() == g and F.mapn() == m end
local function at(g, m, x, y)
  local px, py = F.pos()
  return onMap(g, m) and px == x and py == y
end
local function where()
  local x, y = F.pos()
  return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y)
end
local function settle()
  for _ = 1, 400 do
    if hasControl() then F.idle(30); if hasControl() then return true end end
    if F.reportCrash("settle") then return false end
    F.idle(4)
  end
  return false
end
local function warpXY(g, m, x, y)
  runScript({ 0x39, g, m, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 900 do
    F.idle(2)
    if at(g, m, x, y) and hasControl() then F.idle(60); return true end
  end
  return false
end
local function move(dir)
  local x0, y0 = F.pos()
  local g0, m0 = F.grp(), F.mapn()
  for _ = 1, 30 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 or F.grp() ~= g0 or F.mapn() ~= m0 then F.idle(24); return true end
  end
  F.idle(10)
  return false
end
local function decode(addr, max)
  local out = {}
  for i = 0, (max or 200) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0x00 or c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    else out[#out + 1] = "." end
  end
  return table.concat(out)
end
local function talk(budget)
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  local seen = {}
  for _ = 1, budget or 60 do
    F.idle(20)
    local t = decode(S.gStringVar4, 220)
    if t ~= "" and seen[#seen] ~= t then seen[#seen + 1] = t end
    if hasControl() then break end
    F.press("A", 2)
  end
  F.idle(30)
  return table.concat(seen, " || ")
end
-- Step onto a ladder and wait until the far floor hands back control.
local function climb(dir)
  local g0, m0 = F.grp(), F.mapn()
  move(dir)
  for _ = 1, 300 do
    if not onMap(g0, m0) and hasControl() then F.idle(30); return true end
    if F.reportCrash("climb") then return false end
    F.idle(4)
  end
  return false
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  setKanto(); instantText()
  setFlag(FLAG_HIDE_GUARD, true)

  -- In through the front door.
  F.check("warp below the cave mouth", warpXY(KANTO, CERULEAN, 1, 13), where())
  climb("Up")
  F.check("walked into 1F", at(G, F1, 33, 21), where())
  F.shot("1f_arrive")

  for i, l in ipairs(LADDERS) do
    local from, lx, ly, dir, to, tx, ty, side = table.unpack(l)
    local tag = string.format("%s(%d,%d)->%s(%d,%d)", NAMES[from], lx, ly, NAMES[to], tx, ty)
    local d = DELTA[dir]
    setVar(VAR_REPEL_STEP_COUNT, 250)
    F.check(tag .. " stand beside the ladder", warpXY(G, from, lx - d[1], ly - d[2]), where())
    F.check(tag .. " climb", climb(dir) and at(G, to, tx, ty), where())
    F.shot("ladder" .. i)
    move(side)
    F.check(tag .. " back", climb(OPP[side]) and at(G, from, lx, ly), where())
  end

  for i, it in ipairs(ITEMS) do
    local m, ix, iy, sx, sy, face, flag, name = table.unpack(it)
    local tag = string.format("%s %s (%d,%d)", NAMES[m], name, ix, iy)
    F.check(tag .. " stand by the ball", warpXY(G, m, sx, sy), where())
    F.face(face)
    local txt = talk(40)
    F.L("  " .. tag .. ": " .. txt)
    F.check(tag .. " picked up", getFlag(FLAG_KANTO_BASE + flag) and txt:find(name, 1, true) ~= nil, txt)
    F.check(tag .. " control back", hasControl(), where())
  end
  F.shot("items_done")

  -- Out the front door.
  F.check("back at the cave entrance", warpXY(G, F1, 33, 20), where())
  move("Down")
  for _ = 1, 30 do joypad.set({ Down = true }); emu.frameadvance() end
  settle()
  F.check("left the cave and stepped out below the mouth", at(KANTO, CERULEAN, 1, 13), where())
  F.check("walk on along the ledge", move("Down") and at(KANTO, CERULEAN, 1, 14), where())
  F.shot("outside")
  F.L("  frames " .. emu.framecount())
  F.finish()
end)
