-- A DexNav battle inside the Bug-Catching Contest must play by the contest's rules.
--
-- DexNav's hidden-Pokemon battle starts from a script (`dowildbattle`), which ran the ordinary
-- scripted-battle ending instead of the contest's: losing it blacked out to the last heal spot with
-- contest mode on and the parked team stranded, catching with the last contest ball left the
-- contest running with no ball, and a catch that filled the party let the contest go on.
--
-- Three contests, each with real input from the gate: catch with the last ball, five catches that
-- fill the party, and a loss (the lead's Self-Destruct). Each must end the contest the way a grass
-- battle does and bring the team back at the gate.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BugContestDexNavBattle")

local REGION_JOHTO = 2
local POCKET_POKE_BALLS = 1
local ITEM_SAFARI_BALL = 23
local GATE_G, GATE_M = 83, 7
local CONTEST_G, CONTEST_M = 83, 5
local SYS = 0x948
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET = SYS, SYS + 1
local FLAG_SYS_BUG_CONTEST_MODE = SYS + 0x21
local FLAG_SYS_DEXNAV_GET = SYS + 0xBE
local VAR_REPEL_STEP_COUNT = 0x4021
local VAR_DEXNAV_SPECIES = 0x40FE
local VAR_BUG_CONTEST_STATE = 0xA080 + 0x0E
local DAILY_CONTEST_BIT = 0xC1
local SPECIES_GEODUDE, SPECIES_PIDGEY, SPECIES_RATTATA = 74, 16, 19
local SPECIES_CATERPIE, SPECIES_WEEDLE = 10, 13
local MOVE_SELF_DESTRUCT = 120
local B_OUTCOME_CAUGHT = 7
local PARTY_SIZE = 6
local ONLY = os.getenv("PW_BCDN_ONLY")
-- From the contest entrance up to the y=29 grass band.
local CORRIDOR = { { 12, 43 }, { 15, 43 }, { 15, 42 }, { 18, 42 }, { 18, 34 },
                   { 15, 34 }, { 15, 32 }, { 11, 32 }, { 11, 30 }, { 9, 30 }, { 9, 29 } }
-- struct DexNavSearch: species, ..., proximity, tileX, tileY (map coordinates + 7).
local DN = { species = 0, proximity = 16, tileX = 18, tileY = 20 }

local OFF_CHECKSUM, OFF_SECURE = 28, 32
local SUB1 = { [0]=1,1,2,3,2,3,0,0,0,0,0,0,2,3,1,1,3,2,2,3,1,1,3,2 }

local function count() return F.r8(S.gPartiesCount) end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function inContest() return F.grp() == CONTEST_G and F.mapn() == CONTEST_M end
local function atGate() return F.grp() == GATE_G and F.mapn() == GATE_M end
local function sb1Flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  if on == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function contestMode() return sb1Flag(FLAG_SYS_BUG_CONTEST_MODE) end
local function setVar(id, v) F.w16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2, v) end
local function contestState() return F.r16(F.sb3() + S.SaveBlock3.regionVars + (VAR_BUG_CONTEST_STATE - 0xA000) * 2) end
local function setJohto()
  F.w32(S.gCurrentRegion, REGION_JOHTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_JOHTO)
end
local function clearDaily()
  local a = F.sb3() + S.SaveBlock3.johtoFlags + (DAILY_CONTEST_BIT // 8)
  F.w8(a, F.r8(a) & ~(1 << (DAILY_CONTEST_BIT % 8)) & 0xFF)
end
local function key() return F.r16(F.sb2() + S.SaveBlock2.encryptionKey) end
local function slotAddr(i) return F.r32(S.gBagPockets + POCKET_POKE_BALLS * S.BagPocket.stride) + i * 4 end
local function safariSlot()
  for i = 0, F.pocketCap(POCKET_POKE_BALLS) - 1 do
    if F.r16(slotAddr(i)) == ITEM_SAFARI_BALL then return i end
  end
end
local function safariCount()
  local i = safariSlot()
  if not i then return 0 end
  return F.r16(slotAddr(i) + 2) ~ key()
end
local function setSafariCount(n)
  local i = safariSlot()
  if i then F.w16(slotAddr(i) + 2, n ~ key()) end
end
local function parkedCount() return F.r8(F.sb1() + S.SaveBlock1.playerPartyCount) end
local function inBattle() return (F.cb2() & ~1) == (S.BattleMainCB2 & ~1) end
local function free() return F.ow() and F.r8(S.sLockFieldControls) == 0 end
local MAIN_VBLANK_COUNTER1 = 0x20 -- struct Main.vblankCounter1 (include/main.h)
local function elapsed() return (F.r32(S.gMain + MAIN_VBLANK_COUNTER1) - F.r32(S.sBugContestStartTime)) & 0xFFFFFFFF end

-- Move 1 of a party slot, with 5 PP, through the encrypted substructs.
local function xorSecure(mon)
  local k = F.r32(mon) ~ F.r32(mon + 4)
  for i = 0, 11 do local a = mon + OFF_SECURE + i * 4; F.w32(a, F.r32(a) ~ k) end
end
local function checksum(mon)
  local sum = 0
  for i = 0, 11 do local w = F.r32(mon + OFF_SECURE + i * 4); sum = (sum + w + (w >> 16)) & 0xFFFFFFFF end
  return sum & 0xFFFF
end
local function setMove1(slot, move)
  local mon = S.gParties + slot * S.Pokemon.size
  xorSecure(mon)
  local sub = mon + OFF_SECURE + SUB1[F.r32(mon) % 24] * 12
  F.w16(sub, (F.r16(sub) & 0xF800) | move)
  F.w8(sub + 8, (F.r8(sub + 8) & 0x80) | 5)
  F.w16(mon + OFF_CHECKSUM, checksum(mon))
  xorSecure(mon)
end

-- gStringVar4 as plain text (letters, digits, common punctuation; line breaks as spaces).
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
local function give(sp)
  F.dbg(); F.idle(60)
  tapDown(3); F.press("A", 3); F.idle(50)
  tapDown(1); F.press("A", 3); F.idle(40)
  F.press("Right", 2); F.idle(10)
  for _ = 1, (sp // 10) % 10 do F.press("Up", 2); F.idle(8) end
  F.press("Left", 2); F.idle(10)
  for _ = 1, sp % 10 - 1 do F.press("Up", 2); F.idle(8) end
  F.press("A", 3); F.idle(30)
  F.press("A", 3); F.idle(80)
  for _ = 1, 10 do F.press("B", 3); F.idle(20) end
  drain(20)
end

local function enterContest()
  F.leg(4, 2); F.face("Left"); F.press("A", 3); F.idle(40)
  for _ = 1, 400 do
    F.press("A", 2); F.idle(18)
    if inContest() and F.ow() and contestState() == 2 then break end
    if F.reportCrash("entry") then break end
  end
  drain(30)
  return inContest() and contestMode()
end

local function dnPtr()
  local p = F.r32(S.sDexNavSearchDataPtr)
  if p >= 0x02000000 and p < 0x02040000 then return p end
end

-- R searches for the bound species; walk onto the shaking grass until its battle starts.
local function dexNavBattle(tag, species)
  setVar(VAR_DEXNAV_SPECIES, species)
  -- No random grass battle on the way: a Repel against a level-100 lead (the Repel check reads only
  -- the lead's level byte). The DexNav battle itself ignores the Repel.
  setVar(VAR_REPEL_STEP_COUNT, 250)
  F.w8(S.gParties + 0x54, 100)
  for attempt = 1, 12 do
    F.press("R", 2)
    local p
    for _ = 1, 120 do F.idle(1); p = dnPtr(); if p and F.r16(p + DN.species) == species then break end; p = nil end
    if p then
      local tx, ty = F.rs16(p + DN.tileX) - 7, F.rs16(p + DN.tileY) - 7
      local x, y = F.pos()
      F.L(string.format("  %s search %d: target (%d,%d) player (%d,%d) proximity %d", tag, attempt, tx, ty, x, y, F.r8(p + DN.proximity)))
      for _ = 1, 30 do
        if inBattle() then return true end
        x, y = F.pos()
        if x == tx and y == ty then break end
        local dir
        if x < tx then dir = "Right" elseif x > tx then dir = "Left" elseif y < ty then dir = "Down" else dir = "Up" end
        if not F.step(dir) then
          local alt = (dir == "Left" or dir == "Right") and ((y < ty) and "Down" or "Up") or ((x < tx) and "Right" or "Left")
          if not F.step(alt) then break end
        end
        for _ = 1, 30 do if inBattle() then return true end; emu.frameadvance() end
      end
      for _ = 1, 200 do if inBattle() then return true end; emu.frameadvance() end
    else
      F.L(string.format("  %s search %d: no search data", tag, attempt))
    end
    drain(10)
    if not inContest() then return false end
  end
  return inBattle()
end

local function isAction()
  local cb = F.r32(S.gBattlerControllerFuncs) & ~1
  for _, fn in ipairs(S.ActionInputFunctions) do if cb == (fn & ~1) then return true end end
  return false
end
local function waitBattlers() for _ = 1, 1500 do if F.battlers() >= 2 then break end; emu.frameadvance() end end

-- Pick move 1 (Self-Destruct) once; page everything else with B.
local function selfDestruct(tag)
  waitBattlers()
  local used, outcome = false, 0
  for i = 1, 9000 do
    if F.outcome() ~= 0 then outcome = F.outcome() end
    if not inBattle() then break end
    if isAction() and not used then
      F.idle(20)
      F.shot(tag .. "_action")
      F.w8(S.gActionSelectionCursor, 0)
      F.press("A", 2); F.idle(40); F.press("A", 2); F.idle(20)
      used = true
    elseif i % 15 == 0 then
      F.press("B", 2); joypad.set({})
    else
      emu.frameadvance()
    end
    if i % 120 == 0 and F.reportCrash(tag .. "_battle") then break end
  end
  return outcome
end

-- Weaken the foe to 1 HP and asleep, throw contest balls with the R shortcut, page with B (which
-- also declines the nickname). Returns the battle outcome.
local function catchOne(tag)
  waitBattlers()
  local threw, shot, outcome = 0, false, 0
  for i = 1, 9000 do
    if F.outcome() ~= 0 then outcome = F.outcome() end
    if not inBattle() then break end
    if isAction() then
      F.idle(20)
      if not shot then F.shot(tag .. "_action"); shot = true end
      F.w16(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.hp, 1)
      F.w32(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.status1, 3)
      if safariCount() == 0 or threw >= 8 then
        F.w8(S.gActionSelectionCursor, 3); F.press("A", 2); F.idle(20)
      elseif F.r8(S.gLastUsedBallMenuPresent) ~= 0 then
        F.press("R", 2); threw = threw + 1; F.idle(30)
      else
        F.idle(10)
      end
    elseif i % 15 == 0 then
      F.press(threw > 0 and "B" or "A", 2); joypad.set({})
    else
      emu.frameadvance()
    end
    if i % 120 == 0 and F.reportCrash(tag .. "_battle") then break end
  end
  return outcome
end

-- After a battle: page messages with B and answer the judging party screen (the catch, not the
-- lead), collecting every distinct line, until the contest is over at the gate or the player has
-- been free on the field for 300 frames with nothing new said. Returns the lines.
local function collect(tag)
  local lines, last, idle = {}, text(), 0
  for _ = 1, 4000 do
    if F.reportCrash(tag .. "_after") then break end
    local t = text()
    if t ~= last and t ~= "" then
      last, idle = t, 0
      lines[#lines + 1] = t
      F.L(string.format("  %s text: %s", tag, t))
    end
    if atGate() and not contestMode() and free() then break end
    if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then
      idle = 0
      F.idle(30); F.press("Down", 2); F.idle(20); F.press("A", 2); F.idle(40)
      if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then F.press("A", 2); F.idle(40) end
    elseif free() then
      idle = idle + 12
      if idle >= 300 then break end
      F.idle(12)
    else
      idle = 0
      F.press("B", 2); F.idle(10)
    end
  end
  F.idle(30)
  return lines
end
local function said(lines, needle)
  for _, t in ipairs(lines) do if t:find(needle, 1, true) then return true end end
  return false
end

local function report(tag)
  F.L(string.format("  %s: at %s mode=%s state=%d party=%d parked=%d balls=%d timer=%d elapsed=%d frames=%d",
    tag, where(), tostring(contestMode()), contestState(), count(), parkedCount(), safariCount(),
    F.r8(S.sBugContestTimerActive), elapsed(), emu.framecount()))
end

local function endedAtGate(tag, lines)
  report(tag .. "_end")
  F.shot(tag .. "_end")
  F.check(tag .. ": the contest is over back at the gate", atGate() and not contestMode() and contestState() == 0,
    where() .. " state=" .. contestState())
  F.check(tag .. ": the parked team of three is back", count() == 3, "party=" .. count())
  F.check(tag .. ": no contest ball is left in the bag", safariCount() == 0, "balls=" .. safariCount())
end

local function scLastBall()
  local tag = "last_ball"
  if not F.check(tag .. ": entered", enterContest(), where()) then return end
  setSafariCount(1)
  report(tag .. "_in")
  F.route(CORRIDOR, tag .. "_corridor")
  if not F.check(tag .. ": a DexNav battle starts", dexNavBattle(tag, SPECIES_CATERPIE), where()) then return end
  local out = catchOne(tag)
  F.check(tag .. ": the last contest ball caught it", out == B_OUTCOME_CAUGHT, "outcome=" .. out)
  local lines = collect(tag)
  F.check(tag .. ": the battle that used the last ball ends the contest", said(lines, "The contest is over"),
    "first=" .. tostring(lines[1]) .. " at " .. where())
  endedAtGate(tag, lines)
end

local function scFullParty()
  local tag = "full_party"
  if not F.check(tag .. ": entered", enterContest(), where()) then return end
  report(tag .. "_in")
  F.route(CORRIDOR, tag .. "_corridor")
  local lines = {}
  for n = 1, PARTY_SIZE - 1 do
    local sp = (n % 2 == 1) and SPECIES_CATERPIE or SPECIES_WEEDLE
    if not F.check(string.format("%s: DexNav battle %d starts", tag, n), dexNavBattle(tag .. n, sp), where()) then return end
    local out = catchOne(tag .. n)
    F.L(string.format("  %s %d: outcome=%d party=%d balls=%d elapsed=%d", tag, n, out, count(), safariCount(), elapsed()))
    lines = collect(tag .. n)
    if n < PARTY_SIZE - 1 then
      F.check(string.format("%s: after catch %d the contest goes on", tag, n),
        inContest() and contestMode() and free() and #lines == 0, where() .. " party=" .. count())
      F.idle(30)
    end
    if not inContest() or not contestMode() then break end
  end
  F.check(tag .. ": the catch that filled the party ends the contest", said(lines, "can't carry any"),
    "first=" .. tostring(lines[1]) .. " at " .. where() .. " party=" .. count())
  endedAtGate(tag, lines)
end

local function scWhiteout()
  local tag = "whiteout"
  setMove1(0, MOVE_SELF_DESTRUCT)
  if not F.check(tag .. ": entered", enterContest(), where()) then return end
  report(tag .. "_in")
  F.route(CORRIDOR, tag .. "_corridor")
  if not F.check(tag .. ": a DexNav battle starts", dexNavBattle(tag, SPECIES_CATERPIE), where()) then return end
  local out = selfDestruct(tag)
  F.L("  " .. tag .. ": outcome=" .. out)
  local lines = collect(tag)
  F.check(tag .. ": losing forfeits the contest", said(lines, "forfeited the contest"),
    "first=" .. tostring(lines[1]) .. " at " .. where())
  endedAtGate(tag, lines)
end

local SCENARIOS = { { "last_ball", scLastBall }, { "full_party", scFullParty }, { "whiteout", scWhiteout } }

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  setJohto()
  sb1Flag(FLAG_SYS_POKEMON_GET, true)
  sb1Flag(FLAG_SYS_POKEDEX_GET, true)
  sb1Flag(FLAG_SYS_DEXNAV_GET, true)
  for _, sp in ipairs({ SPECIES_GEODUDE, SPECIES_PIDGEY, SPECIES_RATTATA }) do give(sp) end
  F.check("setup: Geodude leads a party of three", count() == 3, "party=" .. count())
  local n = 0
  for _, sc in ipairs(SCENARIOS) do
    if not ONLY or ONLY == sc[1] then
      n = n + 1
      if n > 1 then F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, 100, 0, "hub" .. n) end
      local ok = F.warpTo(0, 8, 3, 0, 0, 7, 0, 0, 0, GATE_G, GATE_M, "gate_" .. sc[1])
      setJohto()
      clearDaily()
      if not F.check("warp to the National Park gate for " .. sc[1], ok, where()) then break end
      sc[2]()
    end
  end
  F.L("frames used: " .. emu.framecount())
  F.check("no crash", not F.crashScreen())
  F.finish()
end)
