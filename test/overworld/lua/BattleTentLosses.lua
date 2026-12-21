-- Losing, retiring from and pausing a challenge in a Hoenn Battle Tent leaves the player exactly as they
-- were at the attendant. One tent per run: this file plays Verdanturf; BattleTentLossesFallarbor.lua and
-- BattleTentLossesSlateport.lua set PW_TENT_CASE and run this file. Each tent plays, one after the other:
--   first    lose battle 1
--   later    win battle 1, lose battle 2, then a soft reset with no save of the player's own and Continue
--   retire   win battle 1, RETIRE answered No, then RETIRE answered Yes
--   rest     win battle 1, REST and save, the title, Continue, go on, lose battle 2
-- and then enters once more as far as the first battle. After every ending: the lobby with control; the
-- losing desk line and its closing line shown once each; the six Pokemon byte for byte in their old order
-- (species, item, EXP, moves and PP, HP); money, the Bag and the last heal location unchanged; no prize;
-- only the tent's own three maps visited; Pikachu still the choice and walking behind. Then out of the
-- door on foot: no challenge pending, the lobby's status var and the level mode clear, and nothing said
-- again on the way back in.
-- Real input: Follow, the attendant, the picks, the rentals, both saves, the battles' moves, the menus, the
-- resets, Continue and every step. Setup: the party with its items, the money, one warp to the tent's door in
-- town, and the HP on both sides in battle (the side that is to lose is held at 1 HP).
-- PW_BTL_ONLY=<mode> plays one ending.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/BattleTentLosses.lua <rom>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = PW_TENT_CASE or os.getenv("PW_CASE_NAME") or "BattleTentLosses"
local F = require("lib").new(S, CASE)
local W = require("livewalk").new(S, F, 24)
local rentals = require("frontier_rentals")
local ONLY = os.getenv("PW_BTL_ONLY") or ""

local TENTS = {
  BattleTentLosses = { name = "verdanturf", g = 6, lobby = 0, pick = true, town = { g = 0, m = 14 }, door = { 3, 8 },
    prizeOff = 0xE6A, line = "I feel privileged for having seen", closing = "When you have fortified your heart" },
  BattleTentLossesFallarbor = { name = "fallarbor", g = 5, lobby = 1, pick = true, town = { g = 0, m = 13 }, door = { 8, 8 },
    prizeOff = 0xE6C, line = "Thank you so much for participating", closing = "We await your challenge on another" },
  BattleTentLossesSlateport = { name = "slateport", g = 9, lobby = 2, rental = true, town = { g = 0, m = 1 }, door = { 10, 13 },
    prizeOff = 0xE6E, line = "Thank you for participating", closing = "We look forward to your next visit" },
}
-- wins: battles won before the lost one. pick: party slots in the order picked (Pikachu is slot 4).
local MODES = {
  { name = "first", wins = 0, pick = { 5, 3, 1 } },
  { name = "later", wins = 1, pick = { 6, 4, 2 }, reset = true },
  { name = "retire", wins = 1, pick = { 5, 4, 1 }, retire = true },
  { name = "rest", wins = 1, pick = { 6, 3, 2 }, rest = true },
}
-- species, held item, moves
local PARTY = {
  { 6, 472, { 53, 89, 0, 0 } },     -- Charizard, Leftovers
  { 9, 523, { 57, 58, 0, 0 } },     -- Blastoise, Sitrus Berry
  { 3, 462, { 202, 89, 0, 0 } },    -- Venusaur, Quick Claw
  { 25, 426, { 85, 0, 0, 0 } },     -- Pikachu, Charcoal
  { 143, 522, { 34, 89, 0, 0 } },   -- Snorlax, Lum Berry
  { 130, 466, { 57, 58, 0, 0 } },   -- Gyarados, Amulet Coin
}
local PIKACHU, FOLLOWER_SLOT = 25, 4
local SYSTEM_FLAGS, HOENN, HUB, FOLLOWER = 0x948, 3, 100, 0xFE
local STATUS = S.SaveBlock2.frontierChallengeStatus
local STATUS_PAUSED = 2
local VAR_TEMP_0 = 0x4000                       -- VAR_TEMP_CHALLENGE_STATUS
local MON, PARTY_MENU_SLOT = S.Pokemon.size, 9
local MONEY = 123456
local t                                         -- the tent of this run

local function count() return F.r8(S.gPartiesCount) end
local function substruct(i, kind)               -- the 12-byte substructs are encrypted and shuffled
  local a = S.gParties + i * MON
  local p = F.r32(a)
  local key, base = p ~ F.r32(a + 4), a + 32 + F.r8(S.sSubstructOffsets + kind * 24 + p % 24) * 12
  return F.r32(base) ~ key, F.r32(base + 4) ~ key, F.r32(base + 8) ~ key
end
local function species(i) return (substruct(i, 0)) & 0x7FF end
local function monText(i)
  local g0, g1 = substruct(i, 0)
  local m0, m1, pp = substruct(i, 1)
  return string.format("%d item%d exp%d moves%d/%d/%d/%d pp%08X hp%d", g0 & 0x7FF, (g0 >> 16) & 0x3FF, g1 & 0x1FFFFF,
    m0 & 0x7FF, (m0 >> 16) & 0x7FF, m1 & 0x7FF, (m1 >> 16) & 0x7FF, pp, F.r16(S.gParties + i * MON + S.Pokemon.hp))
end
local function partyText()
  local l = {}
  for i = 0, count() - 1 do l[#l + 1] = monText(i) end
  return table.concat(l, " | ")
end
local function partyBytes()
  local l = { count() }
  for i = 0, count() * MON - 1 do l[#l + 1] = F.r8(S.gParties + i) end
  return table.concat(l, ",")
end
local function money() return F.r32(F.sb1() + S.SaveBlock1.money) ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function bag()                            -- every pocket slot, quantities decrypted
  local l, key = {}, F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF
  for p = 0, 4 do
    local ptr, cap = F.r32(S.gBagPockets + p * S.BagPocket.stride), F.pocketCap(p)
    for s = 0, (cap > 0 and cap < 200) and cap - 1 or -1 do
      local id = F.r16(ptr + s * 4)
      if id ~= 0 then l[#l + 1] = id .. "x" .. (F.r16(ptr + s * 4 + 2) ~ key) end
    end
  end
  return table.concat(l, " ")
end
local function heal()
  local a = F.sb1() + S.SaveBlock1.lastHealLocation
  return string.format("%08X %08X", F.r32(a), F.r32(a + 4))
end
local function status() return F.r8(F.sb2() + STATUS) end
local function snapshot() return { text = partyText(), bytes = partyBytes(), money = money(), bag = bag(), heal = heal() } end
local function follower()
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r8(o + S.ObjectEvent.localId) == FOLLOWER then
      return F.r16(o + S.ObjectEvent.graphicsId) & 0x0FFF, (F.r8(o + 1) >> 5) & 1 == 0
    end
  end
end
local function chosenWalks(what)
  local sp, shown = follower()
  F.check(what .. ": Pikachu is still the choice and walks behind",
    sp == PIKACHU and shown and F.r8(F.sb2() + S.SaveBlock2.followerSlot) == FOLLOWER_SLOT and species(3) == PIKACHU,
    string.format("follower=%s shown=%s slot=%d %s", tostring(sp), tostring(shown),
      F.r8(F.sb2() + S.SaveBlock2.followerSlot), W.where()))
end

-- Watched on every field frame of a challenge: the boxes that open, and the maps that are entered.
local seen
local function newWatch() seen = { line = 0, closing = 0, maps = {}, last = nil } end
local function watch()
  if not F.ow() then return end
  seen.maps[F.grp() .. "/" .. F.mapn()] = true
  local raw = F.r32(S.gStringVar4) .. ":" .. F.r32(S.gStringVar4 + 4) .. ":" .. F.r32(S.gStringVar4 + 8)
  if raw == seen.last then return end
  seen.last = raw
  local text = W.decode(S.gStringVar4, 80)
  for _, k in ipairs({ "line", "closing" }) do
    if text:find(t[k], 1, true) then
      seen[k] = seen[k] + 1
      F.idle(80); F.shot(string.format("%s_%s_%s%d", t.name, seen.mode, k, seen[k]))
    end
  end
end
local function strayMaps()
  local own, stray = { [t.g .. "/" .. t.lobby] = true, [t.g .. "/" .. t.lobby + 1] = true, [t.g .. "/" .. t.lobby + 2] = true }, {}
  for m in pairs(seen.maps) do if not own[m] then stray[#stray + 1] = m end end
  return table.concat(stray, " ")
end

local function cb(a) return F.cb2() == (a & ~1) end
local function inPartyMenu() return cb(S.CB2_UpdatePartyMenu) or cb(S.CB2_InitPartyMenu) end
local function inBattle() return cb(S.BattleMainCB2) end
local function atTitle() return cb(S.MainCB2_WorldTitleScreen) or cb(S.MainCB2_Intro) end
local function inLobby() return W.mapIs({ g = t.g, m = t.lobby }) end
local function liveMenu()
  for i = 0, S.Task.count - 1 do
    local task = S.gTasks + i * S.Task.stride
    local fn = F.r32(task + S.Task.func) & ~1
    if F.r8(task + S.Task.isActive) ~= 0 then
      if fn == S.Task_HandleYesNoInput or fn == S.Task_CallYesOrNoCallback then return "yesno" end
      if fn == S.Task_HandleMultichoiceInput then return W.menuMax() == 1 and "yesno" or "multi" end
    end
  end
end
local function choose(want)
  for _ = 1, 8 do
    local c = F.mcur()
    if c == want then F.press("A", 2); F.idle(45); return true end
    F.press(c > want and "Up" or "Down", 2); F.idle(12)
  end
  return false
end
local function awaitMenu()
  for i = 1, 2400 do
    local k = liveMenu()
    if k then F.idle(12); return k end
    if i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
end
local function pickMons(slots)
  for _ = 1, 300 do
    if inPartyMenu() then break end
    F.press("A", 2); F.idle(20)
  end
  F.idle(60)
  for _, slot in ipairs(slots) do
    for _ = 1, 8 do
      local at = F.rs8(S.gPartyMenu + PARTY_MENU_SLOT)
      if at == slot - 1 then break end
      F.press(at > slot - 1 and "Up" or "Down", 2); F.idle(12)
    end
    F.press("A", 2); F.idle(30); F.press("A", 2); F.idle(40)
  end
  F.press("Start", 2); F.idle(40)
  for _ = 1, 8 do
    if not inPartyMenu() then return true end
    F.press("A", 2); F.idle(60)
  end
  return not inPartyMenu()
end
local turn = 0                                  -- each choice tries the next move, so a disabled one cannot stall it
local function steerBattle(f, lose)
  for b = 0, math.min(F.r8(S.gBattlersCount), 4) - 1 do
    local a = S.gBattleMons + b * S.BattlePokemon.size
    local hp, mx = F.r16(a + S.BattlePokemon.hp), F.r16(a + S.BattlePokemon.maxHP)
    if hp > 0 and mx > 0 then F.w16(a + S.BattlePokemon.hp, (b % 2 == 1) ~= lose and 1 or mx) end
  end
  if f % 20 ~= 0 then F.idle(1); return end
  if (F.r32(S.gBattlerControllerFuncs) & ~1) == (S.HandleInputChooseMove & ~1) then
    turn = turn + 1
    F.press("Up", 2); F.idle(4); F.press("Left", 2); F.idle(4)
    if turn % 2 == 1 then F.press("Right", 2); F.idle(4) end
    if turn // 2 % 2 == 1 then F.press("Down", 2); F.idle(4) end
  end
  F.press("A", 2)
end
local function sendOutNext()
  F.idle(40)
  for _ = 1, 6 do
    local slot = F.rs8(S.gPartyMenu + PARTY_MENU_SLOT)
    if slot >= 0 and slot < count() and F.r16(S.gParties + slot * MON + S.Pokemon.hp) > 0 then break end
    F.press("Down", 2); F.idle(20)
  end
  F.press("A", 2); F.idle(40); F.press("A", 2); F.idle(60)
end
local function reset()
  local before = F.cb2()
  for i = 1, 600 do
    joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance()
    if i >= 10 and F.cb2() ~= before then break end
  end
  joypad.set({})
end

-- From the lobby to the "save before the challenge" YES.
local function enter(mode, tag)
  if not F.check(tag .. ": walked to the attendant", F.route({ { 6, 8 }, { 6, 6 } }, tag), W.where()) then return false end
  F.face("Up"); F.press("A", 2)
  if not F.check(tag .. ": the attendant offers a challenge", awaitMenu() == "multi", W.where()) then return false end
  choose(0)
  if t.pick and not F.check(tag .. ": picked slots " .. table.concat(mode.pick, ","), pickMons(mode.pick)) then return false end
  if not F.check(tag .. ": asked to save before the challenge", awaitMenu() == "yesno") then return false end
  choose(0)
  return true
end

-- Play until the challenge is over and the lobby has given control back (or, probing, until battle 1).
local function play(mode, tag, probe)
  local r = { battles = 0, won = 0, lost = 0, refused = 0, retired = false, paused = nil }
  local inB, ended, askedRest, over = false, false, false, false
  local f = 0
  while f < 60000 do
    f = f + 1
    if F.reportCrash(tag) then break end
    watch()
    if cb(S.CB2_SelectScreen) then rentals.rentThree(F)
    elseif inPartyMenu() then sendOutNext()
    elseif inBattle() then
      if probe then return true end
      if not inB then inB, r.battles = true, r.battles + 1; r.team = r.team or partyText() end
      steerBattle(f, r.battles > mode.wins)
    elseif atTitle() then
      F.idle(60)
      local up = F.boot(nil, true)
      r.paused = up and { status = status(), lobby = inLobby(), bytes = partyBytes(), text = partyText() } or {}
      F.shot(t.name .. "_" .. mode.name .. "_continued")
      seen.last = nil
    else
      if inB and F.ow() then
        inB = false
        if F.r8(S.gBattleOutcome) == 1 then r.won = r.won + 1 else r.lost, over = r.lost + 1, true end
      end
      local m = liveMenu()
      if m then
        F.idle(20)
        if m == "multi" and W.menuMax() == 2 and mode.retire then
          F.shot(t.name .. "_" .. mode.name .. "_menu"); choose(2)
        elseif m == "multi" and mode.rest and not r.paused then askedRest = true; choose(1)
        elseif m == "yesno" and mode.retire then
          if r.refused == 0 then r.refused = 1; choose(1) else r.retired, over = true, true; choose(0) end
        elseif m == "yesno" and askedRest then askedRest = false; choose(0)
        elseif m == "yesno" and t.rental then choose(1)       -- no swap
        else choose(0) end
      elseif over and inLobby() and W.hasControl() then
        F.idle(120); watch()
        if W.hasControl() and not liveMenu() then ended = true; break end
      elseif f % 30 == 0 then F.press(over and "B" or "A", 2)
      else F.idle(1) end
    end
  end
  r.ended = ended
  return r
end

local function sameAsBefore(tag, before)
  local now = snapshot()
  F.check(tag .. ": the six Pokemon are as they were, in order", now.bytes == before.bytes,
    now.text == before.text and "same species, items, EXP, moves and HP" or ("now " .. now.text .. " BEFORE " .. before.text))
  F.check(tag .. ": the money is unchanged", now.money == before.money, before.money .. " -> " .. now.money)
  F.check(tag .. ": the Bag is unchanged", now.bag == before.bag, "[" .. before.bag .. "] -> [" .. now.bag .. "]")
  F.check(tag .. ": the last heal location is unchanged", now.heal == before.heal, before.heal .. " -> " .. now.heal)
  F.check(tag .. ": no challenge is pending and no prize is waiting",
    status() == 0 and F.r16(F.sb2() + t.prizeOff) == 0, "status=" .. status() .. " prize=" .. F.r16(F.sb2() + t.prizeOff))
end

local function runMode(mode)
  local tag = t.name .. " " .. mode.name
  local before = snapshot()
  newWatch(); seen.mode = mode.name
  if not enter(mode, tag) then return false end
  local r = play(mode, tag)
  F.L(string.format("  %s: battles=%d won=%d lost=%d team in battle: %s", tag, r.battles, r.won, r.lost, tostring(r.team)))
  F.check(tag .. ": " .. (mode.retire and "won one battle and retired, asked twice" or "won " .. mode.wins .. " and lost the next"),
    r.ended and r.won == mode.wins and r.lost == (mode.retire and 0 or 1) and r.retired == (mode.retire or false)
      and r.refused == (mode.retire and 1 or 0),
    string.format("ended=%s won=%d lost=%d retired=%s refused=%d", tostring(r.ended), r.won, r.lost, tostring(r.retired), r.refused))
  if mode.rest then
    local p = r.paused or {}
    F.check(tag .. ": REST, the title and Continue come back to the lobby, paused", p.lobby and p.status == STATUS_PAUSED,
      "status=" .. tostring(p.status))
    F.check(tag .. ": the save the pause made holds the six Pokemon", p.bytes == before.bytes, tostring(p.text))
  end
  F.check(tag .. ": back in the lobby with control", r.ended and inLobby() and W.hasControl(), W.where())
  F.check(tag .. ": only the tent's own maps were visited", strayMaps() == "", strayMaps())
  sameAsBefore(tag, before)
  if mode.reset then
    reset()
    F.idle(60)
    F.check(tag .. ": reset with no save of one's own: Continue reaches the lobby", F.boot(nil, true) and inLobby(), W.where())
    F.idle(240); watch()
    sameAsBefore(tag .. " after Continue", before)
  end
  F.check(tag .. ": the lobby is walkable", W.stepOne("Down") and W.stepOne("Down"), W.where())
  F.idle(40)
  chosenWalks(tag)
  F.shot(t.name .. "_" .. mode.name .. "_lobby")
  F.check(tag .. ": out of the door on foot", W.through(6, 9, t.town, tag, "Down"), W.where())
  F.idle(60)
  F.check(tag .. ": outside, the challenge status, the lobby's var and the level mode are clear",
    status() == 0 and W.varGet(VAR_TEMP_0) == 0 and F.r8(F.sb2() + STATUS + 1) & 3 == 0,
    string.format("status=%d var=%d lvlMode=%d", status(), W.varGet(VAR_TEMP_0), F.r8(F.sb2() + STATUS + 1) & 3))
  F.check(tag .. ": the town is walkable", W.walkable(tag), W.where())
  chosenWalks(tag .. " outside")
  F.check(tag .. ": back in through the door", W.through(t.door[1], t.door[2], { g = t.g, m = t.lobby }, tag, "Up"), W.where())
  for _ = 1, 120 do watch(); F.idle(1) end
  F.check(tag .. ": the losing desk line and its closing were shown once each", seen.line == 1 and seen.closing == 1,
    string.format("line=%d closing=%d", seen.line, seen.closing))
  sameAsBefore(tag .. " back inside", before)
  return true
end

F.run(function()
  t = TENTS[CASE]
  if not t then F.check("known case " .. CASE, false); F.finish(); return end
  if not F.check("setup: the hub", F.boot(HUB)) then F.finish(); return end
  F.idle(40)
  for _, m in ipairs(PARTY) do
    local b = { 0x23 }
    local function le(v, n) for k = 0, n - 1 do b[#b + 1] = (v >> (8 * k)) & 0xFF end end
    le(S.ScrCmd_createmon | 1, 4); le(0, 1); le(6, 1); le(m[1], 2); le(30, 2)
    le(1 | (15 << 17), 4); le(m[2], 2)          -- bit 0: a held item, bits 17-20: four moves
    for k = 1, 4 do le(m[3][k], 2) end
    le(0x02, 1)
    W.runScript(b)
  end
  F.w32(F.sb1() + S.SaveBlock1.money, MONEY ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey))
  W.flagSet(SYSTEM_FLAGS, true)
  F.w32(S.gCurrentRegion, HOENN); F.w8(F.sb2() + S.SaveBlock2.currentRegion, HOENN)
  F.check("setup: six Pokemon with six items", count() == 6 and species(3) == PIKACHU and money() == MONEY, partyText())
  F.press("Start", 2); F.idle(60)
  F.selectStartIcon(1); F.press("A", 2); F.idle(90)
  for _ = 1, 3 do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(40)
  for _ = 1, W.menuMax() - 2 do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(60); F.press("A", 2); F.idle(40)
  W.awaitControl(900)
  F.check("setup: Follow chosen on Pikachu", F.r8(F.sb2() + S.SaveBlock2.followerSlot) == FOLLOWER_SLOT)
  if not F.check("setup: at the tent's door in town", W.warpScript(t.town, t.door[1], t.door[2]), W.where()) then F.finish(); return end
  F.idle(60)
  if not F.check("into the lobby on foot", W.through(t.door[1], t.door[2], { g = t.g, m = t.lobby }, "in", "Up"), W.where()) then F.finish(); return end

  local ok, err = pcall(function()
    for _, mode in ipairs(MODES) do
      if (ONLY == "" or ONLY == mode.name) and not runMode(mode) then return end
      F.L("  frames so far: " .. emu.framecount())
    end
    newWatch(); seen.mode = "again"
    local tag = t.name .. " again"
    F.check(tag .. ": a new challenge reaches its first battle", enter(MODES[1], tag) and play(MODES[1], tag, true) == true, W.where())
  end)
  if not ok then F.check("ran without a Lua error", false, tostring(err)) end
  F.L("frames used: " .. emu.framecount())
  F.check("no crash screen", not F.reportCrash("end"))
  F.finish()
end)
