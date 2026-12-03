-- The four laboratory healers (#874) under abuse: a wholly fainted party, a seeded mash of every
-- button from the A press through the fade, the fanfare and the fade back, then the same machine
-- again at once, and a save and Continue in front of the machine straight after a heal.
-- The whole party must be healed exactly once per use, the follower must walk again, the field
-- must be walkable, and the lit display must survive the Continue.
-- Run: test/overworld/mgba-run.sh test/overworld/lua/LabHealerStress.lua pokemonworld.gba [--env PW_SEED=n]
local S = require("symbols")
local F = require("lib").new(S, "LabHealerStress")
local FIRST_POKEMON = 0x948
local CONTEXT_RUNNING = 0
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local LOCALID_FOLLOWER = 254
local SEED = tonumber(os.getenv("PW_SEED") or "") or 1212

local labs = {
  {name = "Oak",   group = 38, map = 3, left = 1,  row = 5, display = 1,  idle = 0x2B3, lit = 0x32F},
  {name = "Elm",   group = 76, map = 0, left = 1,  row = 2, display = 1,  idle = 0x2DC, lit = 0x358},
  {name = "Birch", group = 1,  map = 4, left = 10, row = 7, display = 10, idle = 0x21C, lit = 0x29E},
  {name = "Alph",  group = 79, map = 3, left = 8,  row = 2, display = 8,  idle = 0x2B3, lit = 0x359},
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

local rng = SEED
local function rand(n) rng = (rng * 1103515245 + 12345) % 2147483648; return (rng >> 8) % n end
local KEYS = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
local function mash(frames)
  local f = 0
  while f < frames do
    local held = {}
    for _ = 1, 1 + rand(2) do held[KEYS[1 + rand(#KEYS)]] = true end
    local n = 1 + rand(4)
    for _ = 1, n do joypad.set(held); emu.frameadvance() end
    joypad.set({}); emu.frameadvance()
    f = f + n + 1
  end
end
local function settle()
  for _ = 1, 60 do
    if free() then F.idle(20); if free() then return true end end
    F.press("B", 2); F.idle(20)
  end
  return free()
end
local function faintAll(count)
  for i = 0, count - 1 do
    local mon = S.gParties + i * S.Pokemon.size
    F.w16(mon + S.Pokemon.hp, 0); F.w32(mon + S.Pokemon.status, 0x08) -- poisoned and fainted
  end
end
local function healed(count)
  for i = 0, count - 1 do
    local mon = S.gParties + i * S.Pokemon.size
    if F.r16(mon + S.Pokemon.hp) ~= F.r16(mon + S.Pokemon.maxHP) or F.r32(mon + S.Pokemon.status) ~= 0 then return false, i end
  end
  return true
end
local function follower()
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) == 1 and F.r8(o + S.ObjectEvent.localId) == LOCALID_FOLLOWER then return true, (F.r8(o + 1) >> 5) & 1 end
  end
  return false
end
local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return false end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return false
end

F.run(function()
  F.L("seed " .. SEED)
  F.check("fresh save", F.boot(100))
  F.dbg(); F.idle(40); F.sel(2); F.idle(40)
  for _ = 1, 9 do F.press("Down", 3); F.idle(16) end
  F.press("A", 3); F.idle(180); F.bOut(6); F.idle(60)
  local count = F.r8(S.gPartiesCount)
  if not F.check("test party present", count > 0) then F.finish(); return end
  local a = F.sb1() + S.SaveBlock1.flags + FIRST_POKEMON // 8
  F.w8(a, F.r8(a) | (1 << (FIRST_POKEMON % 8)))
  for n, lab in ipairs(labs) do
    for offset = 0, 1 do
      local label = lab.name .. " tile " .. offset
      if F.check(label .. ": approach", approach(lab, lab.left + offset)) then
        faintAll(count)
        F.press("A", 2)
        mash(420)
        F.check(label .. ": control returns after the mash", settle(), string.format("at (%d,%d)", F.pos()))
        local ok, bad = healed(count)
        F.check(label .. ": the fainted party is healed", ok, "member " .. tostring(bad))
        F.check(label .. ": still in the lab", F.grp() == lab.group and F.mapn() == lab.map)
        F.idle(40)
        local there = follower()
        F.check(label .. ": the follower is out again", there)
        F.shot(lab.name .. "_" .. offset .. "_after_mash")
        F.check(label .. ": no crash screen", not F.crashScreen())
      end
    end
    -- Back to the machine, heal with plain input, then save and Continue on the spot.
    if n == #labs or n == 1 then
      local label = lab.name .. " save"
      if F.check(label .. ": approach", approach(lab, lab.left)) then
        faintAll(count)
        F.press("A", 2); F.idle(400)
        F.check(label .. ": control returns", settle())
        F.check(label .. ": healed", (healed(count)))
        if F.check(label .. ": saved from the Start menu", driveSave()) then
          for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
          joypad.set({})
          if F.check(label .. ": Continue", F.boot(nil, true) and F.grp() == lab.group and F.mapn() == lab.map) then
            F.idle(120)
            local x, y = F.pos()
            F.check(label .. ": Continue keeps the tile", x == lab.left and y == lab.row + 1, string.format("at (%d,%d)", x, y))
            F.check(label .. ": the party is still healed", (healed(count)))
            F.check(label .. ": the display is still lit", (displayBlock(lab) & 0x3FF) == lab.lit, ("%04x"):format(displayBlock(lab)))
            F.shot(lab.name .. "_continue")
            faintAll(count); F.face("Up")
            F.press("A", 2); F.idle(400)
            F.check(label .. ": the machine heals after Continue", settle() and (healed(count)))
          end
        end
      end
    end
  end
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
