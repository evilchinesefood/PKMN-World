-- The lottery's top prize, a MASTER BALL for a full five-digit match, when the Poke Balls pocket
-- cannot take it.
--
-- PickLotteryCornerTicket pays sLotteryPrizes[3] (MASTER BALL) when every digit of the winning
-- number matches a Pokemon's ID, and both counters then `giveitem` it. A Balls pocket full of
-- 999-stacks refuses the add, and the clerk is supposed to hold the prize until the player makes
-- room (VAR_RADIO_TOWER_POKELOT_PRIZE_ITEM in Goldenrod, VAR_POKELOT_PRIZE_ITEM in Lilycove, each
-- its own since the counters were split). A silent drop here is the Oak's-five-Poke-Balls class of
-- bug (#460 and its neighbours), so both counters are played full and then with room.
--
-- Scenarios (`PW_LOTTO_ONLY=<name>` runs one):
--   radio    - Goldenrod Radio Tower: draw with every Balls slot at 999 (the prize must be held and
--              named, not dropped), free one slot, talk again and collect the MASTER BALL.
--   lilycove - the same at the Lilycove Department Store, whose counter keeps its own vars.
--
-- Setup: a debug team, the winning number set to the lead's own ID (the draw is random daily, and
-- the clerk's own `dotimebasedevents` is run first with a declined draw so the roll cannot clobber
-- it), and the Balls pocket filled in RAM. The walk, both conversations and every Yes are real
-- input, and the counts are read back out of the bag.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/LotteryMasterBallFullBalls.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "LotteryMasterBallFullBalls")

local HUB = 100
local RADIO_TOWER_1F = { 84, 18 }
local DEPT_STORE_1F = { 13, 16 }
local POCKET_POKE_BALLS = 1
local ITEM_POKE_BALL, ITEM_MASTER_BALL = 1, 4
local VAR_POKELOT_RND1 = 0x404B
local VAR_POKELOT_PRIZE_ITEM = 0x4045          -- Lilycove
local VAR_RADIO_TOWER_POKELOT_PRIZE_ITEM = 0xA0E0  -- Goldenrod (Johto bank)
local FLAG_DAILY_RADIO_TOWER_PICKED_LOTO = 0xA0B
local FLAG_DAILY_PICKED_LOTO_TICKET = 0xA12
local CONTEXT_RUNNING = 0
local MON_OT_ID = 4                            -- struct BoxPokemon.otId, plaintext
local ONLY = os.getenv("PW_LOTTO_ONLY")

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function flagGet(id) return (F.r8(F.sb1() + S.SaveBlock1.flags + id // 8) >> (id % 8)) & 1 == 1 end
local function setVar(v, val) F.w16(F.sb1() + S.SaveBlock1.vars + (v - 0x4000) * 2, val) end
local function getVar(v) return F.r16(F.sb1() + S.SaveBlock1.vars + (v - 0x4000) * 2) end
local function getJohtoVar(v) return F.r16(F.sb3() + S.SaveBlock3.regionVars + (v - 0xA000) * 2) end
local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function warp(m, w, tag)
  local gh, gt, go = d(m[1]); local mh, mt, mo = d(m[2]); local wh, wt, wo = d(w)
  return F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, m[1], m[2], tag)
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function key() return F.r16(F.sb2() + S.SaveBlock2.encryptionKey) end
local function slotAddr(i) return F.r32(S.gBagPockets + POCKET_POKE_BALLS * S.BagPocket.stride) + i * 4 end
local function ballCount(id)
  local n = 0
  for i = 0, F.pocketCap(POCKET_POKE_BALLS) - 1 do
    if F.r16(slotAddr(i)) == id then n = n + (F.r16(slotAddr(i) + 2) ~ key()) end
  end
  return n
end
local function freeSlots()
  local n = 0
  for i = 0, F.pocketCap(POCKET_POKE_BALLS) - 1 do
    if F.r16(slotAddr(i)) == 0 then n = n + 1 end
  end
  return n
end
-- Every slot a full 999-stack: the pocket can take nothing more, not even one ball.
local function fillBalls()
  for i = 0, F.pocketCap(POCKET_POKE_BALLS) - 1 do
    F.w16(slotAddr(i), ITEM_POKE_BALL)
    F.w16(slotAddr(i) + 2, 999 ~ key())
  end
end
local function emptyLastSlot()
  local i = F.pocketCap(POCKET_POKE_BALLS) - 1
  F.w16(slotAddr(i), 0)
  F.w16(slotAddr(i) + 2, 0 ~ key())
end

local CH = { [0x00] = " ", [0x1B] = "e", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-", [0xB0] = "...",
             [0xB8] = ",", [0xB4] = "'", [0xFE] = " ", [0xFA] = " ", [0xFB] = " " }
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
local function text()
  local t = {}
  for i = 0, 400 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    t[#t + 1] = CH[c] or "#"
  end
  return (table.concat(t):gsub("%s+", " "))
end

local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end
local function drain(tries)
  for i = 1, tries or 40 do
    F.press("B", 3); F.idle(20)
    if i % 5 == 0 and F.ensureFree() then return true end
  end
  return F.ensureFree()
end
local function debugAction(path, tag)
  F.dbg(); F.idle(60)
  for i, row in ipairs(path) do
    tapDown(row); F.press("A", 3); F.idle(i == #path and 240 or 60)
  end
  if not drain(20) then F.L("  debug action " .. tag .. " did not return to the field") return false end
  return true
end

-- Talk and answer everything with A (Yes on a Yes/No), collecting each distinct line.
local function talkYes(dir, tag)
  local lines, last = {}, text()
  F.face(dir)
  F.press("A", 2)
  for _ = 1, 600 do
    local t = text()
    if t ~= last and t ~= "" then last = t; lines[#lines + 1] = t; F.L("  " .. tag .. " text: " .. t) end
    if hasControl() and #lines > 0 then break end
    F.press("A", 2); F.idle(12)
  end
  drain(10)
  F.shot(tag)
  return lines
end
-- Talk and decline: B pages the message and answers NO, so the draw is not spent.
local function talkNo(dir, tag)
  F.face(dir)
  F.press("A", 2)
  for _ = 1, 200 do
    if hasControl() then break end
    F.press("B", 2); F.idle(12)
  end
  drain(10)
  return hasControl()
end

local function said(lines, needle)
  needle = needle:lower()
  for _, t in ipairs(lines) do if t:lower():find(needle, 1, true) then return t end end
  return nil
end

local function counter(tag, map, walk, dir, dailyFlag, readPrize)
  if not F.check(tag .. ": warped in", warp(map, 0, tag), where()) then return end
  F.idle(30)
  if not F.check(tag .. ": walked to the lottery counter", F.route(walk, tag .. "_walk"), where()) then return end
  -- The clerk's own dotimebasedevents runs on this declined draw, so the day roll cannot land on
  -- the winning number set below.
  F.check(tag .. ": the draw can be declined", talkNo(dir, tag .. "_decline"), where())
  F.check(tag .. ": declining does not spend the day", not flagGet(dailyFlag))

  local otLow = F.r32(S.gParties + MON_OT_ID) & 0xFFFF
  setVar(VAR_POKELOT_RND1, otLow)
  fillBalls()
  local master0 = ballCount(ITEM_MASTER_BALL)
  F.check(tag .. ": the Balls pocket has no room", freeSlots() == 0 and master0 == 0,
    string.format("free=%d master=%d", freeSlots(), master0))

  local lines = talkYes(dir, tag .. "_draw_full")
  F.check(tag .. ": the ticket matches all five digits",
    said(lines, "all five") ~= nil or said(lines, "five digits") ~= nil,
    "number=" .. getVar(VAR_POKELOT_RND1) .. " ot=" .. otLow)
  F.check(tag .. ": the MASTER BALL is named as the prize", said(lines, "MASTER BALL") ~= nil, "")
  F.check(tag .. ": a full pocket is told so, not left silent", said(lines, "no room") ~= nil
    or said(lines, "No room") ~= nil or said(lines, "BAG is full") ~= nil, "")
  F.check(tag .. ": no MASTER BALL was conjured into the full pocket", ballCount(ITEM_MASTER_BALL) == 0,
    "master=" .. ballCount(ITEM_MASTER_BALL))
  F.check(tag .. ": the clerk holds the prize", readPrize() == ITEM_MASTER_BALL, "prize=" .. readPrize())

  emptyLastSlot()
  local lines2 = talkYes(dir, tag .. "_collect")
  F.check(tag .. ": the held MASTER BALL is handed over once there is room",
    ballCount(ITEM_MASTER_BALL) == 1, "master=" .. ballCount(ITEM_MASTER_BALL))
  F.check(tag .. ": the clerk stops holding it", readPrize() == 0, "prize=" .. readPrize())
  F.check(tag .. ": collecting says what was held", said(lines2, "holding") ~= nil
    or said(lines2, "MASTER BALL") ~= nil, "")
  F.check(tag .. ": control returns", hasControl(), where())
end

local SCENARIOS = {
  { "radio", function()
      counter("radio", RADIO_TOWER_1F, { { 9, 6 }, { 19, 6 }, { 19, 8 } }, "Down",
        FLAG_DAILY_RADIO_TOWER_PICKED_LOTO, function() return getJohtoVar(VAR_RADIO_TOWER_POKELOT_PRIZE_ITEM) end)
    end },
  { "lilycove", function()
      counter("lilycove", DEPT_STORE_1F, { { 8, 4 }, { 10, 4 } }, "Up",
        FLAG_DAILY_PICKED_LOTO_TICKET, function() return getVar(VAR_POKELOT_PRIZE_ITEM) end)
    end },
}

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  F.check("setup: debug Set Party ran", debugAction({ 2, 9 }, "set_party") and F.r8(S.gPartiesCount) >= 1,
    "count=" .. F.r8(S.gPartiesCount))
  for _, sc in ipairs(SCENARIOS) do
    if not ONLY or ONLY == sc[1] then sc[2]() end
  end
  F.check("no crash", not F.crashScreen())
  F.finish()
end)
