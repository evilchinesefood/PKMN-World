-- The road to MT. SILVER and the fight at the top, lost before it is won.
--
-- Nothing played the SILVER gate or a defeat by RED before this. The JOHTO campaign wins that
-- fight first time; the suite below arrives with a Magikarp, whites out, comes back and does it
-- properly, then walks up a third time for the rematch.
--
--   gate      before the JOHTO title the BLACK BELT at RECEPTION GATE (7,7) seals the corridor
--             west to ROUTE 28; after the title he is gone and the warp can be walked through
--   loss      RED beaten with a Lv5 Magikarp: the whiteout lands at the heal site, control
--             returns, FLAG_DEFEATED_RED stays clear, RED is still on the summit and the
--             respawn has NOT moved to NEW BARK (only his defeat does that)
--   win       the same approach with a real team: the Hall of Fame plays, Continue lands in
--             NEW BARK, FLAG_DEFEATED_RED is set and RED is visible again for the rematch
--   rematch   a second win runs the fight and no Hall of Fame, and the field is walkable
--
-- `PW_RED_SEED=<n>` reseeds the induction mash.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/MtSilverRedRetry.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "MtSilverRedRetry")

local HUB = { 100, 0 }
local SUMMIT = { 97, 8 }
local SILVER_CENTER = { 97, 9 }
local ROUTE28 = { 97, 10 }
local GATE = { 98, 10 }
local JOHTO_HOF = { 99, 10 }
local NEW_BARK = { 75, 0 }
local RED_LOCALID, RED_X, RED_Y = 1, 10, 6
local GUARD_LOCALID, GUARD_X, GUARD_Y = 2, 7, 7
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local ROW_PARTY_MENU, ROW_CLEAR_PARTY = 2, 8
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local PARTY_SIZE = 6
local SPECIES_MAGIKARP, SPECIES_RAYQUAZA = 129, 384
local MOVE_SPLASH, MOVE_SWIFT = 150, 129
local FLAG_DEFEATED_RED = 0x61D0
local FLAG_HIDE_MTSILVER_RED = 0x61D1
local FLAG_JOHTO_CHAMPION = 0xA49
local VAR_LEAGUE_STATE = 0xA080 + 0x3B
local REGION_VARS_START = 0xA000
local HEAL_NEW_BARK_GROUP, HEAL_NEW_BARK_MAP = 75, 0
local SEED = tonumber(os.getenv("PW_RED_SEED") or "") or 2026

local MASH = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
local rngState = SEED
local function rnd(n)
  rngState = (rngState * 1103515245 + 12345) & 0x7FFFFFFF
  return (rngState >> 8) % n
end

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function on(m) return F.grp() == m[1] and F.mapn() == m[2] end
local function flagAddr(id)
  if id >= 0x6000 then return F.sb3() + S.SaveBlock3.johtoFlags + (id - 0x6000) // 8, (id - 0x6000) % 8 end
  return F.sb1() + S.SaveBlock1.flags + id // 8, id % 8
end
local function flag(id) local a, b = flagAddr(id); return (F.r8(a) >> b) & 1 == 1 end
local function setRegionVar(id, v) F.w16(F.sb3() + S.SaveBlock3.regionVars + (id - REGION_VARS_START) * 2, v) end
local function healSite()
  local b = F.sb1() + S.SaveBlock1.lastHealLocation
  return F.r8(b), F.r8(b + 1)
end
local function partyCount() return F.r8(S.gPartiesCount) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function free(n)
  for _ = 1, n or 40 do
    if hasControl() then return true end
    F.press("B", 2); F.idle(20)
  end
  return hasControl()
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function le16(b, v) b[#b + 1] = v & 0xFF; b[#b + 1] = (v >> 8) & 0xFF end
local function le32(b, v) le16(b, v & 0xFFFF); le16(b, (v >> 16) & 0xFFFF) end
local function warp(m, x, y)
  for attempt = 1, 3 do
    free(120)
    runScript({ 0x39, m[1], m[2], 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
    for _ = 1, 700 do
      F.idle(4)
      local px, py = F.pos()
      if on(m) and px == x and py == y and hasControl() then F.idle(20); return true end
    end
    F.L(string.format("  warp attempt %d ended at %s", attempt, where()))
  end
  return false
end
local function warpToScene(m)
  free(120)
  runScript({ 0x39, m[1], m[2], 0, 0, 0, 0, 0, 0x27, 0x02 })
  for _ = 1, 700 do
    F.idle(4)
    if on(m) then return true end
  end
  return false
end
-- callnative-free party building, the LeagueLossRetry shape: a real `createmon` script command.
local function giveMon(species, level, move)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for _, m in ipairs({ move, 0, 0, 0 }) do le16(b, m) end
  b[#b + 1] = 0x02
  local before = partyCount()
  runScript(b); F.idle(40)
  return partyCount() == before + 1
end
local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end
local function clearParty()
  F.dbg(); F.idle(60)
  tapDown(ROW_PARTY_MENU); F.press("A", 3); F.idle(60)
  tapDown(ROW_CLEAR_PARTY); F.press("A", 3); F.idle(120)
  for _ = 1, 6 do F.press("B", 3); F.idle(20) end
  free()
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

local function isHof(c)
  return c == S.CB2_DoHallOfFameScreen or c == S.CB2_DoHallOfFameScreenFrlg
    or c == S.CB2_HallOfFame or c == S.CB2_HofIdle
end
local function isFrontEnd(c)
  return c == S.MainCB2_Intro or c == S.CB2_InitCopyrightScreenAfterBootup
    or c == S.MainCB2_WorldTitleScreen or c == S.CB2_InitMainMenu or c == S.CB2_MainMenu
    or c == S.CB2_InitTitleScreen
end
local function mashToFrontEnd(tag, budget)
  local seen, f, nextCrash = { hof = false }, 0, 600
  while f < budget do
    local c = F.cb2()
    if isHof(c) then seen.hof = true end
    if isFrontEnd(c) then seen.frontEnd = c; break end
    if f >= nextCrash then
      nextCrash = nextCrash + 600
      if F.noteCrash(tag .. "_mash" .. f) then break end
    end
    local hold, btn = 2 + rnd(5), MASH[rnd(#MASH) + 1]
    for _ = 1, hold do joypad.set({ [btn] = true }); emu.frameadvance() end
    local gap = rnd(6)
    for _ = 1, gap do joypad.set({}); emu.frameadvance() end
    f = f + hold + gap
  end
  joypad.set({})
  seen.frames = f
  return seen
end
local function continueFromFrontEnd()
  for _ = 1, 3000 do
    local c = F.cb2()
    if c == S.MainCB2_WorldTitleScreen or c == S.CB2_MainMenu then break end
    if c == S.MainCB2_Intro then F.press("Start", 2) end
    F.idle(1)
  end
  if F.cb2() == S.MainCB2_WorldTitleScreen then F.idle(120); F.press("Start", 2) end
  for _ = 1, 600 do if F.cb2() == S.CB2_MainMenu then break end F.idle(1) end
  F.idle(90)
  if F.cb2() ~= S.CB2_MainMenu then return false end
  F.press("A", 2)
  for _ = 1, 3000 do if F.ow() then break end F.idle(1) end
  return F.ow()
end

local function objAt(localId)
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == localId then
      return F.rs16(b + S.ObjectEvent.x) - 7, F.rs16(b + S.ObjectEvent.y) - 7
    end
  end
  return -1, -1
end

-- BattleMainCB2 is the only callback that is unique to a running battle: gBattlersCount and
-- gBattleOutcome both keep the last battle's values while the player walks around.
local function inBattle() return F.cb2() == S.BattleMainCB2 and F.battlers() > 0 end
local function awaitBattle(tag, frames)
  for _ = 1, (frames or 8000) // 10 do
    if F.reportCrash(tag) then return false end
    if inBattle() then F.idle(30); return true end
    F.press("A", 2); F.idle(8)
  end
  return false
end
-- Text speed 3 is instant. Setting all three bits selects 7, which falls back to FAST.
-- Battle Style SET (bit 9) keeps the driver out of voluntary switch prompts.
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3 | (1 << 9))
end
-- Keep A on FIGHT. Even at full HP the lead can faint, so steer the mandatory
-- replacement menu with the shared switch helper before resuming the fight.
local function driveSweep(tag, budget, until_)
  local switchKey = F.forcedSwitchKeys()
  for f = 1, budget do
    if f % 20 == 0 and F.reportCrash(tag) then return false, "crash" end
    if until_() then
      F.L(string.format("  %s: battle complete in %d iterations", tag, f))
      return true, "done"
    end
    if f % 3 == 0 then
      local key = F.cb2() == (S.CB2_UpdatePartyMenu & ~1) and switchKey() or "A"
      F.press(key, 2)
    else
      F.idle(2)
    end
  end
  return false, "budget"
end
-- RED's six are Lv75 to Lv93 with perfect IVs and two FULL RESTOREs, so he out-heals any single
-- move slot and a blind A-sweep loses. Winning is not the subject here; what the win sets is. The
-- fight is therefore decided through the engine's own faint path, exactly as LeagueLossRetry's
-- champion rematch does. Keep the foes at 1 HP and the player's active Pokemon healthy so
-- Ice Beam freezes and Sleep Powder cannot exhaust the sweep. Only the two assisted wins use
-- this loop. The player still picks FIGHT and attacks through the real battle menu.
local function sweep(tag, budget)
  return driveSweep(tag, budget or 80000, function()
    if inBattle() then
      for b = 0, F.battlers() - 1 do
        local a = S.gBattleMons + b * S.BattlePokemon.size
        local hp = F.r16(a + S.BattlePokemon.hp)
        if b % 2 == 1 and hp > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
        if b % 2 == 0 and hp > 0 then
          F.w16(a + S.BattlePokemon.hp, F.r16(a + S.BattlePokemon.maxHP))
          F.w32(a + S.BattlePokemon.status1, 0)
        end
      end
      return false
    end
    return F.outcome() ~= 0
  end)
end

-- Press A through the fight, watching for the Hall of Fame on the way, until the field or the
-- front end comes back. Only the losing fight uses this: the party faints on its own.
local function fightRed(tag, budget)
  local seen = { hof = false, battle = false, frontEnd = nil }
  local started = false
  for i = 1, budget or 40000 do
    local c = F.cb2()
    if isHof(c) then seen.hof = true end
    if isFrontEnd(c) then seen.frontEnd = c; break end
    if F.battlers() > 0 then seen.battle = true end
    if i % 60 == 0 and F.reportCrash(tag) then seen.crash = true; break end
    local running = F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN
    if running then started = true end
    if (started or i > 900) and hasControl() then break end
    joypad.set({ A = true }); emu.frameadvance()
    joypad.set({}); emu.frameadvance()
  end
  joypad.set({})
  seen.started = started
  return seen
end
local function approachRed(tag)
  if not warp(SUMMIT, RED_X, RED_Y + 1) then return false end
  local rx, ry = objAt(RED_LOCALID)
  F.check(tag .. ": RED is on the summit", rx == RED_X and ry == RED_Y, string.format("(%d,%d)", rx, ry))
  F.shot(tag .. "_summit")
  F.face("Up")
  F.press("A", 2)
  return true
end

F.run(function()
  if not F.boot(HUB[1]) then F.check("boot to the hub", false); F.finish(); return end
  F.idle(40)
  F.check("setup: a save exists before the first induction", driveSave() == "done")

  -- gate: the BLACK BELT on the SILVER side
  F.L("-- gate")
  if F.check("gate: at the RECEPTION GATE", warp(GATE, 9, 7), where()) then
    local gx, gy = objAt(GUARD_LOCALID)
    F.shot("gate_before")
    F.check("gate: the SILVER guard stands in the corridor", gx == GUARD_X and gy == GUARD_Y,
      string.format("(%d,%d)", gx, gy))
    F.check("gate: a step west reaches his tile's neighbour", F.step("Left"), where())
    local blocked = not F.step("Left")
    local bx = F.pos()
    F.check("gate: he seals the way west", blocked and bx == 8, string.format("x=%d blocked=%s", bx, tostring(blocked)))
  end

  -- the JOHTO title, earned in the room's own ceremony
  F.L("-- title")
  setRegionVar(VAR_LEAGUE_STATE, 6)
  if not F.check("title: warped into the JOHTO Hall of Fame", warpToScene(JOHTO_HOF), where()) then F.finish(); return end
  local seen = mashToFrontEnd("johto", 60000)
  F.check("title: the Hall of Fame screen ran", seen.hof)
  if not F.check("title: Continue reaches the field", continueFromFrontEnd(), string.format("cb2=%08X", F.cb2())) then
    F.finish(); return
  end
  F.idle(60); free(300)
  F.check("title: the JOHTO title is set", flag(FLAG_JOHTO_CHAMPION))

  F.L("-- gate after")
  if F.check("gate after: at the RECEPTION GATE", warp(GATE, 9, 7), where()) then
    local gx = objAt(GUARD_LOCALID)
    F.shot("gate_after")
    F.check("gate after: the SILVER guard has stood down", gx == -1, "x=" .. gx)
    local walked = F.route({ { 8, 7 }, { 3, 7 }, { 1, 7 }, { 1, 9 } }, "gate_after")
    F.check("gate after: the corridor west is walkable to the ROUTE 28 door", walked, where())
    if walked then
      -- The ROUTE 28 door is the MB_SOUTH_ARROW_WARP at the foot of the gate's west arm, the same
      -- metatile as the ROUTE 26 door at (11,19): it opens on a held DOWN from the tile itself,
      -- not on a step west into the wall.
      for _ = 1, 40 do
        if on(ROUTE28) then break end
        F.press("Down", 8)
      end
      for _ = 1, 400 do if on(ROUTE28) then break end F.idle(2) end
      F.check("gate after: the door leads out to ROUTE 28", on(ROUTE28), where())
    end
  end

  -- loss: a Magikarp against RED
  F.L("-- loss")
  clearParty()
  F.check("loss: the party is empty before the weak mon", partyCount() == 0, "n=" .. partyCount())
  F.check("loss: a Lv5 Magikarp", giveMon(SPECIES_MAGIKARP, 5, MOVE_SPLASH) and partyCount() == 1,
    "n=" .. partyCount())
  -- Heal at the MT. SILVER centre so the whiteout has a known landing.
  F.check("loss: the MT. SILVER centre is the heal site", warp(SILVER_CENTER, 7, 8), where())
  local hg, hm = healSite()
  F.check("loss: the respawn is MT. SILVER, not NEW BARK", hg == SILVER_CENTER[1], string.format("%d/%d", hg, hm))
  if F.check("loss: walked up to RED", approachRed("loss"), where()) then
    local out = fightRed("loss", 60000)
    F.check("loss: the battle started", out.battle)
    F.check("loss: no crash screen", not out.crash)
    F.check("loss: no Hall of Fame for a loss", not out.hof)
    F.check("loss: control returns after the whiteout", free(200), where())
    F.shot("loss_after")
    F.check("loss: the whiteout landed at the heal site, not the summit", not on(SUMMIT), where())
    F.check("loss: RED is not recorded as beaten", not flag(FLAG_DEFEATED_RED))
    local lg = healSite()
    F.check("loss: the respawn did not move to NEW BARK", lg ~= HEAL_NEW_BARK_GROUP, "group=" .. lg)
    F.check("loss: the party was healed", partyCount() == 1 and F.r16(S.gParties + 0x56) > 0,
      string.format("hp=%d", F.r16(S.gParties + 0x56)))
  end

  -- win: the same walk with a team
  F.L("-- win")
  clearParty()
  for _ = 1, 3 do giveMon(SPECIES_RAYQUAZA, 100, MOVE_SWIFT) end
  F.check("win: a real team", partyCount() == 3, "n=" .. partyCount())
  instantText()
  if not F.check("win: walked up to RED", approachRed("win"), where()) then F.finish(); return end
  if not F.check("win: the battle started", awaitBattle("win", 8000), where()) then F.finish(); return end
  local swept = sweep("win")
  F.check("win: RED goes down", swept and F.outcome() == 1, "outcome=" .. F.outcome())
  local out = mashToFrontEnd("win", 90000)
  F.check("win: the Hall of Fame plays on the first win", out.hof)
  F.check("win: the ceremony ends at the front end", out.frontEnd ~= nil, string.format("cb2=%08X", F.cb2()))
  if out.frontEnd then
    F.check("win: Continue reaches the field", continueFromFrontEnd(), string.format("cb2=%08X", F.cb2()))
    F.idle(60); free(300)
    F.shot("win_continued")
    F.check("win: Continue lands in NEW BARK TOWN", on(NEW_BARK), where())
    local wg, wm = healSite()
    F.check("win: the respawn moved to NEW BARK", wg == HEAL_NEW_BARK_GROUP and wm == HEAL_NEW_BARK_MAP,
      string.format("%d/%d", wg, wm))
  end
  F.check("win: RED is recorded as beaten", flag(FLAG_DEFEATED_RED))
  F.check("win: RED is not left hidden", not flag(FLAG_HIDE_MTSILVER_RED))

  -- rematch: the fight again, and no second induction
  F.L("-- rematch")
  clearParty()
  for _ = 1, 3 do giveMon(SPECIES_RAYQUAZA, 100, MOVE_SWIFT) end
  if F.check("rematch: walked up to RED again", approachRed("rematch"), where()) then
    F.check("rematch: the battle started", awaitBattle("rematch", 8000), where())
    local sweptAgain = sweep("rematch")
    F.check("rematch: RED goes down again", sweptAgain and F.outcome() == 1, "outcome=" .. F.outcome())
    local hof = false
    for _ = 1, 400 do
      if isHof(F.cb2()) then hof = true end
      if hasControl() then break end
      F.press("A", 2); F.idle(8)
    end
    F.check("rematch: no second Hall of Fame", not hof)
    F.check("rematch: control returns on the summit", free(200), where())
    F.shot("rematch_after")
    F.check("rematch: still on the summit", on(SUMMIT), where())
    F.check("rematch: RED is still there", select(1, objAt(RED_LOCALID)) == RED_X, where())
    F.check("rematch: the field is walkable", F.ensureFree(), where())
  end
  F.finish()
end)
