-- Two Island's Move Maniac is the only move tutor in this world that charges for the lesson: one
-- BIG MUSHROOM, or two TINY MUSHROOMs. He is also the only one that charges a choice of fees, and
-- no suite had ever talked to him.
--
-- Two things can go wrong with a fee like this and both are silent. The first is the shape #992
-- and RelearnerDeclineHeartScale found at Fallarbor: the script checks the fee, runs the relearner,
-- and takes the fee on the way back, so a decline that leaves VAR_RESULT stale is billed for a
-- lesson that never happened. The second is the fee the player did not pick: the mushroom
-- multichoice lists "2 TINY MUSHROOMS" on row 0 and "1 BIG MUSHROOM" on row 1, and the switch below
-- it maps case 0 to the tiny pair and case 1 to the big one, so a list written in the other order
-- would quietly bill the wrong mushroom.
--
-- Every talk here is real input. Setup gives the debug party, writes the mushrooms into the Items
-- pocket and warps into the house; the fee gate, the Yes/No, the party chooser, the move list and
-- the mushroom board are all driven with the pad. What must hold every time: the fee leaves the
-- bag only when a move is actually taught, and only the fee the player chose leaves it.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "MoveManiacMushroomFee")

local HUB = 100
local REGION_KANTO = 1
local HOUSE_GROUP, HOUSE_MAP = 65, 1               -- MAP_TWO_ISLAND_HOUSE
local MANIAC = { 7, 5 }
local STAND = { 7, 6 }
local POCKET_ITEMS = 0
local ITEM_TINY_MUSHROOM, ITEM_BIG_MUSHROOM = 137, 138
local CONTEXT_SHUTDOWN = 2

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end

local function key16() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function setSlot(p, s, id, n)
  local ptr = pocketPtr(p)
  F.w16(ptr + s * 4, id); F.w16(ptr + s * 4 + 2, n ~ key16())
end
local function qty(p, id)
  local ptr, cap, n = pocketPtr(p), F.pocketCap(p), 0
  for s = 0, cap - 1 do
    if F.r16(ptr + s * 4) == id then n = n + (F.r16(ptr + s * 4 + 2) ~ key16()) end
  end
  return n
end
local function clearPocket(p)
  for s = 0, F.pocketCap(p) - 1 do setSlot(p, s, 0, 0) end
end
-- The whole fee, both kinds, in one string for a message.
local function fee() return string.format("tiny=%d big=%d", qty(POCKET_ITEMS, ITEM_TINY_MUSHROOM),
  qty(POCKET_ITEMS, ITEM_BIG_MUSHROOM)) end
local function setFee(tiny, big)
  clearPocket(POCKET_ITEMS)
  if tiny > 0 then setSlot(POCKET_ITEMS, 0, ITEM_TINY_MUSHROOM, tiny) end
  if big > 0 then setSlot(POCKET_ITEMS, 1, ITEM_BIG_MUSHROOM, big) end
end

local function message()
  local s = {}
  for i = 0, 220 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    if c >= 0xBB and c <= 0xD4 then s[#s + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then s[#s + 1] = string.char(65 + c - 0xD5)
    elseif c == 0xAC then s[#s + 1] = "?"
    else s[#s + 1] = " " end
  end
  return table.concat(s)
end
local function waitFor(pred, frames)
  for _ = 1, frames // 5 do if pred() then return true end; F.idle(5) end
  return pred()
end

local function warpToCoords(grp, map, x, y, tag)
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(grp)); F.spin(d(map))
    F.press("A", 2)
    for _ = 1, 400 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, x)
      F.w16(S.sWarpDestination + 6, y)
      F.idle(1)
      local px, py = F.pos()
      if F.ow() and F.grp() == grp and F.mapn() == map and px == x and py == y then
        F.idle(120); return true
      end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end

-- Talk to the Maniac and collect every line until the field is back or the budget runs out. The
-- Maniac stands on (7,5) so facing Up from (7,6) can never walk onto his tile.
local function talk(tag, budget)
  F.w8(S.gStringVar4, 0xFF)
  F.face("Up")
  local seen, last = {}, nil
  F.press("A", 2)
  for i = 1, (budget or 700) do
    local t = message():gsub("%s+$", "")
    if t ~= last and t ~= "" then seen[#seen + 1] = t; last = t; F.L("  " .. tag .. ": " .. t) end
    if i > 60 and hasControl() then break end
    if i % 8 == 0 and F.reportCrash(tag) then break end
    joypad.set((i % 30 < 2) and { A = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  F.idle(20)
  F.shot(tag)
  return table.concat(seen, " | ")
end

-- The fee gate: with no acceptable fee the Maniac must never reach a Yes/No, so an A-only talk has
-- to end back on the field with the bag untouched.
local function refused(tag, tiny, big)
  setFee(tiny, big)
  local said = talk(tag, 400)
  F.check(tag .. ": the Maniac asks the player to come back with a mushroom",
    said:find("MUSHROOM", 1, true) ~= nil, said)
  F.check(tag .. ": the bag is untouched",
    qty(POCKET_ITEMS, ITEM_TINY_MUSHROOM) == tiny and qty(POCKET_ITEMS, ITEM_BIG_MUSHROOM) == big, fee())
  F.check(tag .. ": control returns", hasControl(), where())
end

-- Back out of the relearner and the party chooser and return every line seen on the way. Answer by
-- what is on screen: B at "Give up?" says NO and drops straight back onto the move list, so that
-- pair flip-flops forever -- the give-up prompt takes A (YES), the move list and the chooser take B.
local function leave(tag)
  local said, last = {}, nil
  for _ = 1, 600 do
    local m = message():gsub("%s+$", "")
    if m ~= last and m ~= "" then said[#said + 1] = m; last = m end
    if hasControl() then F.idle(20); if hasControl() then break end end
    if F.ow() then F.press("A", 2); F.idle(16)
    elseif m:find("GIVE UP", 1, true) then F.press("A", 2); F.idle(40)
    else F.press("B", 2); F.idle(40) end
  end
  local text = table.concat(said, " | ")
  F.L("  " .. tag .. ": " .. text)
  F.shot(tag)
  return text
end

-- Walk the Maniac's conversation as far as his move list: A through the intro, YES, the party
-- chooser (Left lands on slot 1, Up on the debug Wobbuffet, A opens Select, A takes it).
local function openMoveList(tag)
  F.face("Up"); F.press("A", 2); F.idle(30)
  local chooser = false
  for _ = 1, 300 do
    if not F.ow() then chooser = true; break end
    F.press("A", 2); F.idle(14)
  end
  F.idle(90)
  F.check(tag .. ": YES opens the Pokemon chooser", chooser, string.format("cb2=%08X", F.cb2()))
  for _, k in ipairs({ "Left", "Up", "A", "A" }) do F.press(k, 2); F.idle(45) end
  waitFor(F.ow, 400)
  for _ = 1, 60 do
    if not F.ow() then break end
    F.press("A", 2); F.idle(20)
  end
  F.idle(150)
  F.shot(tag .. "_move_list")
  local open = not F.ow() and message():find("TEACH WHICH") ~= nil
  F.check(tag .. ": the relearner opens on its move list", open, message())
  return open
end

F.run(function()
  if not F.boot(HUB) then F.check("boot to the hub", false); F.finish(); return end
  F.dbg(); F.sel(2); F.sel(9); F.idle(120); F.bOut(3)         -- Party > Set Party: the debug party
  F.w32(S.gCurrentRegion, REGION_KANTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_KANTO)
  local opt = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(opt, (F.r16(opt) & ~7) | 3)                           -- instant text
  if not F.check("warp into the Move Maniac's house",
    warpToCoords(HOUSE_GROUP, HOUSE_MAP, STAND[1], STAND[2], "house"), where()) then F.finish(); return end

  -- 1 and 2. The fee gate. An empty bag and a single TINY MUSHROOM are both one short, because the
  --    tiny fee is two; neither may open the lesson.
  refused("no_fee", 0, 0)
  refused("one_tiny", 1, 0)

  -- 3. Both fees held, then the lesson declined at the "Teach X?" prompt. Nothing may be billed.
  setFee(2, 1)
  F.check("the bag holds both fees", qty(POCKET_ITEMS, ITEM_TINY_MUSHROOM) == 2
    and qty(POCKET_ITEMS, ITEM_BIG_MUSHROOM) == 1, fee())
  if F.check("decline: the lesson reaches the move list", openMoveList("decline")) then
    F.press("A", 2)
    -- "TEACH WHICH MOVE" is the list header already on screen, so the prompt is the other one.
    local asked = waitFor(function()
      local m = message()
      return m:find("TEACH ", 1, true) ~= nil and m:find("TEACH WHICH", 1, true) == nil
    end, 240)
    F.idle(120)
    F.shot("decline_prompt")
    F.check("decline: the relearner asks to teach the move", asked, message())
    for _ = 1, 5 do
      if F.mcur() == 1 then break end
      F.press("Down", 2); F.idle(20)
    end
    F.check("decline: the cursor is on NO", F.mcur() == 1, "cursor=" .. F.mcur())
    F.press("A", 2); F.idle(120)
    local text = leave("decline_back")
    F.check("decline: control returns to the field", hasControl(), where())
    F.check("decline: no mushroom was handed over", text:find("HANDED OVER", 1, true) == nil, text)
    F.check("decline: both fees are still in the bag",
      qty(POCKET_ITEMS, ITEM_TINY_MUSHROOM) == 2 and qty(POCKET_ITEMS, ITEM_BIG_MUSHROOM) == 1, fee())
  end

  -- 4. The same bag, the lesson taken, and the BIG MUSHROOM chosen from the fee board. Row 0 of
  --    that board reads "2 TINY MUSHROOMS" and row 1 "1 BIG MUSHROOM", so picking row 1 must take
  --    the one big mushroom and leave the pair of tiny ones alone.
  if F.check("pay_big: the lesson reaches the move list", openMoveList("pay_big")) then
    F.press("A", 2)
    waitFor(function()
      local m = message()
      return m:find("TEACH ", 1, true) ~= nil and m:find("TEACH WHICH", 1, true) == nil
    end, 240)
    F.idle(120)
    F.check("pay_big: the cursor starts on YES", F.mcur() == 0, "cursor=" .. F.mcur())
    F.press("A", 2)
    -- Back to the field through the lesson. A debug party mon with four moves would be asked
    -- which to forget first; A-mashing answers that too, and only the fee is under test here.
    for _ = 1, 150 do
      if F.ow() then break end
      F.press("A", 2); F.idle(20)
    end
    F.idle(60)
    local picked = F.pick(1, "mushroom_board", 20)
    F.shot("pay_big_board")
    F.check("pay_big: the fee board offers the big mushroom on row 1", picked, message())
    local text = leave("pay_big_back")
    F.check("pay_big: the Maniac says he took the big mushroom",
      text:find("BIG MUSHROOM", 1, true) ~= nil, text)
    F.check("pay_big: exactly the one big mushroom left the bag",
      qty(POCKET_ITEMS, ITEM_BIG_MUSHROOM) == 0, fee())
    F.check("pay_big: the two tiny mushrooms the player did not pick are still there",
      qty(POCKET_ITEMS, ITEM_TINY_MUSHROOM) == 2, fee())
    F.check("pay_big: control returns to the field", hasControl(), where())
  end

  F.check("the field is walkable", F.ensureFree(), where())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
