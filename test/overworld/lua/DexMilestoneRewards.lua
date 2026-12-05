-- The World Transit hub's Pokedex researcher (RegionHub_EventScript_DexReward): escalating
-- one-time prizes at 150 caught, 300 caught and a complete National Dex.
--
-- Everything the script decides on comes from one number, RegionHub_ScrGetCaughtCount, plus
-- HasAllMons() for the last tier, and every prize is a one-time flag. The things that can go
-- wrong are off-by-one thresholds, a prize handed out twice, a prize lost to a full bag with the
-- claim flag set anyway (the script sets each flag only after a successful give, so a bag-full
-- player must be able to come back), and the order the tiers are offered in when a player
-- qualifies for several at once.
--
-- Played from the hub floor: the researcher stands at (12,7) facing down, approached from (12,8).
-- Each case sets the caught set, walks up, talks, and reads the bag and the three claim flags.
-- The counts are set as dex flags, which is the same state a catch leaves behind, and the
-- researcher is the real NPC script driven with real A presses.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/DexMilestoneRewards.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "DexMilestoneRewards")

local HUB = 100
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local SYSTEM_FLAGS = 0x948
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET = SYSTEM_FLAGS, SYSTEM_FLAGS + 1
local FLAG_WORLD_MAP_BANK = 0xD40
local FLAG_DEX_REWARD_1 = FLAG_WORLD_MAP_BANK + 0x34
local FLAG_DEX_REWARD_2 = FLAG_WORLD_MAP_BANK + 0x35
local FLAG_DEX_REWARD_3 = FLAG_WORLD_MAP_BANK + 0x36
local ITEM_MASTER_BALL, ITEM_PP_MAX, ITEM_RARE_CANDY = 4, 72, 102
local NATIONAL_DEX_COUNT = 1025
local DEX_BYTES = (NATIONAL_DEX_COUNT + 7) // 8
local SPECIES_ZIGZAGOON, MOVE_TACKLE = 288, 33
-- The researcher stands at (12,7) and is the obstacle on his own tile, so he is reached from
-- (12,6) above him; (12,8) below is walkable but unreachable, he blocks the only way down.
local RESEARCHER_X, STAND_Y = 12, 6

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(bytes)
  local buf = S.gStringVar4 + 960
  for i, b in ipairs(bytes) do F.w8(buf + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(2); if hasControl() then break end end
  F.idle(6)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function callnative(fn)
  local b = { 0x23 }; le32(b, fn | 1); b[#b + 1] = 0x02
  runScript(b)
end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, MOVE_TACKLE); le16(b, 0); le16(b, 0); le16(b, 0)
  b[#b + 1] = 0x02
  runScript(b)
end
local function addItem(id, qty) runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }) end
local function removeItem(id, qty) runScript({ 0x45, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }) end

local function flagAddr(n) return F.sb1() + S.SaveBlock1.flags + n // 8 end
local function flagGet(n) return (F.r8(flagAddr(n)) >> (n % 8)) & 1 end
local function setFlag(n) F.w8(flagAddr(n), F.r8(flagAddr(n)) | (1 << (n % 8))) end
local function clearFlag(n) F.w8(flagAddr(n), F.r8(flagAddr(n)) & ~(1 << (n % 8))) end
local function clearRewards()
  clearFlag(FLAG_DEX_REWARD_1); clearFlag(FLAG_DEX_REWARD_2); clearFlag(FLAG_DEX_REWARD_3)
end
local function rewards()
  return string.format("%d%d%d", flagGet(FLAG_DEX_REWARD_1), flagGet(FLAG_DEX_REWARD_2),
    flagGet(FLAG_DEX_REWARD_3))
end
-- Exactly n caught, national numbers 1..n, seen to match.
local function setCaught(n)
  for i = 0, DEX_BYTES - 1 do
    F.w8(F.sb1() + S.SaveBlock1.dexSeen + i, 0)
    F.w8(F.sb1() + S.SaveBlock1.dexCaught + i, 0)
  end
  for d = 1, n do
    for _, base in ipairs({ S.SaveBlock1.dexSeen, S.SaveBlock1.dexCaught }) do
      local a = F.sb1() + base + (d - 1) // 8
      F.w8(a, F.r8(a) | (1 << ((d - 1) % 8)))
    end
  end
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end

local function awaitControl(tag, budget)
  local calm = 0
  for i = 1, budget or 2000 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 15 then return true end
    if calm == 0 and i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  F.shot(tag .. "_nocontrol")
  return hasControl()
end

-- Walk to the tile below the researcher, face him and page the whole conversation through.
local function talk(tag, shoot)
  if not F.check(tag .. ": reached the researcher's tile", F.leg(RESEARCHER_X, STAND_Y)) then return false end
  F.face("Down")
  F.press("A", 2)
  local shots = 0
  for i = 1, 1500 do
    if hasControl() and i > 60 then break end
    if shoot and (i == 40 or i == 150) then shots = shots + 1; F.shot(tag .. "_" .. shots) end
    if i % 24 == 0 then F.press("A", 2) else F.idle(1) end
  end
  local ok = awaitControl(tag .. "_after")
  F.check(tag .. ": control returns after the researcher", ok)
  F.check(tag .. ": no crash screen", not F.crashScreen())
  return ok
end

local function bag()
  return F.itemCount(ITEM_PP_MAX), F.itemCount(ITEM_MASTER_BALL), F.itemCount(ITEM_RARE_CANDY)
end
local function logBag(tag)
  local pp, mb, rc = bag()
  F.L(string.format("  %s: flags=%s PP MAX=%d MASTER BALL=%d RARE CANDY=%d", tag, rewards(), pp, mb, rc))
end

F.run(function()
  if not F.check("boots to the hub", F.boot(HUB)) then F.finish(); return end
  instantText()
  setFlag(FLAG_SYS_POKEMON_GET); setFlag(FLAG_SYS_POKEDEX_GET)
  createMon(SPECIES_ZIGZAGOON, 30)
  callnative(S.EnableNationalPokedex)
  clearRewards()
  awaitControl("setup")

  -- 149 caught: one short of the first milestone.
  setCaught(149)
  talk("at149", true)
  logBag("at149")
  F.check("149 caught claims nothing", rewards() == "000")
  F.check("149 caught gets no PP MAX", F.itemCount(ITEM_PP_MAX) == 0)

  -- 150 caught: the first milestone, exactly on the boundary.
  setCaught(150)
  talk("at150", true)
  logBag("at150")
  F.check("150 caught claims the first tier", flagGet(FLAG_DEX_REWARD_1) == 1)
  F.check("150 caught hands over a PP MAX", F.itemCount(ITEM_PP_MAX) == 1)
  F.check("150 caught claims nothing else", rewards() == "100")

  -- Back for more: the prize is one-time.
  talk("at150_again", true)
  logBag("at150_again")
  F.check("the first tier is not paid twice", F.itemCount(ITEM_PP_MAX) == 1 and rewards() == "100")

  -- 299 caught: one short of the second milestone.
  setCaught(299)
  talk("at299", true)
  logBag("at299")
  F.check("299 caught claims nothing more", rewards() == "100")
  F.check("299 caught gets no MASTER BALL", F.itemCount(ITEM_MASTER_BALL) == 0)

  -- 300 caught: the second milestone.
  setCaught(300)
  talk("at300", true)
  logBag("at300")
  F.check("300 caught claims the second tier", flagGet(FLAG_DEX_REWARD_2) == 1)
  F.check("300 caught hands over a MASTER BALL", F.itemCount(ITEM_MASTER_BALL) == 1)
  F.check("300 caught leaves the last tier unclaimed", rewards() == "110")

  -- A complete National Dex: the last tier.
  setCaught(NATIONAL_DEX_COUNT)
  talk("complete", true)
  logBag("complete")
  F.check("a complete dex claims the last tier", flagGet(FLAG_DEX_REWARD_3) == 1)
  F.check("a complete dex hands over RARE CANDY", F.itemCount(ITEM_RARE_CANDY) == 1)

  -- Every tier claimed: the researcher has nothing left.
  talk("alldone", true)
  logBag("alldone")
  F.check("nothing is handed out once every tier is claimed",
    rewards() == "111" and F.itemCount(ITEM_PP_MAX) == 1 and F.itemCount(ITEM_MASTER_BALL) == 1
    and F.itemCount(ITEM_RARE_CANDY) == 1)

  -- A full bag must lose nothing: the claim flag is only set after a successful give, so the
  -- player can empty a slot and come back for the same prize.
  clearRewards()
  removeItem(ITEM_PP_MAX, 1)
  setCaught(150)
  local cap = F.pocketCap(0)
  local function freeItemSlots()
    local ptr = F.r32(S.gBagPockets)
    local n = 0
    for s = 0, cap - 1 do if F.r16(ptr + s * 4) == 0 then n = n + 1 end end
    return n
  end
  -- Walk the item ids until every Items-pocket slot holds something; ids that belong to another
  -- pocket land there and simply do not count.
  local id = 13
  while freeItemSlots() > 0 and id < 600 do
    -- never the prize itself: a PP MAX already in the bag would stack and the give would
    -- succeed, which is correct behaviour but not the case under test.
    if id ~= ITEM_PP_MAX and id ~= ITEM_MASTER_BALL and id ~= ITEM_RARE_CANDY then addItem(id, 1) end
    id = id + 1
  end
  local free = freeItemSlots()
  F.L(string.format("  bagfull: Items pocket cap=%d free slots=%d last id=%d", cap, free, id - 1))
  F.check("the Items pocket is full before the claim", free == 0)
  talk("bagfull", true)
  logBag("bagfull")
  F.check("a full bag does not consume the first tier", flagGet(FLAG_DEX_REWARD_1) == 0)
  F.check("a full bag hands over no PP MAX", F.itemCount(ITEM_PP_MAX) == 0)

  -- Free one slot: a filler the loop added with quantity 1, not a prize stack.
  local drop = 0
  do
    local ptr = F.r32(S.gBagPockets)
    for s = 0, cap - 1 do
      local iid = F.r16(ptr + s * 4)
      if iid ~= 0 and iid ~= ITEM_PP_MAX and iid ~= ITEM_MASTER_BALL and iid ~= ITEM_RARE_CANDY then
        drop = iid; break
      end
    end
  end
  removeItem(drop, 1)
  F.L(string.format("  bagfreed: dropped item %d, free slots now %d", drop, freeItemSlots()))
  talk("bagfreed", true)
  logBag("bagfreed")
  F.check("the prize is still there after a slot is freed", flagGet(FLAG_DEX_REWARD_1) == 1)
  F.check("the freed slot takes the PP MAX", F.itemCount(ITEM_PP_MAX) == 1)

  F.check("the field is walkable at the end", F.ensureFree())
  F.check("no crash screen at the end", not F.crashScreen())
  F.finish()
end)
