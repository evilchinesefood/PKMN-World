-- Mahogany hideout B2F: the three generator Electrodes Lance asks you to faint.
--
-- The floor keeps its progress in one counter, VAR_ELECTRODES_FAINTED, and the Lance scene that
-- shuts the generator down and hands over HM WHIRLPOOL fires from a coord trigger that compares
-- that counter with exactly 3. Each Electrode object carries a hide flag
-- (FLAG_HIDE_ROCKETHIDEOUT_ELECTRODE1..3), so a defeated one is meant to stay defeated.
--
-- Every scenario reaches the Electrodes with real input from the floor's own entrance warp, talks
-- to each Electrode and fights the wild battle the script starts. Leaving the floor and coming
-- back is a plain warp out and in, which is what a player heading for a Pokemon Center does; the
-- save/Continue case saves from the Start menu, soft resets and continues, so the floor comes back
-- through ON_LOAD only.
--
-- Scenarios (PW_ELEC_ONLY=<name> runs one, PW_ELEC_SEED=<n> reseeds the mash):
--   respawn   faint one Electrode, leave the floor, come back: it must still be gone.
--   counter   faint every Electrode that is standing, across a map reload, then walk the Lance
--             trigger: the generator scene must run and the counter must never pass three.
--   continue  faint one Electrode, save, soft reset, Continue: it must still be gone.
--   mash      a seeded mash of every button but the soft-reset chord through a fight and the
--             Lance trigger: no crash, control returns, the player is on a walkable tile.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/MahoganyGeneratorElectrodes.lua <rom>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "MahoganyGeneratorElectrodes")

local HUB_GROUP = 100
local B2F_GROUP, B2F_MAP = 92, 14
local B1F_GROUP, B1F_MAP = 92, 13
local CONTEXT_SHUTDOWN = 2
local USM_ICO_SAVE = 7
local SAVE_SENTINEL = 0xFFFF

local REGION_VARS_START = 0xA000
local VAR_JOHTO_BASE = 0xA080
local FLAG_JOHTO_BASE = 0x6000
local VAR_MAHOGANY_TOWN_STATE = VAR_JOHTO_BASE + 0x11
local VAR_ELECTRODES_FAINTED = VAR_JOHTO_BASE + 0x2E
local FLAG_HIDE_MAHOGANY_ROCKETS = FLAG_JOHTO_BASE + 0x172
local FLAG_HIDE_ARIANA_AND_GRUNT = FLAG_JOHTO_BASE + 0x175
local FLAG_HIDE_B2F_GATE = FLAG_JOHTO_BASE + 0x176
local FLAG_HIDE_LANCE_DRAGONITE = FLAG_JOHTO_BASE + 0x177
local FLAG_HIDE_MURKROWGATE = FLAG_JOHTO_BASE + 0x178
local FLAG_HIDE_MURKROWSTAIRS = FLAG_JOHTO_BASE + 0x179
local FLAG_HIDE_ELECTRODE = { FLAG_JOHTO_BASE + 0x181, FLAG_JOHTO_BASE + 0x182, FLAG_JOHTO_BASE + 0x183 }

-- the three Electrodes the player fights, top to bottom
local SPOTS = { { 11, 9 }, { 11, 12 }, { 11, 15 } }
local TRIGGER = { 14, 17 }

local BASE = tonumber(os.getenv("PW_ELEC_SEED")) or 1
local ONLY = os.getenv("PW_ELEC_ONLY")
local seed = BASE
local function rnd(n)
  seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF
  return (seed >> 8) % n
end
local function reseed(tag)
  local h = BASE & 0x7FFFFFFF
  for i = 1, #tag do h = ((h ~ tag:byte(i)) * 16777619) & 0x7FFFFFFF end
  seed = h
  F.L(string.format("== %s == seed=%d", tag, seed))
end

local function at() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function locked() return F.r8(S.sLockFieldControls) ~= 0 end
local function hasControl()
  return F.ow() and not locked() and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end

-- region banks: Johto story vars and flags live in SaveBlock3, not the SaveBlock1 pools
local function rvAddr(id) return F.sb3() + S.SaveBlock3.regionVars + 2 * (id - REGION_VARS_START) end
local function rv(id) return F.r16(rvAddr(id)) end
local function rvSet(id, v) F.w16(rvAddr(id), v) end
local function jfAddr(id) return F.sb3() + S.SaveBlock3.johtoFlags + ((id - FLAG_JOHTO_BASE) >> 3) end
local function jf(id) return (F.r8(jfAddr(id)) >> ((id - FLAG_JOHTO_BASE) & 7)) & 1 end
local function jfSet(id, on)
  local a, b = jfAddr(id), 1 << ((id - FLAG_JOHTO_BASE) & 7)
  local v = F.r8(a)
  F.w8(a, on and (v | b) or (v & ~b))
end

-- the live map grid, so "walkable" is the game's answer after every setmetatile the floor ran
local function gridW() return F.r32(S.gBackupMapLayout) end
local function gridH() return F.r32(S.gBackupMapLayout + 4) end
local function gridEntry(x, y)
  local p = F.r32(S.gBackupMapLayout + 8)
  if p < 0x02000000 then return 0x03FF end
  return F.r16(p + 2 * ((y + 7) * gridW() + (x + 7)))
end
local function passable(x, y)
  if x < 0 or y < 0 or x >= gridW() - 15 or y >= gridH() - 14 then return false end
  return ((gridEntry(x, y) >> 10) & 3) == 0
end
local function objectAt(x, y)
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r8(o + S.ObjectEvent.localId) ~= 254
      and F.r16(o + S.ObjectEvent.x) == x + 7 and F.r16(o + S.ObjectEvent.y) == y + 7 then
      return F.r8(o + S.ObjectEvent.localId), F.r16(o + 0x04)
    end
  end
end
local function walkableHere() local x, y = F.pos(); return passable(x, y) end

-- Breadth-first walk over the live grid. F.leg is axis-first and gives up in a maze like this
-- floor, and the route changes under the suite's feet (the gate the Murkrow opens, a boulder-free
-- tile a scene walked the player onto), so the plan is recomputed from RAM before every leg.
local DIRS = { { 1, 0, "Right" }, { -1, 0, "Left" }, { 0, -1, "Up" }, { 0, 1, "Down" } }
local function planTo(tx, ty, stopShort)
  local sx, sy = F.pos()
  local prev = { [sy * 4096 + sx] = false }
  local q, head = { { sx, sy } }, 1
  while head <= #q do
    local c = q[head]; head = head + 1
    if c[1] == tx and c[2] == ty then
      local out, k = {}, c
      while prev[k[2] * 4096 + k[1]] do
        local p = prev[k[2] * 4096 + k[1]]
        out[#out + 1] = p[3]; k = p
      end
      local rev = {}
      for i = #out, 1, -1 do rev[#rev + 1] = out[i] end
      if stopShort and #rev > 0 then rev[#rev] = nil end
      return rev
    end
    for _, d in ipairs(DIRS) do
      local nx, ny = c[1] + d[1], c[2] + d[2]
      local key = ny * 4096 + nx
      if prev[key] == nil and passable(nx, ny) and not (objectAt(nx, ny) and not (nx == tx and ny == ty)) then
        prev[key] = { c[1], c[2], d[3] }
        q[#q + 1] = { nx, ny }
      end
    end
  end
  return nil
end

local function walkStep(dir)
  local x0, y0 = F.pos()
  for _ = 1, 40 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 then
      for _ = 1, 14 do joypad.set({ [dir] = true }); emu.frameadvance() end
      joypad.set({}); F.idle(4)
      return true
    end
    if locked() or not F.ow() then break end
  end
  joypad.set({}); F.idle(4)
  return false
end

local function scriptDone() return F.ow() and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN end

-- Settle any running script or battle. A wild Electrode is won on its own turn order by holding
-- the foe at 1 HP and the player's lead above water: the suite is about what the floor remembers
-- after the win, not about the fight.
local function settle(maxT)
  local calm = 0
  for _ = 1, (maxT or 4000) do
    if scriptDone() then calm = calm + 1 else calm = 0 end
    if calm >= 6 then return true end
    if F.reportCrash("settle") then return false end
    if F.cb2() == (S.BattleMainCB2 & ~1) then
      for b = 1, 3, 2 do
        local a = S.gBattleMons + b * S.BattlePokemon.size
        if F.r16(a + S.BattlePokemon.hp) > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
      end
      if F.r16(S.gBattleMons + S.BattlePokemon.hp) > 0 then
        F.w16(S.gBattleMons + S.BattlePokemon.maxHP, 999); F.w16(S.gBattleMons + S.BattlePokemon.hp, 999)
      end
      if (F.r32(S.gBattlerControllerFuncs) & ~1) == (S.HandleInputChooseMove & ~1) then
        F.press("Up", 2); F.idle(4); F.press("Left", 2); F.idle(4)
      end
    end
    if calm == 0 then F.press("A", 2) end
    F.idle(10)
  end
  return scriptDone()
end

local function walkTo(tx, ty, tag)
  for attempt = 1, 8 do
    settle(1200)
    local x, y = F.pos()
    if x == tx and y == ty then return true end
    local plan = planTo(tx, ty)
    if not plan then
      F.L(string.format("  walk %s: no route from (%d,%d) to (%d,%d)", tag, x, y, tx, ty))
      return false
    end
    local stuck = false
    for _, d in ipairs(plan) do
      if not walkStep(d) then stuck = true; break end
      if not F.ow() or locked() then break end
    end
    if not stuck then settle(1200) end
    local nx, ny = F.pos()
    if nx == tx and ny == ty then return true end
    if attempt == 8 then
      F.L(string.format("  walk %s stuck at (%d,%d) want (%d,%d)", tag, nx, ny, tx, ty))
    end
  end
  local x, y = F.pos()
  return x == tx and y == ty
end

-- stand next to an Electrode and talk to it, which is how its script starts. An Electrode further
-- than the spawn window is not in gObjectEvents yet, so walk up to it before deciding it is gone.
local function fight(idx, tag)
  local sx, sy = SPOTS[idx][1], SPOTS[idx][2]
  if not walkTo(sx, sy + 1, tag) then return "unreachable" end
  if not objectAt(sx, sy) then return "absent" end
  F.face("Up")
  F.press("A", 2)
  if not settle(5000) then return "stuck" end
  return objectAt(sx, sy) and "survived" or "fainted"
end

local function openStart()
  for _ = 1, 200 do
    if hasControl() then break end
    F.press("B", 2); F.idle(8)
  end
  for _ = 1, 40 do
    F.press("Start", 1); F.idle(1)
    if locked() then F.idle(60); return true end
  end
  return false
end
local function driveSave()
  F.w16(S.gSaveAttemptStatus, SAVE_SENTINEL)
  if not openStart() then return "nomenu" end
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SAVE_SENTINEL then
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
end

local MASH = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
local function mash(frames)
  for i = 1, frames do
    if i % 3 == 0 then
      joypad.set({ [MASH[rnd(#MASH) + 1]] = true })
    else
      joypad.set({})
    end
    emu.frameadvance()
    if F.cb2() == (S.BattleMainCB2 & ~1) then
      for b = 1, 3, 2 do
        local a = S.gBattleMons + b * S.BattlePokemon.size
        if F.r16(a + S.BattlePokemon.hp) > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
      end
      if F.r16(S.gBattleMons + S.BattlePokemon.hp) > 0 then
        F.w16(S.gBattleMons + S.BattlePokemon.maxHP, 999); F.w16(S.gBattleMons + S.BattlePokemon.hp, 999)
      end
    end
  end
  joypad.set({})
end

local function digits(n) return n // 100, (n // 10) % 10, n % 10 end
local function sdigits(n) n = n - 1; return n // 100, (n // 10) % 10, n % 10 end
local function warp(g, m, tag)
  local a, b, c = digits(g); local d, e, f = digits(m)
  return F.warpTo(a, b, c, d, e, f, 0, 0, 0, g, m, tag)
end

-- Put the floor where Lance's Electrode request leaves it: the hideout cleared down to the
-- generator room, Ariana beaten (state 13), Lance and his Dragonite waiting, every Electrode up.
local function stage()
  rvSet(VAR_MAHOGANY_TOWN_STATE, 13)
  rvSet(VAR_ELECTRODES_FAINTED, 0)
  jfSet(FLAG_HIDE_MAHOGANY_ROCKETS, true)
  jfSet(FLAG_HIDE_ARIANA_AND_GRUNT, true)
  jfSet(FLAG_HIDE_B2F_GATE, true)
  jfSet(FLAG_HIDE_MURKROWGATE, true)
  jfSet(FLAG_HIDE_MURKROWSTAIRS, true)
  jfSet(FLAG_HIDE_LANCE_DRAGONITE, false)
  for _, f in ipairs(FLAG_HIDE_ELECTRODE) do jfSet(f, false) end
end

local function standing()
  local n = 0
  for i = 1, #SPOTS do if objectAt(SPOTS[i][1], SPOTS[i][2]) then n = n + 1 end end
  return n
end

local cases = {}

cases.respawn = function()
  reseed("respawn")
  stage()
  if not warp(B2F_GROUP, B2F_MAP, "respawn") then F.check("respawn: reached B2F", false); return end
  settle(1500)
  F.check("respawn: the fight starts with the counter at zero", rv(VAR_ELECTRODES_FAINTED) == 0,
    "counter=" .. rv(VAR_ELECTRODES_FAINTED))
  local r = fight(3, "respawn_fight")
  F.check("respawn: the bottom Electrode faints", r == "fainted", r .. " at " .. at())
  F.check("respawn: the counter went up by one", rv(VAR_ELECTRODES_FAINTED) == 1,
    "counter=" .. rv(VAR_ELECTRODES_FAINTED))
  F.shot("respawn_after_fight")
  -- leave the floor and come back, the way a player heading out to heal does
  if not warp(B1F_GROUP, B1F_MAP, "respawn_out") then F.check("respawn: left the floor", false); return end
  settle(900)
  if not warp(B2F_GROUP, B2F_MAP, "respawn_back") then F.check("respawn: came back", false); return end
  settle(1500)
  if not walkTo(11, 18, "respawn_look") then F.L("  respawn: could not walk back to the row") end
  settle(900)
  F.shot("respawn_after_return")
  F.check("respawn: a defeated Electrode does not come back after a map reload",
    objectAt(SPOTS[3][1], SPOTS[3][2]) == nil,
    string.format("standing=%d counter=%d flags=%d%d%d", standing(), rv(VAR_ELECTRODES_FAINTED),
      jf(FLAG_HIDE_ELECTRODE[1]), jf(FLAG_HIDE_ELECTRODE[2]), jf(FLAG_HIDE_ELECTRODE[3])))
end

cases.counter = function()
  reseed("counter")
  stage()
  if not warp(B2F_GROUP, B2F_MAP, "counter") then F.check("counter: reached B2F", false); return end
  settle(1500)
  local r1 = fight(3, "counter_first")
  F.check("counter: the first Electrode faints", r1 == "fainted", r1)
  if not warp(B1F_GROUP, B1F_MAP, "counter_out") then F.check("counter: left the floor", false); return end
  settle(900)
  if not warp(B2F_GROUP, B2F_MAP, "counter_back") then F.check("counter: came back", false); return end
  settle(1500)
  -- faint every Electrode the floor is showing now
  for i = #SPOTS, 1, -1 do
    local r = fight(i, "counter_" .. i)
    F.L(string.format("  counter: Electrode %d -> %s, counter=%d", i, r, rv(VAR_ELECTRODES_FAINTED)))
  end
  F.check("counter: the Electrode counter never passes three", rv(VAR_ELECTRODES_FAINTED) <= 3,
    "counter=" .. rv(VAR_ELECTRODES_FAINTED))
  F.shot("counter_after_fights")
  -- The Lance scene must run from the trigger it is wired to. The trigger column (14,16..18) is
  -- the only way back south, and every tile of it runs the script, so step onto it from (13,18).
  F.check("counter: walked up to the Lance trigger", walkTo(TRIGGER[1] - 1, TRIGGER[2] + 1, "counter_trigger"), at())
  walkStep("Right")
  settle(6000)
  F.shot("counter_after_trigger")
  F.check("counter: the generator scene runs and the hideout moves on",
    rv(VAR_MAHOGANY_TOWN_STATE) == 14,
    string.format("state=%d counter=%d %s", rv(VAR_MAHOGANY_TOWN_STATE), rv(VAR_ELECTRODES_FAINTED), at()))
  F.check("counter: Lance leaves once the generator is down", jf(FLAG_HIDE_LANCE_DRAGONITE) == 1,
    "flag=" .. jf(FLAG_HIDE_LANCE_DRAGONITE))
  F.check("counter: no Electrode is left standing", standing() == 0, "standing=" .. standing())
  F.check("counter: control returns", hasControl(), at())
  F.check("counter: the player is on a walkable tile", walkableHere(), at())
end

cases.continuesave = function()
  reseed("continuesave")
  stage()
  if not warp(B2F_GROUP, B2F_MAP, "continuesave") then F.check("continue: reached B2F", false); return end
  settle(1500)
  local r = fight(3, "continue_fight")
  F.check("continue: the Electrode faints", r == "fainted", r)
  local bx, by = F.pos()
  F.check("continue: saved inside the generator room", driveSave() == "done", at())
  softReset(); F.idle(60)
  F.check("continue: continued to the field", F.boot(nil, true))
  settle(1500)
  local cx, cy = F.pos()
  F.check("continue: Continue comes back on the same tile",
    F.grp() == B2F_GROUP and F.mapn() == B2F_MAP and cx == bx and cy == by,
    string.format("%s, saved at (%d,%d)", at(), bx, by))
  F.shot("continue_after")
  F.check("continue: the defeated Electrode stays defeated across a save and Continue",
    objectAt(SPOTS[3][1], SPOTS[3][2]) == nil,
    string.format("standing=%d counter=%d", standing(), rv(VAR_ELECTRODES_FAINTED)))
end

cases.mash = function()
  reseed("mash")
  stage()
  if not warp(B2F_GROUP, B2F_MAP, "mash") then F.check("mash: reached B2F", false); return end
  settle(1500)
  if not walkTo(SPOTS[3][1], SPOTS[3][2] + 1, "mash_walk") then
    F.check("mash: reached the bottom Electrode", false, at()); return
  end
  F.face("Up"); F.press("A", 2)
  mash(2400)
  F.check("mash: no crash screen during the fight", not F.reportCrash("mash_fight"), at())
  F.dismiss(20); settle(6000)
  F.check("mash: control returns after the fight", hasControl(), at())
  F.check("mash: the player is on a walkable tile", walkableHere(), at())
  F.shot("mash_after_fight")
  if walkTo(TRIGGER[1] - 1, TRIGGER[2] + 1, "mash_trigger") then
    walkStep("Right")
    mash(1200)
    F.check("mash: no crash screen on the Lance trigger", not F.reportCrash("mash_trigger"), at())
    F.dismiss(20); settle(6000)
    F.check("mash: control returns after the trigger", hasControl(), at())
    F.check("mash: still on a walkable tile", walkableHere(), at())
  end
  F.shot("mash_end")
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  F.dbg(); F.idle(30); F.bOut(4)
  -- Give X -> Pokemon (Basic): one Charmander, level 10
  F.dbg(); F.sel(3); F.sel(1); F.idle(20); F.spin(sdigits(4)); F.idle(20); F.spin(0, 1, 0); F.idle(60); F.bOut(4)
  F.check("setup: one Pokemon in the party", F.r8(S.gPartiesCount) == 1)
  local base = F.out .. "MahoganyGeneratorElectrodes_base.ss"
  client.savestate(base)
  for _, name in ipairs({ "respawn", "counter", "continuesave", "mash" }) do
    if not ONLY or name:find(ONLY, 1, true) then
      client.loadstate(base); F.idle(10)
      local ok, err = pcall(cases[name])
      if not ok then F.check(name .. ": no Lua error", false, tostring(err)) end
    end
  end
  F.check("no crash screen in the run", not F.crashScreen())
  F.finish()
end)
