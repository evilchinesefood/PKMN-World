-- The Cerulean Cave guard keeps the cave shut until the Sevii quest is done, met on foot. The
-- player walks Route 4's top path east into Cerulean and up to the guard before the Hall of Fame
-- and again as Champion with the Sevii quest open: both times the guard answers and the cave tile
-- will not take a step. Then the player hands Celio the Sapphire in the One Island Pokemon Center
-- by real talk, which must set FLAG_HIDE_CERULEAN_CAVE_GUARD, and walks the same path back: the
-- guard's tile is empty and the step north enters Cerulean Cave 1F. FireRed hides the guard in the
-- same Celio scene (pokefirered OneIsland_PokemonCenter_1F/scripts.inc), not at the League.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "CeruleanCaveGuardGate")

local HUB = 100
local KANTO = 37
local CERULEAN, ROUTE4, ROUTE24 = 3, 22, 43
local ONE_PC = { 64, 0 }
local CAVE1F = { 35, 72 }
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local PARTY_SIZE = 6
local REGION_KANTO = 1
local FLAG_KANTO_BASE = 0xA40
local FLAG_HIDE_GUARD = 0xA40 + 0x5C
local FLAG_HIDE_BILL = 0xA40 + 0x72
local FLAG_RECOVERED_SAPPHIRE = 0xA40 + 0x2DC
local FLAG_KANTO_CHAMPION = 0xA40 + 0x08
local FLAG_SYS_GAME_CLEAR = 0x948 + 0x4
local VAR_SCENE_ONE_PC = 0x4F
local ITEM_SAPPHIRE = 757
local SPECIES_LAPRAS, MOVE_SURF = 131, 57
local GUARD_LOCALID = 12

local SCRIPT_BUF = S.gStringVar4 + 960
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
  return F.r8(S.gPartiesCount)
end
local function addItem(id, n)
  runScript({ 0x44, id & 0xFF, id >> 8, n or 1, 0, 0x02 }); F.idle(30)
end
local function setFlag(n, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + n // 8, 1 << (n % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function getFlag(n) return (F.r8(F.sb1() + S.SaveBlock1.flags + n // 8) & (1 << (n % 8))) ~= 0 end
local function setKVar(slice, v) F.w16(F.sb3() + S.SaveBlock3.regionVars + 2 * slice, v) end
local function getKVar(slice) return F.r16(F.sb3() + S.SaveBlock3.regionVars + 2 * slice) end
local function setKanto()
  F.w32(S.gCurrentRegion, REGION_KANTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_KANTO)
  for i = 0, 7 do setFlag(FLAG_KANTO_BASE + 0x0B + i, true) end
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function where()
  local x, y = F.pos()
  return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y)
end
local function warpXY(g, m, x, y)
  runScript({ 0x39, g, m, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 900 do
    F.idle(2)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == m and px == x and py == y and hasControl() then F.idle(60); return true end
  end
  return false
end
local function decode(addr, max)
  local out = {}
  for i = 0, (max or 200) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xB0 then out[#out + 1] = "~"
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xAC then out[#out + 1] = "?"
    elseif c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " / "
    else out[#out + 1] = string.format("<%02X>", c) end
  end
  return table.concat(out)
end
local function objAt(x, y)
  local list = {}
  for _, o in ipairs(F.objdump()) do
    if o.x == x and o.y == y then
      local a = S.gObjectEvents + o.i * S.ObjectEvent.stride
      list[#list + 1] = string.format("slot%d lid=%d map=%d.%d gfx=%d inv=%d", o.i, F.r8(a + S.ObjectEvent.localId),
        F.r8(a + S.ObjectEvent.localId + 2), F.r8(a + S.ObjectEvent.localId + 1), F.r16(a + S.ObjectEvent.graphicsId),
        (F.r8(a + S.ObjectEvent.flags1) >> 5) & 1)
    end
  end
  return list
end
local function dumpObjs(tag)
  for _, o in ipairs(F.objdump()) do
    local a = S.gObjectEvents + o.i * S.ObjectEvent.stride
    F.L(string.format("  obj %s slot%d (%d,%d) lid=%d map=%d.%d gfx=%d inv=%d", tag, o.i, o.x, o.y,
      F.r8(a + S.ObjectEvent.localId), F.r8(a + S.ObjectEvent.localId + 2), F.r8(a + S.ObjectEvent.localId + 1),
      F.r16(a + S.ObjectEvent.graphicsId), (F.r8(a + S.ObjectEvent.flags1) >> 5) & 1))
  end
end
local function talk(budget)
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  local seen = {}
  for _ = 1, budget or 60 do
    F.idle(20)
    local t = decode(S.gStringVar4, 220)
    if t ~= "" and seen[#seen] ~= t then seen[#seen + 1] = t end
    if hasControl() and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then break end
    F.press("A", 2)
  end
  F.idle(30)
  return table.concat(seen, " || ")
end
local function walkTo(x, y, tag)
  return F.route({ { x, y } }, tag)
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  setKanto(); instantText()
  createMon(SPECIES_LAPRAS, 60, { MOVE_SURF })

  -- 1. Before the Hall of Fame: walk east along Route 4's top path to the guard.
  F.check("warp to Route 4 top path", warpXY(KANTO, ROUTE4, 96, 4), where())
  dumpObjs("route4-pre")
  F.check("walk into Cerulean beside the cave", F.route({ { 107, 4 } }, "r4east") and F.step("Right") and F.step("Right"), where())
  dumpObjs("cerulean-pre")
  F.face("Up")
  F.shot("pre_guard")
  local txt = talk()
  F.L("  guard text: " .. txt)
  F.check("guard answers before the Hall of Fame", txt:find("CERULEAN CAVE") ~= nil, txt)
  F.check("cannot step into the cave", not F.step("Up") and F.grp() == KANTO and F.mapn() == CERULEAN, where())

  -- 2. Champion, Sevii not done: the guard stays.
  setFlag(FLAG_KANTO_CHAMPION, true); setFlag(FLAG_SYS_GAME_CLEAR, true)
  F.check("warp to Route 4 top path (champion)", warpXY(KANTO, ROUTE4, 96, 4), where())
  F.check("walk back to the guard (champion)", F.route({ { 107, 4 } }, "r4east2") and F.step("Right") and F.step("Right"), where())
  F.face("Up")
  local txt2 = talk()
  F.check("guard still there after the Hall of Fame", txt2:find("CERULEAN CAVE") ~= nil, txt2)

  -- 3. Give Celio the Sapphire by talking to him.
  setKVar(VAR_SCENE_ONE_PC, 5)
  setFlag(FLAG_RECOVERED_SAPPHIRE, true); setFlag(FLAG_HIDE_BILL, true)
  addItem(ITEM_SAPPHIRE)
  F.check("warp to One Island Center", warpXY(ONE_PC[1], ONE_PC[2], 9, 8), where())
  dumpObjs("onepc")
  F.check("walk below Celio", F.route({ { 9, 7 }, { 15, 7 } }, "celio"), where())
  F.face("Up")
  local ctext = talk(120)
  F.L("  celio text: " .. ctext)
  F.shot("celio_after")
  F.check("guard hide flag set by Celio", getFlag(FLAG_HIDE_GUARD), "scene=" .. getKVar(VAR_SCENE_ONE_PC))

  -- 4. After the Sevii quest, walk the same Route 4 path.
  F.check("warp to Route 4 top path (after)", warpXY(KANTO, ROUTE4, 96, 4), where())
  F.check("walk to Route 4's east end", F.route({ { 107, 4 } }, "r4east3"), where())
  dumpObjs("route4-after")
  F.shot("route4_east_after")
  F.step("Right"); F.step("Right")
  dumpObjs("cerulean-after")
  local occ = objAt(1, 13)
  F.check("nothing stands on the guard's tile after the Sevii quest", #occ == 0, table.concat(occ, "; "))
  F.check("at (1,14)", select(1, F.pos()) == 1, where())
  F.shot("cerulean_after")
  F.step("Up"); F.step("Up"); F.idle(200)
  F.check("walked into Cerulean Cave 1F", F.grp() == CAVE1F[1] and F.mapn() == CAVE1F[2], where())
  F.shot("cave_1f")
  F.L("  frames " .. emu.framecount())
  F.finish()
end)
