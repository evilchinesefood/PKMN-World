-- The hold-item and friendship gates on evolution, driven from the Bag with real input.
--
-- This world has no link cable, so the trade evolutions are reached with the Linking Cord, and an
-- Everstone is the only thing a player can hang on a Pokemon to stop one. Neither path had a
-- suite. Each scenario arms the precondition with debug setup (the party bytes: held item,
-- friendship) and then triggers the evolution the way a player does: Start -> BAG -> the item ->
-- USE -> the party slot -> A.
--
--   1. an Everstone refuses a level-up evolution, and the same Pokemon evolves once it is off;
--   2. an Everstone refuses an evolution stone, and no stone is spent for the refusal;
--   3. the Linking Cord runs the three Kanto trade lines (Machoke, Haunter, Graveler);
--   4. Kadabra evolves through an Everstone (P_KADABRA_EVERSTONE is GEN_LATEST, the Gen 4 rule);
--   5. a friendship evolution waits for the friendship (Golbat below the threshold must not
--      become Crobat at a level the level row cannot reach either);
--   6. Nincada holding an item: Ninjask keeps the item, Shedinja is created holding nothing, and
--      the Bag loses exactly one Poke Ball and no copy of the held item appears.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/EvolutionHoldItemGates.lua <rom>
-- PW_EVOHOLD_ONLY=<text> runs only the scenarios whose tag contains <text>.

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "EvolutionHoldItemGates")

local HUB_GROUP = 100
local ONLY = os.getenv("PW_EVOHOLD_ONLY")
local PARTY_SIZE = 6
local MON = S.Pokemon.size
local USM_ICO_BAG = 2
local POCKET_ITEMS, POCKET_BALLS = 0, 1

local SPECIES = {
  BULBASAUR = 1, IVYSAUR = 2, PIKACHU = 25, RAICHU = 26, GOLBAT = 42, CROBAT = 169,
  KADABRA = 64, ALAKAZAM = 65, MACHOKE = 67, MACHAMP = 68, GRAVELER = 75, GOLEM = 76,
  HAUNTER = 93, GENGAR = 94, NINCADA = 290, NINJASK = 291, SHEDINJA = 292,
}
local ITEM_POKE_BALL, ITEM_POTION, ITEM_RARE_CANDY = 1, 28, 102
local ITEM_THUNDER_STONE, ITEM_EVERSTONE, ITEM_LINKING_CORD = 213, 245, 796
-- P_FRIENDSHIP_EVO_THRESHOLD is GEN_LATEST, so the bar is 160.
local FRIENDSHIP_HIGH, FRIENDSHIP_LOW = 255, 0

-- ---- party decode (EvolutionMashStress.lua) -----------------------------------------------------
local function slotAddr(i) return S.gParties + i * MON end

local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end

-- struct PokemonSubstruct0 (include/pokemon.h): word 0 is species:11 teraType:5 heldItem:10
-- regionalId0:6, word 2 is ppBonuses:8 friendship:8 pokeball:6 ...
local function decode(a)
  local pers, otid = F.r32(a), F.r32(a + 4)
  local key = pers ~ otid
  local w = {}
  for i = 0, 11 do w[i] = F.r32(a + 32 + i * 4) ~ key end
  local sum = 0
  for i = 0, 11 do sum = sum + (w[i] & 0xFFFF) + (w[i] >> 16) end
  local o = order(pers)
  local s0, s3 = o[0], o[3]
  local flags = F.r8(a + 19)
  return {
    pers = pers, otid = otid,
    species = w[s0] & 0x7FF,
    heldItem = (w[s0] >> 16) & 0x3FF,
    friendship = (w[s0 + 2] >> 8) & 0xFF,
    egg = ((w[s3 + 1] >> 30) & 1) == 1,
    badEgg = (flags & 1) ~= 0,
    hasSpecies = (flags & 2) ~= 0,
    checksumOk = (sum & 0xFFFF) == F.r16(a + 28),
    level = F.r8(a + S.Pokemon.level),
    hp = F.r16(a + S.Pokemon.hp), maxHP = F.r16(a + S.Pokemon.maxHP),
    words = w, o = o,
  }
end

local function encode(a, m)
  local key = F.r32(a) ~ F.r32(a + 4)
  local sum = 0
  for i = 0, 11 do
    local v = m.words[i] & 0xFFFFFFFF
    sum = sum + (v & 0xFFFF) + (v >> 16)
    F.w32(a + 32 + i * 4, v ~ key)
  end
  F.w16(a + 28, sum & 0xFFFF)
end

local function setHeldItem(i, item)
  local a = slotAddr(i)
  local m = decode(a)
  m.words[m.o[0]] = (m.words[m.o[0]] & ~(0x3FF << 16)) | ((item & 0x3FF) << 16)
  encode(a, m)
end

local function setFriendship(i, value)
  local a = slotAddr(i)
  local m = decode(a)
  m.words[m.o[0] + 2] = (m.words[m.o[0] + 2] & ~0xFF00) | ((value & 0xFF) << 8)
  encode(a, m)
end

local function blank(a)
  for off = 0, MON - 4, 4 do if F.r32(a + off) ~= 0 then return false end end
  return true
end

local function describe(i)
  local a = slotAddr(i)
  if blank(a) then return string.format("[%d] empty", i) end
  local m = decode(a)
  return string.format("[%d] sp=%d lv=%d hp=%d/%d item=%d fr=%d sum=%s", i, m.species, m.level,
    m.hp, m.maxHP, m.heldItem, m.friendship, m.checksumOk and "ok" or "BAD")
end

local function dumpParty(tag)
  F.L(string.format("  party %s: count=%d", tag, F.r8(S.gPartiesCount)))
  for i = 0, PARTY_SIZE - 1 do F.L("    " .. describe(i)) end
end

local function partyConsistent()
  local n = F.r8(S.gPartiesCount)
  if n > PARTY_SIZE then return false, "count=" .. n end
  for i = 0, PARTY_SIZE - 1 do
    local a = slotAddr(i)
    if i < n then
      if blank(a) then return false, "hole at slot " .. i end
      local m = decode(a)
      if not m.checksumOk then return false, "bad checksum at slot " .. i end
      if m.badEgg then return false, "bad egg at slot " .. i end
      if m.species == 0 or not m.hasSpecies then return false, "no species at slot " .. i end
    elseif not blank(a) and decode(a).species ~= 0 then
      return false, "slot " .. i .. " occupied past count " .. n
    end
  end
  return true, "count=" .. n
end

local function speciesAt(i)
  local a = slotAddr(i)
  if blank(a) then return 0 end
  return decode(a).species
end

-- ---- bag ----------------------------------------------------------------------------------------
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function qtyKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function countItem(id)
  local n = 0
  for p = 0, 4 do
    local ptr, cap = pocketPtr(p), F.pocketCap(p)
    if ptr >= 0x02000000 and ptr < 0x02040000 and cap < 400 then
      for s = 0, cap - 1 do
        if F.r16(ptr + s * 4) == id then n = n + (F.r16(ptr + s * 4 + 2) ~ qtyKey()) end
      end
    end
  end
  return n
end
local function setPocket(p, id, qty)
  local ptr, cap = pocketPtr(p), F.pocketCap(p)
  for s = 0, cap - 1 do F.w16(ptr + s * 4, 0); F.w16(ptr + s * 4 + 2, qtyKey()) end
  if qty > 0 then F.w16(ptr, id); F.w16(ptr + 2, qty ~ qtyKey()) end
end

local function inBag() local c = F.cb2(); return c == (S.CB2_Bag & ~1) or c == (S.CB2_BagMenuRun & ~1) end

local BACK = { Left = "Right", Right = "Left", Up = "Down", Down = "Up" }
local function free()
  local x0, y0 = F.pos()
  for _, dir in ipairs({ "Right", "Left", "Down", "Up" }) do
    if F.step(dir) then
      F.step(BACK[dir])
      local x, y = F.pos()
      return x == x0 and y == y0
    end
  end
  return false
end

local function toField(tag)
  for _ = 1, 12 do
    if F.ow() and free() then return true end
    for _ = 1, 4 do F.press("B", 2); F.idle(30) end
  end
  F.L("  toField " .. tostring(tag) .. " failed cb2=" .. string.format("%08X", F.cb2()))
  return false
end

local function recover(tag, budget)
  for i = 1, budget or 3000 do
    if F.reportCrash(tag) then return false, "crash" end
    if F.ow() and i % 60 == 0 and free() then return true, "free after " .. i end
    if i % 24 < 2 then
      local useA = (i // 24) % 5 == 4 and not F.ow() and not inBag()
      joypad.set({ [useA and "A" or "B"] = true })
    else
      joypad.set({})
    end
    emu.frameadvance()
  end
  return false, string.format("cb2=%08X", F.cb2())
end

local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end

local function zeroParty()
  for off = 0, PARTY_SIZE * MON - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end

local function writeParty(list)
  zeroParty()
  for i, bytes in ipairs(list) do
    local a = slotAddr(i - 1)
    for off = 0, MON - 1 do F.w8(a + off, bytes[off + 1]) end
  end
  F.w8(S.gPartiesCount, #list)
end

local function readSlot(i)
  local a, t = slotAddr(i), {}
  for off = 0, MON - 1 do t[off + 1] = F.r8(a + off) end
  return t
end

local function digits(n) n = n - 1; return n // 100, (n // 10) % 10, n % 10 end
local function giveMon(species, level)
  local n0 = F.r8(S.gPartiesCount)
  F.dbg(); F.sel(3); F.sel(1); F.idle(20)
  F.spin(digits(species)); F.idle(20)
  F.spin(digits(level)); F.idle(60); F.bOut(4)
  return F.r8(S.gPartiesCount) == n0 + 1
end

local templates = {}
local function makeTemplate(name, species, level)
  zeroParty()
  if not giveMon(species, level) then F.L("  give " .. name .. " failed"); return false end
  local m = decode(slotAddr(0))
  F.L(string.format("  template %s: sp=%d lv=%d", name, m.species, m.level))
  if m.species ~= species or m.level ~= level or not m.checksumOk then return false end
  templates[name] = readSlot(0)
  return true
end

-- ---- evolution scene watching -------------------------------------------------------------------
local function evoTask()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (S.Task_EvolutionScene & ~1) then
      return a
    end
  end
  return nil
end

local function drive(tag, keysFn, stop, budget)
  local r = { scenes = 0, states = {}, crash = false, frames = 0 }
  local was = false
  for i = 1, budget or 6000 do
    if i % 4 == 0 and F.reportCrash(tag) then r.crash = true; r.frames = i; break end
    local now = F.r32(S.sEvoStructPtr) ~= 0
    if now and not was then r.scenes = r.scenes + 1 end
    was = now
    local t = evoTask()
    if t then r.states[F.r16(t + S.Task.data)] = true end
    if stop and stop(i, r) then r.frames = i; r.stopped = true; break end
    joypad.set(keysFn and keysFn(i, r) or {})
    emu.frameadvance()
  end
  joypad.set({})
  r.frames = r.frames > 0 and r.frames or (budget or 6000)
  local st = {}
  for k in pairs(r.states) do st[#st + 1] = k end
  table.sort(st)
  r.stateList = table.concat(st, ",")
  F.L(string.format("  %s: scenes=%d stopped=%s frames=%d states=[%s] cb2=%08X", tag, r.scenes,
    tostring(r.stopped == true), r.frames, r.stateList, F.cb2()))
  return r
end

local function waitBagRun(frames)
  for _ = 1, frames or 400 do
    if F.cb2() == (S.CB2_BagMenuRun & ~1) then return true end
    F.idle(2)
  end
  return false
end

local function openBagOnFirstItem()
  for attempt = 1, 3 do
    if F.ow() then
      F.w8(S.gBagPosition + 5, POCKET_ITEMS)
      F.w16(S.gBagPosition + 8 + POCKET_ITEMS * 2, 0)
      F.w16(S.gBagPosition + 18 + POCKET_ITEMS * 2, 0)
      F.press("Start", 2); F.idle(60)
      if F.selectStartIcon(USM_ICO_BAG) then
        F.press("A", 2)
        if waitBagRun() then return true end
      end
    end
    F.L("  bag open attempt " .. attempt .. " failed cb2=" .. string.format("%08X", F.cb2()))
    toField("bagopen")
  end
  return false
end

local function bagUseFirstItem(wantItem)
  toField("bagUse")
  if not openBagOnFirstItem() then return false, "bag never opened" end
  F.idle(30)
  F.press("A", 2); F.idle(40)     -- the item's action menu, USE first
  F.press("A", 2); F.idle(180)    -- USE: the party panel opens on slot 0
  if F.r16(S.gSpecialVar_ItemId) ~= wantItem then
    return false, string.format("armed item=%d want=%d", F.r16(S.gSpecialVar_ItemId), wantItem)
  end
  return true
end

-- Use the armed item on party slot `slot`. `mode` says what the use is expected to do:
--
--   "scene"  the evolution scene runs;
--   "use"    the item is consumed but nothing evolves (an Everstone holder levelling);
--   "refuse" the item is refused, so nothing is consumed and nothing evolves.
--
-- A multi-use item (the Rare Candy) re-opens the party panel after each use, so a blind A mash
-- spends the whole stack: a first draft levelled a Bulbasaur 15 -> 18 on one scenario, and a
-- single A press was eaten by the panel's fade-in and spent nothing. "use" therefore presses A
-- only until the Bag's count of that item drops, then switches to B.
local function useOnSlot(tag, slot, item, mode)
  local n0 = countItem(item)
  for _ = 1, slot do F.press("Down", 2); F.idle(20) end
  if mode == "scene" then
    F.press("A", 2)
    return drive(tag, function(i, rr)
      if rr.scenes >= 1 and F.r32(S.sEvoStructPtr) == 0 then
        return (i % 16 < 2) and { B = true } or {}
      end
      return (i % 12 < 2) and { A = true } or {}
    end, function(i, rr)
      return rr.scenes >= 1 and F.r32(S.sEvoStructPtr) == 0 and i > 300 and (inBag() or F.ow())
    end, 7000)
  elseif mode == "use" then
    return drive(tag, function(i)
      if countItem(item) == n0 then return (i % 16 < 2) and { A = true } or {} end
      return (i % 24 < 2) and { B = true } or {}
    end, function(i) return countItem(item) < n0 and i > 500 end, 3000)
  end
  -- "refuse": A a few times (a refusal can never spend the item), then back out.
  return drive(tag, function(i)
    if i < 500 then return (i % 24 < 2) and { A = true } or {} end
    return (i % 24 < 2) and { B = true } or {}
  end, function(i) return i > 900 end, 1000)
end

local function scenario(tag, body)
  if ONLY and not tag:find(ONLY, 1, true) then return end
  F.L(string.format("== %s ==", tag))
  instantText()
  body()
  local ok, how = recover(tag)
  if not ok then F.shot(tag:gsub("%W", "_") .. "_stuck") end
  F.check(tag .. ": control returns to a walkable field", ok, how)
  local pc, why = partyConsistent()
  F.check(tag .. ": the party is consistent afterwards", pc, why)
end

-- ---- main ---------------------------------------------------------------------------------------
F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  instantText()

  local made = true
  for _, t in ipairs({
    { "bulba15", SPECIES.BULBASAUR, 15 }, { "pika20", SPECIES.PIKACHU, 20 },
    { "machoke40", SPECIES.MACHOKE, 40 }, { "haunter40", SPECIES.HAUNTER, 40 },
    { "graveler40", SPECIES.GRAVELER, 40 }, { "kadabra40", SPECIES.KADABRA, 40 },
    { "golbat20", SPECIES.GOLBAT, 20 }, { "nincada19", SPECIES.NINCADA, 19 },
  }) do
    made = makeTemplate(t[1], t[2], t[3]) and made
  end
  zeroParty()
  F.check("the debug Give menu built every template at its level", made)
  if not made then F.finish(); return end

  -- 1. An Everstone refuses a level-up evolution, and the same Pokemon evolves without it.
  scenario("an Everstone refuses a level-up evolution", function()
    local tag = "an Everstone refuses a level-up evolution"
    writeParty({ templates.bulba15 })
    setHeldItem(0, ITEM_EVERSTONE)
    setPocket(POCKET_ITEMS, ITEM_RARE_CANDY, 3)
    F.check(tag .. ": the Bulbasaur holds the Everstone", decode(slotAddr(0)).heldItem == ITEM_EVERSTONE,
      describe(0))
    local ok, why = bagUseFirstItem(ITEM_RARE_CANDY)
    if not F.check(tag .. ": the Bag armed a candy", ok, why or "") then return end
    local r = useOnSlot("everlevel", 0, ITEM_RARE_CANDY, "use")
    local m = decode(slotAddr(0))
    F.check(tag .. ": no evolution scene ran", r.scenes == 0, "scenes=" .. r.scenes)
    F.check(tag .. ": it levelled to 16 and stayed a Bulbasaur", m.level == 16
      and m.species == SPECIES.BULBASAUR, describe(0))
    F.check(tag .. ": the Everstone is still held", m.heldItem == ITEM_EVERSTONE, describe(0))
    F.check(tag .. ": exactly one candy was spent", countItem(ITEM_RARE_CANDY) == 2,
      "candies=" .. countItem(ITEM_RARE_CANDY))
    -- Control: take the stone off and the next candy must evolve it.
    toField(tag)
    setHeldItem(0, 0)
    local ok2, why2 = bagUseFirstItem(ITEM_RARE_CANDY)
    if not F.check(tag .. ": the Bag armed the control candy", ok2, why2 or "") then return end
    local r2 = useOnSlot("everlevel_ctl", 0, ITEM_RARE_CANDY, "scene")
    F.check(tag .. ": without the Everstone the same candy evolves it",
      r2.scenes == 1 and speciesAt(0) == SPECIES.IVYSAUR, describe(0) .. " scenes=" .. r2.scenes)
  end)

  -- 2. An Everstone refuses an evolution stone, and the stone is not spent on the refusal.
  scenario("an Everstone refuses an evolution stone", function()
    local tag = "an Everstone refuses an evolution stone"
    writeParty({ templates.pika20 })
    setHeldItem(0, ITEM_EVERSTONE)
    setPocket(POCKET_ITEMS, ITEM_THUNDER_STONE, 2)
    local ok, why = bagUseFirstItem(ITEM_THUNDER_STONE)
    if not F.check(tag .. ": the Bag armed the stone", ok, why or "") then return end
    F.shot("everstone_party_select")
    local r = useOnSlot("everstone", 0, ITEM_THUNDER_STONE, "refuse")
    F.check(tag .. ": no evolution scene ran", r.scenes == 0, "scenes=" .. r.scenes)
    F.check(tag .. ": the Pikachu did not change", speciesAt(0) == SPECIES.PIKACHU, describe(0))
    F.check(tag .. ": no stone was spent on the refusal", countItem(ITEM_THUNDER_STONE) == 2,
      "stones=" .. countItem(ITEM_THUNDER_STONE))
    F.shot("everstone_refusal")
    toField(tag)
    setHeldItem(0, 0)
    local ok2, why2 = bagUseFirstItem(ITEM_THUNDER_STONE)
    if not F.check(tag .. ": the Bag armed the control stone", ok2, why2 or "") then return end
    local r2 = useOnSlot("everstone_ctl", 0, ITEM_THUNDER_STONE, "scene")
    F.check(tag .. ": without the Everstone the same stone evolves it",
      r2.scenes == 1 and speciesAt(0) == SPECIES.RAICHU, describe(0) .. " scenes=" .. r2.scenes)
  end)

  -- 3. The Linking Cord stands in for a link trade on all three Kanto trade lines.
  scenario("the Linking Cord runs the trade evolutions", function()
    local tag = "the Linking Cord runs the trade evolutions"
    writeParty({ templates.machoke40, templates.haunter40, templates.graveler40, templates.pika20 })
    setPocket(POCKET_ITEMS, ITEM_LINKING_CORD, 5)
    for _, row in ipairs({ { 0, SPECIES.MACHAMP, "machamp" }, { 1, SPECIES.GENGAR, "gengar" },
                           { 2, SPECIES.GOLEM, "golem" } }) do
      local ok, why = bagUseFirstItem(ITEM_LINKING_CORD)
      if not F.check(tag .. ": the Bag armed a Linking Cord for " .. row[3], ok, why or "") then return end
      local r = useOnSlot("cord_" .. row[3], row[1], ITEM_LINKING_CORD, "scene")
      F.check(tag .. ": slot " .. row[1] .. " became " .. row[3],
        r.scenes == 1 and speciesAt(row[1]) == row[2], describe(row[1]) .. " scenes=" .. r.scenes)
    end
    F.check(tag .. ": three cords were spent", countItem(ITEM_LINKING_CORD) == 2,
      "cords=" .. countItem(ITEM_LINKING_CORD))
    -- A species the cord does not evolve is refused and costs nothing.
    local ok, why = bagUseFirstItem(ITEM_LINKING_CORD)
    if not F.check(tag .. ": the Bag armed a cord for the Pikachu", ok, why or "") then return end
    local r = useOnSlot("cord_refuse", 3, ITEM_LINKING_CORD, "refuse")
    F.check(tag .. ": the Pikachu refuses the cord", r.scenes == 0 and speciesAt(3) == SPECIES.PIKACHU,
      describe(3) .. " scenes=" .. r.scenes)
    F.check(tag .. ": the refused cord was not spent", countItem(ITEM_LINKING_CORD) == 2,
      "cords=" .. countItem(ITEM_LINKING_CORD))
    dumpParty(tag)
  end)

  -- 4. Kadabra ignores an Everstone (P_KADABRA_EVERSTONE = GEN_LATEST).
  scenario("Kadabra evolves through an Everstone", function()
    local tag = "Kadabra evolves through an Everstone"
    writeParty({ templates.kadabra40 })
    setHeldItem(0, ITEM_EVERSTONE)
    setPocket(POCKET_ITEMS, ITEM_LINKING_CORD, 2)
    local ok, why = bagUseFirstItem(ITEM_LINKING_CORD)
    if not F.check(tag .. ": the Bag armed the cord", ok, why or "") then return end
    local r = useOnSlot("kadabra", 0, ITEM_LINKING_CORD, "scene")
    F.check(tag .. ": Kadabra became Alakazam despite the Everstone",
      r.scenes == 1 and speciesAt(0) == SPECIES.ALAKAZAM, describe(0) .. " scenes=" .. r.scenes)
    F.check(tag .. ": the Everstone is still held", decode(slotAddr(0)).heldItem == ITEM_EVERSTONE,
      describe(0))
  end)

  -- 5. A friendship evolution waits for the friendship.
  scenario("a friendship evolution waits for the friendship", function()
    local tag = "a friendship evolution waits for the friendship"
    writeParty({ templates.golbat20 })
    setFriendship(0, FRIENDSHIP_LOW)
    setPocket(POCKET_ITEMS, ITEM_RARE_CANDY, 4)
    F.check(tag .. ": the Golbat starts unfriendly", decode(slotAddr(0)).friendship == FRIENDSHIP_LOW,
      describe(0))
    local ok, why = bagUseFirstItem(ITEM_RARE_CANDY)
    if not F.check(tag .. ": the Bag armed a candy", ok, why or "") then return end
    local r = useOnSlot("golbat_low", 0, ITEM_RARE_CANDY, "use")
    local m = decode(slotAddr(0))
    F.check(tag .. ": an unfriendly Golbat does not become Crobat",
      r.scenes == 0 and m.species == SPECIES.GOLBAT, describe(0) .. " scenes=" .. r.scenes)
    F.check(tag .. ": it still levelled to 21", m.level == 21, describe(0))
    F.check(tag .. ": exactly one candy was spent", countItem(ITEM_RARE_CANDY) == 3,
      "candies=" .. countItem(ITEM_RARE_CANDY))
    F.check(tag .. ": the level stayed under the Golbat level row (32)", m.level < 32, describe(0))
    toField(tag)
    setFriendship(0, FRIENDSHIP_HIGH)
    local ok2, why2 = bagUseFirstItem(ITEM_RARE_CANDY)
    if not F.check(tag .. ": the Bag armed the second candy", ok2, why2 or "") then return end
    local r2 = useOnSlot("golbat_high", 0, ITEM_RARE_CANDY, "scene")
    F.check(tag .. ": a friendly Golbat becomes Crobat on the next level",
      r2.scenes == 1 and speciesAt(0) == SPECIES.CROBAT, describe(0) .. " scenes=" .. r2.scenes)
  end)

  -- 6. Nincada holding an item: the item follows Ninjask, Shedinja arrives empty-handed.
  scenario("Nincada holding an item makes a Shedinja", function()
    local tag = "Nincada holding an item makes a Shedinja"
    writeParty({ templates.nincada19 })
    setHeldItem(0, ITEM_POTION)
    setPocket(POCKET_ITEMS, ITEM_RARE_CANDY, 2)
    setPocket(POCKET_BALLS, ITEM_POKE_BALL, 3)
    local potions0 = countItem(ITEM_POTION)
    F.check(tag .. ": the Nincada holds a Potion and the Bag holds none", potions0 == 0
      and decode(slotAddr(0)).heldItem == ITEM_POTION, describe(0) .. " bagPotions=" .. potions0)
    local ok, why = bagUseFirstItem(ITEM_RARE_CANDY)
    if not F.check(tag .. ": the Bag armed a candy", ok, why or "") then return end
    local r = useOnSlot("shedinja", 0, ITEM_RARE_CANDY, "scene")
    F.check(tag .. ": the evolution scene ran", r.scenes == 1, "scenes=" .. r.scenes)
    dumpParty(tag)
    local ninjask, shed = decode(slotAddr(0)), nil
    if not blank(slotAddr(1)) then shed = decode(slotAddr(1)) end
    F.check(tag .. ": the Nincada became a Ninjask", ninjask.species == SPECIES.NINJASK, describe(0))
    F.check(tag .. ": the Ninjask kept the Potion", ninjask.heldItem == ITEM_POTION, describe(0))
    F.check(tag .. ": a Shedinja joined the party", shed ~= nil and shed.species == SPECIES.SHEDINJA,
      describe(1))
    if shed then
      F.check(tag .. ": the Shedinja holds nothing", shed.heldItem == 0, describe(1))
      F.check(tag .. ": the Shedinja is not a bad egg and decodes", shed.checksumOk and not shed.badEgg,
        describe(1))
    end
    F.check(tag .. ": no copy of the Potion reached the Bag", countItem(ITEM_POTION) == 0,
      "bagPotions=" .. countItem(ITEM_POTION))
    F.check(tag .. ": exactly one Poke Ball was spent", countItem(ITEM_POKE_BALL) == 2,
      "balls=" .. countItem(ITEM_POKE_BALL))
    F.check(tag .. ": the party counts two members", F.r8(S.gPartiesCount) == 2,
      "count=" .. F.r8(S.gPartiesCount))
  end)

  F.finish()
end)
