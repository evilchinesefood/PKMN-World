-- Approach both interaction tiles of each laboratory healer with and without the first-Pokémon flag.
-- Each warp crosses the native map loader, including consecutive visits in different regions.
local S = require("symbols")
local F = require("lib").new(S, "LabHealingStations")
local FIRST_POKEMON = 0x948
local CONTEXT_RUNNING = 0

local labs = {
  {name = "Oak",   group = 38, map = 3, left = 1,  row = 5, display = 1,  idle = 0x2B3, lit = 0x32F},
  {name = "Elm",   group = 76, map = 0, left = 1,  row = 2, display = 1,  idle = 0x2DC, lit = 0x358},
  {name = "Birch", group = 1,  map = 4, left = 10, row = 7, display = 10, idle = 0x21C, lit = 0x29E},
  {name = "Alph",  group = 79, map = 3, left = 8,  row = 2, display = 9,  idle = 0x2B4, lit = 0x359},
}

local function free()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end

local function approach(lab, x)
  local y = lab.row + 1
  local scratch = S.gStringVar4 + 900
  -- Run a normal warp, including the destination's on-load and transition scripts.
  local bytes = {0x39, lab.group, lab.map, 0xFF, x, 0, y, 0, 0x27, 0x02}
  for i, byte in ipairs(bytes) do F.w8(scratch + i - 1, byte) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, scratch)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == lab.group and F.mapn() == lab.map and px == x and py == y and free() then
      F.idle(90)
      F.face("Up")
      return true
    end
  end
  return false
end

local function displayBlock(lab)
  local width = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  local tiles = F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  local offset = S.BackupMapLayout.mapOffset
  return F.r16(tiles + 2 * ((lab.row + offset) * width + lab.display + offset))
end

local function setFirstPokemon(enabled)
  local address = F.sb1() + S.SaveBlock1.flags + FIRST_POKEMON // 8
  local mask = 1 << (FIRST_POKEMON % 8)
  local flags = F.r8(address)
  F.w8(address, enabled and (flags | mask) or (flags & ~mask))
end

local function interact()
  F.press("A", 2)
  F.idle(65)
  for _ = 1, 130 do
    if free() then return true end
    F.press("A", 2)
    F.idle(18)
  end
  return false
end

local function checkMachine(lab, enabled, offset, count)
  local label = lab.name .. (enabled and " enabled " or " before starter ") .. offset
  if not F.check(label .. " approach", approach(lab, lab.left + offset)) then return end
  local tile = displayBlock(lab)
  F.check(label .. " display and collision",
    (tile & 0x3FF) == (enabled and lab.lit or lab.idle) and (tile & 0xC00) ~= 0, ("%04x"):format(tile))
  if offset == 0 then F.shot(lab.name .. (enabled and "_lit" or "_idle")) end
  for i = 0, count - 1 do
    local mon = S.gParties + i * S.Pokemon.size
    F.w16(mon + S.Pokemon.hp, 1)
    F.w32(mon + S.Pokemon.status, 0x40) -- paralysis
  end
  F.check(label .. " returns control", interact())
  for i = 0, count - 1 do
    local mon = S.gParties + i * S.Pokemon.size
    local hp, status = F.r16(mon + S.Pokemon.hp), F.r32(mon + S.Pokemon.status)
    F.check(label .. " party member " .. i,
      hp == (enabled and F.r16(mon + S.Pokemon.maxHP) or 1) and status == (enabled and 0 or 0x40))
  end
end

F.run(function()
  F.check("fresh save", F.boot(100))
  -- Give a companion through the debug menu before staging health and story eligibility.
  F.dbg(); F.idle(40); F.sel(2); F.idle(40)
  for _ = 1, 9 do F.press("Down", 3); F.idle(16) end
  F.press("A", 3); F.idle(180); F.bOut(6); F.idle(60)
  local count = F.r8(S.gPartiesCount)
  if F.check("test party present", count > 0) then
    for _, enabled in ipairs({false, true}) do
      setFirstPokemon(enabled)
      for _, lab in ipairs(labs) do
        for offset = 0, 1 do checkMachine(lab, enabled, offset, count) end
      end
    end
  end
  F.finish()
end)
