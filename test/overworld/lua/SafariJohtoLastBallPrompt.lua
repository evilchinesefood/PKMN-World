-- The Johto Safari Zone's last Safari Ball, thrown in a real wild Safari battle.
--
-- SafariStress plays the last ball in Kanto and Hoenn only (its Johto row carries no grass path),
-- so the out-of-balls prompt had never run on the Johto side: that prompt is the one path that
-- leaves the zone through CB2_EndSafariBattle instead of a step or a menu, and Johto is the one
-- region whose exit router is picked by a flag (FLAG_IN_JOHTO_SAFARI_ZONE) rather than by the map.
--
-- Setup gives one Pokemon, a Pokeblock case (Baoba's gate refuses entry without one) and the
-- wallet. Everything the suite tests is real input: the gate counter script, the walk north out of
-- the entrance corridor into Low Mid's grass, the wild Safari battle, the ball throws, the
-- out-of-balls prompt and the gate counter again on re-entry. Only the ball count is lowered in
-- RAM, which is what 29 real throws leave.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/SafariJohtoLastBallPrompt.lua
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "SafariJohtoLastBallPrompt")

local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_SYS_SAFARI_MODE = 0x948 + 0x2C
local FLAG_IN_JOHTO_SAFARI_ZONE = 0x6000 + 0x1DA
local VAR_SAFARI_ZONE_STATE = 0x40A4
local ROW_GIVE, ROW_MON_BASIC = 3, 1
local ITEM_POKEBLOCK_CASE = 722
local BATTLE_TYPE_SAFARI = 1 << 7
local B_OUTCOME_CAUGHT, B_OUTCOME_NO_SAFARI_BALLS = 7, 8
local JOHTO_STEPS = 500

-- Johto gate entrance (96/2) and the zone's own entrance corridor (96/4).
local GATE_G, GATE_M = 96, 2
local ZONE_G, ZONE_M = 96, 4
-- gMapGroup_SafariZoneJohto numbers its maps 3=Top_Left, 4=Enterance, 5=Low_Left, 6=Low_Mid.
local LOWMID_G, LOWMID_M = 96, 6
local GATE_WARP = { 0, 9, 6, 0, 0, 2, 0, 0, 1 }
local COUNTER_APPROACH = { 9, 3 }

-- SafariZone_Enterance's corridor runs north from the gate warp at (14,9); its top row crosses the
-- map connection into SafariZone_Low_Mid at x+4. The Low Mid waypoints come from a flood of that
-- layout's blockdata on the game's own rules (collision bits 10-11, elevation, no ledge tiles) and
-- end on (13,26), the nearest grass cell reachable from the crossing.
local CORRIDOR_TOP = { { 14, 1 }, { 14, 0 } }
local CROSS_COLUMNS = { 14, 13, 15, 12, 16 }
local IN_LOWMID = { { 17, 29 }, { 17, 28 }, { 13, 28 }, { 13, 26 } }
local GRASS = { { 13, 26 }, { 12, 26 } }

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function key() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function money() return F.r32(F.sb1() + S.SaveBlock1.money) ~ key() end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key()) end
local function balls() return F.r8(S.gNumSafariBalls) end
local function steps() return F.r16(S.gSafariZoneStepCounter) end
local function count() return F.r8(S.gPartiesCount) end
local function on(g, m) return F.grp() == g and F.mapn() == m end
local function sb1Flag(id, on_)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  if on_ == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, on_ and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function johtoFlag(id)
  local o = id - 0x6000
  return (F.r8(F.sb3() + S.SaveBlock3.johtoFlags + o // 8) & (1 << (o % 8))) ~= 0
end
local function safari() return sb1Flag(FLAG_SYS_SAFARI_MODE) end
local function zoneVar() return F.r16(F.sb1() + S.SaveBlock1.vars + (VAR_SAFARI_ZONE_STATE - 0x4000) * 2) end
local function scriptLive()
  local p = F.r32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr)
  return F.r8(S.sGlobalScriptContextStatus) ~= 2 and p >= 0x08000000 and p < 0x0A000000
end
local function inSafariBattle() return (F.battleFlags() & BATTLE_TYPE_SAFARI) ~= 0 end

local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end
local function give(sp)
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

local function giveKeyItem(id)
  local ptr, k = F.r32(S.gBagPockets + 4 * S.BagPocket.stride), key() & 0xFFFF
  for s = 0, F.pocketCap(4) - 1 do
    if F.r16(ptr + s * 4) == id then return true end
  end
  for s = 0, F.pocketCap(4) - 1 do
    if F.r16(ptr + s * 4) == 0 then F.w16(ptr + s * 4, id); F.w16(ptr + s * 4 + 2, 1 ~ k); return true end
  end
  return false
end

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

local BACK = { Up = "Down", Down = "Up", Left = "Right", Right = "Left" }
local function free()
  if not F.ow() or scriptLive() then return false end
  for _, d in ipairs({ "Right", "Left", "Up", "Down" }) do
    if F.step(d) then return F.step(BACK[d]) end
  end
  return false
end

-- Walk up to the gate counter trigger and answer its ¥500 offer with A.
local function enterThroughCounter(tag)
  if not on(GATE_G, GATE_M) then
    if not F.warpTo(GATE_WARP[1], GATE_WARP[2], GATE_WARP[3], GATE_WARP[4], GATE_WARP[5], GATE_WARP[6],
        GATE_WARP[7], GATE_WARP[8], GATE_WARP[9], GATE_G, GATE_M, "johto_gate") then
      return F.check(tag .. ": warp to the Johto gate", false, where())
    end
    settle("B", 30)
  end
  F.leg(COUNTER_APPROACH[1], COUNTER_APPROACH[2])
  F.step("Up")
  for _ = 1, 400 do
    F.press("A", 2); F.idle(18)
    if on(ZONE_G, ZONE_M) and F.ow() then break end
  end
  settle("B", 60)
  return F.check(tag .. ": the Johto counter lets the player in", on(ZONE_G, ZONE_M) and safari(), where())
end

-- From the zone entrance corridor into Low Mid's grass.
local function walkToGrass()
  if not F.route(CORRIDOR_TOP, "johto_corridor") then return false end
  for _, x in ipairs(CROSS_COLUMNS) do
    F.leg(x, 0)
    F.step("Up")
    if on(LOWMID_G, LOWMID_M) then break end
  end
  if not F.check("the corridor crosses north into Low Mid", on(LOWMID_G, LOWMID_M), where()) then return false end
  return F.route(IN_LOWMID, "johto_lowmid")
end

-- Shuttle the grass band until a wild Safari battle starts. Returns the battle flags, or nil.
local function startSafariBattle(tag)
  for i = 1, 200 do
    local g = GRASS[(i % 2) + 1]
    F.leg(g[1], g[2])
    if not F.ow() then break end
    if F.reportCrash(tag .. "_grass") then return nil end
  end
  for _ = 1, 300 do
    if F.battlers() > 0 then break end
    F.idle(10)
  end
  if F.battlers() == 0 then return nil end
  return F.battleFlags()
end

-- Throw with a pure-A driver until the ball count reaches zero. BALL is the first Safari action,
-- so no directional press is needed and none is made (a stray one drifts to BAIT/POKeBLOCK).
local function throwToZero()
  for _ = 1, 600 do
    if balls() == 0 then break end
    if F.ow() then break end
    F.press("A", 2); F.idle(22)
  end
  return balls() == 0
end

-- A Safari Pokemon can flee before the throw lands, which spends no ball. Re-arm and fight again.
local function spendLastBall(tag)
  local flags, fought, why = nil, 0, "no wild battle started in the grass"
  for attempt = 1, 5 do
    F.w8(S.gNumSafariBalls, 1)
    flags = startSafariBattle(tag)
    if flags == nil then break end
    fought = fought + 1
    if throwToZero() then
      F.check(tag .. ": a wild Safari battle is reached from the grass",
        (flags & BATTLE_TYPE_SAFARI) ~= 0, string.format("flags=0x%X", flags))
      return F.check(tag .. ": the last Safari Ball is thrown", true, "battles=" .. fought)
    end
    why = string.format("the wild Pokemon left before the throw (%d battles, outcome=%d)", fought, F.outcome())
    if not settle("B", 200) then break end
  end
  F.check(tag .. ": a wild Safari battle is reached from the grass", flags ~= nil and (flags & BATTLE_TYPE_SAFARI) ~= 0,
    flags and string.format("flags=0x%X", flags) or where())
  return F.check(tag .. ": the last Safari Ball is thrown", false, why)
end

local function assertAtGate(tag)
  F.shot("gate_" .. tag)
  F.check(tag .. ": the player is back in the Johto gate", on(GATE_G, GATE_M), where())
  F.check(tag .. ": Safari mode is off", not safari(), string.format("balls=%d steps=%d", balls(), steps()))
  F.check(tag .. ": the Johto session flag is cleared", not johtoFlag(FLAG_IN_JOHTO_SAFARI_ZONE))
  F.check(tag .. ": the shared safari state var is clear", zoneVar() == 0, "state=" .. zoneVar())
  F.check(tag .. ": the balls and the clock are handed back", balls() == 0 and steps() == 0,
    string.format("balls=%d steps=%d", balls(), steps()))
  F.check(tag .. ": the field is free", free(), where())
  F.check(tag .. ": no crash", not F.crashScreen())
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  sb1Flag(FLAG_SYS_POKEMON_GET, true)
  give(16)
  F.check("setup: one Pokemon in the party", count() == 1, "count=" .. count())
  F.check("setup: a Pokeblock case for Baoba's counter", giveKeyItem(ITEM_POKEBLOCK_CASE))

  setMoney(5000)
  if not enterThroughCounter("entry") then F.finish(); return end
  F.check("entry: the Johto counter charges 500", money() == 4500, "money=" .. money())
  F.check("entry: the Johto clock starts on Johto's own budget", steps() == JOHTO_STEPS,
    string.format("steps=%d want=%d", steps(), JOHTO_STEPS))

  if not walkToGrass() then F.finish(); return end
  F.shot("lowmid_grass")

  -- Round 1: run out of balls, then pay to continue.
  if spendLastBall("pay") then
    for _ = 1, 400 do
      if F.ow() and scriptLive() then break end
      F.press("A", 2); F.idle(20)
    end
    F.idle(60)
    F.shot("out_of_balls_prompt")
    F.check("pay: the out-of-balls prompt takes the field back in the zone",
      on(LOWMID_G, LOWMID_M) and (scriptLive() or F.r8(S.sLockFieldControls) ~= 0), where())
    F.check("pay: the battle ended on a safari outcome",
      F.outcome() == B_OUTCOME_NO_SAFARI_BALLS or F.outcome() == B_OUTCOME_CAUGHT,
      "outcome=" .. F.outcome())
    -- Start must not open a menu under the prompt.
    F.press("Start", 2); F.idle(40)
    F.check("pay: Start does not open a menu under the prompt", F.r32(S.sUsmMemory) == 0, where())
    settle("A", 300)
    F.shot("after_pay")
    F.check("pay: the player stays in the Johto zone", safari() and F.grp() == ZONE_G, where())
    F.check("pay: 500 more is taken", money() == 4000, "money=" .. money())
    F.check("pay: 30 balls come back", balls() == 30, "balls=" .. balls())
    F.check("pay: the refill is Johto's own budget, not Kanto's",
      steps() >= JOHTO_STEPS - 4 and steps() <= JOHTO_STEPS,
      string.format("steps=%d want=%d", steps(), JOHTO_STEPS))
    F.check("pay: no crash", not F.crashScreen())
  end

  -- Round 2: run out of balls again and decline.
  if on(LOWMID_G, LOWMID_M) and safari() then
    if spendLastBall("decline") then
      for _ = 1, 400 do
        if F.ow() and scriptLive() then break end
        F.press("A", 2); F.idle(20)
      end
      F.idle(40)
      -- The first press answers the "run out" message, the rest answer NO on the money box.
      F.press("A", 2); F.idle(40)
      F.press("B", 2); F.idle(40)
      settle("B", 300)
      assertAtGate("decline")
      F.check("decline: no money is taken", money() == 4000, "money=" .. money())
      -- The gate must sell a fresh game again, not replay its exit prompt.
      if enterThroughCounter("reentry") then
        F.check("reentry: a fresh 30 balls and Johto's clock", balls() == 30 and steps() == JOHTO_STEPS,
          string.format("balls=%d steps=%d", balls(), steps()))
        F.check("reentry: 500 is taken again", money() == 3500, "money=" .. money())
        F.shot("reentry")
      end
    end
  end

  F.finish()
end)
