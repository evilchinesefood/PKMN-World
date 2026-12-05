-- The World Transit hub dex researcher must hand over every reward his text promises.
--
-- RegionHub_EventScript_DexReward (SCIENTIST_1 at (12,7)) runs three one-time tiers off the
-- National Dex caught count: 150 -> PP MAX, 300 -> MASTER BALL, a complete dex -> 10 RARE CANDY.
-- include/constants/flags.h calls tier 3 "10 Rare Candies + diploma" and the tier-3 closing line
-- (RegionHub_Text_DexRewardDiploma) says "Those RARE CANDIES are yours, and with them, my personal
-- DIPLOMA", but the script never called Special_ShowDiploma, so the promised diploma never
-- appeared. The two other diploma givers (Celadon, Lilycove) do show it; DiplomaRegionName.lua
-- covers those.
--
-- Every tier is reached by walking up to the researcher and pressing A: only the dex bits, the bag
-- and the reward flags are seeded. Oracles are the text expanded into gStringVar4, the bag
-- quantities, the FLAG_DEX_REWARD_* bits and the diploma's own "This document certifies" page.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/HubDexRewardTiers.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "HubDexRewardTiers")

local HUB = 100
-- The researcher stands on (12,7). (12,8) is wall, so (12,6) is his only approach tile.
local TALK_X, TALK_Y = 12, 6
local CONTEXT_RUNNING = 0
local DEX_BYTES = S.SaveBlock1.dexCaught - S.SaveBlock1.dexSeen
local FLAG_DEX_REWARD_1 = 0xD40 + 0x34    -- FLAG_WORLD_MAP_BANK + 0x34
local FLAG_DEX_REWARD_2 = 0xD40 + 0x35
local FLAG_DEX_REWARD_3 = 0xD40 + 0x36
local ITEM_MASTER_BALL, ITEM_PP_MAX, ITEM_RARE_CANDY, ITEM_POTION = 4, 72, 102, 13
local POCKET_ITEMS = 0
local SEED = tonumber(os.getenv("PW_HUBDEX_SEED") or "") or 31337
math.randomseed(SEED)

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

-- Exactly `n` National Dex numbers (1..n) caught and seen; everything above cleared.
local function setCaught(n)
  local caught, seen = F.sb1() + S.SaveBlock1.dexCaught, F.sb1() + S.SaveBlock1.dexSeen
  for i = 0, DEX_BYTES - 1 do F.w8(caught + i, 0); F.w8(seen + i, 0) end
  for d = 1, n do
    local i, m = (d - 1) // 8, 1 << ((d - 1) % 8)
    F.w8(caught + i, F.r8(caught + i) | m)
    F.w8(seen + i, F.r8(seen + i) | m)
  end
end
local function catchEverything()
  local caught, seen = F.sb1() + S.SaveBlock1.dexCaught, F.sb1() + S.SaveBlock1.dexSeen
  for i = 0, DEX_BYTES - 1 do F.w8(caught + i, 0xFF); F.w8(seen + i, 0xFF) end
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
-- Fill or clear a whole pocket. A pocket with no free slot and no stack of the reward item is
-- what the game's own CheckBagHasSpace calls full.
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

-- Walk up to the researcher, press A and page the whole conversation, collecting every distinct
-- string the script expands. Returns the joined transcript.
-- `mash` drives the scene with a seeded key stream instead of plain A. Start is left out of it on
-- purpose: it dismisses an assert screen, which would hide the very crash the mash is looking for.
local MASH_KEYS = { "A", "B", "Select", "Up", "Down", "Left", "Right", "L", "R" }
local function talk(tag, mash)
  if not F.check(tag .. ": walked to the researcher", F.leg(TALK_X, TALK_Y), where()) then return "" end
  F.face("Down")
  F.w8(S.gStringVar4, 0xFF)
  local seen, order, shot = {}, {}, false
  -- One A to start him, then wait for his script to take control. Pressing A again while the
  -- player is free would simply talk to him a second time and fold two visits into one reading.
  F.press("A", 2)
  for _ = 1, 180 do if not hasControl() then break end; F.idle(1) end
  local calm = 0
  for i = 1, 4000 do
    if i % 16 == 0 and F.reportCrash(tag) then break end
    local t = decode(S.gStringVar4)
    if #t > 2 and not seen[t] then seen[t] = true; order[#order + 1] = t end
    if t:find("This document certifies", 1, true) and not shot then
      shot = true; F.idle(90); F.shot(tag .. "_diploma")
    end
    if hasControl() then
      calm = calm + 1; F.idle(1)
    elseif mash then
      calm = 0
      if i % 6 == 0 then F.press(MASH_KEYS[math.random(#MASH_KEYS)], 2) else F.idle(1) end
    else
      calm = 0
      if i % 24 == 0 then F.press("A", 2) else F.idle(1) end
    end
    if calm >= 60 then break end
  end
  joypad.set({})
  local said = table.concat(order, " | ")
  F.L("  " .. tag .. ": " .. said)
  F.shot(tag)
  for _ = 1, 60 do if hasControl() then break end; F.press("B", 2); F.idle(20) end
  F.check(tag .. ": control returns and the field is walkable", hasControl() and F.ensureFree(), where())
  return said
end

F.run(function()
  if not F.boot(HUB) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  local sx, sy = F.pos()
  F.L(string.format("  spawn %d/%d (%d,%d)", F.grp(), F.mapn(), sx, sy))
  -- The crest is north of the hall. Come down the researcher's own column: (12,8) is wall and he
  -- stands on (12,7), so his only approach tile is (12,6) from above.
  F.check("walked to the hub's main hall",
    F.route({ { TALK_X, sy }, { TALK_X, TALK_Y } }, "approach"), where())
  for _, f in ipairs({ FLAG_DEX_REWARD_1, FLAG_DEX_REWARD_2, FLAG_DEX_REWARD_3 }) do clearFlag(f) end

  -- 1. Below the first milestone: the progress line, no reward, no flag.
  setCaught(149)
  fillPocket(POCKET_ITEMS, nil)
  local t = talk("under150")
  F.check("under 150: he quotes the caught count", t:find("149", 1, true) ~= nil, t)
  F.check("under 150: he names all three milestones",
    t:find("150", 1, true) and t:find("300", 1, true) and t:find("POK", 1, true) ~= nil, t)
  F.check("under 150: no reward handed over", qty(ITEM_PP_MAX) == 0 and flag(FLAG_DEX_REWARD_1) == 0)

  -- 2. Tier 1 at exactly 150.
  setCaught(150)
  t = talk("tier1")
  F.check("tier 1: he says 150 species caught", t:find("150 species", 1, true) ~= nil, t)
  F.check("tier 1: a PP MAX arrives", qty(ITEM_PP_MAX) == 1, "qty " .. qty(ITEM_PP_MAX))
  F.check("tier 1: the explanation names PP MAX", t:find("PP MAX", 1, true) ~= nil, t)
  F.check("tier 1: FLAG_DEX_REWARD_1 is set", flag(FLAG_DEX_REWARD_1) == 1)

  -- 3. Claimed tier 1, still short of 300: back to the progress line, nothing more given.
  setCaught(299)
  t = talk("under300")
  F.check("under 300: he quotes the caught count", t:find("299", 1, true) ~= nil, t)
  F.check("under 300: no second reward", qty(ITEM_MASTER_BALL) == 0 and flag(FLAG_DEX_REWARD_2) == 0)

  -- 4. Tier 2 at exactly 300.
  setCaught(300)
  t = talk("tier2")
  F.check("tier 2: he says 300 species", t:find("300 species", 1, true) ~= nil, t)
  F.check("tier 2: a MASTER BALL arrives", qty(ITEM_MASTER_BALL) == 1, "qty " .. qty(ITEM_MASTER_BALL))
  F.check("tier 2: the explanation names MASTER BALL", t:find("MASTER BALL", 1, true) ~= nil, t)
  F.check("tier 2: FLAG_DEX_REWARD_2 is set", flag(FLAG_DEX_REWARD_2) == 1)

  -- 5. Tier 3 with a full Items pocket: refused, and the flag stays clear so it can be claimed.
  catchEverything()
  fillPocket(POCKET_ITEMS, ITEM_POTION)
  t = talk("tier3_bagfull")
  F.check("tier 3, bag full: he says the BAG is full", t:find("BAG is full", 1, true) ~= nil, t)
  F.check("tier 3, bag full: no RARE CANDY slipped through", qty(ITEM_RARE_CANDY) == 0)
  F.check("tier 3, bag full: FLAG_DEX_REWARD_3 stays clear", flag(FLAG_DEX_REWARD_3) == 0)

  -- 6. Tier 3 with room: 10 RARE CANDY and the diploma the text promises.
  fillPocket(POCKET_ITEMS, nil)
  t = talk("tier3")
  F.check("tier 3: he says the POKeDEX is complete", t:find("complete", 1, true) ~= nil, t)
  F.check("tier 3: ten RARE CANDY arrive", qty(ITEM_RARE_CANDY) == 10, "qty " .. qty(ITEM_RARE_CANDY))
  F.check("tier 3: FLAG_DEX_REWARD_3 is set", flag(FLAG_DEX_REWARD_3) == 1)
  F.check("tier 3: he promises his DIPLOMA", t:find("DIPLOMA", 1, true) ~= nil, t)
  F.check("tier 3: the promised diploma is shown", t:find("This document certifies", 1, true) ~= nil, t)
  F.check("tier 3: the diploma certifies the NATIONAL POKeDEX",
    (t:match("completed your (%u+) POK") or "") == "NATIONAL", t)

  -- 7. Every tier claimed: the closing line, and nothing is handed over twice.
  local before = { qty(ITEM_PP_MAX), qty(ITEM_MASTER_BALL), qty(ITEM_RARE_CANDY) }
  t = talk("alldone")
  F.check("all claimed: he says every reward is already yours",
    t:find("already yours", 1, true) ~= nil, t)
  F.check("all claimed: he hands over nothing a fourth time",
    qty(ITEM_PP_MAX) == before[1] and qty(ITEM_MASTER_BALL) == before[2]
      and qty(ITEM_RARE_CANDY) == before[3],
    string.format("%d/%d/%d -> %d/%d/%d", before[1], before[2], before[3],
      qty(ITEM_PP_MAX), qty(ITEM_MASTER_BALL), qty(ITEM_RARE_CANDY)))

  -- 8. The whole tier-3 scene again under a seeded key mash, which is the hostile way into the
  --    diploma's own screen: it must still hand over exactly ten candies, set its flag once and
  --    give the player back a walkable field.
  clearFlag(FLAG_DEX_REWARD_3)
  fillPocket(POCKET_ITEMS, nil)
  F.L("  mash seed " .. SEED)
  t = talk("tier3_mash", true)
  F.check("tier 3 mashed: no crash screen", F.crashScreen() == nil, tostring(F.crashScreen()))
  F.check("tier 3 mashed: the diploma is still shown",
    t:find("This document certifies", 1, true) ~= nil, t)
  F.check("tier 3 mashed: exactly ten RARE CANDY, once", qty(ITEM_RARE_CANDY) == 10,
    "qty " .. qty(ITEM_RARE_CANDY))
  F.check("tier 3 mashed: FLAG_DEX_REWARD_3 is set", flag(FLAG_DEX_REWARD_3) == 1)
  F.finish()
end)
