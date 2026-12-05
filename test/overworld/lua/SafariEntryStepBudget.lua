-- What each region's Safari Zone sells, and how long it lasts, walked out in full.
--
-- Each zone is entered through its own attendant (the real counter script: the fee, the balls and
-- EnterSafariMode), then the whole clock is walked down to zero one real tile at a time. Nothing is
-- written to the step counter: it is only read, so the count is the game's own. Kanto's Safari Zone
-- is pokefirered's (600 steps), Hoenn's and Johto's are Emerald's and pokemonHnS's (500 each).
-- SafariStress covers the ways out and the pay-to-continue refill; this suite covers the budget the
-- attendant hands over and the step that ends it.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/SafariEntryStepBudget.lua
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "SafariEntryStepBudget")

local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_SYS_SAFARI_MODE = 0x948 + 0x2C
local ROW_GIVE, ROW_MON_BASIC = 3, 1
local ONLY = os.getenv("PW_SESB_ONLY")

local ITEM_POKEBLOCK_CASE = 722
local USM_ICO_RETIRE = 10

-- steps: what that region's source gives (pokefirered 600, pokeemerald 500, pokemonHnS 500).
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
local function sb1Flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  if on == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function safari() return sb1Flag(FLAG_SYS_SAFARI_MODE) end
local function scriptLive()
  local p = F.r32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr)
  return F.r8(S.sGlobalScriptContextStatus) ~= 2 and p >= 0x08000000 and p < 0x0A000000
end
local function count() return F.r8(S.gPartiesCount) end
local function on(g, m) return F.grp() == g and F.mapn() == m end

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

local function enter(z)
  if not on(z.entG, z.entM) and not F.warpTo(z.warp[1], z.warp[2], z.warp[3], z.warp[4], z.warp[5], z.warp[6],
      z.warp[7], z.warp[8], z.warp[9], z.entG, z.entM, z.name .. "_entrance") then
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

-- A left/right pair the player can shuttle between without touching the exit to the south or any
-- encounter tile. Walks one tile deeper (north) and retries if the arrival tile is boxed in.
-- Returns the pair and the number of real steps the search itself spent, which count too.
local function findShuttle(z)
  local probed = 0
  for _ = 1, 4 do
    if F.step("Left") then probed = probed + 1
      if F.step("Right") then probed = probed + 1 end
      return "Left", "Right", probed
    end
    if F.step("Right") then probed = probed + 1
      if F.step("Left") then probed = probed + 1 end
      return "Right", "Left", probed
    end
    if not F.step("Up") then return nil, nil, probed end
    probed = probed + 1
  end
  return nil, nil, probed
end

-- Walk the whole clock down, one real step at a time, reading (never writing) the counter. Every
-- count below is absolute: walked is real steps since EnterSafariMode, checked against z.steps.
local function walkBudget(z)
  local a, b, walked = findShuttle(z)
  if not F.check(z.name .. ": the arrival area has room to walk", a ~= nil, where()) then return false end

  local dir, bad, early, battle = a, nil, nil, nil
  while walked < z.steps do
    if not F.step(dir) then
      dir = (dir == a) and b or a
      if not F.step(dir) then
        F.check(z.name .. ": the shuttle lane stays walkable", false,
          string.format("stuck after %d steps at %s", walked, where()))
        return false
      end
    end
    walked = walked + 1
    if not F.ow() then battle = battle or string.format("step %d at %s", walked, where()); break end
    if not on(z.zoneG, z.zoneM) then
      F.check(z.name .. ": the walk stays inside the zone", false,
        string.format("left after %d steps at %s", walked, where()))
      return false
    end
    if steps() ~= z.steps - walked then
      bad = string.format("step %d of %d left %d on the clock, not %d",
        walked, z.steps, steps(), z.steps - walked)
      break
    end
    if walked < z.steps and scriptLive() then
      early = string.format("a script opened on step %d of %d", walked, z.steps)
      break
    end
    dir = (dir == a) and b or a
  end

  F.check(z.name .. ": no wild battle interrupts the count", battle == nil, battle or "")
  F.check(z.name .. ": every real step costs exactly one step", bad == nil,
    bad or string.format("walked %d of %d", walked, z.steps))
  F.check(z.name .. ": the clock runs only to the end of its own budget", early == nil, early or "")
  if bad or early or battle then return false end

  F.check(z.name .. ": the clock reaches zero on the last step of the budget",
    walked == z.steps and steps() == 0,
    string.format("walked=%d want=%d steps=%d", walked, z.steps, steps()))
  F.idle(40)
  F.shot(z.name .. "_times_up")
  F.check(z.name .. ": the step that ends the clock takes the field",
    scriptLive() or F.r8(S.sLockFieldControls) ~= 0, where())
  F.check(z.name .. ": no crash", not F.crashScreen())

  settle("B", 240)
  F.shot(z.name .. "_game_over")
  F.check(z.name .. ": declining puts the player back in this region's own entrance",
    on(z.entG, z.entM), where())
  F.check(z.name .. ": Safari mode is off", not safari(),
    string.format("balls=%d steps=%d", balls(), steps()))
  return true
end

-- Teardown for a zone whose walk stopped early: leave through the start menu's own RETIRE, so an
-- abandoned session cannot carry Safari mode (or the Johto exit flag) into the next zone and turn
-- one zone's failure into three.
local function bailOut(z)
  if not safari() then return end
  for _ = 1, 4 do
    F.press("Start", 2); F.idle(90)
    if F.selectStartIcon(USM_ICO_RETIRE) then
      F.press("A", 3); F.idle(60)
      settle("A", 200)
      break
    end
    for _ = 1, 6 do F.press("B", 3); F.idle(20) end
  end
  F.L(string.format("  %s: bailed out, safari=%s at %s", z.name, tostring(safari()), where()))
end

local function scenario(z)
  if ONLY and not z.name:find(ONLY, 1, true) then return end
  setMoney(5000)
  if not enter(z) then return end
  F.shot(z.name .. "_entered")
  F.check(z.name .. ": the attendant charges 500", money() == 4500, "money=" .. money())
  F.check(z.name .. ": the attendant hands over 30 balls", balls() == 30, "balls=" .. balls())
  F.check(z.name .. ": the clock starts on this region's own budget", steps() == z.steps,
    string.format("steps=%d want=%d", steps(), z.steps))
  if not walkBudget(z) then bailOut(z) end
end

local function giveKeyItem(id)
  local ptr, k = F.r32(S.gBagPockets + 4 * S.BagPocket.stride), F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF
  for s = 0, F.pocketCap(4) - 1 do
    if F.r16(ptr + s * 4) == id then return true end
  end
  for s = 0, F.pocketCap(4) - 1 do
    if F.r16(ptr + s * 4) == 0 then F.w16(ptr + s * 4, id); F.w16(ptr + s * 4 + 2, 1 ~ k); return true end
  end
  return false
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  sb1Flag(FLAG_SYS_POKEMON_GET, true)
  give(16)
  F.check("setup: one Pokemon in the party", count() == 1, "count=" .. count())
  F.check("setup: a Pokeblock case for the Johto and Hoenn counters", giveKeyItem(ITEM_POKEBLOCK_CASE))
  for _, z in ipairs({ K, J, H }) do scenario(z) end
  F.finish()
end)
