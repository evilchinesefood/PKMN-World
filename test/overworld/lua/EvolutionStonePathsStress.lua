-- Evolution-stone and retry paths the mash suite never drives, with real Bag input.
--
-- EvolutionMashStress covers the scene itself. This suite covers the ways a player REACHES it
-- from the Bag and what the party looks like afterwards:
--
--   1. a stone used on a FAINTED party member (allowed; it must stay fainted at 0 HP and get the
--      evolved form's max HP, not be revived by CalculateMonStats);
--   2. a stone used on a species it does not evolve (refused, nothing spent, the Bag still works);
--   3. the LAST stone of its kind (the Bag must come back on the pocket, not on a ghost row, and
--      the item must be gone);
--   4. nicknames across an evolution (a default name follows the species, a real nickname does not);
--   5. the Pokedex after a stone evolution (the evolved form SEEN and CAUGHT, the pre-evolution's
--      own flags untouched) in each of the three campaign regions and in the World Transit hub;
--   6. an evolution cancelled with B and then retried on the NEXT level (the cancel must not be
--      sticky, and the candy that cancelled must still have been spent).
--
-- Setup is the debug Give menu plus raw party bytes for the preconditions (HP, nickname,
-- friendship). Every evolution is triggered by real input: Start -> BAG -> the item -> USE -> the
-- party slot -> A.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/EvolutionStonePathsStress.lua <rom>
-- PW_EVOSTONE_ONLY=<text> runs only the scenarios whose tag contains <text>.

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "EvolutionStonePathsStress")

local HUB_GROUP = 100
local ONLY = os.getenv("PW_EVOSTONE_ONLY")
local PARTY_SIZE = 6
local MON = S.Pokemon.size
local USM_ICO_PARTY, USM_ICO_BAG = 1, 2
local POCKET_ITEMS = 0

local SPECIES = { BULBASAUR = 1, IVYSAUR = 2, PIKACHU = 25, RAICHU = 26 }
local NATDEX = { BULBASAUR = 1, IVYSAUR = 2, PIKACHU = 25, RAICHU = 26 }
local ITEM_RARE_CANDY, ITEM_THUNDER_STONE = 102, 213

local REGION_KANTO, REGION_JOHTO, REGION_HOENN = 1, 2, 3

-- ---- party decode (EvolutionMashStress.lua) -----------------------------------------------------
local function slotAddr(i) return S.gParties + i * MON end

local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end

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
    egg = ((w[s3 + 1] >> 30) & 1) == 1,
    badEgg = (flags & 1) ~= 0,
    hasSpecies = (flags & 2) ~= 0,
    checksumOk = (sum & 0xFFFF) == F.r16(a + 28),
    level = F.r8(a + S.Pokemon.level),
    hp = F.r16(a + S.Pokemon.hp), maxHP = F.r16(a + S.Pokemon.maxHP),
    words = w, o = o,
  }
end

local function blank(a)
  for off = 0, MON - 4, 4 do if F.r32(a + off) ~= 0 then return false end end
  return true
end

local function describe(i)
  local a = slotAddr(i)
  if blank(a) then return string.format("[%d] empty", i) end
  local m = decode(a)
  return string.format("[%d] sp=%d lv=%d hp=%d/%d egg=%s name=%s sum=%s", i, m.species, m.level,
    m.hp, m.maxHP, tostring(m.egg), nameOf and nameOf(i) or "?", m.checksumOk and "ok" or "BAD")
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

-- Nickname is plaintext in BoxPokemon (+8, 10 bytes) and outside the checksummed substructs.
-- charmap.txt: 'A'..'Z' are 0xBB.., 'a'..'z' are 0xD5.., and species names are mixed case.
local CHARMAP, UNCHAR = {}, {}
for k = 0, 25 do
  local up, lo = string.char(65 + k), string.char(97 + k)
  CHARMAP[up], CHARMAP[lo] = 0xBB + k, 0xD5 + k
  UNCHAR[0xBB + k], UNCHAR[0xD5 + k] = up, lo
end
local EOS = 0xFF
local function setNickname(i, text)
  local a = slotAddr(i) + 8
  for k = 0, 9 do
    local c = text:sub(k + 1, k + 1)
    F.w8(a + k, c ~= "" and (CHARMAP[c] or EOS) or EOS)
  end
end
local function nicknameOf(i)
  local a = slotAddr(i) + 8
  local out = {}
  for k = 0, 9 do
    local b = F.r8(a + k)
    if b == EOS then break end
    out[#out + 1] = UNCHAR[b] or string.format("<%02X>", b)
  end
  return table.concat(out)
end
nameOf = nicknameOf

-- ---- Pokedex flags ------------------------------------------------------------------------------
-- dexSeen / dexCaught are plain bitfields in SaveBlock1, indexed by national dex number - 1.
local function dexBit(bank, natNum)
  local base = F.sb1() + (bank == "seen" and S.SaveBlock1.dexSeen or S.SaveBlock1.dexCaught)
  local idx = natNum - 1
  return (F.r8(base + (idx // 8)) >> (idx % 8)) & 1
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
local function pocketRows(p)
  local ptr, cap, n = pocketPtr(p), F.pocketCap(p), 0
  for s = 0, cap - 1 do if F.r16(ptr + s * 4) ~= 0 then n = n + 1 end end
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
  F.L(string.format("  template %s: sp=%d lv=%d hp=%d/%d", name, m.species, m.level, m.hp, m.maxHP))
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

local EVO_SET_MON_EVOLVED, EVO_CANCEL = 14, 17

-- Drive frames until `stop(i, r)` says so, counting sEvoStructPtr lifetimes as scenes.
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

-- Back out of whatever screen is up until the field is walkable again. Every Bag scenario ends
-- inside the Bag, and Start pressed there opens nothing.
local function toField(tag)
  for t = 1, 12 do
    if F.ow() and free() then return true end
    for _ = 1, 4 do F.press("B", 2); F.idle(30) end
  end
  F.L("  toField " .. tostring(tag) .. " failed cb2=" .. string.format("%08X", F.cb2()))
  return false
end

-- Open the Bag on the Items pocket, cursor on the first row.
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

-- Bag -> first item -> USE -> party select (returns true once the item-use callback is armed).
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

local function speciesAt(i)
  local a = slotAddr(i)
  if blank(a) then return 0 end
  return decode(a).species
end

-- ---- save / soft reset (SaveResetStress.lua's drive) --------------------------------------------
local SAVE_SENTINEL = 0xFFFF
local USM_ICO_SAVE = 7
local function saveGame()
  F.w16(S.gSaveAttemptStatus, SAVE_SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return false end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SAVE_SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return false
end

local function softReset()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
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
    { "pika20", SPECIES.PIKACHU, 20 }, { "bulba16", SPECIES.BULBASAUR, 16 },
    { "bulba15", SPECIES.BULBASAUR, 15 },
  }) do
    made = makeTemplate(t[1], t[2], t[3]) and made
  end
  zeroParty()
  F.check("the debug Give menu built every template at its level", made)
  if not made then F.finish(); return end

  -- 1. A stone used on a fainted party member.
  scenario("stone on a fainted Pokemon", function()
    local tag = "stone on a fainted Pokemon"
    writeParty({ templates.pika20 })
    F.w16(slotAddr(0) + S.Pokemon.hp, 0)
    setPocket(POCKET_ITEMS, ITEM_THUNDER_STONE, 2)
    local before = decode(slotAddr(0))
    F.check(tag .. ": the Pikachu is fainted before the stone", before.hp == 0 and before.species == SPECIES.PIKACHU,
      describe(0))
    local ok, why = bagUseFirstItem(ITEM_THUNDER_STONE)
    if not F.check(tag .. ": the Bag armed the stone", ok, why or "") then return end
    F.shot("fainted_party_select")
    F.press("A", 2)
    local r = drive("faintedstone", function(i) return (i % 12 < 2) and { A = true } or {} end,
      function(_, rr) return rr.scenes >= 1 and F.r32(S.sEvoStructPtr) == 0 and inBag() end, 6000)
    F.check(tag .. ": the evolution scene ran", r.scenes == 1, "scenes=" .. r.scenes)
    F.check(tag .. ": no crash screen", not r.crash)
    local after = decode(slotAddr(0))
    F.check(tag .. ": the fainted Pikachu became a Raichu", after.species == SPECIES.RAICHU, describe(0))
    F.check(tag .. ": it is still fainted at 0 HP", after.hp == 0, describe(0))
    F.check(tag .. ": its max HP was recalculated for the evolved form", after.maxHP > before.maxHP,
      string.format("maxHP %d -> %d", before.maxHP, after.maxHP))
    F.check(tag .. ": exactly one stone was spent", countItem(ITEM_THUNDER_STONE) == 1,
      "stones=" .. countItem(ITEM_THUNDER_STONE))
    F.shot("fainted_after")
    for _ = 1, 8 do F.press("B", 2); F.idle(30) end
  end)

  -- 2. A stone used on a species it does not evolve.
  scenario("stone on the wrong species", function()
    local tag = "stone on the wrong species"
    writeParty({ templates.bulba16 })
    setPocket(POCKET_ITEMS, ITEM_THUNDER_STONE, 2)
    local ok, why = bagUseFirstItem(ITEM_THUNDER_STONE)
    if not F.check(tag .. ": the Bag armed the stone", ok, why or "") then return end
    F.shot("wrongspecies_party_select")
    F.press("A", 2)
    local r = drive("wrongstone", function(i) return (i % 24 < 2) and { A = true } or {} end,
      function(i) return i > 900 end, 1200)
    F.check(tag .. ": no evolution scene ran", r.scenes == 0, "scenes=" .. r.scenes)
    F.check(tag .. ": no crash screen", not r.crash)
    F.check(tag .. ": the Bulbasaur did not change", speciesAt(0) == SPECIES.BULBASAUR, describe(0))
    F.check(tag .. ": no stone was spent", countItem(ITEM_THUNDER_STONE) == 2,
      "stones=" .. countItem(ITEM_THUNDER_STONE))
    F.shot("wrongspecies_refusal")
    for _ = 1, 10 do F.press("B", 2); F.idle(30) end
  end)

  -- 3. The last stone of its kind.
  scenario("the last evolution stone", function()
    local tag = "the last evolution stone"
    writeParty({ templates.pika20 })
    setPocket(POCKET_ITEMS, ITEM_THUNDER_STONE, 1)
    F.check(tag .. ": the Items pocket holds exactly one row", pocketRows(POCKET_ITEMS) == 1,
      "rows=" .. pocketRows(POCKET_ITEMS))
    local ok, why = bagUseFirstItem(ITEM_THUNDER_STONE)
    if not F.check(tag .. ": the Bag armed the stone", ok, why or "") then return end
    F.press("A", 2)
    local r = drive("laststone", function(i) return (i % 12 < 2) and { A = true } or {} end,
      function(_, rr) return rr.scenes >= 1 and F.r32(S.sEvoStructPtr) == 0 and inBag() end, 6000)
    F.check(tag .. ": the evolution scene ran", r.scenes == 1, "scenes=" .. r.scenes)
    F.check(tag .. ": the Pikachu became a Raichu", speciesAt(0) == SPECIES.RAICHU, describe(0))
    F.check(tag .. ": the stone is gone", countItem(ITEM_THUNDER_STONE) == 0,
      "stones=" .. countItem(ITEM_THUNDER_STONE))
    F.check(tag .. ": the Items pocket has no leftover row", pocketRows(POCKET_ITEMS) == 0,
      "rows=" .. pocketRows(POCKET_ITEMS))
    F.idle(120)
    F.shot("laststone_bag_after")
    F.check(tag .. ": the Bag came back rather than the party panel", inBag(),
      string.format("cb2=%08X", F.cb2()))
    -- Control: the same empty Items pocket reached the ordinary way. The two screens must agree,
    -- so a pocket emptied by the item's own use cannot draw differently from one simply empty.
    toField(tag)
    setPocket(POCKET_ITEMS, 0, 0)
    if openBagOnFirstItem() then
      F.idle(120)
      F.shot("laststone_bag_control_empty")
    else
      F.check(tag .. ": the control Bag opened", false)
    end
    toField(tag)
  end)

  -- 4. Nicknames across an evolution.
  scenario("nicknames across a stone evolution", function()
    local tag = "nicknames across a stone evolution"
    writeParty({ templates.pika20, templates.pika20 })
    setNickname(0, "ZAPPY")
    setPocket(POCKET_ITEMS, ITEM_THUNDER_STONE, 2)
    F.check(tag .. ": slot 0 is nicknamed and slot 1 is not", nicknameOf(0) == "ZAPPY"
      and nicknameOf(1) == "Pikachu", string.format("[0]=%s [1]=%s", nicknameOf(0), nicknameOf(1)))
    local ok, why = bagUseFirstItem(ITEM_THUNDER_STONE)
    if not F.check(tag .. ": the Bag armed the stone", ok, why or "") then return end
    F.press("A", 2)   -- slot 0, the nicknamed one
    local r = drive("nickevo", function(i) return (i % 12 < 2) and { A = true } or {} end,
      function(_, rr) return rr.scenes >= 1 and F.r32(S.sEvoStructPtr) == 0 and inBag() end, 6000)
    F.check(tag .. ": the nicknamed Pikachu evolved", r.scenes == 1 and speciesAt(0) == SPECIES.RAICHU,
      describe(0))
    F.check(tag .. ": the nickname survived the evolution", nicknameOf(0) == "ZAPPY",
      "name=" .. nicknameOf(0))
    -- Now the default-named one.
    local ok2, why2 = bagUseFirstItem(ITEM_THUNDER_STONE)
    if not F.check(tag .. ": the Bag armed the second stone", ok2, why2 or "") then return end
    F.press("Down", 2); F.idle(20)
    F.press("A", 2)
    local r2 = drive("nickevo2", function(i) return (i % 12 < 2) and { A = true } or {} end,
      function(_, rr) return rr.scenes >= 1 and F.r32(S.sEvoStructPtr) == 0 and inBag() end, 6000)
    F.check(tag .. ": the default-named Pikachu evolved", r2.scenes == 1 and speciesAt(1) == SPECIES.RAICHU,
      describe(1))
    F.check(tag .. ": the default name followed the species", nicknameOf(1) == "Raichu",
      "name=" .. nicknameOf(1))
    for _ = 1, 10 do F.press("B", 2); F.idle(30) end
  end)

  -- 5. Pokedex registration after a stone evolution, in every campaign region and in the hub.
  for _, place in ipairs({
    -- The World Transit hub reads as Hoenn underfoot whatever campaign is active (stress pass 15),
    -- so a Johto player evolving there is the case the region split can get wrong.
    { "the hub on a Johto campaign", REGION_JOHTO, nil },
    { "Kanto", REGION_KANTO, { 0, 3, 7, 0, 0, 0, 0, 0, 0, 37, 0 } },     -- Pallet Town
  }) do
    scenario("Pokedex after a stone evolution in " .. place[1], function()
      local tag = "Pokedex after a stone evolution in " .. place[1]
      local w = place[3]
      if w then
        if not F.warpTo(w[1], w[2], w[3], w[4], w[5], w[6], w[7], w[8], w[9], w[10], w[11], place[1]) then
          F.check(tag .. ": warped to " .. place[1], false); return
        end
      elseif F.grp() ~= HUB_GROUP then
        if not F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, HUB_GROUP, 0, "hub") then
          F.check(tag .. ": warped to the hub", false); return
        end
      end
      -- The campaign region the Pokedex readout counts (SaveBlock2.currentRegion, mirrored in
      -- gCurrentRegion). Debug setup only: the evolution itself is real Bag input.
      F.w8(F.sb2() + S.SaveBlock2.currentRegion, place[2])
      if S.gCurrentRegion then F.w8(S.gCurrentRegion, place[2]) end
      writeParty({ templates.pika20 })
      setPocket(POCKET_ITEMS, ITEM_THUNDER_STONE, 2)
      local seenPika0, caughtPika0 = dexBit("seen", NATDEX.PIKACHU), dexBit("caught", NATDEX.PIKACHU)
      local ok, why = bagUseFirstItem(ITEM_THUNDER_STONE)
      if not F.check(tag .. ": the Bag armed the stone", ok, why or "") then return end
      F.press("A", 2)
      local r = drive("dexevo", function(i) return (i % 12 < 2) and { A = true } or {} end,
        function(_, rr) return rr.scenes >= 1 and F.r32(S.sEvoStructPtr) == 0 and inBag() end, 6000)
      F.check(tag .. ": the evolution scene ran", r.scenes == 1 and speciesAt(0) == SPECIES.RAICHU,
        describe(0))
      F.check(tag .. ": Raichu is SEEN in the national dex", dexBit("seen", NATDEX.RAICHU) == 1)
      F.check(tag .. ": Raichu is CAUGHT in the national dex", dexBit("caught", NATDEX.RAICHU) == 1)
      F.check(tag .. ": Pikachu's own dex flags were not disturbed",
        dexBit("seen", NATDEX.PIKACHU) == seenPika0 and dexBit("caught", NATDEX.PIKACHU) == caughtPika0,
        string.format("seen %d->%d caught %d->%d", seenPika0, dexBit("seen", NATDEX.PIKACHU),
          caughtPika0, dexBit("caught", NATDEX.PIKACHU)))
      for _ = 1, 10 do F.press("B", 2); F.idle(30) end
    end)
  end

  -- 6. Cancel an evolution with B, then level again: it must come back.
  scenario("a cancelled evolution comes back next level", function()
    local tag = "a cancelled evolution comes back next level"
    if F.grp() ~= HUB_GROUP then F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, HUB_GROUP, 0, "hub") end
    writeParty({ templates.bulba15 })
    setPocket(POCKET_ITEMS, ITEM_RARE_CANDY, 3)
    local ok, why = bagUseFirstItem(ITEM_RARE_CANDY)
    if not F.check(tag .. ": the Bag armed the first candy", ok, why or "") then return end
    F.press("A", 2)
    -- A until the scene opens, then B ALONE: Task_EvolutionScene cancels on exactly B_BUTTON.
    local r = drive("cancel", function(i, rr)
      if rr.scenes == 0 then return (i % 12 < 2) and { A = true } or {} end
      return (i % 2 == 0) and { B = true } or {}
    end, function(i, rr) return rr.scenes >= 1 and F.r32(S.sEvoStructPtr) == 0 and i > 400 end, 9000)
    F.check(tag .. ": the first candy opened an evolution scene", r.scenes >= 1, "scenes=" .. r.scenes)
    F.check(tag .. ": the scene took the CANCEL branch", r.states[EVO_CANCEL] == true,
      "states=" .. r.stateList)
    local mid = decode(slotAddr(0))
    F.check(tag .. ": the Bulbasaur stayed a Bulbasaur at level 16", mid.species == SPECIES.BULBASAUR
      and mid.level == 16, describe(0))
    F.check(tag .. ": the cancelled candy was still spent", countItem(ITEM_RARE_CANDY) == 2,
      "candies=" .. countItem(ITEM_RARE_CANDY))
    -- Back out to the field and use a second candy, this time letting it through.
    for _ = 1, 10 do F.press("B", 2); F.idle(30) end
    recover(tag .. " midway")
    local ok2, why2 = bagUseFirstItem(ITEM_RARE_CANDY)
    if not F.check(tag .. ": the Bag armed the second candy", ok2, why2 or "") then return end
    F.press("A", 2)
    local r2 = drive("retry", function(i) return (i % 12 < 2) and { A = true } or {} end,
      function(i, rr) return rr.scenes >= 1 and F.r32(S.sEvoStructPtr) == 0 and i > 400 end, 7000)
    F.check(tag .. ": the next level-up offered the evolution again", r2.scenes >= 1,
      "scenes=" .. r2.scenes)
    local fin = decode(slotAddr(0))
    F.check(tag .. ": the retried evolution went through", fin.species == SPECIES.IVYSAUR, describe(0))
    F.check(tag .. ": it is level 17 after two candies", fin.level == 17, describe(0))
    F.shot("cancel_retry_after")
    for _ = 1, 10 do F.press("B", 2); F.idle(30) end
  end)

  -- 7. What the player sees afterwards: the Bag's party panel rebuilt under the evolved form,
  -- the party screen's icon and name, and the summary page. The Bag is the only route to an
  -- evolution item here (the party menu's own ITEM row is GIVE / TAKE, not USE), so this is the
  -- screen set an evolution hands back.
  scenario("the party screen and summary after an evolution", function()
    local tag = "the party screen and summary after an evolution"
    if F.grp() ~= HUB_GROUP then F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, HUB_GROUP, 0, "hub") end
    writeParty({ templates.pika20, templates.bulba16 })
    setNickname(0, "ZAPPY")
    setPocket(POCKET_ITEMS, ITEM_THUNDER_STONE, 3)
    local ok, why = bagUseFirstItem(ITEM_THUNDER_STONE)
    if not F.check(tag .. ": the Bag armed the stone", ok, why or "") then return end
    F.press("A", 2)
    local r = drive("panelevo", function(i) return (i % 12 < 2) and { A = true } or {} end,
      function(_, rr) return rr.scenes >= 1 and F.r32(S.sEvoStructPtr) == 0 and inBag() end, 7000)
    F.check(tag .. ": the nicknamed Pikachu became a Raichu",
      r.scenes == 1 and speciesAt(0) == SPECIES.RAICHU, describe(0))
    -- Stones are left in the Bag, so the use re-enters on the party panel: it must be drawn for
    -- the party as it is NOW, with the evolved form in slot 0.
    F.idle(240)
    F.shot("party_panel_after_evo")
    F.check(tag .. ": the Bag flow came back", inBag() or not F.ow(),
      string.format("cb2=%08X", F.cb2()))
    toField(tag)
    -- The ordinary party screen.
    F.press("Start", 2); F.idle(60)
    if not F.check(tag .. ": the party screen opened", F.selectStartIcon(USM_ICO_PARTY)) then return end
    F.press("A", 2); F.idle(240)
    local partyCb = F.cb2()
    F.shot("party_screen_after_evo")
    -- MENU_SUMMARY is row 0 of the field action list (SetPartyMonFieldSelectionActions).
    F.press("A", 2); F.idle(120)
    F.shot("party_action_menu_after_evo")
    F.press("A", 2); F.idle(300)
    F.shot("summary_after_evo")
    F.check(tag .. ": the summary screen took over from the party screen", F.cb2() ~= partyCb,
      string.format("party=%08X now=%08X", partyCb, F.cb2()))
    F.check(tag .. ": the evolved slot still carries its nickname", nicknameOf(0) == "ZAPPY",
      "name=" .. nicknameOf(0))
    toField(tag)
  end)

  -- 8. Soft reset in the middle of a BAG-started evolution, then Continue. The Bag path takes the
  -- stone out of the pocket BEFORE the scene opens and keeps its own heap state alive across it
  -- (sBagItemUseState), so a reset here has more to roll back than the battle-started reset
  -- EvolutionMashStress covers. Nothing was saved after the save, so Continue must give back the
  -- saved party AND the saved stone. Runs last: it reboots the game.
  scenario("soft reset inside a Bag evolution", function()
    local tag = "soft reset inside a Bag evolution"
    if F.grp() ~= HUB_GROUP then F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, HUB_GROUP, 0, "hub") end
    writeParty({ templates.pika20, templates.bulba16 })
    setNickname(0, "ZAPPY")
    setPocket(POCKET_ITEMS, ITEM_THUNDER_STONE, 2)
    local saved = { readSlot(0), readSlot(1) }
    local savedGroup = F.grp()
    F.check(tag .. ": the game saved", saveGame())
    local ok, why = bagUseFirstItem(ITEM_THUNDER_STONE)
    if not F.check(tag .. ": the Bag armed the stone", ok, why or "") then return end
    F.press("A", 2)
    -- Reset once the scene task has reached the sprite cycle (tState 8), as the battle-started
    -- reset scenario does.
    local r = drive("bagreset", function(i) return (i % 12 < 2) and { A = true } or {} end,
      function(_, rr)
        local t = evoTask()
        if rr.scenes >= 1 and t and F.r16(t + S.Task.data) == 8 then softReset(); return true end
        return false
      end, 7000)
    F.check(tag .. ": the reset landed inside the scene", r.stopped == true and r.scenes == 1,
      "scenes=" .. r.scenes)
    F.idle(60)
    local booted = F.boot(savedGroup)
    F.check(tag .. ": Continue reloads the saved game", booted)
    if not booted then return end
    instantText()
    local n = F.r8(S.gPartiesCount)
    local same = n == 2
    for i = 0, 1 do
      local now = readSlot(i)
      for off = 1, 80 do if now[off] ~= saved[i + 1][off] then same = false end end
    end
    F.check(tag .. ": the saved party loaded byte for byte", same, "count=" .. n .. " " .. describe(0))
    F.check(tag .. ": the Pikachu is unevolved and still nicknamed",
      speciesAt(0) == SPECIES.PIKACHU and nicknameOf(0) == "ZAPPY", describe(0))
    F.check(tag .. ": both stones came back", countItem(ITEM_THUNDER_STONE) == 2,
      "stones=" .. countItem(ITEM_THUNDER_STONE))
    F.check(tag .. ": no evolution scene is left behind", F.r32(S.sEvoStructPtr) == 0 and F.ow(),
      string.format("evo=%08X cb2=%08X", F.r32(S.sEvoStructPtr), F.cb2()))
    F.shot("bag_reset_after_continue")
  end)

  F.finish()
end)
