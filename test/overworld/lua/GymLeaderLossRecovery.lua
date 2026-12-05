-- Losing to a gym leader, in all three regions.
--
-- A loss is the one gym outcome a player never plans for, and this hack changes what happens
-- after it: the money taken is counted from the ACTIVE region's badges (HasActiveRegionBadge in
-- src/event_data.c, used by Cmd_getmoneyreward), the recovery cutscene picks a different script
-- per region (src/field_screen_effect.c), and the respawn comes from the region's own heal
-- location. Three region-local tables that have to agree, with a whiteout in between.
--
-- Each region is played the same way: walk into that city's Pokemon Center, which is what sets
-- the respawn, carry a known amount of money to the gym, lose to the leader on purpose, and then
-- check the four things a player would notice.
--   money       exactly sWhiteOutBadgeMoney[badges in this region] * highest party level is taken
--   return      the player wakes in that city's own Pokemon Center, healed, with control back
--   gym state   the leader is still standing, the badge is not awarded and the gym is not marked
--               defeated, so the loss cost progress and did not grant it
--   retry       the leader can be challenged again straight away
--
-- Scenarios (PW_GLL_ONLY=<name> runs one, PW_GLL_SEED=<n> reseeds the mash):
--   hoenn   Roxanne, Rustboro Gym
--   johto   Falkner, Violet Gym
--   kanto   Brock, Pewter Gym
--   mash    a seeded mash of every button but the soft-reset chord through the Hoenn whiteout,
--           which is where a player hammers A to skip the text
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/GymLeaderLossRecovery.lua <rom>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "GymLeaderLossRecovery")

local HUB_GROUP = 100
local CONTEXT_SHUTDOWN = 2
local START_MONEY = 20000
-- src/battle_script_commands.c, sWhiteOutBadgeMoney
local BADGE_MONEY = { [0] = 8, 16, 24, 36, 48, 64, 80, 100, 120 }

local BASE = tonumber(os.getenv("PW_GLL_SEED")) or 1
local ONLY = os.getenv("PW_GLL_ONLY")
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
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function scriptDone() return F.ow() and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN end
local function hasControl() return F.ow() and not locked() and scriptDone() end

-- money and coins are stored XORed with the save's encryption key
local function cryptKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function money() return (F.r32(F.sb1() + S.SaveBlock1.money) ~ cryptKey()) & 0xFFFFFFFF end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, (v ~ cryptKey()) & 0xFFFFFFFF) end

-- Hoenn and Kanto flags share SaveBlock1's array; Johto's bank lives in SaveBlock3
local function hoennKantoFlag(id)
  return (F.r8(F.sb1() + S.SaveBlock1.flags + (id >> 3)) >> (id & 7)) & 1
end
local function johtoFlag(id)
  local o = id - 0x6000
  return (F.r8(F.sb3() + S.SaveBlock3.johtoFlags + (o >> 3)) >> (o & 7)) & 1
end

local function heal(field)
  local p = F.sb1() + S.SaveBlock1.lastHealLocation
  if field == "group" then return F.r8(p) end
  if field == "map" then return F.r8(p + 1) end
  if field == "x" then return F.r16(p + 4) end
  return F.r16(p + 6)
end

-- party
local function partyCount() return F.r8(S.gPartiesCount) end
local function monAddr(i) return S.gParties + i * S.Pokemon.size end
local function monLevel(i) return F.r8(monAddr(i) + S.Pokemon.level) end
local function monHp(i) return F.r16(monAddr(i) + S.Pokemon.hp) end
local function monMaxHp(i) return F.r16(monAddr(i) + S.Pokemon.maxHP) end
local function topLevel()
  local best = 1
  for i = 0, partyCount() - 1 do if monLevel(i) > best then best = monLevel(i) end end
  return best
end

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
local function walkableHere() local x, y = F.pos(); return passable(x, y) end
local function objectAt(x, y)
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    local id = F.r8(o + S.ObjectEvent.localId)
    if (F.r8(o) & 1) ~= 0 and id ~= 254 and id ~= 255
      and F.r16(o + S.ObjectEvent.x) == x + 7 and F.r16(o + S.ObjectEvent.y) == y + 7 then
      return id, F.r16(o + 0x04)
    end
  end
end

local DIRS = { { 1, 0, "Right" }, { -1, 0, "Left" }, { 0, -1, "Up" }, { 0, 1, "Down" } }
local DELTA = { Up = { 0, -1 }, Down = { 0, 1 }, Left = { -1, 0 }, Right = { 1, 0 } }

local function planTo(tx, ty)
  local sx, sy = F.pos()
  local prev = { [sy * 4096 + sx] = false }
  local q, head = { { sx, sy } }, 1
  while head <= #q do
    local c = q[head]; head = head + 1
    if c[1] == tx and c[2] == ty then
      local out, k = {}, c
      while prev[k[2] * 4096 + k[1]] do
        local p = prev[k[2] * 4096 + k[1]]
        out[#out + 1] = { p[1], p[2], p[3] }; k = { p[1], p[2] }
      end
      local rev = {}
      for i = #out, 1, -1 do rev[#rev + 1] = out[i] end
      return rev
    end
    for _, d in ipairs(DIRS) do
      local nx, ny = c[1] + d[1], c[2] + d[2]
      local key = ny * 4096 + nx
      if prev[key] == nil and passable(nx, ny) and not objectAt(nx, ny) then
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
    if x ~= x0 or y ~= y0 then joypad.set({}); F.idle(18); return true end
    if locked() or not F.ow() then break end
  end
  joypad.set({}); F.idle(4)
  return false
end

-- Gym trainers see the player on the way in. Their battles are won by leaving the foe on one
-- point, which keeps the walk moving without touching what the leader's battle will do.
local function settle(maxT)
  local calm = 0
  for _ = 1, (maxT or 4000) do
    if scriptDone() then calm = calm + 1 else calm = 0 end
    if calm >= 6 then return true end
    if F.reportCrash("settle") then return false end
    if inBattle() then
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
  for _ = 1, 10 do
    settle(1500)
    local x, y = F.pos()
    if x == tx and y == ty then return true end
    local plan = planTo(tx, ty)
    if not plan then
      F.L(string.format("  walk %s: no route from (%d,%d) to (%d,%d)", tag, x, y, tx, ty))
      F.idle(240)
      plan = planTo(tx, ty)
      if not plan then return false end
    end
    for _, st in ipairs(plan) do
      local d = DELTA[st[3]]
      if not walkStep(st[3]) then break end
      local ax, ay = F.pos()
      if ax ~= st[1] + d[1] or ay ~= st[2] + d[2] then break end
      if not F.ow() or locked() then break end
    end
    settle(1500)
    local nx, ny = F.pos()
    if nx == tx and ny == ty then return true end
  end
  local x, y = F.pos()
  return x == tx and y == ty
end

local function digits(n) return n // 100, (n // 10) % 10, n % 10 end
local function sdigits(n) n = n - 1; return n // 100, (n // 10) % 10, n % 10 end
local function warp(g, m, w, tag)
  local a, b, c = digits(g); local d, e, f = digits(m); local h, i, j = digits(w)
  return F.warpTo(a, b, c, d, e, f, h, i, j, g, m, tag)
end

local MASH = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
local function mashFrames(n)
  for i = 1, n do
    if i % 3 == 0 then joypad.set({ [MASH[rnd(#MASH) + 1]] = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  joypad.set({})
end

-- Lose on purpose: the player's lead is held at one point so the next hit ends it, and the foe is
-- held at full so nothing the player's Pokemon does can win the fight by accident.
local function loseTo(leaderX, leaderY, tag, mashing)
  local px, py = F.pos()
  local dir = "Up"
  if leaderY > py then dir = "Down" elseif leaderX > px then dir = "Right"
  elseif leaderX < px then dir = "Left" end
  F.face(dir); F.idle(8); F.press("A", 2)
  local sawBattle = false
  for _ = 1, 2600 do
    if F.reportCrash(tag) then return "crash" end
    if inBattle() then
      sawBattle = true
      local me = S.gBattleMons
      local foe = S.gBattleMons + S.BattlePokemon.size
      if F.r16(me + S.BattlePokemon.hp) > 1 then F.w16(me + S.BattlePokemon.hp, 1) end
      local foeMax = F.r16(foe + S.BattlePokemon.maxHP)
      if foeMax > 0 and F.r16(foe + S.BattlePokemon.hp) < foeMax then
        F.w16(foe + S.BattlePokemon.hp, foeMax)
      end
      if (F.r32(S.gBattlerControllerFuncs) & ~1) == (S.HandleInputChooseMove & ~1) then
        F.press("Up", 2); F.idle(4); F.press("Left", 2); F.idle(4)
      end
    elseif sawBattle and hasControl() then
      return "recovered"
    end
    if mashing then mashFrames(9) else F.press("A", 2); F.idle(7) end
  end
  return sawBattle and "stuck after the battle" or "no battle started"
end

local REGIONS = {
  hoenn = {
    label = "hoenn", leader = "Roxanne",
    centerGroup = 11, centerMap = 5, centerWarp = 0, cityGroup = 0, cityMap = 3,
    gymGroup = 11, gymMap = 3, gymWarp = 0,
    leaderX = 5, leaderY = 2, standX = 5, standY = 3,
    badge = 0x94F, defeated = 0x4F0, bank = "sb1",
  },
  johto = {
    label = "johto", leader = "Falkner",
    centerGroup = 78, centerMap = 4, centerWarp = 0, cityGroup = 75, cityMap = 6,
    gymGroup = 78, gymMap = 0, gymWarp = 0,
    leaderX = 9, leaderY = 4, standX = 9, standY = 5,
    badge = 0x63F8, bank = "sb3", johtoDefeated = 0x6000 + 0x2D,
  },
  kanto = {
    label = "kanto", leader = "Brock",
    centerGroup = 40, centerMap = 5, centerWarp = 0, cityGroup = 37, cityMap = 2,
    gymGroup = 40, gymMap = 2, gymWarp = 0,
    leaderX = 6, leaderY = 5, standX = 6, standY = 6,
    badge = 0xA4B, bank = "sb1",
  },
}

local function badgeSet(r)
  if r.bank == "sb3" then return johtoFlag(r.badge) == 1 end
  return hoennKantoFlag(r.badge) == 1
end

local function badgeCount(r)
  local n = 0
  for i = 0, 7 do
    local on = (r.bank == "sb3") and johtoFlag(r.badge + i) or hoennKantoFlag(r.badge + i)
    if on == true or on == 1 then n = n + 1 end
  end
  return n
end

local function playLoss(r, tag, mashing)
  -- walking into the city's Pokemon Center is what sets the respawn
  if not warp(r.centerGroup, r.centerMap, r.centerWarp, tag .. "_center") then
    F.check(tag .. ": reached the Pokemon Center", false); return false
  end
  settle(1500)
  F.check(string.format("%s: walking into the Pokemon Center records this city as the respawn", tag),
    heal("group") == r.cityGroup and heal("map") == r.cityMap,
    string.format("recorded %d/%d (%d,%d)", heal("group"), heal("map"), heal("x"), heal("y")))

  if not warp(r.gymGroup, r.gymMap, r.gymWarp, tag .. "_gym") then
    F.check(tag .. ": reached the gym", false); return false
  end
  settle(1500)
  if not walkTo(r.standX, r.standY, tag .. "_walk") then
    F.check(tag .. ": walked up to the leader", false, at()); return false
  end
  F.check(tag .. ": the leader is standing in the gym", objectAt(r.leaderX, r.leaderY) ~= nil, at())

  -- money is set after the walk in, so the gym trainers' prize money is not in the sum
  setMoney(START_MONEY)
  local badges = badgeCount(r)
  local level = topLevel()
  local expected = BADGE_MONEY[badges] * level
  F.L(string.format("  %s: %d badge(s) in this region, top level %d, so %d should be taken",
    tag, badges, level, expected))

  local outcome = loseTo(r.leaderX, r.leaderY, tag, mashing)
  F.check(string.format("%s: the %s battle runs and the player comes round afterwards", tag, r.leader),
    outcome == "recovered", outcome .. " at " .. at())
  if outcome ~= "recovered" then F.shot(tag .. "_lost_stuck"); return false end

  F.check(string.format("%s: the player wakes in %s's own Pokemon Center", tag, r.label),
    F.grp() == r.centerGroup and F.mapn() == r.centerMap,
    string.format("%s, the centre is %d/%d", at(), r.centerGroup, r.centerMap))
  local cx, cy = F.pos()
  F.check(tag .. ": the player wakes on the Pokemon Center's own respawn tile",
    cx == 7 and cy == 4, at())
  F.check(tag .. ": control returns after the whiteout", hasControl(), at())
  F.check(tag .. ": the player is on a walkable tile", walkableHere(), at())

  local healed = true
  for i = 0, partyCount() - 1 do if monHp(i) ~= monMaxHp(i) or monHp(i) == 0 then healed = false end end
  F.check(tag .. ": the party is healed", healed,
    string.format("lead %d/%d", monHp(0), monMaxHp(0)))

  F.check(tag .. ": the loss takes exactly the badge and level amount",
    money() == START_MONEY - expected,
    string.format("money=%d, expected %d", money(), START_MONEY - expected))

  F.check(tag .. ": losing does not award the badge", not badgeSet(r),
    "badge flag = " .. tostring(badgeSet(r)))
  if r.defeated then
    F.check(tag .. ": losing does not mark the gym defeated", hoennKantoFlag(r.defeated) == 0,
      "defeated flag = " .. hoennKantoFlag(r.defeated))
  end
  if r.johtoDefeated then
    F.check(tag .. ": losing does not mark the gym defeated", johtoFlag(r.johtoDefeated) == 0,
      "defeated flag = " .. johtoFlag(r.johtoDefeated))
  end
  F.shot(tag .. "_after_whiteout")

  -- the whole point of a loss is that the gym can be walked back into
  if not warp(r.gymGroup, r.gymMap, r.gymWarp, tag .. "_again") then
    F.check(tag .. ": went back to the gym", false); return false
  end
  settle(1500)
  if not walkTo(r.standX, r.standY, tag .. "_walk2") then
    F.check(tag .. ": walked up to the leader again", false, at()); return false
  end
  F.check(tag .. ": the leader is still there to be challenged again",
    objectAt(r.leaderX, r.leaderY) ~= nil, at())
  local px, py = F.pos()
  local dir = (r.leaderY < py) and "Up" or "Down"
  F.face(dir); F.idle(8); F.press("A", 2)
  local started = false
  for _ = 1, 800 do
    if inBattle() then started = true; break end
    F.press("A", 2); F.idle(6)
  end
  F.check(tag .. ": the leader can be fought again after the loss", started, at())
  F.shot(tag .. "_retry")
  return true
end

local function setHoennBadges(n)
  for i = 0, 7 do
    local id = 0x94F + i
    local a, b = F.sb1() + S.SaveBlock1.flags + (id >> 3), 1 << (id & 7)
    local v = F.r8(a)
    F.w8(a, (i < n) and (v | b) or (v & ~b))
  end
end

local cases = {}
cases.hoenn = function() reseed("hoenn"); playLoss(REGIONS.hoenn, "hoenn", false) end
-- The amount taken is counted from the ACTIVE region's badges, not from every badge the player
-- owns (HasActiveRegionBadge, src/event_data.c). A champion of Hoenn who loses his first Kanto
-- gym battle must therefore pay the beginner's rate, not the eight-badge rate.
cases.crossregion = function()
  reseed("crossregion")
  setHoennBadges(8)
  F.L("  eight Hoenn badges set before losing in Kanto")
  playLoss(REGIONS.kanto, "crossregion", false)
end
cases.johto = function() reseed("johto"); playLoss(REGIONS.johto, "johto", false) end
cases.kanto = function() reseed("kanto"); playLoss(REGIONS.kanto, "kanto", false) end
cases.mash = function() reseed("mash"); playLoss(REGIONS.hoenn, "mash", true) end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  F.dbg(); F.idle(30); F.bOut(4)
  F.dbg(); F.sel(3); F.sel(1); F.idle(20); F.spin(sdigits(4)); F.idle(20); F.spin(0, 1, 0); F.idle(60); F.bOut(4)
  F.check("setup: one Pokemon in the party", partyCount() == 1)
  local base = F.out .. "GymLeaderLossRecovery_base.ss"
  client.savestate(base)
  for _, name in ipairs({ "hoenn", "johto", "kanto", "crossregion", "mash" }) do
    if not ONLY or name:find(ONLY, 1, true) then
      client.loadstate(base); F.idle(10)
      local ok, err = pcall(cases[name])
      if not ok then F.check(name .. ": no Lua error", false, tostring(err)) end
    end
  end
  F.check("no crash screen in the run", not F.crashScreen())
  F.finish()
end)
