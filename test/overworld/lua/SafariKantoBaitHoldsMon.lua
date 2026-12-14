-- Kanto's Safari Zone attendant promises, in FuchsiaCity_SafariZone_Entrance_Text_ExplainSafariZone,
-- that "If you throw BAIT, the POKeMON becomes less likely to flee, but harder to catch." The harder
-- half is real: Kanto's HandleAction_ThrowPokeblock halves safariCatchFactor. The flee half is the
-- thing under test, and it is measured the only way a player can measure it: feed the same wild
-- Pokemon bait on every single turn and see whether it still runs away.
--
-- The wild side chooses its action before the player commits a throw. On the opening turn it
-- can already have chosen to flee. A first throw that sticks leaves at least one turn of bait
-- after HandleAction_WatchesCarefully, so every subsequent choice is made while eating.

-- Run via: test/overworld/mgba-run.sh test/overworld/lua/SafariKantoBaitHoldsMon.lua <rom>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "SafariKantoBaitHoldsMon")

local FLAG_SYS_SAFARI_MODE = 0x948 + 0x2C
local B_OUTCOME_RAN, B_OUTCOME_MON_FLED = 4, 6
local ROW_GIVE, ROW_MON_BASIC = 3, 1

-- Kanto: entrance 45/0, zone 35/63. Coordinates are SafariStress's, which walk this ground already.
local K = {
  name = "kanto", entG = 45, entM = 0, zoneG = 35, zoneM = 63,
  warp = { 0, 4, 5, 0, 0, 0, 0, 0, 2 }, approach = { { 4, 4 } }, trigger = "Up", arrive = { 26, 30 },
  grassPath = { { 26, 29 }, { 33, 29 }, { 33, 28 } }, grass = { { 33, 28 }, { 34, 28 } },
}

-- Count choices made while eating. The opening throw is extra in each battle.
local TARGET_TURNS = tonumber(os.getenv("PW_BAIT_TURNS") or "") or 50
local TURNS_PER_BATTLE = tonumber(os.getenv("PW_BAIT_PER_BATTLE") or "") or 10
local MAX_BATTLES = tonumber(os.getenv("PW_BAIT_BATTLES") or "") or 14

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function key() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function money() return F.r32(F.sb1() + S.SaveBlock1.money) ~ key() end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key()) end
local function balls() return F.r8(S.gNumSafariBalls) end
local function steps() return F.r16(S.gSafariZoneStepCounter) end
local function sb1Flag(id)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  return (F.r8(a) & m) ~= 0
end
local function safari() return sb1Flag(FLAG_SYS_SAFARI_MODE) end
local function scriptLive()
  local p = F.r32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr)
  return F.r8(S.sGlobalScriptContextStatus) ~= 2 and p >= 0x08000000 and p < 0x0A000000
end
local function on(g, m) return F.grp() == g and F.mapn() == m end

local function settle(btn, maxPresses)
  local calm = 0
  for _ = 1, maxPresses or 200 do
    if F.reportCrash("settle") then return false end
    if F.ow() and not scriptLive() and F.r8(S.sLockFieldControls) == 0 then
      calm = calm + 1
      if calm >= 4 then return true end
      F.idle(20)
    else
      calm = 0
      F.press(btn, 2); F.idle(18)
    end
  end
  return false
end

local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end

local function giveStarter(sp)
  F.dbg(); F.idle(60)
  tapDown(ROW_GIVE); F.press("A", 3); F.idle(50)
  tapDown(ROW_MON_BASIC); F.press("A", 3); F.idle(40)
  F.press("Right", 2); F.idle(10)
  for _ = 1, (sp // 10) % 10 do F.press("Up", 2); F.idle(8) end
  F.press("Left", 2); F.idle(10)
  for _ = 1, sp % 10 - 1 do F.press("Up", 2); F.idle(8) end
  F.press("A", 3); F.idle(30)
  F.press("A", 3); F.idle(80)
  for _ = 1, 10 do F.press("B", 3); F.idle(20) end
end

-- Pay the attendant and walk in, through the real counter script.
local function enter(z)
  if not on(z.entG, z.entM) and not F.warpTo(z.warp[1], z.warp[2], z.warp[3], z.warp[4], z.warp[5],
      z.warp[6], z.warp[7], z.warp[8], z.warp[9], z.entG, z.entM, z.name .. "_entrance") then
    return F.check(z.name .. ": warp to the entrance", false, where())
  end
  settle("B", 30)
  for _, p in ipairs(z.approach) do F.leg(p[1], p[2]) end
  F.step(z.trigger)
  for _ = 1, 400 do
    F.press("A", 2); F.idle(18)
    if on(z.zoneG, z.zoneM) and F.ow() then break end
  end
  settle("B", 60)
  return F.check(z.name .. ": the attendant lets the player in", on(z.zoneG, z.zoneM) and safari(), where())
end

-- Shuttle the grass band until a wild battle starts. Returns true once the field is gone.
local function findBattle()
  if not F.ow() then return true end
  for i = 1, 300 do
    local g = K.grass[(i % 2) + 1]
    F.leg(g[1], g[2])
    if not F.ow() then return true end
    if F.reportCrash("grass") then return false end
    if steps() < 20 then F.w16(S.gSafariZoneStepCounter, 400) end
  end
  return false
end

-- BALL / BAIT above ROCK / RUN. The cursor stops at the edge of each
-- row or column, so move towards the requested tile on each axis.
local ACTION_BAIT, ACTION_RUN = 1, 3
local showedRun = false
local function cursor() return F.r8(S.gActionSelectionCursor) end

-- Put the cursor on `slot` and press A, paging any message that is in the way first.
-- A is only ever pressed on a message, never on a menu whose cursor has not been checked.
local function selectAction(slot)
  for _ = 1, 80 do
    if F.ow() then return false end
    local c0 = cursor()
    F.press("Left", 2); F.idle(8)
    local live = cursor() ~= c0
    if not live then                      -- probe again before blaming the menu
      F.press("Right", 2); F.idle(8)
      live = cursor() ~= c0
    end
    if live then
      if (cursor() & 2) ~= (slot & 2) then F.press((slot & 2) == 0 and "Up" or "Down", 2); F.idle(8) end
      if (cursor() & 1) ~= (slot & 1) then F.press((slot & 1) == 0 and "Left" or "Right", 2); F.idle(8) end
      if cursor() == slot then
        if slot == ACTION_RUN and not showedRun then F.shot("choose_run"); showedRun = true end
        F.press("A", 2); F.idle(44)
        return true
      end
    else
      F.press("A", 2); F.idle(26)         -- a message is up: page it
    end
    if F.crashScreen() then return false end
  end
  return false
end

-- Feed BAIT every turn for the budget. Returns the number of turns actually fed.
local function feedBait(limit)
  local turns = 0
  while turns < limit and not F.ow() do
    if not selectAction(ACTION_BAIT) then break end
    turns = turns + 1
  end
  return turns
end

-- Walk away from a Pokemon that will not leave, so the next battle costs the same either way.
local function runAway()
  for _ = 1, 6 do
    if F.ow() then return end
    if not selectAction(ACTION_RUN) then break end
  end
end

F.boot()
giveStarter(1)
F.check("setup: one Pokemon in the party", F.r8(S.gPartiesCount) >= 1, "count=" .. F.r8(S.gPartiesCount))
setMoney(5000)

if not enter(K) then F.finish(); return end
for _, p in ipairs(K.grassPath) do F.leg(p[1], p[2]) end
F.shot("kanto_grass")

local fedTurns, fled, held, battles, ballsAtStart = 0, 0, 0, 0, balls()
local outcomes = {}
for b = 1, MAX_BATTLES do
  if fedTurns >= TARGET_TURNS then break end
  if not safari() or not on(K.zoneG, K.zoneM) then
    F.L(string.format("  battle %d: the Safari game ended early at %s", b, where()))
    break
  end
  if not findBattle() then
    F.L(string.format("  battle %d: no wild battle from the grass at %s", b, where()))
    break
  end
  battles = battles + 1
  local turns = feedBait(TURNS_PER_BATTLE + 1)
  fedTurns = fedTurns + math.max(0, turns - 1)
  -- selectAction returns during the animation. Let the final throw resolve before
  -- checking the outcome or a flee on the last measured turn would go unnoticed.
  if not F.ow() then runAway() end
  if not F.check("battle " .. b .. " returned to the field", F.ow(), where()) then break end
  -- A second encounter can start on the grass as soon as the field is live.
  -- Record this battle before waiting for the overworld to settle.
  local outcome = F.outcome()
  outcomes[#outcomes + 1] = string.format("%dt/o%d", turns, outcome)
  if outcome == B_OUTCOME_MON_FLED and turns == 1 then
    F.L(string.format("  battle %d: fled on the opening turn, before bait could affect the choice", b))
  elseif outcome == B_OUTCOME_MON_FLED then
    fled = fled + 1
    F.shot("fled_while_eating_" .. b)
    F.L(string.format("  battle %d: the mon RAN after %d turns while eating", b, turns - 1))
  else
    F.check("a full feeding ended with the player choosing RUN", outcome == B_OUTCOME_RAN and turns == TURNS_PER_BATTLE + 1,
      string.format("turns=%d outcome=%d", turns, outcome))
    held = held + 1
  end
  F.idle(70)
end

F.L("  bait battles: outcomes " .. table.concat(outcomes, ","))
F.check("only BAIT was ever thrown, and it costs no Safari Ball", balls() == ballsAtStart,
  string.format("battles=%d turns=%d balls=%d->%d", battles, fedTurns, ballsAtStart, balls()))
F.check("enough fed turns to answer the question", fedTurns >= TARGET_TURNS,
  string.format("turns=%d want=%d over %d battles", fedTurns, TARGET_TURNS, battles))
-- The attendant's promise, stated as the player would check it.
F.check("a Pokemon that is being fed BAIT every turn does not run away", fled == 0,
  string.format("ran=%d of %d battles (stayed=%d) over %d fed turns, outcomes %s",
    fled, battles, held, fedTurns, table.concat(outcomes, ",")))
F.check("no crash", not F.crashScreen())
F.shot("after_bait")
F.finish()
