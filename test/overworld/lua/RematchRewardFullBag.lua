-- A Battle Net rematch reward with the Items pocket full, then with room.
--
-- BattleNet_EventScript_OnLeaderRematchWin (data/scripts/battle_net.inc) pays every Hard rematch
-- win a shard and, once per leader, a Mega Stone. With no room the shard is forfeited and the stone
-- is held: its flag stays clear so the next win gives it. No suite played that branch. Roxanne's
-- Hard rematch (a Green Shard, then the Aggronite) is fought twice by real input, the first time
-- with every Items slot taken and the second with two slots free. Every message is read from
-- gStringVar4 with its case kept.
--
-- First win: the forfeit line and the held-stone line are shown, the held line names the BATTLE NET
-- as its 19 other lines do, nothing is added and the stone flag stays clear. Second win: one Green
-- Shard and the Aggronite are added, the flag is set and no held line is shown.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/RematchRewardFullBag.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "RematchRewardFullBag")

local HUB_GROUP = 100
local CONTEXT_RUNNING = 0
local FLAG_HOENN_CHAMPION = 0xA4A
local TRAINER_FLAGS_START = 0x500
local ROXANNE = 265
local ROXANNE_FLAGS = { 0xA5, 0x4F0, 0x94F, TRAINER_FLAGS_START + ROXANNE }
local GYM = { g = 11, m = 3, x = 5, y = 3 }
local FLAG_ROXANNE_STONE = 0xD7C                     -- FLAG_BNET_STONE_BASE + 0
local GREEN_SHARD, AGGRONITE = 151, 319
local VAR_DIFFICULTY, DIFFICULTY_HARD = 0x40F8, 2

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + id // 8, 1 << (id % 8)
  if on == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function var(id) return F.r16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end

-- ---- the Items pocket ---------------------------------------------------------------------------
local function key16() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function pocketPtr() return F.r32(S.gBagPockets) end
local function qty(id)
  local n, ptr = 0, pocketPtr()
  for s = 0, F.pocketCap(0) - 1 do
    if F.r16(ptr + s * 4) == id then n = n + (F.r16(ptr + s * 4 + 2) ~ key16()) end
  end
  return n
end
local function setSlot(i, id, n)
  local ptr = pocketPtr()
  F.w16(ptr + i * 4, id); F.w16(ptr + i * 4 + 2, id == 0 and 0 or (n ~ key16()))
end
-- Every slot holds one of a distinct filler item, none of them the shard or the stone.
local function fillPocket()
  local id = 28
  for i = 0, F.pocketCap(0) - 1 do
    while id == GREEN_SHARD or id == AGGRONITE do id = id + 1 end
    setSlot(i, id, 1); id = id + 1
  end
end
local function freeSlots()
  local n, ptr = 0, pocketPtr()
  for s = 0, F.pocketCap(0) - 1 do if F.r16(ptr + s * 4) == 0 then n = n + 1 end end
  return n
end

-- ---- what the game says, case kept --------------------------------------------------------------
local PUNCT = { [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xB4] = "'", [0xB8] = "," }
local function shown()
  local out = {}
  for i = 0, 239 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    if c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    else out[#out + 1] = PUNCT[c] or " " end
  end
  return (table.concat(out):gsub("%s+", " "))
end
local function saidAny(said, text)
  for _, s in ipairs(said) do if s:find(text, 1, true) then return s end end
  return nil
end

-- ---- setup --------------------------------------------------------------------------------------
local function setParty()
  F.dbg(); F.idle(60)
  for _ = 1, 2 do F.press("Down", 3); F.idle(16) end
  F.press("A", 3); F.idle(60)
  for _ = 1, 9 do F.press("Down", 3); F.idle(16) end
  F.press("A", 3); F.idle(180)
  for _ = 1, 6 do F.press("B", 3); F.idle(20) end
end
local function warpToGym()
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(GYM.g)); F.spin(d(GYM.m))
    F.press("A", 2)
    for _ = 1, 400 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, GYM.x)
      F.w16(S.sWarpDestination + 6, GYM.y)
      F.idle(1)
      local px, py = F.pos()
      if F.ow() and F.grp() == GYM.g and F.mapn() == GYM.m and px == GYM.x and py == GYM.y then
        F.idle(120)
        for i = 1, 900 do
          if hasControl() then break end
          if i % 20 == 0 then F.press("B", 2) else F.idle(1) end
        end
        return true
      end
    end
    F.bOut(5)
  end
  F.shot("warpfail")
  return false
end

local function koFoes()
  for i = 0, 5 do F.w16(S.gParties + 6 * S.Pokemon.size + i * S.Pokemon.size + S.Pokemon.hp, 0) end
  F.w16(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.hp, 0)
end

-- Talk to Roxanne, answer YES to her rematch, win it and page every line after it with A.
local function rematch(tag)
  F.face("Up")
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  local said, last, prompted, battled, inBattle, outcome, calm, shot = {}, nil, false, false, 0, nil, 0, false
  for f = 1, 20000 do
    local s = shown()
    if s ~= last then last = s; if #s > 0 then said[#said + 1] = s end end
    if not shot and s:find("holding", 1, true) then shot = true; F.idle(200); F.shot(tag .. "_held_line") end
    if F.taskLive(S.Task_HandleYesNoInput) and not prompted then
      prompted = true
      F.idle(20); F.press("A", 2)
    end
    if not F.ow() and F.battlers() > 0 then
      battled = true
      inBattle = inBattle + 1
      if inBattle > 240 and inBattle % 60 == 0 then koFoes() end
      F.w8(S.gActionSelectionCursor, 0)
    end
    if battled and F.ow() and not outcome then outcome = F.outcome() end
    calm = hasControl() and calm + 1 or 0
    if f > 30 and calm >= 30 then break end
    if f % 600 == 0 and F.reportCrash(tag .. f) then break end
    if calm == 0 and f % 18 == 0 and not F.taskLive(S.Task_HandleYesNoInput) then F.press("A", 2) else F.idle(1) end
  end
  F.L("  " .. tag .. " said: " .. table.concat(said, " | "))
  return said, prompted and battled and outcome == 1
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.idle(40)
  setParty()
  for _, id in ipairs(ROXANNE_FLAGS) do flag(id, true) end
  flag(FLAG_HOENN_CHAMPION, true)
  flag(FLAG_ROXANNE_STONE, false)
  if not F.check("Roxanne's gym reached", warpToGym(), where()) then F.finish(); return end
  F.check("Hoenn is on the Hard tier", var(VAR_DIFFICULTY) == DIFFICULTY_HARD, "VAR_DIFFICULTY=" .. var(VAR_DIFFICULTY))

  -- First win, no room.
  fillPocket()
  F.check("setup: every Items slot is taken", freeSlots() == 0 and F.pocketCap(0) > 0, "cap=" .. F.pocketCap(0))
  local said, won = rematch("full")
  F.check("full: the Hard rematch is fought and won", won)
  F.check("full: the shard is forfeited and says so",
    saidAny(said, "Your BAG is full, so today's SHARD payout was forfeited.") ~= nil and qty(GREEN_SHARD) == 0,
    "shards=" .. qty(GREEN_SHARD))
  local held = saidAny(said, "is holding a MEGA STONE")
  F.check("full: the stone is held and says so", held ~= nil and qty(AGGRONITE) == 0, tostring(held))
  F.check("full: the held line names the BATTLE NET as its other lines do",
    held ~= nil and held:find("The BATTLE NET is holding a MEGA STONE", 1, true) ~= nil, tostring(held))
  F.check("full: the stone stays claimable", not flag(FLAG_ROXANNE_STONE))
  F.check("full: control returns", hasControl(), where())

  -- Second win, two slots free.
  setSlot(0, 0, 0); setSlot(1, 0, 0)
  said, won = rematch("room")
  F.check("room: the Hard rematch is fought and won", won)
  F.check("room: one Green Shard and the Aggronite are added", qty(GREEN_SHARD) == 1 and qty(AGGRONITE) == 1,
    string.format("shards=%d aggronite=%d", qty(GREEN_SHARD), qty(AGGRONITE)))
  F.check("room: the stone is claimed", flag(FLAG_ROXANNE_STONE))
  F.check("room: no held line", saidAny(said, "is holding a MEGA STONE") == nil)
  F.check("room: control returns", hasControl(), where())
  F.check("no crash screen", not F.crashScreen())
  F.L("  frames " .. emu.framecount())
  F.finish()
end)
