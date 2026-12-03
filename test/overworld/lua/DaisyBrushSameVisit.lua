-- DAISY's grooming brush lies on her table once she has handed over the TOWN MAP and the player has a
-- Hall of Fame entry (#920). A champion of another region can walk in with the hand-over still
-- pending. The brush sign answers as soon as the map changes hands, so the brush has to be drawn in
-- that same visit, not only on the next map load.
--
-- Real input: every talk to DAISY, the walk from her to the table and every read of the table.
-- Round 1 has no Hall of Fame entry: the hand-over must leave the table bare and silent.
-- Round 2 has one: the table is bare and silent while the hand-over is pending, then the map is
-- handed over and the brush must be on the table and readable at once, and still there after
-- leaving and coming back. (The hand-over cannot be refused for room: the Key Items pocket has a
-- slot for every key item in the game.)
-- Setup only: the flags and the scene var a story beat leaves, the Bag contents, the warps.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/DaisyBrushSameVisit.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "DaisyBrushSameVisit")

local CONTEXT_SHUTDOWN = 2
local MAP_GROUP, MAP_NUM = 38, 2 -- MAP_PALLET_TOWN_RIVALS_HOUSE
local FLAG_SYS_GAME_CLEAR, FLAG_HIDE_TOWN_MAP = 0x94C, 0xA79
local VAR_SCENE = 0xA031 -- VAR_MAP_SCENE_PALLET_TOWN_RIVALS_HOUSE
local ITEM_TOWN_MAP = 713
local METATILE_BRUSH = 0x33A
local BRUSH_X, BRUSH_Y = 7, 4
local BUF = S.gStringVar4 + 900

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(bytes)
  for i, v in ipairs(bytes) do F.w8(BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function settle() for _ = 1, 300 do F.idle(1); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then return end end end
local function op(code, id, v)
  local b = { code, id & 0xFF, id >> 8 }
  if v then b[#b + 1] = v & 0xFF; b[#b + 1] = v >> 8 end
  b[#b + 1] = 0x02
  runScript(b); settle()
end
local function setflag(id) op(0x29, id) end
local function clearflag(id) op(0x2A, id) end
local function setvar(id, v) op(0x16, id, v) end
local function getvar(id) runScript({ 0x19, 0x04, 0x80, id & 0xFF, id >> 8, 0x02 }); settle(); return F.r16(S.gSpecialVar_0x8004) end
local function removeItem(id) op(0x45, id, 1) end
local function hasItem(id) op(0x47, id, 1); return F.r16(S.gSpecialVar_Result) == 1 end
local function warp(g, n, x, y)
  runScript({ 0x39, g, n, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(40); return true end
  end
  return false
end
local function tile(x, y)
  local w = F.r32(S.gBackupMapLayout)
  local map = F.r32(S.gBackupMapLayout + 8)
  return F.r16(map + 2 * ((x + 7) + w * (y + 7))) & 0x3FF
end
-- The field's three tilemaps as the screen has them (BG1 to BG3 screen blocks in VRAM).
local function screenHash()
  local h = 0
  for a = 0x0600E000, 0x0600F7FC, 4 do h = (h * 31 + F.r32(a)) & 0xFFFFFFFF end
  return h
end
local function decode(addr)
  local out = {}
  for i = 0, 300 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0x1B then out[#out + 1] = "e"
    elseif c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = "|"
    else out[#out + 1] = "." end
  end
  return table.concat(out)
end

-- A on what the player faces, paged with A until control returns. Returns every text shown.
local function talk()
  local seen, last = {}, nil
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  for i = 1, 4000 do
    if i > 40 and hasControl() then break end
    local t = decode(S.gStringVar4)
    if t ~= "" and t ~= last then seen[#seen + 1] = t; last = t end
    joypad.set(i % 30 == 0 and { A = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  F.idle(10)
  return table.concat(seen, " // ")
end

-- From DAISY's north side walk to the tile north of the brush and read the table.
local function readTable(tag)
  F.step("Right"); F.step("Right")
  local x, y = F.pos()
  F.face("Down"); F.idle(10)
  local text = talk()
  F.L(string.format("  %s: at (%d,%d) table tile %03X text [%s]", tag, x, y, tile(BRUSH_X, BRUSH_Y), text))
  F.check(tag .. ": stood north of the brush", x == BRUSH_X and y == BRUSH_Y - 1, x .. "," .. y)
  return text
end

local function enter(tag)
  F.check(tag .. ": stand north of DAISY", warp(MAP_GROUP, MAP_NUM, 5, 3))
  F.face("Down"); F.idle(10)
end

local function handOver(tag, wantBrush)
  local before = screenHash()
  local text = talk()
  F.L("  " .. tag .. ": DAISY [" .. text .. "]")
  F.check(tag .. ": DAISY hands over the TOWN MAP", hasItem(ITEM_TOWN_MAP) and getvar(VAR_SCENE) == 2, "scene " .. getvar(VAR_SCENE))
  F.idle(20)
  F.shot(tag .. "_handed_over")
  local drawn = screenHash() ~= before
  if wantBrush then
    F.check(tag .. ": the brush is on the table in the same visit", tile(BRUSH_X, BRUSH_Y) == METATILE_BRUSH, string.format("%03X", tile(BRUSH_X, BRUSH_Y)))
    F.check(tag .. ": the screen was redrawn with it", drawn)
  else
    F.check(tag .. ": the table stays bare", tile(BRUSH_X, BRUSH_Y) ~= METATILE_BRUSH and not drawn, string.format("%03X", tile(BRUSH_X, BRUSH_Y)))
  end
  local read = readTable(tag)
  F.shot(tag .. "_table")
  if wantBrush then
    F.check(tag .. ": the table reads as the grooming brush", read:find("grooming brush") ~= nil, read)
  else
    F.check(tag .. ": the table says nothing", read == "", read)
  end
  F.check(tag .. ": no crash and control returns", F.crashScreen() == nil and hasControl())
end

local function pending()
  setvar(VAR_SCENE, 1)
  clearflag(FLAG_HIDE_TOWN_MAP)
  if hasItem(ITEM_TOWN_MAP) then removeItem(ITEM_TOWN_MAP) end
  return getvar(VAR_SCENE) == 1 and not hasItem(ITEM_TOWN_MAP)
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  local hx, hy = F.pos()
  local hg, hn = F.grp(), F.mapn()

  -- Round 1: no Hall of Fame entry.
  clearflag(FLAG_SYS_GAME_CLEAR)
  F.check("plain: hand-over pending", pending())
  enter("plain")
  F.check("plain: the table is bare on entry", tile(BRUSH_X, BRUSH_Y) ~= METATILE_BRUSH)
  handOver("plain", false)

  -- Round 2: a champion of another region, hand-over pending again.
  F.check("leave", warp(hg, hn, hx, hy))
  setflag(FLAG_SYS_GAME_CLEAR)
  F.check("champion: hand-over pending", pending())
  enter("champion")
  F.check("champion: the table is bare on entry", tile(BRUSH_X, BRUSH_Y) ~= METATILE_BRUSH)
  local read = readTable("pending")
  F.check("pending: the table says nothing before the hand-over", read == "", read)
  F.step("Left"); F.step("Left"); F.face("Down"); F.idle(10)
  handOver("champion", true)

  F.check("leave again", warp(hg, hn, hx, hy))
  F.check("re-enter", warp(MAP_GROUP, MAP_NUM, 5, 3))
  F.shot("reentered")
  F.check("re-entered: the brush is still on the table", tile(BRUSH_X, BRUSH_Y) == METATILE_BRUSH, string.format("%03X", tile(BRUSH_X, BRUSH_Y)))
  F.finish()
end)
