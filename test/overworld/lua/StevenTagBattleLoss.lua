-- Losing the tag battle beside Steven at the Space Center, then coming back to win it. Six Pokemon with
-- held items are in the party and slots 2, 4 and 6 are picked, so the battle runs on a reordered team of
-- three. The loss must give back all six in their own order with their items, healed, off the Space
-- Center, with the battle still on offer and Steven's house still empty. The win must give back the same
-- six and open Steven's house (his HM for DIVE). LanceMultiOutcome covers Johto's twin of this battle.
-- Setup: the party, the story vars the three grunts' defeat leaves, and a script warp to the floor;
-- the foes' HP is lowered for the win. The talk, the choice, both battles and the whiteout are real input.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "StevenTagBattleLoss")
local W = require("livewalk").new(S, F, 24)
local HUB, FLOOR = { g = 100, m = 0 }, { g = 14, m = 10 }
local VAR_CITY, VAR_CENTER, VAR_HOUSE = 0x405D, 0x409F, 0x40C6
local MON, PARTY = S.Pokemon.size, 6
local SPLASH = 150
local TEAM = { { 129, 245 }, { 129, 426 }, { 60, 428 }, { 74, 466 }, { 66, 463 }, { 92, 437 } }   -- species, held item

local function hp(i) return F.r16(S.gParties + i * MON + S.Pokemon.hp) end
local function maxHp(i) return F.r16(S.gParties + i * MON + S.Pokemon.maxHP) end
local function ids()
  local t = {}
  for i = 0, PARTY - 1 do t[#t + 1] = string.format("%08X", F.r32(S.gParties + i * MON)) end
  return table.concat(t, " ")
end
local function giveItem(slot, item)
  local b = { 0x23 }; W.le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  W.le16(b, slot); W.le16(b, 5)
  W.le32(b, (1 << 0) | (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  W.le16(b, item)
  for _, m in ipairs({ SPLASH, 0, 0, 0 }) do W.le16(b, m) end
  b[#b + 1] = 0x02
  W.runScript(b)
end
-- What each Pokemon carries, decrypted: species, held item, experience and the four moves. Friendship is
-- read apart, because fainting lowers it by design.
local function carried()
  local t, friends = {}, {}
  for i = 0, PARTY - 1 do
    local a = S.gParties + i * MON
    local p = F.r32(a); local key = p ~ F.r32(a + 4)
    local function word(sub, w) return F.r32(a + 32 + F.r8(S.sSubstructOffsets + sub * 24 + p % 24) * 12 + w * 4) ~ key end
    t[#t + 1] = string.format("%d+%d exp%d moves%d,%d,%d,%d", word(0, 0) & 0x7FF, (word(0, 0) >> 16) & 0x3FF, word(0, 1) & 0x1FFFFF,
      word(1, 0) & 0x7FF, (word(1, 0) >> 16) & 0x7FF, word(1, 1) & 0x7FF, (word(1, 1) >> 16) & 0x7FF)
    friends[#friends + 1] = (word(0, 2) >> 8) & 0xFF
  end
  return table.concat(t, " | "), table.concat(friends, ",")
end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end

local function challenge(tag)
  F.check(tag .. ": the Space Center's second floor", W.mapIs(FLOOR) or W.warpScript(FLOOR, 4, 8), W.where())
  F.check(tag .. ": beside Steven", W.go(2, 8, tag .. "_walk"), W.where())
  F.face("Left"); F.press("A", 2); F.idle(20)
  local menu = false
  for _ = 1, 400 do
    if F.cb2() == S.CB2_UpdatePartyMenu then menu = true; break end
    F.press("A", 2); F.idle(20)
  end
  if not F.check(tag .. ": Steven's question opens the choice of three", menu, W.where()) then F.shot(tag .. "_nomenu"); return false end
  F.idle(60)
  for slot = 1, 3 do                       -- slots 2, 4 and 6
    F.press("Down", 2); F.idle(20)
    F.press("A", 2); F.idle(30); F.press("A", 2); F.idle(40)
    if slot < 3 then F.press("Down", 2); F.idle(20) end
  end
  F.shot(tag .. "_picked")
  F.press("Start", 2)
  local picked = {}
  for i = 0, 2 do picked[#picked + 1] = F.r8(S.gSelectedOrderFromParty + i) end
  F.check(tag .. ": slots 2, 4 and 6 are picked", table.concat(picked, ",") == "2,4,6", table.concat(picked, ","))
  for _ = 1, 150 do if inBattle() then return true end F.press("A", 2); F.idle(18) end
  F.check(tag .. ": the tag battle starts", false, W.where())
  return false
end

-- A picks FIGHT, the first move and its target. `win` keeps the foes at 1 HP and the player's side full.
local function fight(tag, win)
  for i = 1, 40000 do
    if i % 60 == 0 and F.reportCrash(tag) then return false end
    -- A faint opens the party menu inside the battle: send out the next Pokemon that can fight.
    if F.cb2() == S.CB2_UpdatePartyMenu then
      F.idle(30)
      -- The menu opens on its first row, and the party is in the menu's order while it is up.
      for slot = 0, 2 do
        if hp(slot) > 0 then break end
        F.press("Down", 2); F.idle(20)
      end
      F.press("A", 2); F.idle(30); F.press("A", 2); F.idle(120)
    elseif not inBattle() and F.outcome() ~= 0 then return true end
    if win and i % 30 == 0 then
      for b = 0, F.battlers() - 1 do
        local a = S.gBattleMons + b * S.BattlePokemon.size
        local cur = F.r16(a + S.BattlePokemon.hp)
        if b % 2 == 1 and cur > 1 then F.w16(a + S.BattlePokemon.hp, 1) end
        if b % 2 == 0 and cur > 0 then F.w16(a + S.BattlePokemon.hp, F.r16(a + S.BattlePokemon.maxHP)) end
      end
    end
    joypad.set(i % 12 < 2 and { A = true } or {}); emu.frameadvance()
  end
  return false
end

F.run(function()
  F.check("boot", F.boot(HUB.g), W.where())
  for i = 0, PARTY * MON - 4, 4 do F.w32(S.gParties + i, 0) end
  F.w8(S.gPartiesCount, 0)
  for _, t in ipairs(TEAM) do giveItem(t[1], t[2]) end
  F.check("setup: six Pokemon", F.r8(S.gPartiesCount) == PARTY, "n=" .. F.r8(S.gPartiesCount))
  W.varSet(VAR_CITY, 2); W.varSet(VAR_CENTER, 2)
  for _, f in ipairs({ 0x35E, 0x35F }) do W.flagSet(f, false) end
  local order, data, friends = ids(), carried()
  F.L("  before: " .. data .. " friendship " .. friends)

  if challenge("loss") then
    F.check("loss: the battle ends", fight("loss", false), W.where())
    F.check("loss: it was lost", F.outcome() == 2, "outcome=" .. F.outcome())
    for _ = 1, 600 do if F.ow() and not W.mapIs(FLOOR) then break end F.press("A", 2); F.idle(16) end
    F.check("loss: the player wakes with control", W.awaitControl(6000), W.where())
    F.shot("loss_woke")
    F.check("loss: off the Space Center", not W.mapIs(FLOOR), W.where())
    F.check("loss: all six are back in their own order", F.r8(S.gPartiesCount) == PARTY and ids() == order, ids() .. " was " .. order)
    local now, nowFriends = carried()
    F.L("  after the loss: friendship " .. nowFriends)
    F.check("loss: with their items, moves and experience", now == data, now)
    local hurt = {}
    for i = 0, PARTY - 1 do if hp(i) ~= maxHp(i) or hp(i) == 0 then hurt[#hurt + 1] = i .. ":" .. hp(i) .. "/" .. maxHp(i) end end
    F.check("loss: all six are healed", #hurt == 0, table.concat(hurt, " "))
    F.check("loss: the battle is still on offer", W.varGet(VAR_CENTER) == 2 and W.varGet(VAR_CITY) == 2)
    F.check("loss: Steven's house stays shut", W.varGet(VAR_HOUSE) == 0, "house=" .. W.varGet(VAR_HOUSE))
    F.check("loss: the field is walkable", W.walkable("loss_walk"), W.where())
  end
  if challenge("win") then
    F.check("win: the battle ends", fight("win", true), W.where())
    F.check("win: it was won", F.outcome() == 1, "outcome=" .. F.outcome())
    for _ = 1, 900 do if W.hasControl() and W.varGet(VAR_HOUSE) == 1 then break end F.press("A", 2); F.idle(16) end
    F.check("win: control returns on the same floor", W.awaitControl(3000) and W.mapIs(FLOOR), W.where())
    F.shot("win_end")
    F.check("win: Steven waits at home", W.varGet(VAR_HOUSE) == 1 and W.varGet(VAR_CENTER) == 3)
    F.check("win: the same six in the same order", F.r8(S.gPartiesCount) == PARTY and ids() == order, ids() .. " was " .. order)
    F.check("win: the field is walkable", W.walkable("win_walk"), W.where())
  end
  F.finish()
end)
