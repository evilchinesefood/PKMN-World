-- The Goldenrod Radio Tower lottery terminal's lamp against the counter, played with real input.
--
-- The lamp is set on entry, after a draw, when a prize is stored and collected, and when the
-- terminal is read. Nothing set it when the day rolled over with the player already at the counter:
-- the clerk offered the new day's draw under the red "ticket drawn" lamp.
--
-- Scenarios, all through the clerk and the terminal:
--   open:    on entry the lamp is green and the terminal says the draw is open.
--   prize:   a real draw whose ticket matches two digits of the lead's ID with a full Items pocket.
--            The clerk keeps the PP Up, the lamp is gold, the terminal names the item, leaving and
--            re-entering keeps it gold, and nothing is given or taken by reading.
--   collect: with room made, the clerk hands the PP Up over once and the lamp follows the daily flag.
--   used:    the same day the clerk refuses a second draw and the lamp is red.
--   nextday: the clock passes midnight while the player stands at the counter. When the clerk's
--            Yes/No for the new draw is up the lamp must be green. NO leaves it green.
--   mash:    a seeded mash at the counter and the terminal; control returns and the lamp still
--            matches the prize variable and the daily flag.
--   idle:    a draw today, then midnight passes while the player walks the lobby and talks to
--            nobody. The field's periodic time check clears the daily flag; the lamp must turn
--            green with it, not stay red until the counter or the terminal is used.
--
-- Setup only: the clock flag, a party, the Items pocket, and the lead's ID once the ticket number is
-- on screen (a match needs an ID that ends in the day's number). PW_LOTTO_SEED reseeds the mash.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/LotteryTerminalLamp.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "LotteryTerminalLamp")

local HUB = 100
local RADIO_TOWER_1F = { 84, 18 }
local FLAG_SYS_CLOCK_SET = 0x97D
local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_DAILY_RADIO_TOWER_PICKED_LOTO_TICKET = 0xA0B
local VAR_RADIO_TOWER_POKELOT_PRIZE_ITEM = 0xA0E0
local ITEM_POTION, ITEM_PP_UP = 13, 71
local SPECIES_CHARIZARD = 6
local LAMP_OPEN, LAMP_USED, LAMP_PRIZE = 0x2A1, 0x2AA, 0x2AC -- METATILE_GoldenrodUndergroundRocket_LotoTerminalTop_*
local LAMP_NAME = { [LAMP_OPEN] = "open", [LAMP_USED] = "used", [LAMP_PRIZE] = "prize" }
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local SCRIPT_BUF = S.gStringVar4 + 960
local SEED = tonumber(os.getenv("PW_LOTTO_SEED") or "") or 979

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function warp(m, w, tag)
  local gh, gt, go = d(m[1]); local mh, mt, mo = d(m[2]); local wh, wt, wo = d(w)
  return F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, m[1], m[2], tag)
end
local function flagAddr(id) return F.sb1() + S.SaveBlock1.flags + id // 8 end
local function flagGet(id) return (F.r8(flagAddr(id)) >> (id % 8)) & 1 == 1 end
local function flagSet(id) F.w8(flagAddr(id), F.r8(flagAddr(id)) | (1 << (id % 8))) end
local function prizeVar() return F.r16(F.sb3() + S.SaveBlock3.regionVars + (VAR_RADIO_TOWER_POKELOT_PRIZE_ITEM - 0xA000) * 2) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function metatileAt(x, y)
  local width = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  local map = F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  local o = S.BackupMapLayout.mapOffset
  return (F.r16(map + ((x + o) + (y + o) * width) * 2) >> S.Metatiles.idShift) & S.Metatiles.idMask
end
local function lamp() return metatileAt(20, 9) end
local function lampName() local l = lamp(); return LAMP_NAME[l] or string.format("0x%X", l) end
-- What the lamp must show for the saved state.
local function wantLamp()
  if prizeVar() ~= 0 then return LAMP_PRIZE end
  return flagGet(FLAG_DAILY_RADIO_TOWER_PICKED_LOTO_TICKET) and LAMP_USED or LAMP_OPEN
end
local function lampMatches(tag)
  return F.check(tag .. ": the lamp matches the prize variable and the daily flag", lamp() == wantLamp(),
    string.format("lamp=%s prize=%d drawn=%s", lampName(), prizeVar(), tostring(flagGet(FLAG_DAILY_RADIO_TOWER_PICKED_LOTO_TICKET))))
end

local function runScript(b)
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(30)
end
local function createMon(species, level)
  local b = { 0x23 }
  local function le16(v) b[#b + 1] = v & 0xFF; b[#b + 1] = (v >> 8) & 0xFF end
  local function le32(v) le16(v & 0xFFFF); le16((v >> 16) & 0xFFFF) end
  le32(S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(species); le16(level); le32(0)
  b[#b + 1] = 0x02
  runScript(b)
end
-- The ID is half of the substruct key, so the four substructs are re-encrypted with the new one.
local function setLeadId(low16)
  local mon = S.gParties
  local pid, ot = F.r32(mon), F.r32(mon + 4)
  local newOt = (ot & 0xFFFF0000) | low16
  for off = 32, 76, 4 do F.w32(mon + off, F.r32(mon + off) ~ ot ~ newOt) end
  F.w32(mon + 4, newOt)
  return pid
end
local function leadChecksumOk()
  local mon = S.gParties
  local key, c = F.r32(mon) ~ F.r32(mon + 4), 0
  for off = 32, 76, 4 do local w = F.r32(mon + off) ~ key; c = c + (w & 0xFFFF) + (w >> 16) end
  return (c & 0xFFFF) == F.r16(mon + 28)
end

local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride + S.BagPocket.itemsPtr) end
local function key16() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function fillItemsPocket(id)
  local ptr, cap = pocketPtr(0), F.pocketCap(0)
  for s = 0, cap - 1 do F.w16(ptr + s * 4, id); F.w16(ptr + s * 4 + 2, 1 ~ key16()) end
  return cap
end
local function freeOneItemSlot()
  local ptr, cap = pocketPtr(0), F.pocketCap(0)
  F.w16(ptr + (cap - 1) * 4, 0); F.w16(ptr + (cap - 1) * 4 + 2, key16())
end

local function now()
  local t = S.gLocalTime
  return F.rs16(t + S.Time.days), F.rs8(t + S.Time.hours), F.rs8(t + S.Time.minutes), F.rs8(t + S.Time.seconds)
end
-- gLocalTime = RTC - localTimeOffset; move the offset so the local clock reads the target.
local function windTo(days, h, m)
  local o = F.sb2() + S.SaveBlock2.localTimeOffset
  local function secs(dd, hh, mm, ss) return ((dd * 24 + hh) * 60 + mm) * 60 + ss end
  local d0, h0, m0, s0 = now()
  local rtc = secs(d0, h0, m0, s0) + secs(F.rs16(o), F.rs8(o + 2), F.rs8(o + 3), F.rs8(o + 4))
  local new = rtc - secs(days, h, m, 0)
  local nd = new // 86400
  local r = new - nd * 86400
  F.w16(o, nd & 0xFFFF); F.w8(o + 2, r // 3600); F.w8(o + 3, (r % 3600) // 60); F.w8(o + 4, r % 60)
end

local CH = { [0] = " ", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xB8] = ",", [0xB4] = "'", [0xF0] = ":", [0x1B] = "e" }
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
local function text(addr)
  local t = {}
  for i = 0, 300 do
    local b = F.r8(addr + i)
    if b == 0xFF then break end
    t[#t + 1] = CH[b] or " "
  end
  return (table.concat(t):gsub("%s+", " "))
end
local function yesNoUp()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    local fn = F.r32(a + S.Task.func) & 0xFFFFFFFE
    if F.r8(a + S.Task.isActive) ~= 0 and (fn == S.Task_HandleYesNoInput or fn == S.Task_CallYesOrNoCallback) then return true end
  end
  return false
end

-- Talk in a direction. answer is the key for the Yes/No. onNumber runs once when the ticket number is
-- on screen, onYesNo once when the Yes/No is up. Returns control, the texts shown and whether a
-- Yes/No came up.
local function talk(dir, tag, answer, onNumber, onYesNo)
  F.face(dir)
  for i = 0, 7 do F.w8(S.gStringVar1 + i, 0xFF) end
  F.press("A", 2)
  local started = false
  for _ = 1, 120 do if not hasControl() then started = true; break end; F.idle(1) end
  if not started then F.shot(tag .. "_nostart"); return false, "", false end
  local seen, last, asked = {}, "", false
  for _ = 1, 400 do
    for _ = 1, 20 do
      F.idle(1)
      if onNumber then
        local digits = true
        for i = 0, 4 do local b = F.r8(S.gStringVar1 + i); if b < 0xA1 or b > 0xAA then digits = false end end
        if digits and F.r8(S.gStringVar1 + 5) == 0xFF then onNumber(tonumber(text(S.gStringVar1))); onNumber = nil end
      end
    end
    local s = text(S.gStringVar4)
    if s ~= last then last = s; seen[#seen + 1] = s end
    if hasControl() then break end
    if yesNoUp() then
      if not asked and onYesNo then onYesNo() end
      asked = true
      F.press(answer or "A", 2)
    else
      F.press("A", 2)
    end
  end
  F.idle(20)
  F.shot(tag)
  return hasControl(), table.concat(seen, " | "), asked
end
local function toCounter(tag)
  return F.check(tag .. ": walked to the lottery counter", F.route({ { 9, 6 }, { 19, 6 }, { 19, 8 } }, tag), where())
end
-- The clerk is across the counter from (19,8); the terminal is the next tile east of her.
local function readTerminal(tag)
  F.step("Right")
  local ok, seen = talk("Down", tag)
  F.step("Left")
  return ok, seen
end

-- Pass 14. Saving from the Start menu, and a soft reset into Continue.
local USM_ICO_SAVE, SAVE_SENTINEL = 7, 0xFFFF
local function driveSave()
  F.w16(S.gSaveAttemptStatus, SAVE_SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SAVE_SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end
local function softReset()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
end
-- Wind the clock a day on and wait for the field's periodic check to see it.
local function passMidnight()
  local day, h, m = now()
  windTo(day + 1, h, m)
  for _ = 1, 100 do
    F.idle(100)
    if not flagGet(FLAG_DAILY_RADIO_TOWER_PICKED_LOTO_TICKET) then return true end
  end
  return false
end

local rngState = SEED
local function rnd(n) rngState = (rngState * 1103515245 + 12345) & 0x7FFFFFFF; return (rngState >> 8) % n end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  flagSet(FLAG_SYS_CLOCK_SET); flagSet(FLAG_SYS_POKEMON_GET)
  for off = 0, 6 * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
  createMon(SPECIES_CHARIZARD, 50)
  if not F.check("setup: one Pokemon in the party", F.r8(S.gPartiesCount) == 1) then F.finish(); return end

  -- open
  if not F.check("open: warped into the Radio Tower", warp(RADIO_TOWER_1F, 0, "radio"), where()) then F.finish(); return end
  F.idle(30)
  F.check("open: the lamp is green on entry", lamp() == LAMP_OPEN, lampName())
  if not toCounter("open") then F.finish(); return end
  local ok, seen = readTerminal("open_terminal")
  F.check("open: the terminal says the draw is open", ok and seen:find("Today's draw is open", 1, true) ~= nil, seen)
  lampMatches("open")

  -- prize: a two-digit match with no room in the Items pocket
  local cap = fillItemsPocket(ITEM_POTION)
  local ticket, pid
  local asked
  ok, seen, asked = talk("Down", "prize_draw", "A", function(num)
    ticket = num
    pid = setLeadId(num % 100 + 100 * (((num // 100) % 10 + 1) % 10))
  end)
  F.L(string.format("  ticket %s, Items pocket %d slots", tostring(ticket), cap))
  F.check("prize: the clerk offered a draw and drew a ticket", ok and asked and ticket ~= nil, seen)
  F.check("prize: two digits matched for the third prize", seen:find("Two digits matched", 1, true) ~= nil, seen)
  F.check("prize: the clerk keeps the PP Up for a full Bag", seen:find("no room for this", 1, true) ~= nil
    and prizeVar() == ITEM_PP_UP and F.itemCount(ITEM_PP_UP) == 0, string.format("var=%d bag=%d", prizeVar(), F.itemCount(ITEM_PP_UP)))
  F.check("prize: the lamp is gold", lamp() == LAMP_PRIZE, lampName())
  F.check("prize: the lead is intact", leadChecksumOk() and F.r32(S.gParties) == pid)
  ok, seen = readTerminal("prize_terminal")
  F.check("prize: the terminal names the held PP Up", ok and seen:find("A prize is held at the counter: PP Up.", 1, true) ~= nil, seen)
  F.check("prize: reading gives and takes nothing", prizeVar() == ITEM_PP_UP and F.itemCount(ITEM_PP_UP) == 0)
  F.check("prize: left for the hub", warp({ HUB, 0 }, 0, "hub"), where())
  F.check("prize: came back", warp(RADIO_TOWER_1F, 0, "radio2"), where())
  F.idle(30)
  F.check("prize: the lamp is gold on re-entry", lamp() == LAMP_PRIZE, lampName())
  if not toCounter("prize") then F.finish(); return end
  ok, seen = talk("Down", "prize_still_full")
  F.check("prize: a still-full Bag keeps the prize at the counter", ok and prizeVar() == ITEM_PP_UP and lamp() == LAMP_PRIZE, seen)

  -- collect
  freeOneItemSlot()
  ok, seen = talk("Down", "collect")
  F.check("collect: the clerk hands the PP Up over once", ok and F.itemCount(ITEM_PP_UP) == 1 and prizeVar() == 0,
    string.format("bag=%d var=%d %s", F.itemCount(ITEM_PP_UP), prizeVar(), seen))
  lampMatches("collect")

  -- used
  ok, seen, asked = talk("Down", "used_clerk")
  F.check("used: no second draw the same day", ok and not asked and seen:find("come back tomorrow", 1, true) ~= nil, seen)
  F.check("used: the lamp is red", lamp() == LAMP_USED, lampName())
  ok, seen = readTerminal("used_terminal")
  F.check("used: the terminal says the ticket has been drawn", ok and seen:find("ticket has been drawn", 1, true) ~= nil, seen)
  F.check("used: one PP Up, no more", F.itemCount(ITEM_PP_UP) == 1)

  -- nextday: midnight passes at the counter
  local day, h, m = now()
  windTo(day + 1, h, m)
  F.idle(120)
  local lampAtOffer
  ok, seen, asked = talk("Down", "nextday_offer", "B", nil, function()
    lampAtOffer = lamp()
    F.shot("nextday_yesno")
  end)
  F.check("nextday: the clerk offers the new day's draw", ok and asked and (now()) == day + 1, seen)
  F.check("nextday: the lamp is green while the draw is offered", lampAtOffer == LAMP_OPEN,
    LAMP_NAME[lampAtOffer] or tostring(lampAtOffer))
  F.check("nextday: NO draws nothing", not flagGet(FLAG_DAILY_RADIO_TOWER_PICKED_LOTO_TICKET))
  lampMatches("nextday")

  -- mash
  local keys = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
  local vblank = F.r32(S.gMain + 0x20)
  for i = 1, 400 do
    local k = keys[rnd(#keys) + 1]
    -- Stay east of the clerk and off the lobby's upper rows: Jessie and James stand at (16,7) and
    -- (17,7) on a fresh save and a talk starts their battle.
    local px, py = F.pos()
    if k == "Up" and py <= 8 then k = "Down" end
    if k == "Left" and px <= 19 then k = "Right" end
    F.press(k, 1 + rnd(3)); F.idle(rnd(12))
    if F.reportCrash("mash" .. i) then break end
    if F.grp() ~= RADIO_TOWER_1F[1] or F.mapn() ~= RADIO_TOWER_1F[2] then break end
  end
  F.check("mash: no crash screen and the frame counter runs", not F.crashScreen() and F.r32(S.gMain + 0x20) ~= vblank, "seed " .. SEED)
  for _ = 1, 80 do
    if hasControl() then break end
    F.press("B", 2); F.idle(30)
  end
  F.check("mash: control returns", hasControl(), "seed " .. SEED .. " at " .. where())
  if F.grp() == RADIO_TOWER_1F[1] and F.mapn() == RADIO_TOWER_1F[2] then
    F.step("Up"); F.step("Down")
    lampMatches("mash")
  end
  F.check("mash: the party is intact", F.r8(S.gPartiesCount) == 1 and leadChecksumOk() and F.r32(S.gParties) == pid, "seed " .. SEED)
  F.shot("mash_end")

  -- idle: draw today (no digit can match), then let midnight pass while the player walks the lobby
  -- and talks to nobody. The field's periodic time check reopens the draw; the lamp must follow it.
  F.check("idle: left for the hub", warp({ HUB, 0 }, 0, "hub_idle"), where())
  F.check("idle: came back", warp(RADIO_TOWER_1F, 0, "radio_idle"), where())
  F.idle(30)
  if not toCounter("idle") then F.finish(); return end
  local drawn = flagGet(FLAG_DAILY_RADIO_TOWER_PICKED_LOTO_TICKET)
  if not drawn then
    ok, seen, asked = talk("Down", "idle_draw", "A", function(num)
      -- Prizes count matching digits from the right, so a different last digit wins nothing.
      pid = setLeadId(10 + (num % 10 + 5) % 10)
    end)
    F.check("idle: today's draw is taken", ok and asked and flagGet(FLAG_DAILY_RADIO_TOWER_PICKED_LOTO_TICKET), seen)
  end
  F.check("idle: the lamp is red after today's draw", lamp() == LAMP_USED and prizeVar() == 0, lampName())
  day, h, m = now()
  windTo(day + 1, h, m)
  -- Walk away from the counter, then stand: control stays with the player for the whole wait.
  F.step("Up"); F.step("Left"); F.step("Left")
  local reopened = false
  for _ = 1, 100 do
    F.idle(100)
    if not flagGet(FLAG_DAILY_RADIO_TOWER_PICKED_LOTO_TICKET) then reopened = true; break end
  end
  F.idle(10)
  F.check("idle: the field's time check reopens the draw with nobody talked to", reopened and hasControl(),
    string.format("drawn=%s control=%s", tostring(flagGet(FLAG_DAILY_RADIO_TOWER_PICKED_LOTO_TICKET)), tostring(hasControl())))
  F.shot("idle_reopened")
  lampMatches("idle")
  F.check("idle: the lamp shows the open draw", lamp() == LAMP_OPEN, lampName())
  F.check("idle: the party is intact", F.r8(S.gPartiesCount) == 1 and leadChecksumOk() and F.r32(S.gParties) == pid)

  -- Pass 14, the neighbours of the #1057 fix. RefreshMapForNewDay only runs while the player stands
  -- in this lobby, so the other two ways a day can turn over must still leave the lamp right: the
  -- clock passing midnight in another map, and a save whose Continue crosses the day change.

  -- otherroom: draw, leave, let the day turn over in the hub, and come back. Nothing redraws the
  -- lamp while away; the map's ON_LOAD script must do it on entry.
  -- The idle scenario ends a couple of tiles west of the counter, inside toCounter's first leg.
  if not F.check("otherroom: walked back to the lottery counter",
    F.route({ { 19, 7 }, { 19, 8 } }, "otherroom"), where()) then F.finish(); return end
  ok, seen, asked = talk("Down", "otherroom_draw", "A", function(num)
    pid = setLeadId(10 + (num % 10 + 5) % 10)
  end)
  F.check("otherroom: today's draw is taken", ok and asked
    and flagGet(FLAG_DAILY_RADIO_TOWER_PICKED_LOTO_TICKET) and prizeVar() == 0, seen)
  F.check("otherroom: the lamp is red after the draw", lamp() == LAMP_USED, lampName())
  F.check("otherroom: left for the hub", warp({ HUB, 0 }, 0, "hub_other"), where())
  F.check("otherroom: the day turned over away from the lobby", passMidnight(),
    tostring(flagGet(FLAG_DAILY_RADIO_TOWER_PICKED_LOTO_TICKET)))
  F.check("otherroom: came back", warp(RADIO_TOWER_1F, 0, "radio_other"), where())
  F.idle(30)
  F.shot("otherroom_entry")
  F.check("otherroom: the lamp is green on entry after the day turned over elsewhere",
    lamp() == LAMP_OPEN, lampName())
  lampMatches("otherroom")

  -- continue: draw, wind the clock past midnight and save before the field's check sees it, then
  -- soft reset. Continue clears the daily flag through DoTimeBasedEvents, and the lamp must follow:
  -- the saved map view holds the red lamp, so only the ON_LOAD script can put it right.
  if not toCounter("continue") then F.finish(); return end
  ok, seen, asked = talk("Down", "continue_draw", "A", function(num)
    pid = setLeadId(10 + (num % 10 + 5) % 10)
  end)
  F.check("continue: the new day's draw is taken", ok and asked
    and flagGet(FLAG_DAILY_RADIO_TOWER_PICKED_LOTO_TICKET) and prizeVar() == 0, seen)
  F.check("continue: the lamp is red before the save", lamp() == LAMP_USED, lampName())
  day, h, m = now()
  windTo(day + 1, h, m)
  local saved = driveSave()
  F.check("continue: saved with the draw used and the clock past midnight", saved == "done", saved)
  F.check("continue: the save still holds the used draw",
    flagGet(FLAG_DAILY_RADIO_TOWER_PICKED_LOTO_TICKET), "the field's check beat the save")
  softReset()
  if F.check("continue: continued into the lobby", F.boot(RADIO_TOWER_1F[1], true)
      and F.mapn() == RADIO_TOWER_1F[2], where()) then
    F.idle(60)
    F.shot("continue_field")
    F.check("continue: the day turned over on Continue",
      not flagGet(FLAG_DAILY_RADIO_TOWER_PICKED_LOTO_TICKET),
      tostring(flagGet(FLAG_DAILY_RADIO_TOWER_PICKED_LOTO_TICKET)))
    F.check("continue: the lamp is green on the continued field", lamp() == LAMP_OPEN, lampName())
    lampMatches("continue")
    F.check("continue: control returns", hasControl(), where())
  end

  -- prizeday: a prize held at the counter outranks the daily flag. Win one, then let the day turn
  -- over in the lobby: the refresh must leave the lamp gold, not reopen it with the draw.
  fillItemsPocket(ITEM_POTION)
  -- Continue puts the player back on the saved tile, which is the one in front of the clerk.
  if not F.check("prizeday: standing at the lottery counter",
    F.route({ { 19, 8 } }, "prizeday"), where()) then F.finish(); return end
  ok, seen, asked = talk("Down", "prizeday_draw", "A", function(num)
    pid = setLeadId(num % 100 + 100 * (((num // 100) % 10 + 1) % 10))
  end)
  F.check("prizeday: the draw held a prize at the counter", ok and asked and prizeVar() ~= 0,
    string.format("var=%d %s", prizeVar(), seen))
  F.check("prizeday: the lamp is gold", lamp() == LAMP_PRIZE, lampName())
  local held = prizeVar()
  F.check("prizeday: the day turned over in the lobby", passMidnight(),
    tostring(flagGet(FLAG_DAILY_RADIO_TOWER_PICKED_LOTO_TICKET)))
  F.idle(30)
  F.shot("prizeday_refreshed")
  F.check("prizeday: the held prize survives the day change", prizeVar() == held,
    string.format("%d vs %d", prizeVar(), held))
  F.check("prizeday: the lamp stays gold over the reopened draw", lamp() == LAMP_PRIZE, lampName())
  lampMatches("prizeday")
  F.check("prizeday: control returns", hasControl(), where())
  F.check("prizeday: the party is intact", F.r8(S.gPartiesCount) == 1 and leadChecksumOk()
    and F.r32(S.gParties) == pid)
  F.finish()
end)
