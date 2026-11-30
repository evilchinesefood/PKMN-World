-- Select an earned ribbon on the boxed record via each region's Pokemon Center PC.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BoxRibbonTitles")
local T = require("fixtures.facility_title")

local function tap(key, frames)
  F.press(key, 2)
  F.idle(frames or 24)
end

local function warp(group, map, x, y)
  local addr = S.gStringVar4 + 960
  local bytes = {0x39, group, map, 0xFF, x, 0, y, 0, 0x27, 0x02}
  for i, byte in ipairs(bytes) do F.w8(addr + i - 1, byte) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, addr)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 400 do
    F.idle(4)
    if F.grp() == group and F.mapn() == map and F.ow() and F.ensureFree() then return true end
  end
  return false
end

local function openBox()
  F.face("Up")
  F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
  for _ = 1, 100 do
    tap("A", 15)
    if F.rs8(S.sMenu + S.Menu.maxCursorPos) == 4 and F.mcur() == 0 then
      tap("Down"); tap("Down"); tap("A", 160) -- Withdraw
      tap("A"); tap("Down"); tap("A", 150) -- boxed slot > Summary
      return true
    end
  end
  return false
end

local function hoennGatesClosed()
  for _, flag in ipairs({0x94A, 0x12F, 0x130}) do
    if F.r8(F.sb1() + S.SaveBlock1.flags + flag // 8) & (1 << (flag % 8)) ~= 0 then return false end
  end
  return true
end

F.run(function()
  if not F.check("boot", F.boot(100)) then F.finish(); return end
  F.dbg(); F.sel(2); F.sel(9); F.bOut(6)
  if not F.check("fixture party", F.r8(S.gPartiesCount) == 1) then F.finish(); return end
  local box = F.r32(S.gPokemonStoragePtr) + 4
  for i = 0, S.BoxPokemon.size - 1 do F.w8(box + i, F.r8(S.gParties + i)) end
  local mon = T.equip(F, S, box)
  for _, region in ipairs({
    {"Kanto", 1, 39, 4, 11, 2}, -- Viridian
    {"Johto", 2, 78, 4, 11, 2}, -- Violet
    {"Hoenn", 3, 2, 2, 10, 2}, -- Oldale
  }) do
    local name, id = region[1], region[2]
    F.w8(F.sb2() + S.SaveBlock2.currentRegion, id)
    if not F.check(name .. " Center", warp(region[3], region[4], region[5], region[6])) then break end
    F.check(name .. " active region", F.r8(S.gCurrentRegion) == id)
    F.check(name .. " story flags before", hoennGatesClosed())
    if not F.check(name .. " PC storage menu", openBox()) then break end
    box = F.r32(S.gPokemonStoragePtr) + 4 -- overworld transitions relocate the save blocks
    F.check(name .. " boxed fixture reached", T.isOriginalChampion(F, S, box, mon))
    tap("A"); tap("Left"); tap("A")
    F.check(name .. " clears boxed Champion", T.id(F, box) == 0)
    tap("Right"); tap("A")
    F.check(name .. " equips boxed Champion", T.isOriginalChampion(F, S, box, mon))
    F.shot(name .. "_boxed_champion")
    for _ = 1, 40 do
      tap("B", 30)
      if F.ow() and F.ensureFree() then break end
    end
    F.check(name .. " returns to field", F.ow() and F.ensureFree())
    F.check(name .. " party untouched", T.id(F, S.gParties) == 0)
    F.check(name .. " story flags after", hoennGatesClosed())
  end
  F.finish()
end)
