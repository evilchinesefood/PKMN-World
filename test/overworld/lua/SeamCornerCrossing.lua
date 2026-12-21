-- Where three maps meet, crossing one connection and turning straight into the next must work.
-- The engine carries the 15x14 cells around the player into the new map. Cells that belonged to no map
-- before the crossing came along as "undefined", which nothing can enter, and overwrote the third
-- map's first cells: surfing out of the Olivine port and west toward Route 40 hit a wall in open water
-- until the map was loaded again.
--
-- Each case is warped a few cells from the first edge (setup), then crosses both with the D-pad.
package.path = "test/overworld/lua/?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "SeamCornerCrossing")

local HUB = 100
local CASES = {
  -- name, group, map, x, y, key over the first edge, group and map there, key over the second, group and map there
  { "port_olivine_route40", 88, 9, 1, 4, "Up", 87, 0, "Left", 87, 1 },
  { "route128_129_130", 0, 43, 3, 37, "Down", 0, 44, "Left", 0, 45 },
  { "route130_129_128", 0, 45, 77, 3, "Right", 0, 44, "Up", 0, 43 },
}

local function where() return string.format("%d.%d (%d,%d)", F.grp(), F.mapn(), F.pos()) end

-- warp group map x y, waitstate, end, run from EWRAM.
local function warp(g, m, x, y)
  local buf = S.gStringVar4 + 900
  for i, v in ipairs({ 0x39, g, m, 0xFF, x & 255, x >> 8, y & 255, y >> 8, 0x27, 0x02 }) do F.w8(buf + i - 1, v) end
  F.w8(S.sLockFieldControls, 1)
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1); F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 200 do F.idle(1); if not F.ow() then break end end
  for _ = 1, 600 do
    F.idle(1)
    if F.ow() and F.grp() == g and F.mapn() == m and F.r8(S.sLockFieldControls) == 0 then break end
  end
  F.idle(60)
  local px, py = F.pos()
  return F.grp() == g and F.mapn() == m and px == x and py == y
end

-- One cell with the D-pad, however long the turn or the map load takes.
local function step(key)
  local x0, y0 = F.pos()
  local m0 = F.mapn()
  for _ = 1, 60 do
    joypad.set({ [key] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 or F.mapn() ~= m0 then F.idle(40); return true end
  end
  return false
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  local anchor = F.out .. "corner_anchor.ss"
  client.savestate(anchor)
  for _, c in ipairs(CASES) do
    local name, g, m, x, y, key, g2, m2, key2, g3, m3 = table.unpack(c)
    client.loadstate(anchor); F.idle(5)
    F.w16(F.sb1() + S.SaveBlock1.vars + (0x4021 - 0x4000) * 2, 250)  -- VAR_REPEL_STEP_COUNT
    if F.check(name .. ": start", warp(g, m, x, y), where()) then
      for _ = 1, 6 do if F.mapn() == m and F.grp() == g then step(key) end end
      if F.check(name .. ": over the first edge", F.grp() == g2 and F.mapn() == m2, where()) then
        for _ = 1, 10 do if F.mapn() == m2 and F.grp() == g2 and not step(key2) then break end end
        F.shot(name)
        F.check(name .. ": over the second edge", F.grp() == g3 and F.mapn() == m3, where())
      end
    end
  end
  F.finish()
end)
