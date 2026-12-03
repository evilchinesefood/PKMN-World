-- Where the roaming beasts are after a cold Continue in Petalburg City (#1031).
--
-- The roamers' current maps are not saved, and Petalburg City is map 0/0, the value an unset map
-- reads as. #1031 traced the source and expected a Johto beast to turn up on Petalburg's ponds
-- after a reset. This plays it: Entei and Raikou are released by the Burned Tower special (setup),
-- the game is saved standing in Petalburg City, soft reset and continued several times, and after
-- each Continue both beasts must already stand on one of their own Johto routes, before any map
-- change. The player then Surfs the pond beside the save spot until wild Pokemon have been met or
-- the step budget runs out: none of those battles may be a roamer battle, and no beast may walk
-- the pond as an overworld Pokemon.
--
-- PW_RCC_CONTINUES=<n> (default 6) cold continues, PW_RCC_STEPS=<n> (default 2500) surf steps on
-- the last one, PW_RCC_BATTLES=<n> (default 4) water battles that end the surf early.
-- PW_RCC_UNSET=1 is the control: it zeroes both roamer maps before the surf, the state #1031
-- assumed. The suite must then FAIL with a beast on the pond (use PW_RCC_BATTLES=12).
-- Run: test/overworld/mgba-run.sh test/overworld/lua/RoamerColdContinue.lua pokemonworld.gba

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "RoamerColdContinue")

local PETALBURG = { 0, 0 }
local SPECIES_JOLTEON, MOVE_NUZZLE = 135, 609
local SPECIES_LAPRAS, MOVE_SURF = 131, 57
local SPECIES_ENTEI, SPECIES_RAIKOU = 244, 243
local ITEM_SURF_TOOL = 876
local FLAG_BADGE05_GET = 2387
local ROAMER_COUNT, ROAMER_SIZE = 2, 28
local BATTLE_TYPE_ROAMER = 1 << 10
local AVATAR_SURFING = 1 << 3
local CONTEXT_RUNNING = 0
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local CONTINUES = tonumber(os.getenv("PW_RCC_CONTINUES") or "6")
local STEPS = tonumber(os.getenv("PW_RCC_STEPS") or "2500")
local BATTLES = tonumber(os.getenv("PW_RCC_BATTLES") or "4")

-- The map groups of sRoamerLocationsJohto's routes (29 to 39, 42 to 46 and 48).
local JOHTO_ROAM_GROUPS = { [75] = true, [80] = true, [83] = true, [85] = true, [89] = true, [91] = true, [93] = true }

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function mapIs(m) return F.grp() == m[1] and F.mapn() == m[2] end
local function surfing() return (F.r8(S.gPlayerAvatar) & AVATAR_SURFING) ~= 0 end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function roamer(i)
  local a = F.sb1() + S.SaveBlock1.roamer + i * ROAMER_SIZE
  return { species = F.r16(a + 8), active = F.r8(a + 19) ~= 0 }
end
local function roamerMap(i) return F.r8(S.sRoamerLocation + i * 2), F.r8(S.sRoamerLocation + i * 2 + 1) end

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  F.idle(20)
end
local function giveMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 3) | (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, 0)
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function scriptWarp(map, x, y)
  local b = { 0x39, map[1], map[2], 0xFF }; le16(b, x); le16(b, y)
  b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 900 do
    F.idle(1)
    if mapIs(map) and hasControl() then F.idle(40); return true end
  end
  return false
end
local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end
local function softReset()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
  F.idle(60)
end

local OPPOSITE = { Left = "Right", Right = "Left", Up = "Down", Down = "Up" }

-- A wild battle: note what it is, then run (B puts the cursor on RUN, A takes it).
local battles = {}
local function runFromBattle()
  local noted = false
  for i = 1, 6000 do
    if hasControl() then return true end
    if not F.ow() and not noted and F.battlers() >= 2 and F.r16(S.gBattleMons + S.BattlePokemon.size) ~= 0 then
      noted = true
      local species = F.r16(S.gBattleMons + S.BattlePokemon.size)
      local isRoamer = (F.battleFlags() & BATTLE_TYPE_ROAMER) ~= 0
      battles[#battles + 1] = { species = species, roamer = isRoamer }
      local g0, m0 = roamerMap(0)
      local g1, m1 = roamerMap(1)
      F.L(string.format("  battle %d: species %d, roamer battle %s, at %s, roamers on %d/%d and %d/%d", #battles, species,
        tostring(isRoamer), where(), g0, m0, g1, m1))
      if #battles <= 2 or isRoamer then F.shot("battle" .. #battles) end
    end
    if not F.ow() then joypad.set({ B = true, A = (i % 40) < 3 or nil })
    elseif i % 30 == 0 then joypad.set({ B = true })
    else joypad.set({}) end
    emu.frameadvance()
    if i % 600 == 0 and F.reportCrash("battle") then return false end
  end
  return hasControl()
end

-- A wild Pokemon walking the map as an object: its graphics id is OBJ_EVENT_MON + species.
local OBJ_EVENT_MON, SPECIES_MASK = 1 << 14, 0xFFF
local beastSeen = nil
local function beastObject()
  for i = 0, 15 do
    local a = S.gObjectEvents + i * S.ObjectEvent.stride
    local gfx = F.r16(a + S.ObjectEvent.graphicsId)
    if (F.r8(a) & 1) == 1 and (gfx & OBJ_EVENT_MON) ~= 0 then
      local species = gfx & SPECIES_MASK
      if species == SPECIES_ENTEI or species == SPECIES_RAIKOU then return species end
    end
  end
end

local function startSurf(dir)
  F.face(dir or "Up"); F.idle(20)
  for _ = 1, 8 do
    F.press("A", 2); F.idle(40)
    if surfing() then break end
  end
  F.idle(200)
  return surfing() and hasControl()
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  giveMon(SPECIES_JOLTEON, 100, { MOVE_NUZZLE })
  giveMon(SPECIES_LAPRAS, 50, { MOVE_SURF })
  local b = {}
  b[#b + 1] = 0x44; le16(b, ITEM_SURF_TOOL); le16(b, 1)
  b[#b + 1] = 0x29; le16(b, FLAG_BADGE05_GET)
  b[#b + 1] = 0x23; le32(b, S.InitJohtoBeastRoamers | 1)
  b[#b + 1] = 0x02
  runScript(b)
  local r0, r1 = roamer(0), roamer(1)
  F.check("setup: Entei and Raikou roam", r0.active and r1.active and r0.species == SPECIES_ENTEI and r1.species == SPECIES_RAIKOU,
    string.format("%d/%s %d/%s", r0.species, tostring(r0.active), r1.species, tostring(r1.active)))
  F.check("setup: below the Petalburg pond", scriptWarp(PETALBURG, 22, 9), where())
  local saved = driveSave()
  F.check("setup: saved in Petalburg City", saved == "done", saved)

  for n = 1, CONTINUES do
    local tag = "continue " .. n
    softReset()
    local booted = F.boot(nil, true)
    for _ = 1, 600 do if hasControl() then break end F.idle(1) end
    if not F.check(tag .. ": back in Petalburg City", booted and mapIs(PETALBURG), where()) then break end
    for i = 0, ROAMER_COUNT - 1 do
      local g, m = roamerMap(i)
      F.L(string.format("  %s: roamer %d (species %d, active %s) is on map %d/%d", tag, i, roamer(i).species,
        tostring(roamer(i).active), g, m))
      F.check(tag .. ": roamer " .. i .. " is still active", roamer(i).active)
      F.check(tag .. ": roamer " .. i .. " is not on the player's map", not (g == PETALBURG[1] and m == PETALBURG[2]),
        g .. "/" .. m)
      F.check(tag .. ": roamer " .. i .. " is on a Johto route", JOHTO_ROAM_GROUPS[g] == true, g .. "/" .. m)
    end
    F.check(tag .. ": no arrival cue is queued", F.r16(S.sRoamerArrivalCueSpecies) == 0)
  end

  if os.getenv("PW_RCC_UNSET") == "1" then
    F.L("  CONTROL: zeroing both roamer maps; a beast is expected on the pond and the suite should fail")
    for i = 0, ROAMER_COUNT * 2 - 1 do F.w8(S.sRoamerLocation + i, 0) end
  end

  -- Surf the pond on the last Continue, before any map change.
  if F.check("surf: on the pond", startSurf(), where()) then
    F.shot("pond")
    local steps, dirs, d = 0, { "Left", "Right", "Up", "Right", "Left", "Down" }, 1
    local stuck, lastDir = 0, "Up"
    while steps < STEPS and #battles < BATTLES do
      local seen = beastObject()
      if seen and not beastSeen then
        beastSeen = seen
        F.L(string.format("  surf: species %d is walking the pond after %d steps", seen, steps))
        F.shot("beast_on_pond")
      end
      if not hasControl() then
        if not runFromBattle() then F.check("surf: control returns after a battle", false, where()); break end
        F.idle(20)
      elseif not surfing() then
        -- Stepped ashore: turn round and Surf again from the bank.
        local back = startSurf(OPPOSITE[lastDir])
        for _, dir in ipairs({ "Up", "Left", "Right", "Down" }) do back = back or startSurf(dir) end
        if not back then F.check("surf: back on the pond", false, where()); break end
      else
        local x0, y0 = F.pos()
        lastDir = dirs[d]
        for _ = 1, 20 do
          joypad.set({ [dirs[d]] = true }); emu.frameadvance()
          local x, y = F.pos()
          if x ~= x0 or y ~= y0 or not hasControl() then break end
        end
        joypad.set({})
        local x, y = F.pos()
        if x ~= x0 or y ~= y0 then steps = steps + 1; stuck = 0 else stuck = stuck + 1 end
        if stuck > 0 or steps % 7 == 0 then d = d % #dirs + 1 end
        if stuck > 40 then F.check("surf: the pond stays navigable", false, where()); break end
        if not mapIs(PETALBURG) then F.check("surf: stayed in Petalburg City", false, where()); break end
      end
    end
    if not hasControl() then runFromBattle() end
    local seen = {}
    for _, bt in ipairs(battles) do seen[#seen + 1] = tostring(bt.species) .. (bt.roamer and "R" or "") end
    F.L(string.format("  surf: %d steps, %d wild battles (%s)", steps, #battles, table.concat(seen, ",")))
    for i = 0, ROAMER_COUNT - 1 do
      local g, m = roamerMap(i)
      F.L(string.format("  surf: roamer %d ends on map %d/%d", i, g, m))
    end
    F.check("surf: at least one wild Pokemon was met on the pond", #battles >= 1, "steps=" .. steps)
    local beasts = 0
    for _, bt in ipairs(battles) do
      if bt.roamer or bt.species == SPECIES_ENTEI or bt.species == SPECIES_RAIKOU then beasts = beasts + 1 end
    end
    F.check("surf: no roaming beast was met in Petalburg City", beasts == 0, table.concat(seen, ","))
    F.check("surf: no roaming beast walked the pond", beastSeen == nil, "species " .. tostring(beastSeen))
    for i = 0, ROAMER_COUNT - 1 do
      F.check("surf: roamer " .. i .. " is still roaming", roamer(i).active)
    end
  else
    F.shot("surf_refused")
  end

  F.check("no crash screen", not F.reportCrash("end"))
  F.check("control at the end", hasControl(), where())
  F.finish()
end)
