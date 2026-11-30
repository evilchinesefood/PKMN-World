-- Stage the Mystery Gift encounter index, then examine its trace and use the native Sweet Scent field effect.
local S = require("symbols")
local F = require("lib").new(S, "AlteringCaveResidents")
local BM_ABILITY, ABILITY_RUN_AWAY, ACTION_RUN = 32, 50, 3
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function ctrl(b) return F.r32(S.gBattlerControllerFuncs + b * 4) & ~1 end
local function isAction()
  for _, p in ipairs(S.ActionInputFunctions) do if ctrl(0) == (p & ~1) then return true end end
  return false
end
local function runScript(bytes)
  local ptr = S.gStringVar4 + 900
  for i, byte in ipairs(bytes) do F.w8(ptr + i - 1, byte) end
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, ptr)
  F.w8(S.sGlobalScriptContextStatus, 0)
end

local function inControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= 0
end

local function arrive(group, map)
  runScript({0x39, group, map, 0xFF, 17, 0, 22, 0, 0x27, 0x02})
  for i = 1, 600 do
    F.idle(4)
    local x,y = F.pos()
    if F.grp() == group and F.mapn() == map and x == 17 and y == 22 and inControl() then F.idle(100); return true end
  end
  return false
end

local function metatileAt(x, y)
  local width = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  local map = F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  local o = S.BackupMapLayout.mapOffset
  return (F.r16(map + ((x + o) + (y + o) * width) * 2) >> S.Metatiles.idShift) & S.Metatiles.idMask
end

local function steer(want)
  for _ = 1, 8 do
    local cur = F.r8(S.gActionSelectionCursor)
    if cur == want then return true end
    local key
    if (cur & 1) ~= (want & 1) then key = (cur & 1) < (want & 1) and "Right" or "Left"
    else key = (cur & 2) < (want & 2) and "Down" or "Up" end
    F.press(key, 2); F.idle(10)
  end
  return F.r8(S.gActionSelectionCursor) == want
end

local function leaveBattle()
  F.w16(S.gBattleMons + BM_ABILITY, ABILITY_RUN_AWAY)
  if not steer(ACTION_RUN) then return false end
  F.press("A", 2)
  for i = 1, 300 do
    F.idle(5)
    if i % 6 == 0 then F.press("B", 2) end
    if inControl() then F.idle(40); return true end
  end
  return false
end

local function encounter()
  -- Use the party lead for the field effect. The engine generates the enemy from this map’s live encounters.
  runScript({0x9D, 0, 0, 0, 0x9C, 51, 0, 0x02})
  for i = 1, 450 do
    F.idle(4)
    if inBattle() and isAction() then return F.r16(S.gBattleMons + S.BattlePokemon.size) end
    if i % 10 == 0 and inBattle() then F.press("B",2) end
  end
end

local residents = {
  {41, "ZUBAT"}, {179, "MAREEP"}, {204, "PINECO"}, {228, "HOUNDOUR"}, {216, "TEDDIURSA"},
  {190, "AIPOM"}, {213, "SHUCKLE"}, {234, "STANTLER"}, {235, "SMEARGLE"},
}
local function messageNames(species)
  local letters = {}
  for i = 0, 255 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    letters[#letters+1] = c >= 0xBB and c <= 0xD4 and string.char(65 + c - 0xBB) or " "
  end
  return table.concat(letters):find(species, 1, true) ~= nil
end
local caves = {{24,106,0x39E,"Hoenn"}, {35,122,0x318,"Six Island"}}
F.run(function()
  if not F.check("fresh game", F.boot(100)) then F.finish(); return end
  F.dbg(); F.sel(3); F.sel(1); F.idle(20)
  F.spin(0, 0, 1); F.idle(20); F.spin(0, 5, 0); F.idle(60); F.bOut(4)
  if not F.check("healthy lead for a wild battle", F.r8(S.gPartiesCount) > 0) then F.finish(); return end
  for _, cave in ipairs(caves) do
    for set = 0,9 do
      local ix = set < #residents and set or 0
      local tag = cave[4] .. " set " .. set
      F.w16(F.sb1()+S.SaveBlock1.vars+0x3e*2, set)
      if not F.check(tag .. " arrival", arrive(cave[1],cave[2])) then F.finish(); return end
      F.check(tag .. " habitat trace", metatileAt(16,22) == cave[3]+ix)
      F.face("Left"); F.press("A",2); F.idle(70)
      F.check(tag .. " examine habitat trace", F.r8(S.sLockFieldControls) ~= 0 and messageNames(residents[ix+1][2]))
      if set == 1 then F.idle(300); F.shot(cave[4]:gsub(" ","_") .. "_wool") end
      for i=1,20 do if inControl() then break end; F.press("B",2); F.idle(16) end
      local enemy = encounter()
      if not F.check(tag .. " wild battle has the resident", enemy == residents[ix+1][1], tostring(enemy)) then F.finish(); return end
      if set == 1 then F.shot(cave[4]:gsub(" ","_") .. "_wild_Mareep") end
      if not F.check(tag .. " back in cave", leaveBattle()) then F.finish(); return end
    end
  end
  F.finish()
end)
