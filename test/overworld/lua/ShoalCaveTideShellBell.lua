-- Shoal Cave's tides and the Shell Bell trade, by real input (stress pass 19, lane trickhouse2).
--
-- The cave's entrance room picks its high or low tide layout on entry from Route 125
-- (UpdateShoalTideFlag reads the clock only when the last warp came from outdoors) and the inner
-- room follows FLAG_SYS_SHOAL_TIDE. The Shell Bell expert by the entrance trades four SHOAL SALT and
-- four SHOAL SHELLS for a SHELL BELL and, since this project, ends his advice with the tide.
--
-- The default run plays both cases in one boot; PW_CASE_NAME=ShoalCaveTide or ShoalCaveShellBell plays one.
-- ShoalCaveTide: the clock is set to 08:56, low tide. The player walks in from
--   Route 125, asks the expert (out), walks to the inner room and picks Shoal Salt 2 while the
--   clock passes 09:00. Back in the entrance room, still at low tide on ground the high tide floods,
--   the room must stay low tide and the expert must still say the tide is out. Out to Route 125 and
--   back in: high tide, he says in. A save there, a soft reset, the clock moved on to 15:30 and
--   Continue keep the high tide room until the next walk in from outside, which gives the low tide.
--   The day then turns: talking to the expert respawns the Shoal items, and the same salt pile is
--   full again and gives a second salt.
-- ShoalCaveShellBell: the trade with 0, 3 and 4 of each ingredient, NO, YES with a seeded mash,
--   and a full Items pocket holding 4/4, 5/5 and 5/4 (the space check counts the slot the
--   ingredients free) and a SHELL BELL already in the pocket.
--
-- Debug setup only reaches scenes: the party, items, flags, the clock (SaveBlock2.localTimeOffset)
-- and warp scripts. Every walk, talk, choice, salt pile, save and reset is real input.
-- PW_SHOAL_SEED seeds the mashes; PW_SHOAL_TEXT sets the text speed (default 3, instant).
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/ShoalCaveTideShellBell.lua pokemonworld.gba
--        [--case-name ShoalCaveTide|ShoalCaveShellBell] --out _pwtest/shoal --timeout 1800

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "ShoalCaveTideShellBell"
local F = require("lib").new(S, CASE)

local SEED = tonumber(os.getenv("PW_SHOAL_SEED") or "") or 19125
local TEXT_SPEED = tonumber(os.getenv("PW_SHOAL_TEXT") or "") or 3

local HUB_GROUP = 100
local ROUTE125 = { g = 0, m = 40 }
local ENTRANCE = { g = 24, m = 46 }
local INNER = { g = 24, m = 47 }
local STAIRS = { g = 24, m = 48 }
local LOWER = { g = 24, m = 49 }
local CAVE_DOOR = { 22, 19 }           -- Route 125 warp into the entrance room

local FLAG_SYS_POKEMON_GET, FLAG_SYS_CLOCK_SET = 0x948, 0x97D
local FLAG_SYS_SHOAL_TIDE, FLAG_SYS_SHOAL_ITEM = 0x982, 0x9A7
local FLAG_RECEIVED_SALT_1 = 0x3B8      -- 1..4 salt, then 1..4 shell
local VAR_REPEL_STEP_COUNT, VAR_DAYS = 0x4021, 0x4040

local ITEM_SHOAL_SALT, ITEM_SHOAL_SHELL, ITEM_SHELL_BELL = 146, 147, 473
local ITEM_SURF_TOOL = 876
local FILLER_ITEM_FIRST = 28
local SPECIES_SWAMPERT, MOVE_SURF = 260, 57

local W = require("livewalk").new(S, F, SEED)
local flagGet, flagSet, varGet, varSet, mapIs, where = W.flagGet, W.flagSet, W.varGet, W.varSet, W.mapIs, W.where
local surfing, hasControl, awaitControl = W.surfing, W.hasControl, W.awaitControl
local clock, clockText, advance, setTime = W.clock, W.clockText, W.advance, W.setTime
local tile, tileText, go, through, legs, stepOne, walkable = W.tile, W.tileText, W.go, W.through, W.legs, W.stepOne, W.walkable
local warpScript, createMon, addItem, setPocket, pocketFree, qty = W.warpScript, W.createMon, W.addItem, W.setPocket, W.pocketFree, W.qty
local said, readFacing, driveSave, softReset = W.said, W.readFacing, W.driveSave, W.softReset
local POCKET_ITEMS = 0

local function layoutId() return F.r16(F.sb1() + 0x32) end   -- SaveBlock1.mapLayoutId (global.h:1224)

-- The entrance room's (19,6) and the inner room's (31,8) are ground at low tide and water at high.
local function entranceHigh() local t = tile(19, 6); return t ~= nil and t.surfable end
local function innerHigh() local t = tile(31, 8); return t ~= nil and t.surfable end

local function counts() return qty(ITEM_SHOAL_SALT), qty(ITEM_SHOAL_SHELL), qty(ITEM_SHELL_BELL) end
local function countText() local a, b, c = counts(); return string.format("salt=%d shell=%d bell=%d", a, b, c) end
-- ingredients plus fillers: full=true fills every other slot
local function stock(salt, shell, bell, full)
  local slots = {}
  if salt > 0 then slots[#slots + 1] = { ITEM_SHOAL_SALT, salt } end
  if shell > 0 then slots[#slots + 1] = { ITEM_SHOAL_SHELL, shell } end
  if bell > 0 then slots[#slots + 1] = { ITEM_SHELL_BELL, bell } end
  if full then
    local id = FILLER_ITEM_FIRST
    while #slots < F.pocketCap(POCKET_ITEMS) do slots[#slots + 1] = { id, 1 }; id = id + 1 end
  end
  setPocket(slots)
end

-- ---- text --------------------------------------------------------------------------------------
-- The Shell Bell expert stands at (18,15); he is talked to from (18,16).
local function talkExpert(tag, answer) return W.talk(18, 16, "Up", tag, answer) end

-- ---- cave walks --------------------------------------------------------------------------------
local function enterFromRoute125(tag)
  if not warpScript(ROUTE125, CAVE_DOOR[1], CAVE_DOOR[2] + 1) then F.check(tag .. ": on Route 125 below the cave", false, where()); return false end
  local ok = through(CAVE_DOOR[1], CAVE_DOOR[2], ENTRANCE, tag .. "_in", "Up")
  F.check(tag .. ": walked into Shoal Cave from Route 125", ok, where())
  F.idle(30)
  return ok
end
local function leaveToRoute125(tag)
  local ok = through(20, 30, ROUTE125, tag .. "_out", "Down")
  F.check(tag .. ": walked out to Route 125", ok, where())
  return ok
end

-- Room-to-room legs (warp tile, the map it leads to, the push an arrow warp needs). Shoal Salt 2 at
-- (14,26) is reached from the inner room's west door, which only the lower room leads to.
local TO_SALT2 = {
  { 38, 15, STAIRS }, { 7, 4, INNER }, { 19, 14, LOWER }, { 2, 6, INNER, "Down" },
}
local SALT2_TO_ENTRANCE = {
  { 15, 19, LOWER }, { 7, 2, INNER }, { 42, 4, STAIRS }, { 3, 12, INNER }, { 34, 29, ENTRANCE, "Down" },
}

local function tideCase()
  setTime(8, 56)
  F.L("clock " .. clockText())
  if not enterFromRoute125("low") then return end
  F.check("low: 08:5x picks the low tide entrance room", not entranceHigh() and not flagGet(FLAG_SYS_SHOAL_TIDE),
    string.format("%s high=%s flag=%s layout=%d", clockText(), tostring(entranceHigh()), tostring(flagGet(FLAG_SYS_SHOAL_TIDE)), layoutId()))
  F.shot("low_entrance")
  local p = talkExpert("low_expert")
  F.check("low: the expert with nothing asks for the ingredients and says the tide is out",
    said(p, "Are you planning") and said(p, "The tide's out right now"), table.concat(p, " // "))

  -- into the inner room and on to Shoal Salt 2 (14,26) while the clock passes 09:00
  local inOk = through(19, 5, INNER, "low_inner")
  F.check("low: walked into the inner room", inOk, where())
  if not inOk then return end
  F.check("low: the inner room is at low tide", not innerHigh(), tileText(tile(31, 8)))
  local reached = legs(TO_SALT2, "salt2") and go(14, 25, "salt2")
  F.check("low: walked to the salt pile at (14,26)", reached, where())
  F.face("Down")
  local salt0 = qty(ITEM_SHOAL_SALT)
  local pile = tile(14, 26)
  local sp = readFacing("salt2_take")
  F.check("low: the salt pile gives one SHOAL SALT", qty(ITEM_SHOAL_SALT) == salt0 + 1 and flagGet(FLAG_RECEIVED_SALT_1 + 1),
    countText() .. " " .. table.concat(sp, " // "))
  F.check("low: the pile shrinks", tile(14, 26).id ~= pile.id, tileText(pile) .. " -> " .. tileText(tile(14, 26)))
  F.shot("salt2_taken")
  for _ = 1, 40 do
    local _, h = clock()
    if h >= 9 then break end
    F.idle(600)
  end
  F.L("clock " .. clockText())
  F.check("low: the clock has passed 09:00 inside the cave", select(2, clock()) == 9, clockText())

  -- back to the entrance room: the tide is picked only from outside, so it must still be low
  F.check("high clock: walked back into the entrance room", legs(SALT2_TO_ENTRANCE, "back") and mapIs(ENTRANCE), where())
  local x, y = F.pos()
  local here = tile(x, y)
  F.check("high clock: the entrance room is still the low tide room", not entranceHigh() and not flagGet(FLAG_SYS_SHOAL_TIDE),
    clockText() .. " " .. tileText(tile(19, 6)))
  F.check("high clock: the player stands on ground", here and here.col == 0 and not here.surfable and not surfing(), tileText(here))
  F.shot("high_clock_entrance")
  p = talkExpert("high_clock_expert")
  F.check("high clock: the expert matches the room the player stands in (out)",
    said(p, "The tide's out right now") and not said(p, "The tide's in right now"), table.concat(p, " // "))

  -- out and back in: now the high tide
  if not leaveToRoute125("high") then return end
  local again = through(CAVE_DOOR[1], CAVE_DOOR[2], ENTRANCE, "high_in", "Up")
  F.check("high: walked back in from Route 125", again, where())
  F.check("high: the entrance room is now the high tide room", entranceHigh() and flagGet(FLAG_SYS_SHOAL_TIDE),
    clockText() .. " " .. tileText(tile(19, 6)))
  F.shot("high_entrance")
  p = talkExpert("high_expert")
  F.check("high: with one salt the expert asks for four each and says the tide is in",
    said(p, "If you bring me four each") and said(p, "The tide's in right now"), table.concat(p, " // "))

  -- save at high tide, reset, and the clock moves on to low tide before Continue
  F.check("reset: saved beside the expert", driveSave(), where())
  local sx, sy = F.pos()
  softReset(); F.idle(60)
  local booted = F.boot(nil, true)
  F.check("reset: Continue reaches the field", booted)
  if not booted then return end
  setTime(15, 30)
  F.L("clock " .. clockText())
  x, y = F.pos()
  F.check("reset: Continue stands the player where the save was", mapIs(ENTRANCE) and x == sx and y == sy, where())
  F.check("reset: the room is still the high tide room", entranceHigh() and flagGet(FLAG_SYS_SHOAL_TIDE), tileText(tile(19, 6)))
  F.check("reset: control returns", awaitControl(900), where())
  p = talkExpert("reset_expert")
  F.check("reset: the expert still says the tide is in", said(p, "The tide's in right now"), table.concat(p, " // "))
  if not leaveToRoute125("low2") then return end
  again = through(CAVE_DOOR[1], CAVE_DOOR[2], ENTRANCE, "low2_in", "Up")
  F.check("low2: back in at 15:3x the room is the low tide room", again and not entranceHigh() and not flagGet(FLAG_SYS_SHOAL_TIDE),
    clockText() .. " " .. tileText(tile(19, 6)))
  F.shot("low2_entrance")

  -- the next day: the expert respawns the items and the same pile gives salt again
  advance(24 * 60)
  F.L("clock " .. clockText())
  p = talkExpert("nextday_expert")
  F.check("nextday: talking to the expert respawns the Shoal items", not flagGet(FLAG_RECEIVED_SALT_1 + 1) and not flagGet(FLAG_SYS_SHOAL_ITEM),
    string.format("received2=%s item=%s days=%d", tostring(flagGet(FLAG_RECEIVED_SALT_1 + 1)), tostring(flagGet(FLAG_SYS_SHOAL_ITEM)), varGet(VAR_DAYS)))
  inOk = through(19, 5, INNER, "nextday_inner")
  reached = inOk and legs(TO_SALT2, "salt2_again") and go(14, 25, "salt2_again")
  F.check("nextday: back at the salt pile", reached, where())
  F.check("nextday: the pile is full again", tile(14, 26).id == pile.id, tileText(tile(14, 26)))
  F.face("Down")
  salt0 = qty(ITEM_SHOAL_SALT)
  readFacing("salt2_again_take")
  F.check("nextday: the pile gives another SHOAL SALT", qty(ITEM_SHOAL_SALT) == salt0 + 1, countText())
  readFacing("salt2_again_empty")
  F.check("nextday: a second look finds nothing", qty(ITEM_SHOAL_SALT) == salt0 + 1, countText())
  F.shot("nextday_done")
end

local function trade(tag, salt, shell, bell, full, answer, expect)
  stock(salt, shell, bell, full)
  local free0 = pocketFree()
  local p = talkExpert(tag, answer)
  local a, b, c = counts()
  F.check(string.format("%s: %d/%d%s%s -> %s", tag, salt, shell, bell > 0 and (" +" .. bell .. " bell") or "",
    full and " full pocket" or "", expect.what),
    said(p, expect.text) and a == expect.salt and b == expect.shell and c == expect.bell,
    countText() .. " free0=" .. free0 .. " :: " .. table.concat(p, " // "))
  F.check(tag .. ": control returns", awaitControl(600), where())
  return p
end

local function shellBellCase()
  setTime(12, 0)
  if not enterFromRoute125("bell") then return end
  trade("none", 0, 0, 0, false, nil, { what = "asks for the ingredients", text = "Are you planning", salt = 0, shell = 0, bell = 0 })
  trade("three", 3, 3, 0, false, nil, { what = "asks for four each", text = "If you bring me four each", salt = 3, shell = 3, bell = 0 })
  trade("salt four", 4, 3, 0, false, nil, { what = "asks for four each", text = "If you bring me four each", salt = 4, shell = 3, bell = 0 })
  trade("shell four", 3, 4, 0, false, nil, { what = "asks for four each", text = "If you bring me four each", salt = 3, shell = 4, bell = 0 })
  trade("decline", 4, 4, 0, false, "no", { what = "NO keeps both", text = "I wanted to make a SHELL BELL", salt = 4, shell = 4, bell = 0 })
  trade("make", 4, 4, 0, false, "mash", { what = "a SHELL BELL under a mash", text = "There! Done!", salt = 0, shell = 0, bell = 1 })
  trade("full exact", 4, 4, 0, true, "yes", { what = "the freed slot holds the bell", text = "hold on to that", salt = 0, shell = 0, bell = 1 })
  trade("full extra", 5, 5, 0, true, "yes", { what = "no room, nothing taken", text = "You don't have space", salt = 5, shell = 5, bell = 0 })
  trade("full shells free", 5, 4, 0, true, "yes", { what = "the shell slot frees", text = "There! Done!", salt = 1, shell = 0, bell = 1 })
  trade("full has bell", 5, 5, 1, true, "yes", { what = "the bell stacks", text = "There! Done!", salt = 1, shell = 1, bell = 2 })
  F.check("bell: no items lost beyond the trades", pocketFree() >= 0, countText())
  F.check("bell: the field is walkable", walkable("bell"), where())
end

F.run(function()
  F.L(string.format("case=%s seed=%d text=%d", CASE, SEED, TEXT_SPEED))
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | TEXT_SPEED)
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)
  flagSet(FLAG_SYS_POKEMON_GET, true)
  flagSet(FLAG_SYS_CLOCK_SET, true)
  createMon(SPECIES_SWAMPERT, 70, { MOVE_SURF })
  addItem(ITEM_SURF_TOOL, 1)
  varSet(VAR_REPEL_STEP_COUNT, 999)
  F.check("setup: one Pokemon with Surf", F.r8(S.gPartiesCount) == 1, "party=" .. F.r8(S.gPartiesCount))
  if CASE ~= "ShoalCaveShellBell" then tideCase() end
  if CASE ~= "ShoalCaveTide" then shellBellCase() end
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)
