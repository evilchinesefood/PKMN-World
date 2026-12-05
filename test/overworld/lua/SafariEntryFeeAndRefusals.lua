-- What each region's Safari Zone counter does with the player's wallet, and what it does when the
-- player says no. SafariStress plays the ways out and SafariEntryStepBudget plays what the
-- attendant hands over on a full wallet; neither tries to get in with the wrong money.
--
-- Every entry here is real input on the counter's own trigger script: the suite walks onto the
-- tile and answers the box (A for yes, B for no), then reads the wallet, the ball count, the step
-- clock and FLAG_SYS_SAFARI_MODE out of RAM. The wallet is written before each attempt, which is
-- setup, not the behaviour under test.
--
-- Cases per region (Kanto, Johto, Hoenn): nothing in the wallet, one short of the fee, exactly the
-- fee, a maxed wallet, saying no, and a full party with box room still getting in (the counters
-- refuse only a player with no room anywhere, since no Safari Ball could be thrown then). Each
-- refusal must leave the wallet alone, Safari mode off, the player on the entrance map with the
-- field free, and the counter able to sell a game on the next try. Each entry must take exactly
-- 500 and hand over 30 balls and that region's own clock. Seeded mashes through the whole script
-- close with the invariant that binds the two: the fee is taken if and only if the player got in.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/SafariEntryFeeAndRefusals.lua
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "SafariEntryFeeAndRefusals")

local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_SYS_SAFARI_MODE = 0x948 + 0x2C
local ROW_GIVE, ROW_MON_BASIC = 3, 1
local ITEM_POKEBLOCK_CASE = 722
local USM_ICO_RETIRE = 10
local FEE = 500
local ONLY = os.getenv("PW_SEFR_ONLY")
local SEED = tonumber(os.getenv("PW_SEFR_SEED") or "20261205")

local K = {
  name = "kanto", entG = 45, entM = 0, zoneG = 35, zoneM = 63, steps = 600,
  warp = { 0, 4, 5, 0, 0, 0, 0, 0, 2 }, approach = { { 4, 4 } }, trigger = "Up",
}
local J = {
  name = "johto", entG = 96, entM = 2, zoneG = 96, zoneM = 4, steps = 500,
  warp = { 0, 9, 6, 0, 0, 2, 0, 0, 1 }, approach = { { 9, 3 } }, trigger = "Up",
}
local H = {
  name = "hoenn", entG = 23, entM = 0, zoneG = 26, zoneM = 3, steps = 500,
  warp = { 0, 2, 3, 0, 0, 0, 0, 0, 2 }, approach = { { 14, 4 }, { 9, 4 } }, trigger = "Left",
}

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function key() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function money() return F.r32(F.sb1() + S.SaveBlock1.money) ~ key() end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key()) end
local function balls() return F.r8(S.gNumSafariBalls) end
local function steps() return F.r16(S.gSafariZoneStepCounter) end
local function count() return F.r8(S.gPartiesCount) end
local function on(g, m) return F.grp() == g and F.mapn() == m end
local function sb1Flag(id, v)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  if v == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, v and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function safari() return sb1Flag(FLAG_SYS_SAFARI_MODE) end
local function scriptLive()
  local p = F.r32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr)
  return F.r8(S.sGlobalScriptContextStatus) ~= 2 and p >= 0x08000000 and p < 0x0A000000
end
local function idle() return F.ow() and not scriptLive() and F.r8(S.sLockFieldControls) == 0 end

local BACK = { Up = "Down", Down = "Up", Left = "Right", Right = "Left" }
-- "Can the player still walk?", probed with a step and a step back.
-- `avoid` is the direction that re-enters the counter's coord_event: a refused player is standing
-- one tile off that trigger, so probing into it re-runs the whole entry script, and the step back
-- is then blocked by the script's own lock. That reads as a frozen field when nothing is wrong.
local function free(avoid)
  if not idle() then return false end
  -- Up first: all three zones are entered walking north, so inside the zone it steps further in,
  -- while Down from the arrival tile is the warp straight back out.
  for _, d in ipairs({ "Up", "Down", "Right", "Left" }) do
    if d ~= avoid and F.step(d) then return F.step(BACK[d]) end
  end
  return false
end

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
    if idle() then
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

local function atEntrance(z)
  if on(z.entG, z.entM) then return true end
  if not F.warpTo(z.warp[1], z.warp[2], z.warp[3], z.warp[4], z.warp[5], z.warp[6],
      z.warp[7], z.warp[8], z.warp[9], z.entG, z.entM, z.name .. "_entrance") then
    return false
  end
  return settle("B", 30)
end

-- Walk onto the counter trigger and answer the whole script with one button.
-- Returns true once the script has finished (in the zone or pushed back outside).
local function talkToCounter(z, btn)
  for _, p in ipairs(z.approach) do F.leg(p[1], p[2]) end
  F.step(z.trigger)
  for _ = 1, 400 do
    F.press(btn, 2); F.idle(18)
    if on(z.zoneG, z.zoneM) and F.ow() then break end
    if idle() and not on(z.zoneG, z.zoneM) then break end
  end
  return settle(btn, 80)
end

local function openRetire()
  for _ = 1, 4 do
    F.press("Start", 2); F.idle(90)
    if F.selectStartIcon(USM_ICO_RETIRE) then return true end
    for _ = 1, 6 do F.press("B", 3); F.idle(20) end
  end
  return false
end

-- Leave a started game so the next case starts from the entrance again.
local function retireOut(z, tag)
  if not safari() then return end
  if not openRetire() then F.check(z.name .. " " .. tag .. ": RETIRE is offered", false, where()); return end
  F.press("A", 3); F.idle(60)
  settle("A", 300)
  F.check(z.name .. " " .. tag .. ": RETIRE lands back in the entrance", on(z.entG, z.entM) and not safari(), where())
end

-- Every entrance puts the door into the zone one tile past the counter's coord_event, so the only
-- thing stopping a refused player from walking in for free is that the trigger re-fires and pushes
-- them back. Kanto fences all three columns of its passage; Johto and Hoenn fence a single tile.
-- Push the turnstile instead of trusting it: refuse, then keep walking at the door.
local function cannotSneakIn(z, tag, wallet)
  for _ = 1, 3 do
    F.step(z.trigger)
    settle("B", 120)
    if on(z.zoneG, z.zoneM) then break end
  end
  F.check(z.name .. " " .. tag .. ": walking at the door does not open the zone",
    not on(z.zoneG, z.zoneM) and not safari(), where())
  F.check(z.name .. " " .. tag .. ": pushing the turnstile still costs nothing",
    money() == wallet and balls() == 0 and steps() == 0,
    string.format("money=%d balls=%d steps=%d", money(), balls(), steps()))
end

local function refused(z, tag, wallet)
  F.shot(z.name .. "_" .. tag)
  F.check(z.name .. " " .. tag .. ": the counter does not let the player in",
    on(z.entG, z.entM) and not safari(), where())
  F.check(z.name .. " " .. tag .. ": the wallet is untouched", money() == wallet, "money=" .. money())
  F.check(z.name .. " " .. tag .. ": no Safari Balls are handed over", balls() == 0, "balls=" .. balls())
  F.check(z.name .. " " .. tag .. ": the clock does not start", steps() == 0, "steps=" .. steps())
  F.check(z.name .. " " .. tag .. ": the field is free", free(z.trigger), where())
  F.check(z.name .. " " .. tag .. ": no crash", not F.crashScreen())
  cannotSneakIn(z, tag, wallet)
end

local function admitted(z, tag, before)
  F.shot(z.name .. "_" .. tag)
  F.check(z.name .. " " .. tag .. ": the counter lets the player in", on(z.zoneG, z.zoneM) and safari(), where())
  F.check(z.name .. " " .. tag .. ": exactly the fee is taken", money() == before - FEE,
    string.format("money=%d want=%d", money(), before - FEE))
  F.check(z.name .. " " .. tag .. ": 30 Safari Balls", balls() == 30, "balls=" .. balls())
  F.check(z.name .. " " .. tag .. ": this region's own clock", steps() == z.steps,
    string.format("steps=%d want=%d", steps(), z.steps))
  F.check(z.name .. " " .. tag .. ": no crash", not F.crashScreen())
end

local MASH = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
local function mashEntry(z, seed)
  local rng = seed
  local function nextKey()
    rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF
    return MASH[(rng >> 16) % #MASH + 1]
  end
  for _, p in ipairs(z.approach) do F.leg(p[1], p[2]) end
  F.step(z.trigger)
  for _ = 1, 220 do
    F.press(nextKey(), 2); F.idle(14)
    if F.reportCrash(z.name .. "_mash") then return end
    if on(z.zoneG, z.zoneM) and idle() then break end
  end
  settle("B", 120)
  local tag = "mash" .. seed
  local inZone = on(z.zoneG, z.zoneM)
  F.shot(z.name .. "_" .. tag)
  F.check(z.name .. " " .. tag .. ": the player ends on the entrance or inside the zone",
    inZone or on(z.entG, z.entM), where())
  -- The invariant the whole counter script exists to keep.
  F.check(z.name .. " " .. tag .. ": the fee is taken if and only if the game started",
    (money() == 5000 - FEE) == (inZone and safari()),
    string.format("money=%d inZone=%s safari=%s", money(), tostring(inZone), tostring(safari())))
  if inZone and safari() then
    F.check(z.name .. " " .. tag .. ": a started game is a whole game",
      balls() == 30 and steps() == z.steps, string.format("balls=%d steps=%d", balls(), steps()))
  else
    F.check(z.name .. " " .. tag .. ": a game that did not start hands over nothing",
      balls() == 0 and steps() == 0, string.format("balls=%d steps=%d", balls(), steps()))
  end
  F.check(z.name .. " " .. tag .. ": the field is free", free(not inZone and z.trigger or nil), where())
  F.check(z.name .. " " .. tag .. ": no crash", not F.crashScreen())
  retireOut(z, tag)
end

local function scenarios(z)
  local function want(tag) return not ONLY or (z.name .. "_" .. tag):find(ONLY, 1, true) end
  if not atEntrance(z) then F.check(z.name .. ": reach the entrance", false, where()); return end

  if want("broke") then
    setMoney(0)
    talkToCounter(z, "A")
    refused(z, "broke", 0)
  end

  if want("short") then
    setMoney(FEE - 1)
    talkToCounter(z, "A")
    refused(z, "short", FEE - 1)
  end

  if want("no") then
    setMoney(5000)
    talkToCounter(z, "B")
    refused(z, "no", 5000)
  end

  if want("exact") then
    setMoney(FEE)
    talkToCounter(z, "A")
    admitted(z, "exact", FEE)
    F.check(z.name .. " exact: the wallet is empty, not wrapped", money() == 0, "money=" .. money())
    retireOut(z, "exact")
  end

  if want("rich") then
    setMoney(999999)
    talkToCounter(z, "A")
    admitted(z, "rich", 999999)
    retireOut(z, "rich")
  end

  if want("fullparty") then
    -- A full party alone is not "no room": the catch would go to the PC.
    while count() < 6 do
      local sp = ({ 16, 19, 21, 27, 29, 32 })[count() + 1]
      give(sp)
      if not atEntrance(z) then break end
    end
    F.check(z.name .. " fullparty: setup: six in the party", count() == 6, "count=" .. count())
    setMoney(5000)
    talkToCounter(z, "A")
    admitted(z, "fullparty", 5000)
    retireOut(z, "fullparty")
  end

  if want("mash") then
    for i = 0, 1 do
      setMoney(5000)
      if not atEntrance(z) then break end
      mashEntry(z, SEED + i)
    end
  end
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  sb1Flag(FLAG_SYS_POKEMON_GET, true)
  give(16)
  F.check("setup: one Pokemon in the party", count() == 1, "count=" .. count())
  F.check("setup: a Pokeblock case for the Johto and Hoenn counters", giveKeyItem(ITEM_POKEBLOCK_CASE))
  for _, z in ipairs({ K, J, H }) do scenarios(z) end
  F.finish()
end)
