-- The Cerulean Cave guard cannot be got around by water or by air. The player surfs south from
-- Route 24's west bank down the river to the ledge below the cave, one tile per press because
-- surfing outpaces F.route's held steps, and the guard still answers and blocks. With the Sky
-- Charm the player flies from Route 24 over the cave mouth, lands on the mouth tile itself and
-- pushes north (the cave must not open past the guard), cannot land on the guard, and lands on the
-- ledge to meet him. After the Sevii quest hides the guard, the Surf route walks into the cave and
-- a Sky Charm landing on the guard's old tile does too.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "CeruleanCaveGuardSurfSkyCharm")

local HUB = 100
local KANTO = 37
local CERULEAN, ROUTE24 = 3, 43
local CAVE1F = { 35, 72 }
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local PARTY_SIZE = 6
local REGION_KANTO = 1
local FLAG_KANTO_BASE = 0xA40
local FLAG_HIDE_GUARD = 0xA40 + 0x5C
local VAR_REPEL_STEP_COUNT = 0x4021
local ITEM_SKY_CHARM = 891
local SPECIES_LAPRAS, MOVE_SURF = 131, 57
local PLAYER_AVATAR_FLAG_SURFING = 1 << 3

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
end
local function addItem(id, n) runScript({ 0x44, id & 0xFF, id >> 8, n or 1, 0, 0x02 }); F.idle(30) end
local function setFlag(n, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + n // 8, 1 << (n % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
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
local function flying() return F.r8(S.sFlightActive) ~= 0 end
local function surfing() return (F.r8(S.gPlayerAvatar) & PLAYER_AVATAR_FLAG_SURFING) ~= 0 end
local function where()
  local x, y = F.pos()
  return string.format("%d/%d (%d,%d) fly=%s surf=%s", F.grp(), F.mapn(), x, y, tostring(flying()), tostring(surfing()))
end
local function onMap(g, m) return F.grp() == g and F.mapn() == m end
local function warpXY(g, m, x, y)
  runScript({ 0x39, g, m, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 900 do
    F.idle(2)
    local px, py = F.pos()
    if onMap(g, m) and px == x and py == y and hasControl() then F.idle(60); return true end
  end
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
-- One tile in flight or on foot, by holding the direction until the coordinates change.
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
local function skyCharm()
  F.press("Select", 2); F.idle(150)
  for _ = 1, 10 do
    if hasControl() then break end
    F.press("B", 2); F.idle(40)
  end
  F.idle(20)
end
local function flyTo(tx, ty)
  for _ = 1, 80 do
    local x, y = F.pos()
    if x == tx and y == ty then return true end
    if x < tx then move("Right") elseif x > tx then move("Left")
    elseif y < ty then move("Down") else move("Up") end
  end
  local x, y = F.pos()
  return x == tx and y == ty
end
local function moveUntilMap(dir, g, m)
  for _ = 1, 30 do
    if onMap(g, m) then return true end
    if not move(dir) then break end
  end
  return onMap(g, m)
end
-- Hold Up against the tile ahead and wait for a warp, a script or nothing.
local function pushUp()
  for _ = 1, 40 do joypad.set({ Up = true }); emu.frameadvance() end
  for _ = 1, 300 do
    if hasControl() then break end
    if F.reportCrash("pushUp") then return end
    F.idle(4)
  end
  F.idle(60)
end
local function guardCheck(tag)
  F.check(tag .. ": walked to the tile below the guard", F.route({ { 1, 14 } }, tag), where())
  F.face("Up")
  local txt = talk()
  F.L("  " .. tag .. " guard: " .. txt)
  F.shot(tag .. "_guard")
  F.check(tag .. ": the guard answers", txt:find("CAVE") ~= nil, txt)
  pushUp()
  F.check(tag .. ": the guard blocks the cave", onMap(KANTO, CERULEAN), where())
end
local function surfToLedge(tag)
  F.check(tag .. ": warp to Route 24's west bank", warpXY(KANTO, ROUTE24, 5, 31), where())
  setVar(VAR_REPEL_STEP_COUNT, 250)
  F.face("Right")
  for _ = 1, 10 do
    F.press("A", 2); F.idle(40)
    if surfing() then break end
  end
  F.idle(120)
  F.check(tag .. ": surfing on Route 24", surfing(), where())
  F.check(tag .. ": surfed south into Cerulean", moveUntilMap("Down", KANTO, CERULEAN), where())
  -- Surfing is faster than walking here, so go tile by tile instead of F.route's held steps.
  for _ = 1, 3 do move("Down") end
  for _ = 1, 13 do move("Left") end
  for _ = 1, 11 do move("Down") end
  F.L("  " .. tag .. " in the river: " .. where())
  move("Left"); move("Left"); F.idle(40)
  F.check(tag .. ": landed on the cave ledge", onMap(KANTO, CERULEAN) and not surfing() and select(1, F.pos()) <= 3, where())
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  setKanto(); instantText()
  createMon(SPECIES_LAPRAS, 60, { MOVE_SURF })
  addItem(ITEM_SKY_CHARM)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_SKY_CHARM)

  -- 1. Surf from Route 24, guard present.
  surfToLedge("surf")
  guardCheck("surf")

  -- 2. Sky Charm from Route 24, guard present: try the cave mouth, then the guard's tile, then beside him.
  F.check("sky: warp to Route 24", warpXY(KANTO, ROUTE24, 5, 31), where())
  setVar(VAR_REPEL_STEP_COUNT, 250)
  skyCharm()
  F.check("sky: took off", flying(), where())
  F.check("sky: flew into Cerulean", moveUntilMap("Down", KANTO, CERULEAN), where())
  F.check("sky: over the cave mouth", flyTo(1, 12), where())
  skyCharm()
  F.shot("sky_mouth")
  F.L("  landing on the cave mouth: " .. where())
  if not flying() then
    pushUp()
    F.L("  after Up on the mouth: " .. where())
    F.check("sky: standing on the mouth does not enter the cave past the guard", onMap(KANTO, CERULEAN), where())
    skyCharm()
  end
  F.check("sky: over the guard", flyTo(1, 13), where())
  skyCharm()
  F.check("sky: no landing on the guard", flying(), where())
  F.check("sky: over the ledge", flyTo(2, 14), where())
  skyCharm()
  F.check("sky: landed on the ledge", not flying() and onMap(KANTO, CERULEAN), where())
  guardCheck("sky")

  -- 3. After the Sevii quest the guard is gone.
  setFlag(FLAG_HIDE_GUARD, true)
  surfToLedge("after")
  F.check("after: walked to the cave door", F.route({ { 1, 13 } }, "after"), where())
  pushUp()
  F.shot("after_cave")
  F.check("after: Surf route walks into the cave", onMap(CAVE1F[1], CAVE1F[2]), where())

  F.check("after sky: warp to Route 24", warpXY(KANTO, ROUTE24, 5, 31), where())
  skyCharm()
  F.check("after sky: flew into Cerulean", moveUntilMap("Down", KANTO, CERULEAN), where())
  F.check("after sky: over the guard's tile", flyTo(1, 13), where())
  skyCharm()
  F.check("after sky: landed where the guard stood", not flying(), where())
  pushUp()
  F.shot("after_sky_cave")
  F.check("after sky: walked into the cave", onMap(CAVE1F[1], CAVE1F[2]), where())
  F.L("  frames " .. emu.framecount())
  F.finish()
end)
