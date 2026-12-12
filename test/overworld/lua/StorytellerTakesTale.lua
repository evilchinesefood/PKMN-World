-- The Mauville storyteller takes the player's tale once a game stat he tells of has reached its
-- story's minimum, and the Trainer Card's back is read beside him.
--
-- StorytellerInitializeRandomStat (src/mauville_old_man.c) walks the stories in a random order to
-- find one of the player's stats worth a tale. pokeemerald (ScrambleStatList) and pokemonHnS fill
-- the order with 0..n-1 before swapping; this tree calls Shuffle on the array without filling it,
-- so it walked stack bytes, read past sStorytellerStories, and told a player with a qualifying stat
-- "Hmm... I'm not satisfied...".
-- A tale's count was also printed without a comma from 1,000.
-- The Trainer Card's POKeMON EVOLVED row counted owned species that are an evolution
-- (GetEvolvedCaughtCount), so two Caterpies evolved read 1 on the card and 2 from the storyteller.
-- The owner chose B in #1321: the card prints the evolutions done, GAME_STAT_EVOLVED_POKEMON.
--
-- Played: the player's trainer ID is set to end in 6 and SetMauvilleOldMan run (the old man is the
-- storyteller for IDs ending in 6 or 7), FLAG_SYS_POKEDEX_GET set, and two level-6 Caterpies given
-- in turn through the debug Give menu. Each is fed one Rare Candy from the Bag with real input and
-- evolves into Metapod, so GAME_STAT_EVOLVED_POKEMON is 2 and no other storyteller stat has moved.
-- The Trainer Card is opened from the Start menu and flipped: its back's POKeMON EVOLVED row must
-- read 2, right-aligned and drawn in the ROM's font (glyphtext.lua), as the storyteller counts.
-- Then the storyteller in Mauville's Pokemon Center is talked to twice with YES at every question
-- and A on his tale list: the first talk must record
-- the player's tale ("Evolved POKeMON / 2 time(s)?!"), the second must tell it ("made 2 POKeMON
-- evolve"). Then the stat is set to 1234 in RAM, as after a long game: the third talk must update
-- the tale with a comma ("Evolved POKeMON / 1,234 time(s)?!") and the fourth tell it ("made 1,234
-- POKeMON evolve"), the #1267 rule for numbers outside battle lines, TV lines and Mom's digit picker;
-- the storyteller printed them with ConvertIntToDecimalStringN. The card must then read 1,234 too,
-- and at the stat's cap (IncrementGameStat stops at 0xFFFFFF) 16,777,215, whole and clear of its
-- label. Setup (flags, trainer ID, the old man, gifts, stats, warps) is by script, RAM or debug
-- menu; every Bag action, evolution, card press and talk is real input.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/StorytellerTakesTale.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "StorytellerTakesTale")
local G = require("glyphtext").new(F, S)

local HUB_GROUP = 100
local ONLY = os.getenv("PW_CANDY_ONLY")
local PARTY_SIZE = 6
local MON = S.Pokemon.size
local USM_ICO_BAG = 2
local POCKET_ITEMS = 0

local BULBASAUR, IVYSAUR = 1, 2
local CRADILY = 346
local MOVE_STOCKPILE, MOVE_SPIT_UP, MOVE_SWALLOW, MOVE_ENERGY_BALL = 254, 255, 256, 412
local ITEM_RARE_CANDY = 102
local MOVE_VINE_WHIP, MOVE_GROWTH, MOVE_LEECH_SEED, MOVE_RAZOR_LEAF = 22, 74, 73, 75
local MOVE_POISON_POWDER, MOVE_SLEEP_POWDER = 77, 79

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
  local s0, s1 = o[0], o[1]
  return {
    species = w[s0] & 0x7FF,
    moves = { w[s1] & 0x7FF, (w[s1] >> 16) & 0x7FF, w[s1 + 1] & 0x7FF, (w[s1 + 1] >> 16) & 0x7FF },
    pp = { w[s1 + 2] & 0x7F, (w[s1 + 2] >> 8) & 0x7F, (w[s1 + 2] >> 16) & 0x7F, (w[s1 + 2] >> 24) & 0x7F },
    checksumOk = (sum & 0xFFFF) == F.r16(a + 28),
    level = F.r8(a + S.Pokemon.level),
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

local function describe(i)
  local m = decode(slotAddr(i))
  return string.format("[%d] sp=%d lv=%d moves=%d,%d,%d,%d pp=%d,%d,%d,%d sum=%s", i, m.species, m.level,
    m.moves[1], m.moves[2], m.moves[3], m.moves[4], m.pp[1], m.pp[2], m.pp[3], m.pp[4],
    m.checksumOk and "ok" or "BAD")
end

local function knows(m, move)
  for k = 1, 4 do if m.moves[k] == move then return true end end
  return false
end

local function movesetSane(m)
  local seen = {}
  for k = 1, 4 do
    local mv, pp = m.moves[k], m.pp[k]
    if mv == 0 then
      if pp ~= 0 then return false, "empty slot " .. k .. " has pp " .. pp end
    else
      if seen[mv] then return false, "duplicate move " .. mv end
      seen[mv] = true
      if pp == 0 or pp > 64 then return false, "move " .. mv .. " pp " .. pp end
    end
  end
  if m.moves[1] == 0 then return false, "no first move" end
  return true, "ok"
end

-- Empty move slots 3 and 4 the way a two-move mon has them: move 0, PP 0.
local function keepTwoMoves(i)
  local a = slotAddr(i)
  local m = decode(a)
  local s1 = m.o[1]
  m.words[s1 + 1] = 0
  m.words[s1 + 2] = m.words[s1 + 2] & 0xFFFF
  encode(a, m)
end

local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function qtyKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function countItem(id)
  local n, ptr, cap = 0, pocketPtr(POCKET_ITEMS), F.pocketCap(POCKET_ITEMS)
  for s = 0, cap - 1 do
    if F.r16(ptr + s * 4) == id then n = n + (F.r16(ptr + s * 4 + 2) ~ qtyKey()) end
  end
  return n
end
local function setPocket(p, id, qty)
  local ptr, cap = pocketPtr(p), F.pocketCap(p)
  for s = 0, cap - 1 do F.w16(ptr + s * 4, 0); F.w16(ptr + s * 4 + 2, qtyKey()) end
  if qty > 0 then F.w16(ptr, id); F.w16(ptr + 2, qty ~ qtyKey()) end
end

local function inBag() return F.cb2() == (S.CB2_BagMenuRun & ~1) end

local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end

local function zeroParty()
  for off = 0, PARTY_SIZE * MON - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end

local function digits(n) n = n - 1; return n // 100, (n // 10) % 10, n % 10 end
-- A debug-menu open right after a Bag close can desync; retry from a flushed menu.
local function giveMon(species, level)
  for _ = 1, 3 do
    zeroParty()
    F.dbg(); F.idle(30); F.bOut(4)
    F.dbg(); F.sel(3); F.sel(1); F.idle(20)
    F.spin(digits(species)); F.idle(20)
    F.spin(digits(level)); F.idle(60); F.bOut(4)
    local m = decode(slotAddr(0))
    if F.r8(S.gPartiesCount) == 1 and m.species == species and m.level == level and m.checksumOk then return true end
    F.idle(60)
  end
  return false
end

local function openBagOnFirstItem()
  F.w8(S.gBagPosition + 5, POCKET_ITEMS)
  F.w16(S.gBagPosition + 8 + POCKET_ITEMS * 2, 0)
  F.w16(S.gBagPosition + 18 + POCKET_ITEMS * 2, 0)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_BAG) then return false end
  F.press("A", 2)
  for _ = 1, 150 do
    if inBag() then return true end
    F.idle(2)
  end
  return false
end

-- Drive the Bag from "candy chosen" onward with one key, tapped every `gap` frames, until the
-- candies are spent and the scene is back in the Bag. Records each move offered and whether an
-- evolution scene ran.
local function drive(tag, key, frames)
  local r = { offered = {}, order = {}, evolved = false, crash = false }
  local last = F.r16(S.gMoveToLearn)
  for i = 1, frames do
    if i % 8 == 0 and F.reportCrash(tag) then r.crash = true; break end
    local mv = F.r16(S.gMoveToLearn)
    if mv ~= last and mv ~= 0 then
      if not r.offered[mv] then r.order[#r.order + 1] = mv end
      r.offered[mv] = true
    end
    last = mv
    if F.r32(S.sEvoStructPtr) ~= 0 then r.evolved = true
    elseif r.evolved and inBag() then break end
    joypad.set((i % 20 < 2) and { [key] = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  local list = {}
  for _, v in ipairs(r.order) do list[#list + 1] = tostring(v) end
  r.list = table.concat(list, ",")
  F.L(string.format("  %s: offered=[%s] evolved=%s cb2=%08X", tag, r.list, tostring(r.evolved), F.cb2()))
  return r
end

local function backToField()
  for _ = 1, 40 do
    if F.ow() then break end
    F.press("B", 2); F.idle(20)
  end
  F.idle(30)
  return F.ow()
end

local function scenario(tag, body)
  if ONLY and not tag:find(ONLY, 1, true) then return end
  F.L("== " .. tag .. " ==")
  instantText()
  body(tag)
  if not backToField() then
    F.shot(tag:gsub("%W", "_") .. "_stuck")
    F.check(tag .. ": back on the field", false, string.format("cb2=%08X", F.cb2()))
  end
end

-- Give the Pokemon, set the candies, open the Bag and pick Use on slot 0. Returns false if any
-- step of the setup did not land.
local function useCandiesOn(species, tag, level, candies, uses, twoMoves)
  if not giveMon(species, level) then F.check(tag .. ": the debug Give made the Pokemon", false, describe(0)); return false end
  if twoMoves then keepTwoMoves(0) end
  F.L("  before " .. describe(0))
  setPocket(POCKET_ITEMS, ITEM_RARE_CANDY, candies)
  F.w16(S.gMoveToLearn, 0)
  if not openBagOnFirstItem() then F.check(tag .. ": the bag opened", false); return false end
  F.idle(30)
  F.press("A", 2); F.idle(40)       -- action menu
  F.press("A", 2); F.idle(60)       -- Use: party select on slot 0
  F.press("A", 2); F.idle(60)       -- slot 0 (with more than one candy, "Use how many?")
  if candies > 1 then
    for _ = 2, uses do F.press("Up", 2); F.idle(12) end
    F.press("A", 2)
  end
  return true
end

local CATERPIE, METAPOD = 10, 11
local FLAG_SYS_POKEDEX_GET = 0x949
local GAME_STAT_EVOLVED_POKEMON = 14
local USM_ICO_TRAINER = 5
local CONTEXT_SHUTDOWN = 2
local function flagSet(id) local a = F.sb1() + S.SaveBlock1.flags + id // 8; F.w8(a, F.r8(a) | (1 << (id % 8))) end
local function gameStat(i)
  return F.r32(F.sb1() + S.SaveBlock1.gameStats + i * 4) ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey)
end
local function setGameStat(i, v)
  F.w32(F.sb1() + S.SaveBlock1.gameStats + i * 4, v ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey))
end
local SBUF = S.gStringVar4 + 960
local function runScript(bytes)
  for k, b in ipairs(bytes) do F.w8(SBUF + k - 1, b) end
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SBUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 300 do F.idle(2); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then break end end
  F.idle(6)
end
local function callnative(addr)
  local a = addr | 1
  runScript({ 0x23, a & 0xFF, (a >> 8) & 0xFF, (a >> 16) & 0xFF, (a >> 24) & 0xFF, 0x02 })
end
local function warpXY(g, m, x, y)
  for _ = 1, 3 do
    runScript({ 0x39, g, m, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
    for _ = 1, 600 do
      F.idle(2)
      local px, py = F.pos()
      if F.ow() and F.grp() == g and F.mapn() == m and px == x and py == y then F.idle(60); return true end
    end
  end
  return false
end
local CH = {}
for k = 0, 9 do CH[0xA1 + k] = string.char(48 + k) end
for k = 0, 25 do CH[0xBB + k] = string.char(65 + k); CH[0xD5 + k] = string.char(97 + k) end
CH[0x00] = " "; CH[0xAB] = "!"; CH[0xAC] = "?"; CH[0xAD] = "."; CH[0xB4] = "'"; CH[0xB8] = ","; CH[0x1B] = "e"
CH[0xFE] = "/"; CH[0xFA] = "/"; CH[0xFB] = "/p "
local function text()
  local s = {}
  for k = 0, 300 do local c = F.r8(S.gStringVar4 + k); if c == 0xFF then break end; s[#s + 1] = CH[c] or "~" end
  return table.concat(s)
end
local function yesNoUp()
  for k = 0, S.Task.count - 1 do
    local a = S.gTasks + k * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (S.Task_HandleYesNoInput & ~1) then return true end
  end
  return false
end
local function talk(tag)
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  local said, last, calm, shots = {}, nil, 0, 0
  for f = 1, 6000 do
    local s = text()
    if s ~= last and #s > 0 then last = s; said[#said + 1] = s; F.idle(8) end
    if yesNoUp() then F.idle(10); F.press("A", 2); F.idle(30)
    elseif F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then
      calm = calm + 1; if calm > 30 then break end; F.idle(1)
    else
      calm = 0
      if f % 16 == 0 then
        if (last or ""):find("POKeMON/evolve", 1, true) and shots < 2 then shots = shots + 1; F.shot(tag .. "_page") end
        F.press("A", 2)
      else
        F.idle(1)
      end
    end
  end
  for _, s in ipairs(said) do F.L("  " .. tag .. " said: " .. s) end
  return table.concat(said, " | ")
end

-- The card's back, in the Emerald layout this tree always draws (sData->isHoenn): WIN_CARD_TEXT sits
-- at tile (1, 1), and PrintStatOnBackOfCard prints row 1's label at x 16 and its count right-aligned
-- in 216, at y 1 * 16 + 33. The back is striped, so the glyphs are found over any background.
local CARD_X, CARD_Y, LABEL_X, RIGHT, ROW_Y, ROW_H = 8, 8, 16, 216, 49, 15
local EVOLVED_LABEL = { 0xCA, 0xC9, 0xC5, 0x1B, 0xC7, 0xC9, 0xC8, 0x00, 0xBF, 0xD0, 0xC9, 0xC6, 0xD0, 0xBF, 0xBE }

-- Opens the Trainer Card from the Start menu, flips it, and reads the POKeMON EVOLVED row: the label
-- from x 16, and in the box from just past the label to the right edge, exactly `want` right-aligned
-- with nothing else drawn. Closes the card and the Start menu.
local function cardEvolvedRow(tag, want)
  F.press("Start", 2); F.idle(40)
  local opened = F.selectStartIcon(USM_ICO_TRAINER)
  if opened then
    F.press("A", 2)
    for _ = 1, 400 do F.idle(1); if not F.ow() then break end end
    F.idle(150)
    F.press("A", 2); F.idle(120)
    F.shot((tag:gsub("%W", "_")))
    local img = client.screenshotImage()
    local labelW, valueW = G.width("normal", EVOLVED_LABEL), G.width("normal", want)
    local y0, y1 = CARD_Y + ROW_Y - 2, CARD_Y + ROW_Y + 2
    local lx, ly = G.find(img, CARD_X + LABEL_X, y0, CARD_X + LABEL_X, y1, labelW, ROW_H,
      { { font = "normal", x = 0, y = 0, codes = EVOLVED_LABEL } }, true)
    F.check(tag .. ": the back's second row is labelled POKeMON EVOLVED", lx ~= nil, string.format("label at %s,%s", tostring(lx), tostring(ly)))
    local gapX = LABEL_X + labelW + 2
    local boxW = RIGHT - gapX
    local vx, vy = G.find(img, CARD_X + gapX, y0, CARD_X + gapX, y1, boxW, ROW_H,
      { { font = "normal", x = boxW - valueW, y = 0, text = want } }, true)
    F.check(string.format("%s: the row reads %s, right-aligned and clear of its label", tag, want),
      vx ~= nil and vy == ly and valueW < boxW,
      string.format("count at %s,%s (label row y %s), %d px in a %d px box; stat %d", tostring(vx), tostring(vy),
        tostring(ly), valueW, boxW, gameStat(GAME_STAT_EVOLVED_POKEMON)))
    for _ = 1, 3 do F.press("B", 2); for _ = 1, 200 do F.idle(1); if F.ow() then break end end; if F.ow() then break end end
    F.idle(60); for _ = 1, 3 do F.press("B", 2); F.idle(20) end
  end
  return F.check(tag .. ": the Trainer Card opened, flipped and closed", opened and F.ow())
end


F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  flagSet(FLAG_SYS_POKEDEX_GET)
  F.w8(F.sb2() + 0x0A, 6); F.w8(F.sb2() + 0x0B, 0)   -- playerTrainerId: 6, which ends in 6
  callnative(S.SetMauvilleOldMan)
  F.check("setup: no Pokemon has evolved yet", gameStat(GAME_STAT_EVOLVED_POKEMON) == 0, tostring(gameStat(GAME_STAT_EVOLVED_POKEMON)))
  for k = 1, 2 do
    local tag = "caterpie " .. k
    if useCandiesOn(CATERPIE, tag, 6, 1, 1, false) then
      local r = drive(tag, "A", 2400)
      F.check(tag .. ": the Rare Candy's evolution scene ran", r.evolved)
      F.check(tag .. ": it is a Metapod", decode(slotAddr(0)).species == METAPOD, describe(0))
    end
    backToField()
  end
  F.check("two evolutions are counted", gameStat(GAME_STAT_EVOLVED_POKEMON) == 2, tostring(gameStat(GAME_STAT_EVOLVED_POKEMON)))

  cardEvolvedRow("card after two evolutions", "2")

  if not F.check("warp to Mauville City's Pokemon Center", warpXY(10, 5, 2, 4)) then F.finish(); return end
  F.face("Up"); F.idle(10)
  local first = talk("first talk")
  F.check("first talk: the storyteller takes the evolutions tale",
    first:find("Evolved POKeMON/2 time", 1, true) ~= nil, first)
  F.idle(30)
  local second = talk("second talk")
  F.check("second talk: he tells it", second:find("made 2 POKeMON/evolve", 1, true) ~= nil, second)

  -- A long game: the stat has grown past 1,000. He updates the player's own tale when he tells it.
  setGameStat(GAME_STAT_EVOLVED_POKEMON, 1234)
  F.idle(30)
  local third = talk("third talk")
  F.check("third talk: the grown stat is read with a comma", third:find("Evolved POKeMON/1,234 time", 1, true) ~= nil, third)
  F.idle(30)
  local fourth = talk("fourth talk")
  F.check("fourth talk: the tale is told with a comma", fourth:find("made 1,234 POKeMON/evolve", 1, true) ~= nil, fourth)
  F.idle(30)
  cardEvolvedRow("card at 1234", "1,234")
  -- The largest count: IncrementGameStat stops at 0xFFFFFF.
  setGameStat(GAME_STAT_EVOLVED_POKEMON, 0xFFFFFF)
  cardEvolvedRow("card at the cap", "16,777,215")
  F.check("no crash screen", not F.crashScreen())
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)
