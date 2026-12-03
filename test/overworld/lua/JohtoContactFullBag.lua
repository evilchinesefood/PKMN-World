-- Wade's daily Berry (Route 31) and Liz's rematch Lemonade (Route 32) against a full Bag pocket.
--
-- Wade: beaten and registered on an earlier day, Berries pocket full of other Berries. Talking to
-- him must leave the day's Berry with him (no daily flag, nothing added), and after one slot is
-- freed the next talk must hand over exactly one Berry and use the day up. Then each of his four
-- Berries in turn is the only one with room (its own stack): the day's Berry is one Berry, so once
-- he has kept it for want of room, more talks that day must not hand over a different one.
-- Liz: beaten and registered on an earlier day, Items pocket full. The real rematch is won, the
-- Lemonade must stay waiting behind its flag with today's battle used up, a second talk must not
-- start another battle or add anything, and once a slot is free the next talk hands over exactly
-- one Lemonade and a further talk hands over nothing.
-- The pockets are filled by setup writes; every talk, answer and battle is real input.
-- Run: test/overworld/mgba-run.sh test/overworld/lua/JohtoContactFullBag.lua pokemonworld.gba

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "JohtoContactFullBag")

local ROUTE30, ROUTE31, ROUTE32 = { 75, 3 }, { 75, 4 }, { 75, 5 }
local SPECIES_JOLTEON, MOVE_THUNDERBOLT = 135, 85
local VARS_START, VAR_REPEL_STEP_COUNT = 0x4000, 0x4021
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local FLAG_JOHTO_BASE = 0x6000
local FLAG_HAS_MATCH_CALL, FLAG_ADDED_MATCH_CALL_TO_POKENAV = 0x12F, 0x130
local FLAG_MOM_VISITED, FLAG_HIDE_ROUTE_30_NPCS = 24612, 24587
local FLAG_CONTACT_JOEY, FLAG_CONTACT_WADE, FLAG_CONTACT_LIZ, FLAG_CONTACT_LIZ_PRIZE_WAITING = 25188, 25189, 25190, 25191
local FLAG_DAILY_JOEY, FLAG_DAILY_WADE, FLAG_DAILY_LIZ = 2572, 2573, 2574
local TRAINER_FLAGS_START, TRAINER_JOEY, TRAINER_LIZ = 1280, 1060, 861
local JOHTO_EXT_TRAINER_ID_OFFSET, TRAINER_WADE = 1727, 1732

local TRACE = os.getenv("PW_CONTACT_TRACE") == "1"
local SHOT_FRAME = 110
local CALM_FRAMES = 200 -- a battle transition leaves the field idle for a while before the battle

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function mapIs(m) return F.grp() == m[1] and F.mapn() == m[2] end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function flagAddr(id)
  if id >= FLAG_JOHTO_BASE then return F.sb3() + S.SaveBlock3.johtoFlags + ((id - FLAG_JOHTO_BASE) // 8), id % 8 end
  return F.sb1() + S.SaveBlock1.flags + id // 8, id % 8
end
local function flagGet(id) local a, b = flagAddr(id); return (F.r8(a) >> b) & 1 == 1 end
local function flagSet(id, on)
  local a, b = flagAddr(id)
  local v = F.r8(a)
  F.w8(a, on and (v | (1 << b)) or (v & ~(1 << b) & 0xFF))
end
local function wadeBeaten(on)
  local bit = TRAINER_WADE - JOHTO_EXT_TRAINER_ID_OFFSET
  local a = F.sb3() + S.SaveBlock3.johtoTrainerFlags + bit // 8
  local v = F.r8(a)
  F.w8(a, on and (v | (1 << (bit % 8))) or (v & ~(1 << (bit % 8)) & 0xFF))
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  F.idle(20)
end
local function giveMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 3) | (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, 0)
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function scriptWarp(map, x, y)
  local b = { 0x39, map[1], map[2], 0xFF }; le16(b, x); le16(b, y)
  b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 900 do
    F.idle(1)
    if mapIs(map) and (hasControl() or not F.ow()) then
      F.w16(F.sb1() + S.SaveBlock1.vars + (VAR_REPEL_STEP_COUNT - VARS_START) * 2, 250)
      return true
    end
  end
  return false
end

-- Face the trainer and talk; A answers every prompt (Yes) and picks the first move in a battle.
-- Returns whether a battle was fought before control came back.
local function talk(tag, shotName)
  local battled, calm, last = false, 0, ""
  F.idle(30)
  -- Unless the trainer has already spotted the player, start the talk and make sure it started.
  local function scriptActive() return F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN or not F.ow() end
  for _ = 1, 8 do
    if scriptActive() then break end
    F.face("Up"); F.idle(10); F.press("A", 2)
    for _ = 1, 30 do if scriptActive() then break end F.idle(1) end
  end
  F.check(tag .. ": the trainer answers", scriptActive(), where())
  for i = 1, 20000 do
    local state = string.format("ow=%s lock=%d ctx=%d", tostring(F.ow()), F.r8(S.sLockFieldControls),
      F.r8(S.sGlobalScriptContextStatus))
    if TRACE and state ~= last then F.L(string.format("    %s frame %d: %s", tag, i, state)); last = state end
    if not F.ow() then battled = true end
    if i == SHOT_FRAME and shotName then F.shot(shotName) end
    if hasControl() then
      calm = calm + 1
      if calm >= CALM_FRAMES then break end
      F.idle(1)
    else
      calm = 0
      -- Let the first page print in full for the screenshot before answering.
      if i % 12 == 0 and (i > SHOT_FRAME or not shotName) then F.press("A", 2) else F.idle(1) end
    end
    if i % 600 == 0 and F.reportCrash(tag) then break end
  end
  F.idle(20)
  if not F.check(tag .. ": control returns", hasControl(), where()) then F.shot(tag:gsub("%W", "_") .. "_stuck") end
  return battled
end

local POCKET_ITEMS, POCKET_BERRIES = 0, 3
local ITEM_POTION, ITEM_LEMONADE, ITEM_RAZZ_BERRY = 28, 37, 529
local WADE_BERRIES = { 514, 516, 520, 521 } -- Cheri, Pecha, Oran, Persim

local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function key() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
-- Fill every slot of a pocket with one of each item from firstId up, skipping `skip`.
local function fillPocket(p, firstId, skip)
  local ptr, cap, id = pocketPtr(p), F.pocketCap(p), firstId
  for s = 0, cap - 1 do
    if id == skip then id = id + 1 end
    F.w16(ptr + s * 4, id); F.w16(ptr + s * 4 + 2, 1 ~ key())
    id = id + 1
  end
  return cap
end
local function freeLastSlot(p)
  local ptr, cap = pocketPtr(p), F.pocketCap(p)
  F.w16(ptr + (cap - 1) * 4, 0); F.w16(ptr + (cap - 1) * 4 + 2, key())
end
local function quantity(p, id)
  local ptr, n = pocketPtr(p), 0
  for s = 0, F.pocketCap(p) - 1 do
    if F.r16(ptr + s * 4) == id then n = n + (F.r16(ptr + s * 4 + 2) ~ key()) end
  end
  return n
end
local function used(p)
  local ptr, n = pocketPtr(p), 0
  for s = 0, F.pocketCap(p) - 1 do if F.r16(ptr + s * 4) ~= 0 then n = n + 1 end end
  return n
end
local function wadeBerries()
  local n = 0
  for _, id in ipairs(WADE_BERRIES) do n = n + quantity(POCKET_BERRIES, id) end
  return n
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  giveMon(SPECIES_JOLTEON, 10, { MOVE_THUNDERBOLT })
  F.check("setup: a level 10 Jolteon leads", F.r8(S.gPartiesCount) == 1)
  flagSet(FLAG_HAS_MATCH_CALL, true); flagSet(FLAG_ADDED_MATCH_CALL_TO_POKENAV, true)

  F.L("== Wade, Berries pocket full ==")
  wadeBeaten(true); flagSet(FLAG_CONTACT_WADE, true); flagSet(FLAG_DAILY_WADE, false)
  local cap = fillPocket(POCKET_BERRIES, ITEM_RAZZ_BERRY, 0)
  F.check("Wade: the Berries pocket is full of other Berries", used(POCKET_BERRIES) == cap and wadeBerries() == 0, "slots " .. cap)
  F.check("Wade: warped beside the trainer", scriptWarp(ROUTE31, 27, 11), where())
  for round = 1, 2 do
    local battled = talk("Wade full, talk " .. round, "Wade_full_" .. round)
    F.check("Wade full, talk " .. round .. ": no battle", not battled)
    F.check("Wade full, talk " .. round .. ": the Berry stays with him", not flagGet(FLAG_DAILY_WADE))
    F.check("Wade full, talk " .. round .. ": nothing was added", wadeBerries() == 0 and used(POCKET_BERRIES) == cap)
  end
  freeLastSlot(POCKET_BERRIES)
  talk("Wade with room", "Wade_room")
  F.check("Wade with room: exactly one Berry was handed over", wadeBerries() == 1 and used(POCKET_BERRIES) == cap, "got " .. wadeBerries())
  F.check("Wade with room: the day is used up", flagGet(FLAG_DAILY_WADE))
  talk("Wade after the Berry", "Wade_after")
  F.check("Wade after the Berry: no second Berry", wadeBerries() == 1)

  -- Stress pass 13: the day's Berry is one Berry. The pocket is full, and only one of Wade's four Berries
  -- has room, in its own stack. Once he has said he will hold on to today's Berry, more talks on the same
  -- day must not hand over a different one: he only gives it when there is room for the one he holds.
  -- Each of the four Berries takes a turn as the one with room, so on most rounds his Berry has none.
  F.L("== Wade, room for only one of his Berries ==")
  local refusedRounds = 0
  for r, roomId in ipairs(WADE_BERRIES) do
    local tag = "Wade room for " .. roomId
    flagSet(FLAG_DAILY_WADE, false)
    cap = fillPocket(POCKET_BERRIES, ITEM_RAZZ_BERRY, 0)
    local ptr = pocketPtr(POCKET_BERRIES)
    F.w16(ptr, roomId); F.w16(ptr + 2, 1 ~ key())
    F.check(tag .. ": setup", used(POCKET_BERRIES) == cap and wadeBerries() == 1)
    local firstGave
    for t = 1, 6 do
      talk(tag .. ", talk " .. t, t <= 2 and ("Wade_room" .. r .. "_" .. t) or nil)
      local gave = flagGet(FLAG_DAILY_WADE)
      if t == 1 then
        firstGave = gave
        if not gave then refusedRounds = refusedRounds + 1 end
      end
      if gave then
        F.check(tag .. ": a talk after he held the Berry does not hand one over", firstGave,
          "handed over on talk " .. t .. ", talk 1 " .. (firstGave and "gave" or "was refused"))
        F.check(tag .. ": the Berry he gave is the one with room", quantity(POCKET_BERRIES, roomId) == 2 and wadeBerries() == 2)
        break
      end
      F.check(tag .. ", talk " .. t .. ": nothing was added", wadeBerries() == 1 and used(POCKET_BERRIES) == cap)
    end
  end
  F.L("  rounds where today's Berry had no room: " .. refusedRounds)
  F.check("Wade: three of the four rounds found no room for today's Berry", refusedRounds == 3, tostring(refusedRounds))

  F.L("== Liz, Items pocket full ==")
  flagSet(TRAINER_FLAGS_START + TRAINER_LIZ, true); flagSet(FLAG_CONTACT_LIZ, true)
  flagSet(FLAG_DAILY_LIZ, false); flagSet(FLAG_CONTACT_LIZ_PRIZE_WAITING, false)
  cap = fillPocket(POCKET_ITEMS, ITEM_POTION, ITEM_LEMONADE)
  F.check("Liz: the Items pocket is full with no Lemonade", used(POCKET_ITEMS) == cap and quantity(POCKET_ITEMS, ITEM_LEMONADE) == 0, "slots " .. cap)
  F.check("Liz: warped beside the trainer", scriptWarp(ROUTE32, 20, 32), where())
  local battled = talk("Liz full, rematch", nil)
  F.shot("Liz_full_after_rematch")
  F.check("Liz full: the rematch was fought", battled)
  F.check("Liz full: today's battle is used up", flagGet(FLAG_DAILY_LIZ))
  F.check("Liz full: the Lemonade waits", flagGet(FLAG_CONTACT_LIZ_PRIZE_WAITING) and quantity(POCKET_ITEMS, ITEM_LEMONADE) == 0)
  battled = talk("Liz full, second talk", "Liz_full_2")
  F.check("Liz full, second talk: no second battle", not battled)
  F.check("Liz full, second talk: the Lemonade still waits", flagGet(FLAG_CONTACT_LIZ_PRIZE_WAITING) and quantity(POCKET_ITEMS, ITEM_LEMONADE) == 0 and used(POCKET_ITEMS) == cap)
  freeLastSlot(POCKET_ITEMS)
  battled = talk("Liz with room", "Liz_room")
  F.check("Liz with room: exactly one Lemonade, no battle", not battled and quantity(POCKET_ITEMS, ITEM_LEMONADE) == 1)
  F.check("Liz with room: nothing is left waiting", not flagGet(FLAG_CONTACT_LIZ_PRIZE_WAITING))
  battled = talk("Liz after the prize", "Liz_after")
  F.check("Liz after the prize: no second Lemonade or battle", not battled and quantity(POCKET_ITEMS, ITEM_LEMONADE) == 1)

  F.check("no crash screen", not F.reportCrash("end"))
  F.finish()
end)
