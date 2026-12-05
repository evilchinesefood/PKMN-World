-- Prof. Oak's five aides must gate their gifts on the Kanto Dex, quote the right numbers and give
-- each item once.
--
-- Route 2 East Building (HM05), Route 10 Pokemon Center (EVERSTONE), Route 11 East Entrance 2F
-- (ITEMFINDER), Route 16 North Entrance 2F (AMULET COIN) and Route 15 West Entrance 2F
-- (EXP. SHARE) all run the same shape: a YES/NO offer, `GetFrlgPokedexCount` with VAR_0x8004 = 0,
-- and a compare against VAR_0x8006, the KANTO caught count. Passes 14 to 16 fixed four separate
-- NPCs that read the wrong region's dex (#1071, #1077, #1081, #1104), and `GetKantoPokedexCount`
-- itself was wrong until #1071, so each aide is also shown a 156-entry dex with no Kanto Dex
-- species in it at all: he must read 0 and quote 0, never 156.
--
-- Everything is reached by walking to the aide and pressing A; only the dex bits, the bag and the
-- gift flags are seeded. Oracles are the text expanded into gStringVar4, the bag quantities and
-- the FLAG_GOT_* bits.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/KantoAideDexGifts.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "KantoAideDexGifts")

local HUB = 100
local CONTEXT_RUNNING = 0
local DEX_BYTES = S.SaveBlock1.dexCaught - S.SaveBlock1.dexSeen
local POCKET_ITEMS = 0
local ITEM_POTION = 13
-- A control dex of Gen 5 species: 156 National entries and not one Kanto Dex entry (the Kanto
-- list admits only Gen 2 and Gen 4 cross-generation evolutions). Every aide must read 0 from it.
local OFFDEX_FIRST, OFFDEX_LAST, OFFDEX_N = 494, 649, 156

-- Each aide: where to warp, where to stand, what he wants and what he hands over.
-- `pocket` is the pocket his gift lands in (nil = key items, which cannot be filled here).
local AIDES = {
  { tag = "route2", name = "Route 2 East Building", grp = 49, map = 2, warp = { 0, 0, 0 },
    at = { 4, 7 }, face = "Up", arrive = { { 4, 9 }, { 4, 7 } },
    need = 10, item = 686, itemText = "HM05", flag = 0xA40 + 0x23B, pocket = nil },
  { tag = "route10", name = "Route 10 Pokemon Center", grp = 55, map = 0, warp = { 0, 0, 0 },
    at = { 12, 4 }, face = "Down", arrive = { { 13, 8 }, { 13, 4 }, { 12, 4 } },
    need = 20, item = 245, itemText = "EVERSTONE", flag = 0xA40 + 0x2FA, pocket = POCKET_ITEMS },
  { tag = "route11", name = "Route 11 East Entrance 2F", grp = 56, map = 1, warp = { 0, 0, 0 },
    at = { 2, 7 }, face = "Up", arrive = { { 10, 7 }, { 2, 7 } },
    need = 30, item = 712, itemText = "Dowsing Machine", flag = 0xA40 + 0x252, pocket = nil },
  { tag = "route16", name = "Route 16 North Entrance 2F", grp = 59, map = 2, warp = { 0, 0, 0 },
    at = { 10, 7 }, face = "Up", arrive = { { 10, 7 } },
    need = 40, item = 466, itemText = "AMULET COIN", flag = 0xA40 + 0x2FD, pocket = POCKET_ITEMS },
  { tag = "route15", name = "Route 15 West Entrance 2F", grp = 58, map = 1, warp = { 0, 0, 0 },
    at = { 5, 6 }, face = "Up", arrive = { { 10, 7 }, { 5, 7 }, { 5, 6 } },
    need = 50, item = 461, itemText = "Exp. Share", flag = 0xA40 + 0x256, pocket = POCKET_ITEMS },
}

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end

-- ----------------------------------------------------------------- state
local function flagAddr(n) return F.sb1() + S.SaveBlock1.flags + n // 8 end
local function flag(n) return (F.r8(flagAddr(n)) >> (n % 8)) & 1 end
local function clearFlag(n) local a = flagAddr(n); F.w8(a, F.r8(a) & ~(1 << (n % 8))) end

-- Caught (and seen) exactly the National Dex numbers lo..hi, nothing else. National 1..150 are the
-- Kanto Dex's own species, so `caught(1, n)` is n Kanto entries; 152..251 is a Johto-only dex.
local function caught(lo, hi)
  local c, s = F.sb1() + S.SaveBlock1.dexCaught, F.sb1() + S.SaveBlock1.dexSeen
  for i = 0, DEX_BYTES - 1 do F.w8(c + i, 0); F.w8(s + i, 0) end
  for d = lo, hi do
    local i, m = (d - 1) // 8, 1 << ((d - 1) % 8)
    F.w8(c + i, F.r8(c + i) | m)
    F.w8(s + i, F.r8(s + i) | m)
  end
end

local function qtyKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function qty(id)
  local n = 0
  for p = 0, 4 do
    local ptr, cap = pocketPtr(p), F.pocketCap(p)
    if ptr >= 0x02000000 and ptr < 0x02040000 and cap > 0 and cap < 400 then
      for s = 0, cap - 1 do if F.r16(ptr + s * 4) == id then n = n + (F.r16(ptr + s * 4 + 2) ~ qtyKey()) end end
    end
  end
  return n
end
local function fillPocket(p, id)
  local ptr, cap = pocketPtr(p), F.pocketCap(p)
  for s = 0, cap - 1 do
    F.w16(ptr + s * 4, id or 0)
    F.w16(ptr + s * 4 + 2, (id and 1 or 0) ~ qtyKey())
  end
end

-- ----------------------------------------------------------------- text
local function decode(addr, max)
  local out = {}
  for i = 0, (max or 500) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 then out[#out + 1] = " "
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAC then out[#out + 1] = "?"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xAE then out[#out + 1] = "-"
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    else out[#out + 1] = "?" end
  end
  return (table.concat(out):gsub("%s+", " "))
end

-- Talk, answering his YES/NO offer with `answer`, and page the rest.
local function talk(a, tag, answer)
  if not F.check(tag .. ": walked to the aide", F.leg(a.at[1], a.at[2]), where()) then return "" end
  F.face(a.face)
  F.w8(S.gStringVar4, 0xFF)
  local seen, order, asked = {}, {}, false
  F.press("A", 2)
  for _ = 1, 180 do if not hasControl() then break end; F.idle(1) end
  local calm = 0
  for i = 1, 4000 do
    if i % 16 == 0 and F.reportCrash(tag) then break end
    local t = decode(S.gStringVar4)
    if #t > 2 and not seen[t] then seen[t] = true; order[#order + 1] = t end
    if not asked and F.taskLive(S.Task_HandleYesNoInput) then
      -- The box rests on YES; one Down moves to NO. Read nothing, press what the case wants.
      asked = true
      F.idle(12)
      if answer == "no" then F.press("Down", 2); F.idle(12) end
      F.press("A", 2); F.idle(12)
    elseif hasControl() then
      calm = calm + 1; F.idle(1)
    else
      calm = 0
      if i % 24 == 0 then F.press("A", 2) else F.idle(1) end
    end
    if calm >= 60 then break end
  end
  joypad.set({})
  local said = table.concat(order, " | ")
  F.L("  " .. tag .. ": " .. said)
  F.check(tag .. ": he put the question", asked or answer == nil, said)
  F.shot(tag)
  for _ = 1, 60 do if hasControl() then break end; F.press("B", 2); F.idle(20) end
  F.check(tag .. ": control returns and the field is walkable", hasControl() and F.ensureFree(), where())
  return said
end

F.run(function()
  if not F.boot(HUB) then F.check("boot to the hub", false); F.finish(); return end
  instantText()

  for _, a in ipairs(AIDES) do
    local g, m, w = a.grp, a.map, a.warp
    F.check(a.tag .. ": warp to " .. a.name,
      F.warpTo(g // 100, (g // 10) % 10, g % 10, m // 100, (m // 10) % 10, m % 10,
        w[1], w[2], w[3], g, m, a.tag))
    instantText()
    local px, py = F.pos()
    F.L(string.format("  %s: arrived %d/%d (%d,%d)", a.tag, F.grp(), F.mapn(), px, py))
    F.check(a.tag .. ": walked from the warp to the aide", F.route(a.arrive, a.tag), where())
    clearFlag(a.flag)
    if a.pocket then fillPocket(a.pocket, nil) end

    -- 1. A dex with no Kanto entry at all but 156 National ones: he must read 0, not 156.
    caught(OFFDEX_FIRST, OFFDEX_LAST)
    local t = talk(a, a.tag .. "_offdex", "yes")
    F.check(a.tag .. ": an all-foreign dex is refused", t:find("Uh-oh", 1, true) ~= nil, t)
    F.check(a.tag .. ": he reads the Kanto Dex, not the National one",
      t:find("only 0 kinds", 1, true) ~= nil
        and t:find("only " .. OFFDEX_N .. " kinds", 1, true) == nil, t)
    F.check(a.tag .. ": nothing handed over for an all-foreign dex",
      qty(a.item) == 0 and flag(a.flag) == 0)

    -- 2. One Kanto species short: refused, and he quotes both numbers.
    caught(1, a.need - 1)
    t = talk(a, a.tag .. "_short", "yes")
    F.check(a.tag .. ": one short, he quotes the count",
      t:find("only " .. (a.need - 1) .. " kinds", 1, true) ~= nil, t)
    F.check(a.tag .. ": one short, he quotes the threshold",
      t:find("need " .. a.need .. " kinds", 1, true) ~= nil, t)
    F.check(a.tag .. ": one short, he names the gift", t:find(a.itemText, 1, true) ~= nil, t)
    F.check(a.tag .. ": one short, nothing handed over", qty(a.item) == 0 and flag(a.flag) == 0)

    -- 3. On the threshold but answering NO: he says to come back, and gives nothing.
    caught(1, a.need)
    t = talk(a, a.tag .. "_no", "no")
    F.check(a.tag .. ": NO sends the player away",
      t:find("come back for the", 1, true) ~= nil, t)
    F.check(a.tag .. ": NO hands nothing over", qty(a.item) == 0 and flag(a.flag) == 0)

    -- 4. On the threshold with a full pocket: refused, and the flag stays clear.
    if a.pocket then
      fillPocket(a.pocket, ITEM_POTION)
      t = talk(a, a.tag .. "_bagfull", "yes")
      F.check(a.tag .. ": a full pocket is refused", t:find("room", 1, true) ~= nil, t)
      F.check(a.tag .. ": a full pocket leaves the flag clear",
        qty(a.item) == 0 and flag(a.flag) == 0)
      fillPocket(a.pocket, nil)
    end

    -- 5. On the threshold with room: the gift and its flag.
    t = talk(a, a.tag .. "_give", "yes")
    F.check(a.tag .. ": on the threshold he hands the gift over", qty(a.item) == 1,
      "qty " .. qty(a.item))
    F.check(a.tag .. ": the gift sets its flag", flag(a.flag) == 1)

    -- 6. Back again: the explanation only, never a second copy.
    t = talk(a, a.tag .. "_again", nil)
    F.check(a.tag .. ": a repeat visit gives no second copy", qty(a.item) == 1,
      "qty " .. qty(a.item))
    F.check(a.tag .. ": a repeat visit still says something", #t > 2, t)
  end
  F.finish()
end)
