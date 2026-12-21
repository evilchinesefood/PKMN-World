-- Every field of the four save blocks by name, and snapshots of them from RAM or from a flash image.
--
-- Encrypted fields are decrypted, so two snapshots compare across the key the game rerolls on every
-- map load. `coverage()` names any gap in the tables. Use: local SF = require("save_fields").new(S, F).

local M = {}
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
local function xor32(s, k) return (s:gsub("....", function(w) return string.pack("<I4", string.unpack("<I4", w) ~ k) end)) end
local function xorQty(s, k) return (s:gsub("(..)(..)", function(id, q) return id .. string.pack("<I2", string.unpack("<I2", q) ~ (k & 0xFFFF)) end)) end
-- blocks: { sb1, sb2, sb3, pc } as strings.
local function fields(blocks)
  local k, t = string.unpack("<I4", blocks[2], 173), {}
  for i, list in ipairs({ SB1, SB2, SB3, PC }) do
    for _, f in ipairs(list) do t[f[1]] = blocks[i]:sub(f[2] + 1, f[2] + f[3]) end
  end
  t["money"], t["game stats"] = xor32(t["money"], k), xor32(t["game stats"], k)
  t["coins"] = string.pack("<I2", string.unpack("<I2", t["coins"]) ~ (k & 0xFFFF))
  local crush = t["Berry Crush"]
  t["Berry Crush"] = crush:sub(1, 8) .. xor32(crush:sub(9, 12), k) .. crush:sub(13)
  for name, v in pairs(t) do if name:sub(1, 5) == "Bag: " then t[name] = xorQty(v, k) end end
  return t
end

local ORDER = { "party" }
for _, block in ipairs({ SB1, SB2, SB3, PC }) do for _, f in ipairs(block) do ORDER[#ORDER + 1] = f[1] end end

local LENGTH = { 14752, 3884, 1408, 34144 }

function M.new(S, F)
  local SF = { ORDER = ORDER, LIVE = LIVE, ON_CONTINUE = ON_CONTINUE, xor32 = xor32 }
  function SF.bytes(at, n)
    local t, chunk = {}, 512
    for i = 0, n - 1, chunk do t[#t + 1] = memory.readbyterange(at + i, math.min(chunk, n - i)) end
    return table.concat(t)
  end
  function SF.ram()
    local t = fields({ SF.bytes(F.sb1(), LENGTH[1]), SF.bytes(F.sb2(), LENGTH[2]), SF.bytes(F.sb3(), LENGTH[3]),
      SF.bytes(F.r32(S.gPokemonStoragePtr), LENGTH[4]) })
    t["party"] = SF.bytes(S.gParties, 6 * MON) .. string.char(F.r8(S.gPartiesCount))
    return t
  end
  -- The newest slot of a flash image whose slots are both sound, or whose other slot is empty.
  function SF.image(img)
    local best, slot = -1, 0
    for n = 0, 1 do
      local sig, ctr = string.unpack("<I4I4", img, (n * 14 + 13) * 0x1000 + 0xFF9)
      if sig == 0x08012025 and ctr > best then best, slot = ctr, n end
    end
    local part = {}
    for n = slot * 14, slot * 14 + 13 do
      local s = img:sub(n * 0x1000 + 1, (n + 1) * 0x1000)
      part[string.unpack("<I2", s, 0xFF5)] = s
    end
    local function join(first, last)
      local t = {}
      for id = first, last do t[#t + 1] = part[id]:sub(1, 3968) end
      return table.concat(t)
    end
    local sb3 = {}
    for id = 0, 13 do sb3[#sb3 + 1] = part[id]:sub(3969, 3968 + 116) end
    local t = fields({ join(1, 4), join(0, 0), table.concat(sb3), join(5, 13) })
    -- SaveBlock1's copy is { count, 3 bytes, the party }.
    t["party"] = t["party copy"]:sub(5) .. t["party copy"]:sub(1, 1)
    return t
  end
  -- "" when field `name` is the same in a and b, or the first changed bytes. skip = { first, last }.
  function SF.diff(a, b, name, skip)
    local d = {}
    for i = 1, #a[name] do
      local x, y = a[name]:byte(i), b[name]:byte(i)
      if x ~= y and not (skip and i - 1 >= skip[1] and i - 1 <= skip[2]) then
        d[#d + 1] = string.format("+%d %02X->%02X", i - 1, x, y)
      end
    end
    return #d == 0 and "" or #d .. " bytes: " .. table.concat(d, " ", 1, math.min(#d, 6))
  end
  -- Gaps in the tables wider than the compiler's padding, and the bytes named.
  function SF.coverage()
    local gaps, named = {}, {}
    for b, list in ipairs({ SB1, SB2, SB3, PC }) do
      local sorted, n, at = { table.unpack(list) }, 0, 0
      table.sort(sorted, function(x, y) return x[2] < y[2] end)
      for _, f in ipairs(sorted) do
        if f[2] - at > 4 or f[2] < at then gaps[#gaps + 1] = string.format("%s at %d after %d", f[1], f[2], at) end
        n, at = n + f[3], f[2] + f[3]
      end
      if LENGTH[b] - at > 3 then gaps[#gaps + 1] = "the end of block " .. b end
      named[#named + 1] = n .. " of " .. LENGTH[b]
    end
    return table.concat(gaps, "; "), table.concat(named, ", ")
  end
  return SF
end

return M
