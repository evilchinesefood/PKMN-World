-- Losing a real trainer battle on purpose, and cutting the power at the two moments a trainer
-- battle hands control over: the intro transition, and the first frame the field comes back.
--
-- The bed is Route 102's Calvin (33,14), who faces down with a sight range of three, so a walk
-- north up column 33 from (33,17) is a real spot on flat ground, with no forced movement, no
-- weather and no water in the way.
--
--   loss    A party that cannot win loses to him. The whiteout must charge the wallet, land the
--           player on the recorded heal point, heal the party, leave his trainer flag clear and
--           let him challenge again when the player walks back into the same cone.
--   intro   The game is saved on the tile, the walk starts the battle, and the four-button reset
--           is held during the intro transition, before the battle's own main callback runs.
--           Continue must give back the saved tile and party with no battle in progress, and he
--           must still be unbeaten.
--   back    The same save, but the battle is won and the reset lands on the first frame control
--           returns to the field. The win was never saved, so Continue must give back the saved
--           state and an unbeaten Calvin, not a half-applied win.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/TrainerLossAndResetEdges.lua
-- (PW_TLRE_CASE=name,name runs a subset.)

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "TrainerLossAndResetEdges")

local HUB_GROUP = 100
local GRP_HOENN, MAP_ROUTE102, MAP_OLDALE = 0, 17, 10
-- Column 33 is walkable only as far down as row 17, and rows 15 to 17 are all inside his sight
-- cone, so the player waits one tile to the east and steps west into it.
local START = { 34, 17 }
local SPOT = { 33, 17 }
local CALVIN = { 33, 14 }
local TRAINER_CALVIN_1 = 318
local TRAINER_FLAGS_START = 0x500

-- A fresh save has no recorded heal point (0/0 (0,0)), so the whiteout falls back to the game's
-- own start. The suite records the Oldale Town Centre's own heal location first. Because
-- OW_WHITEOUT_CUTSCENE is GEN_LATEST and that warp data is in the heal-location table,
-- SetWarpDestinationToLastHealLocation takes the Gen 4 branch and the respawn lands inside the
-- Centre beside its nurse, not on the town tile.
local HEAL = { grp = 0, map = 10, x = 6, y = 17 }
local RESPAWN = { grp = 2, map = 2 }   -- MAP_OLDALE_TOWN_POKEMON_CENTER_1F

local SPECIES_MAGIKARP, SPECIES_LAPRAS = 129, 131
local MOVE_SPLASH, MOVE_SURF = 150, 57
local CONTEXT_RUNNING = 0
local MAP_OFFSET = 7
local BATTLE_TYPE_TRAINER = 1 << 3
local B_OUTCOME_WON, B_OUTCOME_LOST = 1, 2
local USM_ICO_SAVE, SAVE_SENTINEL = 7, 0xFFFF
local PARTY_SIZE = 6
local SCRIPT_BUF = 0x02020000

-- ---- readers ---------------------------------------------------------------------------------
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function where()
  local x, y = F.pos()
  return string.format("grp=%d map=%d (%d,%d)", F.grp(), F.mapn(), x, y)
end
local function healPoint()
  local a = F.sb1() + S.SaveBlock1.lastHealLocation
  return F.rs8(a), F.rs8(a + 1), F.rs16(a + 4), F.rs16(a + 6)
end
local function setHealPoint(g, m, x, y)
  local a = F.sb1() + S.SaveBlock1.lastHealLocation
  F.w8(a, g); F.w8(a + 1, m); F.w8(a + 2, 0xFF)
  F.w16(a + 4, x); F.w16(a + 6, y)
end
local function healStr()
  local g, m, x, y = healPoint()
  return string.format("%d/%d (%d,%d)", g, m, x, y)
end
local function partyHash()
  local h = 0
  for i = 0, PARTY_SIZE * S.Pokemon.size - 4, 4 do h = (h * 33 + F.r32(S.gParties + i)) & 0xFFFFFFFF end
  return h
end
local function flagAddr(id) return F.sb1() + S.SaveBlock1.flags + id // 8, 1 << (id % 8) end
local function getFlag(id) local a, bit = flagAddr(id); return (F.r8(a) & bit) ~= 0 end
local function setFlag(id, on)
  local a, bit = flagAddr(id)
  F.w8(a, on and (F.r8(a) | bit) or (F.r8(a) & ~bit & 0xFF))
end
local function calvinBeaten() return getFlag(TRAINER_FLAGS_START + TRAINER_CALVIN_1) end
-- Each case needs him unbeaten; a case that wins his battle would otherwise silence him for the
-- rest of the run.
local function clearCalvin() setFlag(TRAINER_FLAGS_START + TRAINER_CALVIN_1, false) end
-- A fainted party reads 0 in every slot's current HP; a whiteout heal must undo that.
local function partyHp()
  local alive, total = 0, F.r8(S.gPartiesCount)
  for s = 0, total - 1 do
    if F.r16(S.gParties + s * S.Pokemon.size + S.Pokemon.hp) > 0 then alive = alive + 1 end
  end
  return alive, total
end
-- The first object on column `x` between `yTop` and `yBottom` (exclusive of the player's tile).
local function objInColumn(x, yTop, yBottom)
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 then
      local ox = F.rs16(b + S.ObjectEvent.x) - MAP_OFFSET
      local oy = F.rs16(b + S.ObjectEvent.y) - MAP_OFFSET
      if ox == x and oy >= yTop and oy < yBottom then return oy end
    end
  end
end
local function objDump(tag)
  local out = {}
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 then
      out[#out + 1] = string.format("%d:(%d,%d)", F.r8(b + S.ObjectEvent.localId),
        F.rs16(b + S.ObjectEvent.x) - MAP_OFFSET, F.rs16(b + S.ObjectEvent.y) - MAP_OFFSET)
    end
  end
  F.L("  " .. tag .. " objects: " .. table.concat(out, " "))
end

-- ---- setup -----------------------------------------------------------------------------------
local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  F.idle(20)
end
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
local function clearParty()
  for off = 0, PARTY_SIZE * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function options() return F.sb2() + S.SaveBlock2.optionsU16 end
local function instantText() F.w16(options(), (F.r16(options()) & ~7) | 3) end
local function setMoney(v)
  F.w32(F.sb1() + S.SaveBlock1.money, v ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey))
end

-- Warping to the map the player is already on leaves the debug menu open, so step off it first.
local function warpAway(grp, map)
  if not (F.grp() == grp and F.mapn() == map) then return end
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(GRP_HOENN)); F.spin(d(MAP_OLDALE))
    F.press("A", 2)
    for _ = 1, 400 do
      F.idle(1)
      if F.ow() and F.grp() == GRP_HOENN and F.mapn() == MAP_OLDALE then F.idle(90); return end
    end
    F.bOut(5)
  end
end

local function warpToCoords(grp, map, x, y, tag)
  for _ = 1, 200 do
    if hasControl() then break end
    F.press("B", 2); F.idle(10)
  end
  warpAway(grp, map)
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(grp)); F.spin(d(map))
    F.press("A", 2)
    for _ = 1, 600 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, x)
      F.w16(S.sWarpDestination + 6, y)
      F.idle(1)
      local px, py = F.pos()
      if F.ow() and F.grp() == grp and F.mapn() == map and px == x and py == y then
        -- No ensureFree here: it steps the player, and one step west is the spot under test.
        F.idle(120)
        for _ = 1, 60 do
          if hasControl() then break end
          F.press("B", 2); F.idle(10)
        end
        return true
      end
    end
    F.bOut(5)
  end
  F.L(string.format("  warpfail %s: ow=%s control=%s cb2=%08X lock=%d script=%d %s", tag,
    tostring(F.ow()), tostring(hasControl()), F.cb2(), F.r8(S.sLockFieldControls),
    F.r8(S.sGlobalScriptContextStatus), where()))
  F.shot(tag .. "_warpfail")
  return false
end

local function usmIcons()
  local p = F.r32(S.sUsmState)
  if p < 0x02000000 or p >= 0x02040000 then return "nostate" end
  local n = F.r8(p + 23)
  if n < 1 or n > 12 then return "n=" .. n end
  local out = {}
  for i = 0, n - 1 do out[#out + 1] = F.r8(p + 11 + i) end
  return table.concat(out, ",")
end
local function driveSave()
  F.w16(S.gSaveAttemptStatus, SAVE_SENTINEL)
  -- B presses only: F.ensureFree steps the player, and one step west walks into the cone.
  for _ = 1, 60 do
    if hasControl() then break end
    F.press("B", 2); F.idle(10)
  end
  F.L(string.format("  save: pre-Start ow=%s control=%s cb2=%08X lock=%d script=%d %s",
    tostring(F.ow()), tostring(hasControl()), F.cb2(), F.r8(S.sLockFieldControls),
    F.r8(S.sGlobalScriptContextStatus), where()))
  F.press("Start", 2); F.idle(90)
  if not F.selectStartIcon(USM_ICO_SAVE) then
    F.L(string.format("  save: post-Start cb2=%08X icons=%s", F.cb2(), usmIcons()))
    F.shot("save_nomenu")
    return "noicon"
  end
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

-- Step west into Calvin's cone. Returns the frame the battle flags first showed a trainer.
local function walkIntoCalvin(tag, budget)
  for _ = 1, 3 do
    local x = F.pos()
    if inBattle() or F.r8(S.sLockFieldControls) ~= 0 or x == SPOT[1] then break end
    F.step("Left")
  end
  for i = 1, budget or 3000 do
    if (F.battleFlags() & BATTLE_TYPE_TRAINER) ~= 0 then return i end
    F.idle(1)
    if i % 20 == 0 and F.r8(S.sLockFieldControls) ~= 0 then F.press("A", 2) end
    if F.reportCrash(tag .. "_walk") then return nil end
  end
  return nil
end

local function ctrl(b) return F.r32(S.gBattlerControllerFuncs + b * 4) & ~1 end
local function isAction()
  for _, p in ipairs(S.ActionInputFunctions) do if ctrl(0) == (p & ~1) then return true end end
  return false
end
-- Mash through a battle without steering. With a Magikarp that only knows SPLASH this loses; with
-- a Lv100 Lapras holding SURF against Calvin's Zigzagoon it wins.
local function mashBattle(tag, budget, onField, keepAlive)
  -- The spot is detected while the intro transition is still running, so wait for the battle's
  -- own main callback before treating "not in battle" as "the battle is over".
  -- The approach walk and the challenge text come first and both wait on A.
  local started = false
  for i = 1, 3000 do
    if inBattle() then started = true; break end
    if i % 12 == 0 then F.press("A", 2) else F.idle(1) end
    if F.reportCrash(tag .. "_intro") then return false end
  end
  F.L(string.format("  %s: battle started=%s flags=0x%08X", tag, tostring(started), F.battleFlags()))
  for i = 1, budget or 40000 do
    if not inBattle() then
      if onField and hasControl() then return true end
      if not onField then break end
    end
    -- keepAlive tops the lead up between turns only, so the write never lands inside a damage or
    -- faint sequence. It is how a case that only needs the battle to END avoids a second whiteout.
    if keepAlive and isAction() then
      F.w16(S.gBattleMons + S.BattlePokemon.hp, F.r16(S.gBattleMons + S.BattlePokemon.maxHP))
    end
    if i % 10 == 0 then F.press("A", 2) end
    if i % 1200 == 0 then
      F.L(string.format("    %s t=%d cb2=%08X battlers=%d hp0=%d hp1=%d outcome=%d", tag, i, F.cb2(),
        F.r8(S.gBattlersCount), F.r16(S.gBattleMons + S.BattlePokemon.hp),
        F.r16(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.hp), F.outcome()))
    end
    F.idle(1)
    if F.reportCrash(tag .. "_battle") then return false end
    if onField and hasControl() then return true end
  end
  return true
end
local function settle(tag, budget)
  for i = 1, budget or 6000 do
    if hasControl() then return true end
    F.idle(1)
    if i % 12 == 0 then F.press("A", 2) end
    if i % 97 == 0 then F.press("B", 2) end
    if F.reportCrash(tag .. "_settle") then return false end
  end
  return hasControl()
end

-- ---- cases -----------------------------------------------------------------------------------
local function giveLoser()
  clearParty(); createMon(SPECIES_MAGIKARP, 5, { MOVE_SPLASH })
end
local function giveWinner()
  clearParty(); createMon(SPECIES_LAPRAS, 100, { MOVE_SURF })
end

local function caseLoss()
  local tag = "loss"
  -- Reach the waiting tile BEFORE clearing his flag: the previous case can leave the player
  -- standing inside the cone, where an unbeaten Calvin challenges at once.
  if not F.check(tag .. ": reaches Route 102 beside the trainer's column",
    warpToCoords(GRP_HOENN, MAP_ROUTE102, START[1], START[2], tag)) then return end
  giveLoser()
  clearCalvin()
  setMoney(50000)
  setHealPoint(HEAL.grp, HEAL.map, HEAL.x, HEAL.y)
  instantText(); F.idle(60)
  local hg, hm, hx, hy = healPoint()
  local money0 = F.money()
  F.L(string.format("%s: start %s money=%d heal=%s beaten=%s", tag, where(), money0, healStr(),
    tostring(calvinBeaten())))
  F.shot(tag .. "_start")

  local hit = walkIntoCalvin(tag)
  if not F.check(tag .. ": the trainer spots the player walking up his column", hit ~= nil, where()) then
    F.shot(tag .. "_nospot"); return
  end
  F.check(tag .. ": it is a trainer battle", (F.battleFlags() & BATTLE_TYPE_TRAINER) ~= 0,
    string.format("gBattleTypeFlags=0x%08X", F.battleFlags()))
  mashBattle(tag, 40000, false)
  local outcome = F.outcome()
  F.L(string.format("%s: battle outcome %d", tag, outcome))
  if not F.check(tag .. ": the player loses", outcome == B_OUTCOME_LOST, "outcome=" .. outcome) then
    F.shot(tag .. "_notlost"); return
  end
  if not F.check(tag .. ": the field comes back after the whiteout", settle(tag, 9000), where()) then
    F.shot(tag .. "_stuck"); return
  end
  F.idle(90)
  local x, y = F.pos()
  local money1 = F.money()
  local alive, total = partyHp()
  F.L(string.format("%s: after %s money=%d->%d party=%d/%d", tag, where(), money0, money1, alive, total))
  F.shot(tag .. "_respawn")
  F.check(tag .. ": the whiteout lands in the recorded heal point's Centre",
    F.grp() == RESPAWN.grp and F.mapn() == RESPAWN.map,
    string.format("%s heal=%s want %d/%d", where(), healStr(), RESPAWN.grp, RESPAWN.map))
  F.check(tag .. ": the loss costs money", money1 < money0, money0 .. " -> " .. money1)
  F.check(tag .. ": the party is healed", alive == total and total > 0,
    string.format("%d/%d", alive, total))
  F.check(tag .. ": the trainer is not marked beaten by a loss", not calvinBeaten())

  -- Back for the rematch of the same first battle: he must challenge again, not walk past.
  if not F.check(tag .. ": returns to the same tile",
    warpToCoords(GRP_HOENN, MAP_ROUTE102, START[1], START[2], tag .. "_again")) then return end
  objDump(tag .. "_again")
  -- He spots the player the moment the map settles and starts walking down column 33, so read
  -- his column rather than the tile he began on.
  giveWinner()
  local cb = objInColumn(CALVIN[1], CALVIN[2], SPOT[2] + 1)
  F.check(tag .. ": the trainer is still in his column above the player", cb ~= nil, tostring(cb))
  local again = walkIntoCalvin(tag .. "_again")
  F.check(tag .. ": the trainer challenges again after the loss", again ~= nil, where())
  if again then
    mashBattle(tag .. "_again", 40000, false, true)
    F.L(string.format("%s: rematch outcome %d", tag, F.outcome()))
    settle(tag .. "_again", 9000)
  end
  F.L(string.format("%s: case ends %s control=%s", tag, where(), tostring(hasControl())))
  F.shot(tag .. "_after_again")
end

-- Save on the tile, start the battle, reset at `when`, Continue, and read the save back.
local function resetCase(tag, when)
  if not F.check(tag .. ": reaches Route 102 beside the trainer's column",
    warpToCoords(GRP_HOENN, MAP_ROUTE102, START[1], START[2], tag)) then return end
  giveWinner()
  clearCalvin()
  instantText(); F.idle(60)
  local saved = driveSave()
  if not F.check(tag .. ": the game saves on the tile", saved == "done", saved) then return end
  local sx, sy = F.pos()
  local before = { grp = F.grp(), map = F.mapn(), x = sx, y = sy, party = partyHash(),
                   n = F.r8(S.gPartiesCount), money = F.money() }
  F.L(string.format("%s: saved at %s party=%08X money=%d", tag, where(), before.party, before.money))

  if when == "intro" then
    -- Step in and hold the chord the moment the field callback is gone but the battle's own main
    -- callback has not taken over: that window is the intro transition.
    for _ = 1, 3 do
      local x = F.pos()
      if not F.ow() or x == SPOT[1] then break end
      F.step("Left")
    end
    -- BattleSetup fills gBattleTypeFlags before the transition hands over to the battle's own
    -- main callback; that gap is the intro transition.
    local fired = false
    for i = 1, 4000 do
      if F.battleFlags() ~= 0 and not inBattle() then
        F.shot(tag .. "_transition"); softReset(); fired = true; break
      end
      if inBattle() then break end
      F.idle(1)
      if i % 20 == 0 and F.r8(S.sLockFieldControls) ~= 0 then F.press("A", 2) end
    end
    if not F.check(tag .. ": the reset lands inside the intro transition", fired, where()) then return end
  else
    local hit = walkIntoCalvin(tag)
    if not F.check(tag .. ": the trainer spots the player", hit ~= nil, where()) then return end
    local won = false
    for i = 1, 40000 do
      if not inBattle() and hasControl() then won = true; break end
      if i % 10 == 0 then F.press("A", 2) end
      F.idle(1)
      if F.reportCrash(tag .. "_battle") then return end
    end
    F.L(string.format("%s: battle outcome %d, control back=%s", tag, F.outcome(), tostring(won)))
    if not F.check(tag .. ": the battle is won", F.outcome() == B_OUTCOME_WON, "outcome=" .. F.outcome()) then
      return
    end
    if not F.check(tag .. ": control returns before the reset", won, where()) then return end
    F.check(tag .. ": the win marks the trainer beaten in RAM", calvinBeaten())
    softReset()
  end

  F.idle(60)
  if not F.check(tag .. ": Continue reaches the field", F.boot(nil, true)) then return end
  F.idle(60)
  if F.reportCrash(tag .. "_continue") then F.check(tag .. ": no crash on Continue", false); return end
  local x, y = F.pos()
  F.L(string.format("%s: continued at %s party=%08X money=%d beaten=%s", tag, where(), partyHash(),
    F.money(), tostring(calvinBeaten())))
  F.shot(tag .. "_continued")
  F.check(tag .. ": Continue gives back the saved tile",
    F.grp() == before.grp and F.mapn() == before.map and x == before.x and y == before.y,
    string.format("%s want %d/%d (%d,%d)", where(), before.grp, before.map, before.x, before.y))
  F.check(tag .. ": Continue gives back the saved party",
    partyHash() == before.party and F.r8(S.gPartiesCount) == before.n,
    string.format("%08X/%d want %08X/%d", partyHash(), F.r8(S.gPartiesCount), before.party, before.n))
  F.check(tag .. ": no battle is in progress", not inBattle() and hasControl(), where())
  F.check(tag .. ": the unsaved win did not stick", not calvinBeaten())
  objDump(tag .. "_continued")
  F.check(tag .. ": the trainer is back in his column",
    objInColumn(CALVIN[1], CALVIN[2], SPOT[2] + 1) ~= nil)
  local again = walkIntoCalvin(tag .. "_again")
  F.check(tag .. ": the trainer challenges again", again ~= nil, where())
  if again then
    mashBattle(tag .. "_again", 40000, false, true)
    settle(tag .. "_again", 9000)
  end
  F.shot(tag .. "_after_again")
end

local CASES = {
  loss = caseLoss,
  intro = function() resetCase("intro", "intro") end,
  back = function() resetCase("back", "back") end,
}
local ORDER = { "loss", "intro", "back" }

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  if F.reportCrash("post_boot") then F.check("boot survived", false); F.finish(); return end
  instantText()

  local pick = os.getenv and (os.getenv("PW_TLRE_CASE") or os.getenv("PW_CASE_NAME")) or nil
  local run = {}
  if pick and CASES[pick] then
    run = { pick }
  elseif pick and pick ~= "" and pick:find(",") then
    for name in pick:gmatch("[^,]+") do run[#run + 1] = name end
  else
    run = ORDER
  end
  for _, name in ipairs(run) do
    if CASES[name] then
      F.L("== case " .. name .. " ==")
      CASES[name]()
      if F.reportCrash(name .. "_end") then break end
    end
  end
  F.finish()
end)
