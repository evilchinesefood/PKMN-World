-- Interrupting an ice slide: Mahogany Gym (Johto) and Sootopolis Gym (Hoenn).
--
-- No suite drove the Johto ice floor at all, and the Hoenn one was only saved on. The slide is a
-- forced movement: PLAYER_AVATAR_FLAG_FORCED_MOVE is up, the field controls still run, and a gym
-- trainer's line of sight, the Start menu and a whiteout can all land in the middle of one.
--
-- Every scenario reaches the ice with real input from the entrance warp (the routes below are the
-- shortest press sequences the slide rules allow) and asserts after each press: no crash screen,
-- the map is still the gym, the player stands on a tile the live map grid calls walkable, and
-- control comes back.
--
-- Scenarios (PW_ICE_ONLY=<name> runs one, PW_ICE_SEED=<n> reseeds the mashes):
--   mash      a seeded mash of A, B, Start, Select, L, R and the D-pad through every slide of the
--             run from the door to Pryce's platform.
--   trainer   the slide that ends under Clarissa (8,3): she must challenge from the tile the slide
--             stopped on, and after the battle the player must have control on a walkable tile and
--             the next slide must still run.
--   menu      Start pressed on alternating frames so the menu opens on the landing frame of a nine
--             tile slide, with a Pokemon following; the Trainer Card is opened and backed out of,
--             and the game must keep running and the next slide must still work.
--   whiteout  a one-Pokemon party loses to Clarissa on the ice: the whiteout must land on a
--             walkable tile outside the gym with control and the player must be able to walk back
--             in and slide again.
--   sootopolis  the Hoenn thin-ice puzzle mashed, including the slide-south chutes.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/IceSlideInterrupts.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "IceSlideInterrupts")

local HUB_GROUP = 100
local CONTEXT_SHUTDOWN = 2
local FORCED_MOVE = 0x40
local SPECIES_SWINUB, SPECIES_LAPRAS = 220, 131
local OBJ_EVENT_ID_FOLLOWER = 0xFE
local USM_ICO_TRAINER = 5
local MB_ICE = 0x20
local MB_THIN_ICE = 0x27
local METATILE_SootopolisGym_Ice_Cracked = 0x20E
local METATILE_SootopolisGym_Ice_Broken = 0x206

local BASE = tonumber(os.getenv("PW_ICE_SEED")) or 1
local ONLY = os.getenv("PW_ICE_ONLY")
local TEXT_SPEED = tonumber(os.getenv("PW_ICE_TEXT") or "") or 3   -- 0 slow .. 3 instant
-- a gym trainer can Sing a level 80 Lapras to sleep and stall for minutes of game time, so the
-- budget to clear one interruption is generous; PW_ICE_CLEAR shortens it when bisecting a hang.
local CLEAR_BUDGET = tonumber(os.getenv("PW_ICE_CLEAR") or "") or 30000

-- Mahogany Gym (92,0). Shortest press list from the door (12,28) that the slide rules allow,
-- ending beside Pryce; the ninth slide of the tail stops under Clarissa at (8,4).
local MGYM_TO_CLARISSA = { "Right", "Right", "Right", "Up", "Right", "Up", "Left", "Up", "Up",
                           "Up", "Up", "Up", "Up", "Up", "Up", "Left", "Up" }
local MGYM_TO_PRYCE = { "Right", "Right", "Down", "Right" }
local CLARISSA_TILE = { 8, 4 }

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

local function avatar() return F.r8(S.gPlayerAvatar) end
local function locked() return F.r8(S.sLockFieldControls) ~= 0 end
local function hasControl()
  return F.ow() and not locked() and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function playerObj() return S.gObjectEvents + F.r8(S.gPlayerAvatar + 5) * S.ObjectEvent.stride end
local function copyable() return F.r8(playerObj() + 0x22) end
local function behaviorHere() return F.r8(playerObj() + 0x1E) end
local function playTime()
  local sb2 = F.sb2()
  return F.r8(sb2 + 0x11) * 60 + F.r8(sb2 + 0x12)
end
local function at() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end

-- the live map grid, so "walkable" is the game's own answer and not a copy of the layout file
local function gridEntry(x, y)
  local w = F.r32(S.gBackupMapLayout)
  local p = F.r32(S.gBackupMapLayout + 8)
  if p < 0x02000000 then return 0x03FF end
  return F.r16(p + 2 * ((y + 7) * w + (x + 7)))
end
local function metatileAt(x, y) return gridEntry(x, y) & 0x3FF end
local function walkableHere()
  local x, y = F.pos()
  return ((gridEntry(x, y) >> 10) & 3) == 0
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, 0)
  b[#b + 1] = 0x02
  runScript(b)
end
local MOVE_EARTHQUAKE = 89
-- A pure-A battle driver only ever picks move slot 0, so give every slot one reliable attack:
-- a level-up slot 0 can be Perish Song or a resisted Surf and the fight runs to the frame cap.
local function armMon(index)
  for slot = 0, 3 do
    runScript({ 0x7B, index, slot, MOVE_EARTHQUAKE & 0xFF, MOVE_EARTHQUAKE >> 8, 0x02 })
  end
end
local function clearParty()
  for i = 0, 5 do
    for j = 0, S.Pokemon.size - 4, 4 do F.w32(S.gParties + i * S.Pokemon.size + j, 0) end
  end
  F.w8(S.gPartiesCount, 0)
end

local function follower()
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r8(o + 8) == OBJ_EVENT_ID_FOLLOWER then return o end
  end
end

-- press dir until the player leaves the tile, then let the whole slide play out.
-- mash(i) may press extra buttons on each frame.
local function slideStep(dir, mash)
  local x0, y0 = F.pos()
  local frame = 0
  for _ = 1, 48 do
    frame = frame + 1
    local t = { [dir] = true }
    if mash then mash(t, frame) end
    joypad.set(t); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 then break end
    if locked() or not F.ow() then break end
  end
  -- gBattlersCount stays at its last value after a battle ends, so it cannot say "a battle is
  -- running": a slide right after one would be cut off on its first frame. Watch the callback.
  local still, lx, ly = 0, F.pos()
  for _ = 1, 600 do
    frame = frame + 1
    local t = {}
    if mash then mash(t, frame) end
    joypad.set(t); emu.frameadvance()
    local x, y = F.pos()
    if x == lx and y == ly then still = still + 1 else still = 0; lx, ly = x, y end
    if locked() or not F.ow() then break end
    if still > 22 and (avatar() & FORCED_MOVE) == 0 and F.r8(S.gPlayerAvatar + 3) == 0 then break end
  end
  joypad.set({})
  local x, y = F.pos()
  return x, y, x ~= x0 or y ~= y0
end

local function awaitControl(maxT)
  for _ = 1, (maxT or 600) do
    if hasControl() then return true end
    F.idle(1)
  end
  return hasControl()
end

-- clear whatever is on screen: A through a battle, B through text, and the forced-switch party
-- screen driven by its own key sequence (a fixed cycle strands on the fainted Pokemon).
local partyKey
local function clearInterrupt(budget)
  for _ = 1, (budget or 3000) do
    local key
    if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then
      partyKey = partyKey or F.forcedSwitchKeys()
      key = partyKey()
    elseif F.cb2() == (S.BattleMainCB2 & ~1) then
      key = "A"
    else
      partyKey = nil
      key = "B"
    end
    joypad.set({ [key] = true }); emu.frameadvance(); joypad.set({}); emu.frameadvance()
    if hasControl() then return true end
  end
  return hasControl()
end

-- A scenario that beats a gym trainer leaves her defeat flag set, and the next scenario would
-- then walk past a trainer who no longer looks up. Mahogany's trainers live in the Johto trainer
-- flag bank, so clear the whole 32 byte bank between scenarios.
local function clearJohtoTrainerFlags()
  for i = 0, 31 do F.w8(F.sb3() + S.SaveBlock3.johtoTrainerFlags + i, 0) end
end

local function toMahoganyGym(tag)
  return F.warpTo(0, 9, 2, 0, 0, 0, 0, 0, 0, 92, 0, tag)
end

-- Walk a solved press list. A gym trainer can challenge at the end of any slide; that is the
-- point of the floor, so clear the challenge and carry on from the same tile.
local function runRoute(list, tag, mash, stop)
  local interrupts = 0
  for i, d in ipairs(list) do
    local x, y, moved = slideStep(d, mash)
    if F.reportCrash(string.format("%s_%d", tag, i)) then
      F.check(tag .. ": no crash screen", false, string.format("step %d %s at %s", i, d, at()))
      return false
    end
    if locked() or not F.ow() then
      interrupts = interrupts + 1
      if not clearInterrupt(CLEAR_BUDGET) then
        F.check(tag .. ": control comes back after a challenge on the ice", false,
          string.format("step %d at %s lock=%d cb2=%08X", i, at(), F.r8(S.sLockFieldControls), F.cb2()))
        F.shot(tag .. "_stuck")
        return false
      end
      x, y = F.pos()
    end
    if not moved then
      F.L(string.format("  %s step %d (%s) did not move, at %s", tag, i, d, at()))
    end
    if stop and stop() then return true, i, interrupts end
    if ((gridEntry(x, y) >> 10) & 3) ~= 0 then
      F.check(tag .. ": the slide never stops inside a wall", false, string.format("step %d at %s", i, at()))
      return false
    end
  end
  return true, nil, interrupts
end

----------------------------------------------------------------------------------------------
local cases = {}

cases.mash = function()
  reseed("mash")
  if not toMahoganyGym("mash") then F.check("mash: reached Mahogany Gym", false); return end
  createMon(SPECIES_LAPRAS, 80)
  createMon(SPECIES_LAPRAS, 80)
  createMon(SPECIES_SWINUB, 80)
  for i = 0, 2 do armMon(i) end
  local keys = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
  local dirs = { "Up", "Down", "Left", "Right" }
  local function mash(t, _)
    if rnd(3) == 0 then t[keys[rnd(#keys) + 1]] = true end
    if rnd(9) == 0 then t[keys[rnd(#keys) + 1]] = true end
  end
  local interrupts, reentries = 0, 0
  for i = 1, 40 do
    local d = dirs[rnd(#dirs) + 1]
    local x, y = slideStep(d, mash)
    if F.reportCrash("mash_" .. i) then F.check("mash: no crash screen", false, at()); return end
    if locked() or not F.ow() then
      interrupts = interrupts + 1
      if not clearInterrupt(CLEAR_BUDGET) then
        F.check("mash: control comes back after an interruption", false,
          string.format("round %d, lock=%d cb2=%08X %s", i, F.r8(S.sLockFieldControls), F.cb2(), at()))
        F.shot("mash_stuck")
        return
      end
      x, y = F.pos()
    end
    if not walkableHere() then
      F.check("mash: the player never comes to rest inside a wall", false,
        string.format("round %d at %s entry=%04X", i, at(), gridEntry(x, y)))
      F.shot("mash_in_wall")
      return
    end
    if F.grp() ~= 92 or F.mapn() ~= 0 then
      -- the mash walked out of the door; that is legal, go back in
      reentries = reentries + 1
      if not toMahoganyGym("mash_back") then F.check("mash: back into the gym", false, at()); return end
    end
    if i % 10 == 0 then F.L(string.format("  mash round %2d %-5s -> %s", i, d, at())) end
  end
  F.L(string.format("  mash cleared %d interruptions and %d trips out of the door", interrupts, reentries))
  F.check("mash: no crash screen through the run", not F.crashSeen)
  F.check("mash: control returns at the end", awaitControl(900), at())
  F.check("mash: the player is on a walkable tile", walkableHere(), at())
  F.check("mash: the field is free to walk", F.ensureFree(), at())
  F.check("mash: the party survived the mash", F.r8(S.gPartiesCount) == 3, tostring(F.r8(S.gPartiesCount)))
  F.shot("mash_end")
end

cases.trainer = function()
  reseed("trainer")
  clearJohtoTrainerFlags()
  if not toMahoganyGym("trainer") then F.check("trainer: reached Mahogany Gym", false); return end
  createMon(SPECIES_SWINUB, 60)
  createMon(SPECIES_LAPRAS, 60)
  armMon(0); armMon(1)
  F.check("trainer: a party is in hand", F.r8(S.gPartiesCount) >= 2, tostring(F.r8(S.gPartiesCount)))
  local ok, _, routeInterrupts = runRoute(MGYM_TO_CLARISSA, "trainer")
  if not ok then return end
  local x, y = F.pos()
  F.L(string.format("  after the last slide: %s beh=%02X av=%02X", at(), behaviorHere(), avatar()))
  F.check("trainer: the slide stops on the tile below Clarissa",
    x == CLARISSA_TILE[1] and y == CLARISSA_TILE[2], at())
  -- she rotates, so she may look up on the landing frame of the last slide (the route clears
  -- that one itself) or a moment later; either counts as a challenge from the ice.
  local sawBattle = routeInterrupts > 0
  if not sawBattle then
    for _ = 1, 40 do
      F.idle(30)
      if locked() or not F.ow() then sawBattle = true; break end
    end
  end
  F.shot("trainer_challenge")
  F.check("trainer: Clarissa challenges the player standing on the ice", sawBattle,
    string.format("%s lock=%d battlers=%d", at(), F.r8(S.sLockFieldControls), F.battlers()))
  if not sawBattle then return end
  if routeInterrupts == 0 then
    local inBattle = false
    for _ = 1, 600 do
      if F.cb2() == (S.BattleMainCB2 & ~1) then inBattle = true; break end
      joypad.set({ B = true }); emu.frameadvance(); joypad.set({}); emu.frameadvance()
    end
    F.check("trainer: the challenge reaches a battle", inBattle, string.format("%s cb2=%08X", at(), F.cb2()))
  end
  F.check("trainer: control comes back after the battle", clearInterrupt(CLEAR_BUDGET),
    string.format("%s lock=%d battlers=%d cb2=%08X", at(), F.r8(S.sLockFieldControls), F.battlers(), F.cb2()))
  F.check("trainer: no crash screen", not F.reportCrash("trainer_after"))
  local ax, ay = F.pos()
  F.L(string.format("  after the battle: %s outcome=%d av=%02X", at(), F.outcome(), avatar()))
  F.check("trainer: the player is on a walkable tile after the battle", walkableHere(), at())
  F.check("trainer: the forced-move flag is cleared after the battle", (avatar() & FORCED_MOVE) == 0,
    string.format("avatar=%02X", avatar()))
  F.shot("trainer_after")
  -- the ice must still work
  local bx, by = slideStep("Down")
  F.check("trainer: the ice still slides after the battle", by > ay + 1 or bx ~= ax,
    string.format("(%d,%d) -> (%d,%d)", ax, ay, bx, by))
  F.check("trainer: still walkable after that slide", walkableHere(), at())
end

cases.menu = function()
  reseed("menu")
  -- the party is made before the warp so the follower spawns with the map
  createMon(SPECIES_LAPRAS, 80)
  armMon(0)
  for phase = 0, 1 do
    if not toMahoganyGym("menu" .. phase) then F.check("menu: reached Mahogany Gym", false); return end
    local list = {}
    for i = 1, 15 do list[i] = MGYM_TO_CLARISSA[i] end   -- door to (13,13)
    if not runRoute(list, "menu" .. phase) then return end
    local sx, sy = F.pos()
    F.check(string.format("menu phase %d: staged at the foot of the five tile slide", phase),
      sx == 13 and sy == 13, at())
    F.check(string.format("menu phase %d: a Pokemon is following", phase), follower() ~= nil)
    -- hold Left to start the slide west, then tap Start on alternating frames from halfway on,
    -- so one phase lands it on the frame the slide stops
    local opened, ox, oy, copy = false, -1, -1, -1
    for i = 1, 400 do
      local t = {}
      if i <= 16 then t.Left = true end
      local px = F.pos()
      if i > 16 and px <= 10 and (i + phase) % 2 == 0 then t.Start = true end
      joypad.set(t); emu.frameadvance()
      if locked() then ox, oy = F.pos(); copy = copyable(); opened = true; break end
    end
    joypad.set({})
    F.L(string.format("  phase %d: menu opened=%s at (%d,%d) copyable=%d avatar=%02X", phase,
      tostring(opened), ox, oy, copy, avatar()))
    F.shot("menu_open_" .. phase)
    F.check(string.format("menu phase %d: the Start menu never opens on a wall tile", phase),
      not opened or ((gridEntry(ox, oy) >> 10) & 3) == 0, string.format("(%d,%d)", ox, oy))
    if opened then
      F.idle(30)
      if F.selectStartIcon(USM_ICO_TRAINER) then
        F.press("A", 2); F.idle(150)
        F.press("B", 2); F.idle(180)
      end
      for _ = 1, 4 do F.press("B", 2); F.idle(25) end
    end
    local t0 = playTime(); F.idle(120)
    F.check(string.format("menu phase %d: the game keeps running after the menu closes", phase),
      playTime() ~= t0, string.format("play time %d -> %d", t0, playTime()))
    if locked() or not F.ow() then clearInterrupt(CLEAR_BUDGET) end
    F.check(string.format("menu phase %d: control returns", phase), awaitControl(900), at())
    F.check(string.format("menu phase %d: no crash screen", phase), not F.reportCrash("menu_" .. phase))
    F.check(string.format("menu phase %d: the player is on a walkable tile", phase), walkableHere(), at())
    local ax, ay = F.pos()
    local bx, by = slideStep("Up")
    F.check(string.format("menu phase %d: the ice still slides afterwards", phase), bx ~= ax or by ~= ay,
      string.format("(%d,%d) -> (%d,%d)", ax, ay, bx, by))
    if locked() or not F.ow() then clearInterrupt(CLEAR_BUDGET) end
    F.idle(60)
    local fl = follower()
    local px, py = F.pos()
    local fx = fl and F.rs16(fl + S.ObjectEvent.x) - 7 or -99
    local fy = fl and F.rs16(fl + S.ObjectEvent.y) - 7 or -99
    F.check(string.format("menu phase %d: the follower comes back beside the player", phase),
      fl ~= nil and math.abs(fx - px) + math.abs(fy - py) <= 1,
      string.format("follower (%d,%d) player (%d,%d)", fx, fy, px, py))
    F.shot("menu_after_" .. phase)
  end
end

cases.whiteout = function()
  reseed("whiteout")
  clearJohtoTrainerFlags()
  if not toMahoganyGym("whiteout") then F.check("whiteout: reached Mahogany Gym", false); return end
  clearParty()
  createMon(SPECIES_SWINUB, 5)
  F.check("whiteout: one weak Pokemon in the party", F.r8(S.gPartiesCount) == 1, tostring(F.r8(S.gPartiesCount)))
  local money0 = F.money()
  -- Any of the five trainers on this floor beats a level 5 Swinub, so the route runs until the
  -- loss takes the player out of the gym rather than insisting on one particular trainer.
  local inGym = function() return F.grp() == 92 and F.mapn() == 0 end
  local ok, step = runRoute(MGYM_TO_CLARISSA, "whiteout", nil, function() return not inGym() end)
  if not ok then return end
  F.check("whiteout: a gym trainer beats the one-Pokemon party on the ice", not inGym(),
    string.format("step %s at %s", tostring(step), at()))
  if inGym() then return end
  F.check("whiteout: control returns after the whiteout", awaitControl(1800),
    string.format("%s lock=%d cb2=%08X", at(), F.r8(S.sLockFieldControls), F.cb2()))
  F.check("whiteout: no crash screen", not F.reportCrash("whiteout_after"))
  F.shot("whiteout_after")
  F.L(string.format("  whiteout landed at %s money %d -> %d", at(), money0, F.money()))
  F.check("whiteout: the player is on a walkable tile", walkableHere(), at())
  F.check("whiteout: the forced-move flag is cleared", (avatar() & FORCED_MOVE) == 0,
    string.format("avatar=%02X", avatar()))
  F.check("whiteout: the party is revived", F.r8(S.gPartiesCount) == 1 and F.r16(S.gParties + S.Pokemon.hp) > 0,
    string.format("hp=%d", F.r16(S.gParties + S.Pokemon.hp)))
  F.check("whiteout: the field is free to walk", F.ensureFree(), at())
  -- back onto the same ice: the floor must still slide after a whiteout off it
  if not toMahoganyGym("whiteout_again") then
    F.check("whiteout: the gym can be re-entered", false, at()); return
  end
  clearParty()
  createMon(SPECIES_LAPRAS, 80)
  armMon(0)
  -- the door sits on plain floor, so walk the first legs of the route and watch for a real slide
  local best, bx, by = 0, F.pos()
  for i = 1, 6 do
    local x0, y0 = F.pos()
    local x1, y1 = slideStep(MGYM_TO_CLARISSA[i])
    if locked() or not F.ow() then clearInterrupt(CLEAR_BUDGET); x1, y1 = F.pos() end
    local d = math.abs(x1 - x0) + math.abs(y1 - y0)
    if d > best then best, bx, by = d, x1, y1 end
  end
  F.check("whiteout: the ice still slides after a whiteout off it", best > 1,
    string.format("longest slide %d tiles, ending (%d,%d)", best, bx, by))
  F.check("whiteout: the player rests on a walkable tile", walkableHere(), at())
  F.check("whiteout: no crash screen on the second ride", not F.reportCrash("whiteout_again"))
end

cases.sootopolis = function()
  reseed("sootopolis")
  -- Sootopolis Gym 1F is (15,0); warp 0 is the door at (8,25)
  if not F.warpTo(0, 1, 5, 0, 0, 0, 0, 0, 0, 15, 0, "sgym") then
    F.check("sootopolis: reached Sootopolis Gym", false); return
  end
  createMon(SPECIES_LAPRAS, 40)
  armMon(0)
  local keys = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
  local function mash(t, _)
    local k = keys[rnd(#keys) + 1]
    if rnd(3) == 0 then t[k] = true end
  end
  -- up the middle: thin ice, then the slide-south chutes at x=8
  local route = { "Up", "Up", "Up", "Up", "Up", "Up", "Up", "Up", "Up", "Up", "Up", "Up" }
  for i, d in ipairs(route) do
    local x, y = slideStep(d, mash)
    if F.reportCrash("soot_" .. i) then F.check("sootopolis: no crash screen", false, at()); return end
    if locked() or not F.ow() then
      if not clearInterrupt() then
        F.check("sootopolis: control comes back after an interruption", false,
          string.format("step %d %s lock=%d", i, at(), F.r8(S.sLockFieldControls)))
        F.shot("soot_stuck"); return
      end
    end
    if ((gridEntry(x, y) >> 10) & 3) ~= 0 then
      F.check("sootopolis: the player never ends inside a wall", false, string.format("step %d %s", i, at()))
      F.shot("soot_in_wall"); return
    end
    F.L(string.format("  sootopolis step %2d %-5s -> %s beh=%02X", i, d, at(), behaviorHere()))
  end
  F.check("sootopolis: control returns", awaitControl(900), at())
  F.check("sootopolis: the player is on a walkable tile", walkableHere(), at())
  F.check("sootopolis: still in the gym", F.grp() == 15 and F.mapn() == 0, at())
  F.shot("soot_end")
end

-- Sootopolis Gym's thin ice: the first step cracks a tile, the second breaks it and drops the
-- player to the floor below. The cracked tiles are kept in three row vars, so they have to still
-- be marked after leaving the gym and coming back.
local function toSootopolisGym(tag) return F.warpTo(0, 1, 5, 0, 0, 0, 0, 0, 0, 15, 0, tag) end

cases.cracks = function()
  reseed("cracks")
  if not toSootopolisGym("cracks") then F.check("cracks: reached Sootopolis Gym", false); return end
  for _ = 1, 6 do slideStep("Up") end
  local x, y = F.pos()
  F.check("cracks: standing on thin ice", behaviorHere() == MB_THIN_ICE,
    string.format("%s beh=%02X", at(), behaviorHere()))
  if behaviorHere() ~= MB_THIN_ICE then F.shot("cracks_lost"); return end
  F.idle(30)
  F.check("cracks: the first step cracks the tile",
    metatileAt(x, y) == METATILE_SootopolisGym_Ice_Cracked,
    string.format("metatile %03X at (%d,%d)", metatileAt(x, y), x, y))
  slideStep("Up")
  local cx, cy = F.pos()
  slideStep("Down")
  local fell = false
  for _ = 1, 600 do
    F.idle(2)
    if F.grp() == 15 and F.mapn() == 1 then fell = true; break end
  end
  F.check("cracks: no crash screen on the break", not F.reportCrash("cracks_break"))
  F.check("cracks: the second step drops the player onto the floor below", fell, at())
  F.check("cracks: control returns after the drop", awaitControl(1200), at())
  F.check("cracks: the player lands on a walkable tile", walkableHere(), at())
  F.shot("cracks_fell")
  -- the floor below has its own trainers, and one of them looks up a beat after the player lands,
  -- so wait for the challenge before trying to leave rather than only sampling once
  for _ = 1, 10 do
    F.idle(30)
    if locked() or not F.ow() then
      F.check("cracks: control comes back after the landing", clearInterrupt(CLEAR_BUDGET),
        string.format("%s lock=%d cb2=%08X", at(), F.r8(S.sLockFieldControls), F.cb2()))
      break
    end
  end
  -- the puzzle is kept in temp vars, so a map load is its reset: the floor must come back whole
  -- and walkable rather than keeping a hole the player could not cross
  if not toSootopolisGym("cracks_back") then F.check("cracks: re-entered the gym", false); return end
  local function marked(mx, my)
    local t = metatileAt(mx, my)
    return t == METATILE_SootopolisGym_Ice_Cracked or t == METATILE_SootopolisGym_Ice_Broken
  end
  F.check("cracks: the broken tile is whole again on re-entry", not marked(x, y),
    string.format("metatile %03X at (%d,%d)", metatileAt(x, y), x, y))
  F.check("cracks: the cracked tile is whole again on re-entry", not marked(cx, cy),
    string.format("metatile %03X at (%d,%d)", metatileAt(cx, cy), cx, cy))
  for _ = 1, 6 do slideStep("Up") end
  F.check("cracks: the reset floor can be walked again", behaviorHere() == MB_THIN_ICE, 
    string.format("%s beh=%02X", at(), behaviorHere()))
  F.check("cracks: it cracks again", metatileAt(F.pos()) == METATILE_SootopolisGym_Ice_Cracked,
    string.format("metatile %03X", metatileAt(F.pos())))
  F.shot("cracks_back")
end

local ORDER = { "mash", "trainer", "menu", "whiteout", "sootopolis", "cracks" }

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | TEXT_SPEED)
  F.L(string.format("seed %d text speed %d", BASE, TEXT_SPEED))
  for _, name in ipairs(ORDER) do
    if not ONLY or name:find(ONLY, 1, true) then
      F.L("")
      cases[name]()
    end
  end
  F.finish()
end)
