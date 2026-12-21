-- Every stored field through a save, a reset and CONTINUE, named one by one.
--
-- A hub game is filled: six party Pokemon and all 420 box slots with every substruct field set
-- (moves, PP, PP Ups, held item, EVs, IVs, contest stats, every ribbon, Pokerus, met data, markings,
-- lost HP), 14 box names and wallpapers, all five Bag pockets and the item PC at capacity, money,
-- coins, battle points and Berry Powder, options, Pokedex, play time, the trainer flags and badges of
-- the three regions, the saved variables of the three regions, daycare, Mail, berry trees, secret
-- bases, contest winners, Frontier records, regional team memory and the event and gift fields. The
-- values are a byte pattern where the game accepts any byte and legal values where it does not.
--
-- The save blocks are read out of RAM with the encrypted fields decrypted (the key changes on every
-- map load) before a Start-menu save, after the reset and CONTINUE, and again after a second round.
-- Each field below must be byte for byte the same in all three; the fields left out move while the
-- field map runs and are listed in LIVE with the reason.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/SaveEveryField.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "SaveEveryField")

local HUB_GROUP, USM_ICO_SAVE, SENTINEL, CONTEXT_SHUTDOWN = 100, 7, 0xFFFF, 2
local OK = 1
local BOXES, SLOTS, BOX_MON, MON = 14, 30, 80, 100

-- { name, offset, size }, from the compiled structs. A size that drifts fails the coverage check.
local SB1 = {
  { "position", 0, 4 }, { "location", 4, 8 }, { "continue warp", 12, 8 }, { "dynamic warp", 20, 8 }, { "last heal location", 28, 8 },
  { "escape warp", 36, 8 }, { "saved music", 44, 2 }, { "weather", 46, 3 }, { "map layout", 50, 2 }, { "map view", 52, 512 },
  { "party copy", 564, 604 }, { "money", 1168, 4 }, { "coins", 1172, 2 }, { "registered items", 1174, 8 }, { "item PC", 1184, 600 },
  { "Bag: Items", 1784, 240 }, { "Bag: Key Items", 2024, 396 }, { "Bag: Poke Balls", 2420, 64 }, { "Bag: TMs and HMs", 2484, 256 },
  { "Bag: Berries", 2740, 184 }, { "Pokeblocks", 2924, 320 }, { "filler1", 3244, 52 }, { "Berry Blender records", 3296, 6 },
  { "unused_9C2", 3302, 2 }, { "daily seed", 3304, 4 }, { "rematch step counter", 3308, 2 }, { "trainer rematches", 3310, 100 },
  { "object events", 3412, 576 }, { "object templates", 3988, 1536 }, { "flags", 5524, 518 }, { "vars", 6042, 512 },
  { "game stats", 6556, 256 }, { "berry trees", 6812, 1024 }, { "secret bases", 7836, 3200 }, { "decorations", 11036, 174 },
  { "TV shows", 11212, 900 }, { "Poke News", 12112, 64 }, { "outbreak", 12176, 20 }, { "Gabby and Ty", 12196, 16 },
  { "easy chat phrases", 12212, 48 }, { "Mail", 12260, 576 }, { "trendy sayings", 12836, 5 }, { "old man", 12844, 64 },
  { "Dewford trends", 12908, 40 }, { "contest winners", 12948, 416 }, { "daycare", 13364, 288 }, { "link battle records", 13652, 88 },
  { "gift ribbons", 13740, 7 }, { "mystery event data", 13751, 41 }, { "roamers", 13792, 56 }, { "enigma berry", 13848, 52 },
  { "Pokedex seen", 13900, 129 }, { "Pokedex caught", 14029, 129 }, { "Trainer Hill times", 14160, 16 },
  { "record mixing gift", 14176, 16 }, { "Lilycove lady", 14192, 64 }, { "trainer name records", 14256, 240 },
  { "union room chat", 14496, 212 }, { "Trainer Hill", 14708, 12 }, { "Walda phrase", 14720, 24 }, { "rival name", 14744, 8 },
}
local SB2 = {
  { "player name", 0, 8 }, { "gender", 8, 1 }, { "warp flags", 9, 1 }, { "trainer id", 10, 4 }, { "play time", 14, 5 },
  { "options", 19, 5 }, { "Pokedex state", 24, 120 }, { "current region", 144, 1 }, { "save version", 145, 1 }, { "region intros", 146, 1 },
  { "follower slot", 147, 1 }, { "region checksum", 148, 2 }, { "Bag sorts", 150, 1 }, { "filler_97", 151, 1 }, { "clock offset", 152, 5 },
  { "berry clock", 160, 5 }, { "link flags", 168, 4 }, { "encryption key", 172, 4 }, { "apprentices", 176, 316 }, { "Berry Crush", 492, 16 },
  { "Pokemon Jump and berry picking", 508, 32 }, { "ranking halls", 540, 1032 }, { "contest link results", 1572, 40 },
  { "Battle Tower records", 1612, 1628 }, { "Frontier challenge", 3240, 88 }, { "Frontier streaks and records", 3328, 440 },
  { "battle points", 3768, 2 }, { "card battle points", 3770, 2 }, { "Frontier tail", 3772, 112 },
}
local SB3 = {
  { "SaveBlock3 head", 0, 8 }, { "region vars", 8, 768 }, { "Johto flags", 776, 128 }, { "Start menu order", 904, 13 },
  { "Kanto trainer flags", 917, 80 }, { "Route 5 daycare", 1000, 140 }, { "obstacle table hash", 1140, 4 }, { "cleared obstacles", 1144, 64 },
  { "Johto trainer flags", 1208, 32 }, { "regional team memory", 1240, 168 },
}
local PC = { { "current box", 0, 1 }, { "box names", 33604, 126 }, { "box wallpapers", 33730, 14 }, { "fused Pokemon", 33744, 400 } }
for b = 0, BOXES - 1 do PC[#PC + 1] = { "box " .. b + 1, 4 + b * SLOTS * BOX_MON, SLOTS * BOX_MON } end
local LIVE = {
  ["map view"] = "redrawn from the map around the player", ["object events"] = "the hub's people keep walking",
  ["play time"] = "runs (checked on its own)", ["encryption key"] = "new on every map load", ["region checksum"] = "stamped by each save",
  ["party copy"] = "the live party is compared instead",
}
-- Bytes inside a field that CONTINUE changes on purpose: first, last and the code that does it.
local ON_CONTINUE = {
  ["trainer rematches"] = { 78, 99 },     -- ClearAllTrainerRematchStates: the Kanto VS Seeker's offers
  ["TV shows"] = { 180, 215 },            -- TryPutTodaysRivalTrainerOnAir: one normal show's slot
  ["region vars"] = { 142, 143 },         -- ResetSafariZoneFlag_: Fuchsia's Safari entrance scene
  ["game stats"] = { 0, 3 },              -- the number of saves, checked on its own
}

-- ---- decrypted snapshots ---------------------------------------------------------------------
local function bytes(at, n)
  local t, chunk = {}, 512
  for i = 0, n - 1, chunk do t[#t + 1] = memory.readbyterange(at + i, math.min(chunk, n - i)) end
  return table.concat(t)
end
local function key() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function xor32(s, k) return (s:gsub("....", function(w) return string.pack("<I4", string.unpack("<I4", w) ~ k) end)) end
local function xorQty(s, k) return (s:gsub("(..)(..)", function(id, q) return id .. string.pack("<I2", string.unpack("<I2", q) ~ (k & 0xFFFF)) end)) end
local function snapshot()
  local k, t = key(), {}
  for _, block in ipairs({ { SB1, F.sb1() }, { SB2, F.sb2() }, { SB3, F.sb3() }, { PC, F.r32(S.gPokemonStoragePtr) } }) do
    for _, f in ipairs(block[1]) do t[f[1]] = bytes(block[2] + f[2], f[3]) end
  end
  t["money"], t["game stats"] = xor32(t["money"], k), xor32(t["game stats"], k)
  t["coins"] = string.pack("<I2", string.unpack("<I2", t["coins"]) ~ (k & 0xFFFF))
  local crush = t["Berry Crush"]
  t["Berry Crush"] = crush:sub(1, 8) .. xor32(crush:sub(9, 12), k) .. crush:sub(13)
  for name, v in pairs(t) do if name:sub(1, 5) == "Bag: " then t[name] = xorQty(v, k) end end
  t["party"] = bytes(S.gParties, 6 * MON) .. string.char(F.r8(S.gPartiesCount))
  return t
end
local ORDER = { "party" }
for _, block in ipairs({ SB1, SB2, SB3, PC }) do for _, f in ipairs(block) do ORDER[#ORDER + 1] = f[1] end end

-- ---- Pokemon ---------------------------------------------------------------------------------
-- Substruct k's place for personality % 24, by the game's order table (growth, attacks, EVs, misc).
local PLACE = { { 0, 1, 2, 3 }, { 0, 1, 3, 2 }, { 0, 2, 1, 3 }, { 0, 3, 1, 2 }, { 0, 2, 3, 1 }, { 0, 3, 2, 1 },
  { 1, 0, 2, 3 }, { 1, 0, 3, 2 }, { 2, 0, 1, 3 }, { 3, 0, 1, 2 }, { 2, 0, 3, 1 }, { 3, 0, 2, 1 },
  { 1, 2, 0, 3 }, { 1, 3, 0, 2 }, { 2, 1, 0, 3 }, { 3, 1, 0, 2 }, { 2, 3, 0, 1 }, { 3, 2, 0, 1 },
  { 1, 2, 3, 0 }, { 1, 3, 2, 0 }, { 2, 1, 3, 0 }, { 3, 1, 2, 0 }, { 2, 3, 1, 0 }, { 3, 2, 1, 0 } }
local function plainSubs(raw)
  local pid, ot = string.unpack("<I4I4", raw)
  local body = xor32(raw:sub(33, 80), pid ~ ot)
  local subs, place = {}, PLACE[pid % 24 + 1]
  for k = 1, 4 do subs[k] = body:sub(place[k] * 12 + 1, place[k] * 12 + 12) end
  return subs, pid, ot
end
local function sum16(s) local t = 0; for i = 1, #s, 2 do t = (t + string.unpack("<I2", s, i)) & 0xFFFF end; return t end
-- The 80 stored bytes of raw's species with personality pid and every other field set from seed.
local function filledMon(raw, pid, seed)
  local subs, _, ot = plainSubs(raw)
  local s0, s1, s3 = subs[1], subs[2], subs[4]
  local w0 = string.unpack("<I2", s0)
  local exp = string.unpack("<I4", s0, 5)
  s0 = string.pack("<I2I2I4", w0, (28 + seed % 60) | (string.unpack("<I2", s0, 3) & 0xFC00), exp) .. string.char(0xE4, 100 + seed % 150) .. s0:sub(11)
  local moves = {}
  for i = 0, 3 do moves[i + 1] = (string.unpack("<I2", s1, 1 + i * 2) & 0xF800) | (33 + (seed * 4 + i) % 200) end
  s1 = string.pack("<I2I2I2I2", table.unpack(moves)) .. string.char(1 + seed % 5, 2 + seed % 5, 3 + seed % 5, 4 + seed % 5)
  local s2 = ""
  for i = 1, 12 do s2 = s2 .. string.char((seed * 7 + i * 19) % 80 + 1) end
  local ivs = string.unpack("<I4", s3, 5) & 0xC0000000
  for i = 0, 5 do ivs = ivs | ((seed + i * 5) % 31 + 1) << (i * 5) end
  local ribbons = 4 | 4 << 3 | 4 << 6 | 4 << 9 | 4 << 12 | 0xFFF << 15
  s3 = string.char(0x10, 16 + seed % 60) .. string.pack("<I2I4I4", (string.unpack("<I2", s3, 3) & 0xF800) | (5 + seed % 90) | (3 << 7), ivs,
    ribbons | (string.unpack("<I4", s3, 9) & 0xF8000000))
  subs = { s0, s1, s2, s3 }
  local body, place = {}, PLACE[pid % 24 + 1]
  for k = 1, 4 do body[place[k] + 1] = subs[k] end
  local name = ""
  for i = 0, 9 do name = name .. string.char(0xBB + (seed + i) % 26) end
  local nameByte = raw:byte(28)
  return string.pack("<I4I4", pid, ot) .. name .. raw:sub(19, 27) .. string.char((nameByte & 0xF0) | (seed % 15 + 1))
    .. string.pack("<I2", sum16(table.concat(subs))) .. raw:sub(31, 32) .. xor32(table.concat(body), pid ~ ot)
end
local function write(at, s) for i = 1, #s do F.w8(at + i - 1, s:byte(i)) end end
local function pattern(seed, n) local t = {}; for i = 0, n - 1 do t[#t + 1] = string.char((seed * 31 + i * 7 + i // 256) & 0xFF) end; return table.concat(t) end

-- ---- driving ---------------------------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function createMon(species, level)
  local a = S.ScrCmd_createmon | 1
  local b = { 0x23, a & 0xFF, (a >> 8) & 0xFF, (a >> 16) & 0xFF, a >> 24, 0, 6, species & 0xFF, species >> 8, level, 0, 0, 0, 0, 0, 0x02 }
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1); F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF); F.w8(S.sGlobalScriptContextStatus, 0)
  F.idle(20)
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function awaitControl(budget)
  for i = 1, budget or 600 do
    if hasControl() then return true end
    if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end
local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  if not awaitControl(300) then return "nocontrol" end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  local snap
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      snap = snapshot()
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == OK and "done" or "failed", snap
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end

local function fill()
  local k, sb1, sb2, sb3, pc = key(), F.sb1(), F.sb2(), F.sb3(), F.r32(S.gPokemonStoragePtr)
  local qty = function(q) return q ~ (k & 0xFFFF) end
  local base = {}
  for i = 0, 5 do
    local raw = bytes(S.gParties + i * MON, BOX_MON)
    base[i] = raw
    write(S.gParties + i * MON, filledMon(raw, (string.unpack("<I4", raw)), i))
  end
  for b = 0, BOXES - 1 do
    for s = 0, SLOTS - 1 do
      local n = b * SLOTS + s
      write(pc + 4 + n * BOX_MON, filledMon(base[n % 6], 0x10203040 + n * 7919, n))
    end
    local name = "BOX" .. string.char(65 + b) .. "LONG"
    for i = 1, 8 do F.w8(pc + 33604 + b * 9 + i - 1, 0xBB + name:byte(i) - 65) end
    F.w8(pc + 33604 + b * 9 + 8, 0xFF)
    F.w8(pc + 33730 + b, (b * 5 + 3) % 16)
    emu.frameadvance()
  end
  F.w8(pc, 9)
  local function pocket(at, count, first, q) for i = 0, count - 1 do F.w16(at + i * 4, first + i); F.w16(at + i * 4 + 2, q) end end
  pocket(sb1 + 1784, 60, 28, qty(999)); pocket(sb1 + 2024, 94, 690, qty(1)); pocket(sb1 + 2024 + 94 * 4, 5, 690, qty(1))
  pocket(sb1 + 2420, 16, 1, qty(999)); pocket(sb1 + 2484, 64, 582, qty(1)); pocket(sb1 + 2740, 46, 514, qty(999))
  pocket(sb1 + 1184, 150, 100, 999)
  F.w32(sb1 + 1168, 999999 ~ k); F.w16(sb1 + 1172, 9999 ~ (k & 0xFFFF))
  F.w32(sb2 + 500, 99999 ~ k); F.w16(sb2 + 3768, 9999); F.w16(sb2 + 3770, 1234)
  for i = 1, 63 do F.w32(sb1 + 6556 + i * 4, (i * 1237) ~ k) end
  -- Pattern bytes over fields the hub's field code neither reads nor rewrites.
  local function pat(block, at, n) write(block + at, pattern(at, n)) end
  pat(sb1, 3296, 6); pat(sb1, 3310, 100); pat(sb1, 5524 + 0x500 // 8, 136); pat(sb1, 7836, 3200)
  pat(sb1, 11036, 174); pat(sb1, 12212, 48); pat(sb1, 12260, 576); pat(sb1, 12948, 416); pat(sb1, 13652, 88)
  pat(sb1, 13740, 7); pat(sb1, 13751, 41); pat(sb1, 13900, 258); pat(sb1, 14160, 32); pat(sb1, 14256, 240); pat(sb1, 14496, 212)
  pat(sb1, 14720, 23)
  write(sb1 + 13364, bytes(pc + 4, BOX_MON)); write(sb1 + 13364 + 140, bytes(pc + 4 + BOX_MON, BOX_MON))
  for i = 0, 127 do F.w8(sb1 + 6812 + i * 8, i % 60 + 1); F.w8(sb1 + 6812 + i * 8 + 1, 5) end
  for i = 0, 7 do
    for _, id in ipairs({ 2383 + i, 2635 + i }) do local a = sb1 + 5524 + id // 8; F.w8(a, F.r8(a) | 1 << id % 8) end
  end
  pat(sb2, 220, 272); pat(sb2, 508, 32); pat(sb2, 540, 1072); pat(sb2, 1848, 1180); pat(sb2, 3296, 32); pat(sb2, 3340, 24); pat(sb2, 3528, 60)
  F.w16(sb2 + 20, 3 | 7 << 3 | 1 << 8 | 1 << 9 | 1 << 10 | 1 << 12)
  F.w16(sb2 + 14, 123); F.w8(sb2 + 16, 45)
  pat(sb3, 8, 768); pat(sb3, 776 + 64, 64); pat(sb3, 917, 80); pat(sb3, 1144, 64); pat(sb3, 1208, 32); pat(sb3, 1240, 168)
  write(sb3 + 1000, bytes(pc + 4 + 2 * BOX_MON, BOX_MON))
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  -- The table covers every byte of the four blocks but the holes the compiler leaves.
  local covered = {}
  for _, b in ipairs({ { "SaveBlock1", SB1 }, { "SaveBlock2", SB2 }, { "SaveBlock3", SB3 }, { "PC", PC } }) do
    local n, at, gaps = 0, 0, {}
    local fields = { table.unpack(b[2]) }
    table.sort(fields, function(x, y) return x[2] < y[2] end)
    for _, f in ipairs(fields) do
      if f[2] - at > 4 or f[2] < at then gaps[#gaps + 1] = string.format("%s at %d after %d", f[1], f[2], at) end
      n, at = n + f[3], f[2] + f[3]
    end
    covered[#covered + 1] = string.format("%s %d of %d", b[1], n, at)
    F.check("the field table leaves no gap in " .. b[1], #gaps == 0, table.concat(gaps, "; "))
  end
  F.L("  bytes named: " .. table.concat(covered, ", "))
  for i, sp in ipairs({ 6, 9, 3, 25, 143, 150 }) do createMon(sp, 50 + i) end
  if not F.check("six Pokemon in the party", F.r8(S.gPartiesCount) == 6, F.r8(S.gPartiesCount)) then F.finish(); return end
  fill()
  local t0 = F.r16(F.sb2() + 14) * 3600 + F.r8(F.sb2() + 16) * 60 + F.r8(F.sb2() + 17)
  local snaps = {}
  local st
  st, snaps[1] = driveSave()
  if not F.check("the filled game saves", st == "done", st) then F.finish(); return end
  for round = 2, 3 do
    client.reboot_core()
    local ok = F.boot(nil, true) and awaitControl(1200)
    if not F.check("round " .. round .. ": CONTINUE reaches the field", ok and not F.crashScreen()) then F.shot("no_field"); break end
    F.check("round " .. round .. ": the save loads clean", F.r8(S.gSaveFileStatus) == OK and F.r8(S.gRegionSaveCorrupt) == 0,
      F.r8(S.gSaveFileStatus) .. "/" .. F.r8(S.gRegionSaveCorrupt))
    snaps[round] = snapshot()
    local set = 0
    for _, name in ipairs(ORDER) do
      if not LIVE[name] then
        local a, b, diffs = snaps[1][name], snaps[round][name], {}
        local skip = ON_CONTINUE[name] or { -1, -1 }
        for i = 1, #a do
          if a:byte(i) ~= b:byte(i) and not (i - 1 >= skip[1] and i - 1 <= skip[2]) then diffs[#diffs + 1] = string.format("+%d %02X->%02X", i - 1, a:byte(i), b:byte(i)) end
        end
        if a:find("[^\0]") then set = set + 1 end
        F.check(string.format("round %d: %s", round, name), #diffs == 0, #diffs == 0 and "" or #diffs .. " bytes: " .. table.concat(diffs, " ", 1, math.min(#diffs, 6)))
      end
    end
    F.L("  fields holding data: " .. set)
    local t = F.r16(F.sb2() + 14) * 3600 + F.r8(F.sb2() + 16) * 60 + F.r8(F.sb2() + 17)
    F.check("round " .. round .. ": play time runs on from the saved value", t >= t0 and t < t0 + 300, t0 .. "->" .. t)
    F.check("round " .. round .. ": the save count", string.unpack("<I4", snaps[round]["game stats"]) == round - 1, string.unpack("<I4", snaps[round]["game stats"]))
    if round == 2 then st = driveSave(); F.check("the continued game saves again", st == "done", st) end
  end
  F.shot("field")
  F.finish()
end)
