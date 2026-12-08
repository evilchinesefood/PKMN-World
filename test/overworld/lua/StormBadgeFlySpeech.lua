-- Chuck's badge speech must name the field move the Storm Badge unlocks.
--
-- Johto's Fly gate is the 5th badge: sFieldMoveBadges[REGION_JOHTO][FIELD_MOVE_FLY] is 4 (Storm),
-- and Fly is one of the two field moves with no QOL_FIELD_MOVES_ITEM_GATE tool item, so the badge
-- is the only thing standing between the player and flying. Chuck's own victory script agrees: it
-- sets VAR_GETFLY so his wife hands over HM Fly the moment the player steps outside.
--
-- Every other badge speech in the game that unlocks a field move names it: Falkner FLASH, Bugsy
-- CUT, Whitney STRENGTH, Morty SURF, Pryce WHIRLPOOL, Clair waterfalls, Misty CUT, Surge FLY.
-- Chuck's says only that the badge raises the obedience cap to L60, so the one Johto badge that
-- opens up the whole region by air is also the one badge that keeps quiet about it.
--
-- Played, not read: the gym's three Strength boulders are shoved out of the way with real steps,
-- Chuck is talked to and fought, and the speech is read out of gStringVar4 where the field message
-- system expands it. Debug setup only reaches the scene (party, the gym trainers' defeat flags and
-- FLAG_SYS_USE_STRENGTH, which is what a player arriving here with Strength already has).
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "StormBadgeFlySpeech")

local HUB_GROUP = 100
local CIANWOOD_GYM_G, CIANWOOD_GYM_M = 90, 0
local CONTEXT_SHUTDOWN = 2
local PARTY_SIZE = 6
local MON = S.Pokemon.size
local BP_STRIDE, BP_HP = S.BattlePokemon.size, S.BattlePokemon.hp
local B_OUTCOME_WON = 1
local TRAINER_FLAGS_START = 0x500
local GYM_TRAINERS = { 968, 969, 971, 1067 }   -- Nob, Yoshi, Lao, Lung
local FLAG_SYS_USE_STRENGTH = 0x971
local JOHTO_BASE = 0x6000
local FLAG_JOHTO_BADGE_5 = JOHTO_BASE + 0x3FC
local SPECIES_PIDGEOT, USM_ICO_PARTY = 18, 1

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function flagAddr(n)
  if n >= JOHTO_BASE then return F.sb3() + S.SaveBlock3.johtoFlags + (n - JOHTO_BASE) // 8, (n - JOHTO_BASE) % 8 end
  return F.sb1() + S.SaveBlock1.flags + n // 8, n % 8
end
local function setFlag(n) local a, b = flagAddr(n); F.w8(a, F.r8(a) | (1 << b)) end
local function getFlag(n) local a, b = flagAddr(n); return (F.r8(a) >> b) & 1 end

local function decode(addr, max)
  local out = {}
  for i = 0, (max or 400) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAC then out[#out + 1] = "?"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xAE then out[#out + 1] = "-"
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = "|"
    else out[#out + 1] = "?" end
  end
  return table.concat(out)
end

local function record(tag, frames, key, gap, seen, stop)
  seen = seen or {}
  for i = 1, frames do
    if i % 8 == 0 and F.reportCrash(tag) then break end
    local t = decode(S.gStringVar4)
    if not seen[t] then
      seen[t] = true; seen[#seen + 1] = t; F.L("  " .. tag .. ": " .. t)
    end
    if stop and stop(t) then break end
    joypad.set((key and i % gap < 2) and { [key] = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  return seen
end

local function backToControl()
  for _ = 1, 100 do
    if hasControl() then return true end
    F.press("B", 2); F.idle(20)
  end
  return hasControl()
end

local function zeroParty()
  for off = 0, PARTY_SIZE * MON - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function digits(n) n = n - 1; return n // 100, (n // 10) % 10, n % 10 end
local function giveMon(species, level)
  for _ = 1, 3 do
    zeroParty()
    F.dbg(); F.idle(30); F.bOut(4)
    F.dbg(); F.sel(3); F.sel(1); F.idle(20)
    F.spin(digits(species)); F.idle(20)
    F.spin(digits(level)); F.idle(60); F.bOut(4)
    if F.r8(S.gPartiesCount) == 1 then return true end
    F.idle(60)
  end
  return false
end
local function warpDigits(n) return n // 100, (n // 10) % 10, n % 10 end

-- Walk into a boulder: the push and the player's own step are one movement, so wait for the move
-- to land rather than counting frames.
local function shove(dir, wantX, wantY, tag)
  for _ = 1, 8 do
    for _ = 1, 90 do
      joypad.set({ [dir] = true }); emu.frameadvance()
      local x, y = F.pos()
      if x == wantX and y == wantY then break end
    end
    joypad.set({}); F.idle(30)
    local x, y = F.pos()
    if x == wantX and y == wantY then F.L("  shove " .. tag .. " ok " .. where()); return true end
  end
  F.L("  shove " .. tag .. " failed at " .. where())
  return false
end

-- Open the party menu on the first mon and shoot it: the field-move rows the game offers are the
-- player-visible answer to "what can this badge do now".
local function shootPartyActions(tag)
  F.press("Start", 2); F.idle(60)
  local picked = F.selectStartIcon(USM_ICO_PARTY)
  F.press("A", 2); F.idle(150)
  F.press("A", 2); F.idle(120)
  F.shot(tag)
  for _ = 1, 10 do if hasControl() then break end F.press("B", 2); F.idle(60) end
  return picked and backToControl()
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  F.check("give a PIDGEOT (it can learn FLY, so the party menu offers the move once it is unlocked)",
    giveMon(SPECIES_PIDGEOT, 60))
  for _, id in ipairs(GYM_TRAINERS) do setFlag(TRAINER_FLAGS_START + id) end

  local a, b, c = warpDigits(CIANWOOD_GYM_G)
  local d, e, f = warpDigits(CIANWOOD_GYM_M)
  if not F.check("warp into the Cianwood Gym", F.warpTo(a, b, c, d, e, f, 0, 0, 0, CIANWOOD_GYM_G, CIANWOOD_GYM_M, "cianwood_gym")) then
    F.finish(); return
  end
  instantText()
  -- ClearTemporaryFieldEventData clears this on every warp, so it has to be set on arrival: it
  -- stands in for the player answering yes to the boulder's own "use STRENGTH?" prompt.
  setFlag(FLAG_SYS_USE_STRENGTH)
  F.check("STRENGTH is active in the gym", getFlag(FLAG_SYS_USE_STRENGTH) == 1)
  F.check("the Storm Badge is not won yet", getFlag(FLAG_JOHTO_BADGE_5) == 0)
  F.check("the party menu opens before the badge", shootPartyActions("party_before_storm_badge"), where())

  -- Column 10 is the only way north and all three boulders sit in it.
  F.check("walk to the west stair", F.route({ { 10, 10 }, { 4, 10 }, { 4, 8 } }, "to_row8"), where())
  F.check("walk along row 8 to the first boulder", F.route({ { 9, 8 } }, "to_boulder1"), where())
  F.check("shove the row 8 boulder east", shove("Right", 10, 8, "boulder1"), where())
  F.check("step up to the second boulder", F.route({ { 10, 7 } }, "to_boulder2"), where())
  F.check("shove the row 6 boulder north", shove("Up", 10, 6, "boulder2"), where())
  F.check("walk the row 6 corridor to the west stair", F.route({ { 5, 6 }, { 5, 4 } }, "to_row4"), where())
  F.check("walk along row 4 to the third boulder", F.route({ { 9, 4 } }, "to_boulder3"), where())
  F.check("shove the row 4 boulder east", shove("Right", 10, 4, "boulder3"), where())
  F.check("step in front of CHUCK", F.route({ { 10, 3 } }, "to_chuck"), where())

  F.face("Up")
  F.press("A", 2)
  local started = false
  for _ = 1, 90 do
    if F.battlers() > 0 and not F.ow() then started = true; break end
    F.press("A", 2); F.idle(30)
  end
  F.check("CHUCK's battle started", started, where())
  for t = 1, 8000 do
    local n = F.battlers()
    for i = 1, n - 1, 2 do F.w16(S.gBattleMons + i * BP_STRIDE + BP_HP, 0) end
    F.w8(S.gBattleOutcome, B_OUTCOME_WON)
    F.press("A", t % 3 == 0 and 2 or 1); F.idle(1)
    if F.ow() then break end
  end

  local seen = record("chuck", 4000, "A", 40, nil, function(t) return t:find("TM", 1, true) ~= nil and t:find("FOCUS", 1, true) ~= nil end)
  local speech = ""
  for _, t in ipairs(seen) do if t:find("STORM BADGE", 1, true) then speech = speech .. t .. " | " end end
  F.idle(30); F.shot("chuck_badge_speech")

  F.check("CHUCK's STORM BADGE speech was read", speech ~= "", table.concat(seen, " | "):sub(1, 500))
  F.check("the speech quotes the obedience cap of L60", speech:find("L60 obey", 1, true) ~= nil, speech)
  F.check("the speech names FLY, the field move this badge unlocks", speech:find("FLY", 1, true) ~= nil, speech)
  backToControl()
  F.check("the Storm Badge is won", getFlag(FLAG_JOHTO_BADGE_5) == 1)
  F.check("the party menu opens after the badge", shootPartyActions("party_after_storm_badge"), where())

  F.check("control is back on the field", hasControl(), where())
  F.check("no crash", not F.crashScreen())
  F.finish()
end)
