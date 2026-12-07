-- DexNav on Kanto's Cycling Road and under the sea on Hoenn's Routes 124 and 126.
--
-- DexNav picks a tile around the player (DexNavPickTile, src/dexnav.c): tall grass for a land
-- species, any surfable or underwater tile for a water species, never within two tiles of a walker
-- or seven of a bike. Route 17's grass is Cycling Road pull-down grass, where the bike slides south
-- unless B is held; Routes 124 and 126 hide Clamperl, Chinchou and Relicanth in the seaweed under
-- the water. Every place is reached the way a player reaches it and played by real input:
--   foot   a Sky Charm walker: take off on Route 16, fly over the wall onto Route 17 and land; on
--          foot the slope does not pull. R searches for Doduo.
--   bike   from the Route 16 gate (it arms the road), the forced bike rides onto Route 17, holding B
--          on the slope between moves; R searches for Doduo.
--   dive124, dive126   DIVE from the deep water above the seaweed; R searches for Clamperl.
-- In each place: the search starts, the player reaches the Pokemon and the DexNav battle is an
-- ordinary wild battle; SURF wins it and the chain is 1, and the player is back where the battle
-- started (B still holding the bike) as they were (on the bike with the road armed, on foot, or
-- under the sea) with no search left; R searches again at once and the first search window shows the
-- chain of 1 (a search that finds nothing nearby keeps the chain, one that gets away ends it); RUN
-- from that DexNav battle gets away and the chain is 0. Then the walker walks on and the bike, let
-- go, slides south again.
--
-- Setup only builds the party, gives the Bicycle (and the shop's flag) or the Sky Charm, registers
-- the Sky Charm on SELECT, binds the DexNav species (what the DexNav menu's register does), sets
-- badges, Kanto's beaten trainers and the region, warps to the gate, Route 16 or the deep water, and
-- holds a Repel against random battles.
--
-- PW_DCD_ONLY=<place> runs one place (foot, bike, dive124, dive126).
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/DexNavCyclingDive.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "DexNavCyclingDive"
local F = require("lib").new(S, CASE)
local ONLY = os.getenv("PW_DCD_ONLY")

local REGION_KANTO, REGION_HOENN = 1, 3
local SYS = 0x948
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET = SYS, SYS + 1
local FLAG_SYS_DEXNAV_SEARCHING, FLAG_SYS_DEXNAV_GET = SYS + 0xBD, SYS + 0xBE
local FLAG_GOT_BICYCLE, FLAG_SYS_ON_CYCLING_ROAD = 0xA40 + 0x271, 0xDC6
local VAR_REPEL_STEP_COUNT, VAR_DEXNAV_SPECIES = 0x4021, 0x40FE
local ENV_WATER = 1 << 14
local ITEM_BICYCLE, ITEM_SKY_CHARM = 706, 891
local SPECIES_MEW, SPECIES_DODUO, SPECIES_CLAMPERL = 151, 84, 366
local MOVE_SURF, MOVE_DIVE, MOVE_SPLASH = 57, 291, 150
local B_OUTCOME_WON, B_OUTCOME_RAN = 1, 4
local BATTLE_TYPE_SAFARI = 1 << 7
local ACT_FIGHT, ACT_RUN = 0, 3
local CONTEXT_RUNNING = 0
local AV_ON_FOOT, AV_ACRO, AV_UNDERWATER = 1 << 0, 1 << 2, 1 << 4
local BADGES = { 0x94F, 0x950, 0x951, 0x952, 0x953, 0x954, 0x955, 0x956,
  0xA4B, 0xA4C, 0xA4D, 0xA4E, 0xA4F, 0xA50, 0xA51, 0xA52,
  0x63F8, 0x63F9, 0x63FA, 0x63FB, 0x63FC, 0x63FD, 0x63FE, 0x63FF }
local GATE, ROUTE16, ROUTE17 = { 59, 1 }, { 37, 34 }, { 37, 35 }
local ROUTE124, UNDER124, ROUTE126, UNDER126 = { 0, 39 }, { 0, 50 }, { 0, 41 }, { 0, 51 }

-- ---- memory -----------------------------------------------------------------------------------

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function on(m) return F.grp() == m[1] and F.mapn() == m[2] end
local function flagAddr(n)
  if n >= 0x6000 then return F.sb3() + S.SaveBlock3.johtoFlags + (n - 0x6000) // 8 end
  return F.sb1() + S.SaveBlock1.flags + n // 8
end
local function flag(n) return (F.r8(flagAddr(n)) & (1 << (n % 8))) ~= 0 end
local function setFlagRaw(n) F.w8(flagAddr(n), F.r8(flagAddr(n)) | (1 << (n % 8))) end
local function setVar(id, v) F.w16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2, v) end
local function setRegion(r)
  F.w32(S.gCurrentRegion, r)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, r)
end
local function partyCount() return F.r8(S.gPartiesCount) end
local function inBattle() return (F.cb2() & ~1) == (S.BattleMainCB2 & ~1) end
local function dnPtr()
  local p = F.r32(S.sDexNavSearchDataPtr)
  if p >= 0x02000000 and p < 0x02040000 then return p end
end
local function searching() return flag(FLAG_SYS_DEXNAV_SEARCHING) or dnPtr() ~= nil end
local function avatar() return F.r8(S.gPlayerAvatar) end
local function flying() return F.r8(S.sFlightActive) ~= 0 end
-- dexNavChain is SaveBlock3's first field with this ROM's config (load_save.c pins region at 0x08).
local function chain() return F.r8(F.sb3()) end

-- ---- control and text -------------------------------------------------------------------------

local function scriptLive() return F.r8(S.sGlobalScriptContextStatus) == CONTEXT_RUNNING end
local function hasControl() return F.ow() and F.r8(S.sLockFieldControls) == 0 and not scriptLive() end
local function awaitControl(budget)
  local calm = 0
  for i = 1, budget or 1200 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 20 then return true end
    if calm == 0 and i % 24 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end
local function yesNoLive() return F.taskLive(S.Task_HandleYesNoInput) end
local function decodeStr(addr, maxLen)
  local out = {}
  for i = 0, (maxLen or 400) - 1 do
    local b = F.r8(addr + i)
    if b == 0xFF then break end
    local c
    if b == 0x00 then c = " "
    elseif b >= 0xA1 and b <= 0xAA then c = string.char(48 + b - 0xA1)
    elseif b == 0xAB then c = "!"
    elseif b == 0xAC then c = "?"
    elseif b == 0xAD then c = "."
    elseif b == 0xAE then c = "-"
    elseif b == 0xB8 then c = ","
    elseif b == 0xB4 then c = "'"
    elseif b >= 0xBB and b <= 0xD4 then c = string.char(65 + b - 0xBB)
    elseif b >= 0xD5 and b <= 0xEE then c = string.char(97 + b - 0xD5)
    elseif b == 0xFA or b == 0xFB or b == 0xFE then c = " "
    elseif b == 0xFC or b == 0xFD then c = ""
    else c = "~" end
    out[#out + 1] = c
  end
  return table.concat(out)
end
local seen = {}
local function clearText() F.w8(S.gStringVar4, 0xFF); F.w8(S.gDisplayedStringBattle, 0xFF); seen = {} end
local function sampleText()
  for _, a in ipairs({ S.gStringVar4, S.gDisplayedStringBattle }) do
    if F.r8(a) ~= 0xFF then
      local s = decodeStr(a)
      if #s > 0 and seen[#seen] ~= s then seen[#seen + 1] = s end
    end
  end
end

-- ---- setup through injected script commands ---------------------------------------------------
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
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(20)
end
local function giveItem(item, qty) local b = { 0x44 }; le16(b, item); le16(b, qty); b[#b + 1] = 0x02; runScript(b) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function warpXY(g, m, x, y, tag)
  local b = { 0x39, g, m, 0xFF }
  le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 600 do
    F.idle(4)
    if F.reportCrash("warp_" .. tag) then return false end
    if F.grp() == g and F.mapn() == m and F.ow() then awaitControl(600); return true end
  end
  return false
end

-- ---- movement ---------------------------------------------------------------------------------

-- On the Cycling Road the bike slides south unless B is held with no direction (bike.c,
-- AcroBikeHandleInput_Slope); `hold` is B there and nothing elsewhere. Keys stay held until the
-- next joypad.set, so a held B keeps the bike in place between moves.
local hold = {}
local function rest(n) for _ = 1, n do joypad.set(hold); emu.frameadvance() end end
local function move(dir)
  local x0, y0 = F.pos()
  local g0, m0 = F.grp(), F.mapn()
  for _ = 1, 40 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 or F.grp() ~= g0 or F.mapn() ~= m0 then rest(20); return true end
    if inBattle() then return true end
  end
  rest(8)
  return false
end
local function pressR()
  local k = {}; for a, b in pairs(hold) do k[a] = b end; k.R = true
  for _ = 1, 3 do joypad.set(k); emu.frameadvance() end
  rest(1)
end
-- Page a message: B is let go and pressed afresh (a held B pages nothing). The bike reads no input
-- while a message is up, so letting go of B does not start the slide.
local function page()
  for _ = 1, 2 do joypad.set({}); emu.frameadvance() end
  for _ = 1, 2 do joypad.set({ B = true }); emu.frameadvance() end
  rest(16)
end

-- Wait for the field after a battle with `hold` held, so the bike stays put on the slope.
local function afterBattle()
  local calm = 0
  for i = 1, 1500 do
    if hasControl() then
      calm = calm + 1
      if calm >= 20 then return true end
      rest(1)
    else
      calm = 0
      sampleText()
      if i % 24 == 0 then page() else rest(1) end
    end
  end
  return hasControl()
end

-- The first step of a shortest walk to (tx,ty) over tiles with no collision (gBackupMapLayout's
-- collision bits; objects are not counted), or nil. A water Pokemon's tile sits among rocks.
local function blocked(x, y)
  local w = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  local h = F.r32(S.gBackupMapLayout + S.BackupMapLayout.height)
  local map = F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  local gx, gy = x + 7, y + 7
  if gx < 0 or gy < 0 or gx >= w or gy >= h then return true end
  return (F.r16(map + (gx + gy * w) * 2) & 0x0C00) ~= 0
end
local STEPS = { { "Up", 0, -1 }, { "Left", -1, 0 }, { "Right", 1, 0 }, { "Down", 0, 1 } }
local function firstStep(tx, ty)
  local sx, sy = F.pos()
  local function key(x, y) return x * 1024 + y end
  local from, queue, head = { [key(sx, sy)] = false }, { { sx, sy } }, 1
  while head <= #queue do
    local x, y = queue[head][1], queue[head][2]; head = head + 1
    if x == tx and y == ty then
      while true do
        local f = from[key(x, y)]
        if not f then return nil end
        if f[1] == sx and f[2] == sy then return f[3] end
        x, y = f[1], f[2]
      end
    end
    for _, d in ipairs(STEPS) do
      local nx, ny = x + d[2], y + d[3]
      if math.abs(nx - sx) <= 24 and math.abs(ny - sy) <= 24 and from[key(nx, ny)] == nil
          and (not blocked(nx, ny) or (nx == tx and ny == ty)) then
        from[key(nx, ny)] = { x, y, d[1] }
        queue[#queue + 1] = { nx, ny }
      end
    end
  end
end

-- R searches for the bound species and the player walks to its tile until the battle starts. A
-- search that finds nothing nearby, gets away or loses the signal is paged and R is pressed again.
-- `onSearch(p, n)` sees the nth search that starts.
local function dexNavWalk(tag, onSearch)
  local started = 0
  for attempt = 1, 40 do
    rest(30)
    local p = dnPtr()
    if not p then
      seen = {}
      pressR()
      for _ = 1, 120 do rest(1); p = dnPtr(); if p and F.r16(p) ~= 0 then break end; p = nil end
      if p then
        started = started + 1
        local x, y = F.pos()
        F.L(string.format("  %s search %d (R %d): target (%d,%d) player (%d,%d)", tag, started, attempt,
          F.rs16(p + 18) - 7, F.rs16(p + 20) - 7, x, y))
        if onSearch then onSearch(p, started) end
      end
    end
    if p then
      for _ = 1, 80 do
        if inBattle() then return true end
        if not dnPtr() then break end
        local x, y = F.pos()
        local tx, ty = F.rs16(p + 18) - 7, F.rs16(p + 20) - 7 -- a water Pokemon moves
        if x == tx and y == ty then rest(10)
        else
          local dir = firstStep(tx, ty)
          if not dir then break end
          move(dir)
        end
      end
      for _ = 1, 120 do if inBattle() then return true end; rest(1) end
    end
    for _ = 1, 30 do
      if inBattle() then return true end
      sampleText()
      if hasControl() then break end
      page()
    end
    if not p then F.L(string.format("  %s R %d: no search at %s, said %s", tag, attempt, where(), seen[#seen] or "")) end
  end
  return inBattle()
end
local function isAction()
  local cb = F.r32(S.gBattlerControllerFuncs) & ~1
  for _, fn in ipairs(S.ActionInputFunctions) do if cb == (fn & ~1) then return true end end
  return false
end
-- The action box is two by two: Up and Left reach the top-left choice, then Right and Down.
local function choose(action)
  F.press("Up", 2); F.idle(6); F.press("Left", 2); F.idle(6)
  if action == 1 or action == 3 then F.press("Right", 2); F.idle(6) end
  if action >= 2 then F.press("Down", 2); F.idle(6) end
  F.press("A", 2); F.idle(30)
end

-- Run one battle: `pick(turn)` names the action. FIGHT takes the first move (SURF). B pages text.
local function fight(tag, pick)
  local outcome, flags, turn = 0, nil, 0
  for i = 1, 20000 do
    if F.outcome() ~= 0 then outcome = F.outcome() end
    if not inBattle() then break end
    sampleText()
    if isAction() then
      F.idle(20)
      turn = turn + 1
      if not flags then flags = F.battleFlags(); F.shot(tag .. "_action") end
      local act = pick(turn)
      choose(act)
      if act == ACT_FIGHT then F.idle(20); F.press("A", 2); joypad.set({}); F.idle(30) end
    elseif i % 15 == 0 then
      F.press("B", 2); joypad.set({}) -- keys stay held until released
    else
      emu.frameadvance()
    end
    if i % 120 == 0 and F.reportCrash(tag .. "_battle") then break end
  end
  return outcome, flags or F.battleFlags()
end

-- ---- the places -------------------------------------------------------------------------------

local function windowShown()
  local s = decodeStr(S.gStringVar4, 40)
  return tonumber(s:match("(%d+)%s*$") or "-1"), s
end

-- `mode()` names how the player stands ("bike", "foot", "under") and `same()` checks it after.
local function play(tag, map, mode, same)
  local c0 = chain()
  local started = dexNavWalk(tag .. " 1")
  local bx, by = F.pos()
  if not F.check(tag .. ": the DexNav search finds the Pokemon and the battle starts", started, where()) then return end
  local outcome, flags = fight(tag .. " 1", function() return ACT_FIGHT end)
  F.L(string.format("  %s 1: outcome=%d flags=0x%X chain %d->%d", tag, outcome, flags, c0, chain()))
  F.check(tag .. ": the DexNav battle is an ordinary wild battle", (flags & BATTLE_TYPE_SAFARI) == 0 and flags ~= 0,
    string.format("flags=0x%X", flags))
  F.check(tag .. ": SURF wins it and the chain is 1", outcome == B_OUTCOME_WON and chain() == 1,
    string.format("outcome=%d chain=%d", outcome, chain()))
  local ok = afterBattle()
  F.shot(tag .. "_after1")
  local x1, y1 = F.pos()
  F.check(tag .. ": back on " .. mode .. " where the battle started, with no search left", ok and on(map)
    and x1 == bx and y1 == by and same() and not searching(), string.format("%s, started (%d,%d) avatar=%02X searching=%s control=%s",
      where(), bx, by, avatar(), tostring(searching()), tostring(ok)))
  local shown, text
  local again = dexNavWalk(tag .. " 2", function(_, n)
    if n > 1 then return end
    rest(2); shown, text = windowShown()
    F.L(string.format("  %s 2: first window '%s'", tag, text))
  end)
  bx, by = F.pos()
  if not F.check(tag .. ": a second search finds a Pokemon", again, where()) then return end
  F.check(tag .. ": the next search's window shows the chain of 1", shown == 1, "window=" .. tostring(text))
  local out2 = fight(tag .. " 2", function() return ACT_RUN end)
  F.check(tag .. ": RUN gets away and the chain is 0", out2 == B_OUTCOME_RAN and chain() == 0,
    string.format("outcome=%d chain=%d", out2, chain()))
  ok = afterBattle()
  F.shot(tag .. "_after2")
  x1, y1 = F.pos()
  F.check(tag .. ": still on " .. mode .. " where that battle started, with no search left", ok and on(map)
    and x1 == bx and y1 == by and same() and not searching(), string.format("%s, started (%d,%d) avatar=%02X searching=%s",
      where(), bx, by, avatar(), tostring(searching())))
  F.check(tag .. ": no crash", not F.crashScreen())
end

local function bike()
  local tag = "bike"
  hold = {}
  setFlagRaw(FLAG_GOT_BICYCLE)
  giveItem(ITEM_BICYCLE, 1)
  setRegion(REGION_KANTO)
  if not F.check(tag .. ": warp into the Route 16 gate", warpXY(GATE[1], GATE[2], 9, 12, "gate"), where()) then return end
  F.leg(2, 12)
  for _ = 1, 3 do if on(ROUTE16) then break end; F.step("Left") end
  for _ = 1, 300 do if on(ROUTE16) and hasControl() then break end; F.idle(1) end
  awaitControl(600)
  F.check(tag .. ": the gate arms the road and puts the player on the bike", on(ROUTE16)
    and (avatar() & AV_ACRO) ~= 0 and flag(FLAG_SYS_ON_CYCLING_ROAD),
    string.format("%s avatar=%02X road=%s", where(), avatar(), tostring(flag(FLAG_SYS_ON_CYCLING_ROAD))))
  for _ = 1, 10 do local x = F.pos(); if x <= 13 then break end; move("Left") end
  -- Down to Route 17; once on the slope, B holds the bike between moves. Then right, across the
  -- grass, to the road's east edge at its foot: the bike keeps seven tiles clear, so DexNav finds
  -- grass only with the patch up and to the left.
  for _ = 1, 40 do
    if on(ROUTE17) then hold = { B = true } end
    local _, y = F.pos()
    if on(ROUTE17) and y >= 21 then break end
    move("Down")
  end
  for _ = 1, 12 do local x = F.pos(); if x >= 21 then break end; move("Right") end
  rest(60)
  local x, y = F.pos()
  F.L(string.format("  bike: acro state %d running %d", F.r8(S.gPlayerAvatar + 8), F.r8(S.gPlayerAvatar + 2)))
  F.check(tag .. ": the bike rides onto Route 17 and B holds it on the slope", on(ROUTE17) and x == 21 and y >= 21
    and (avatar() & AV_ACRO) ~= 0, string.format("%s avatar=%02X", where(), avatar()))
  setVar(VAR_DEXNAV_SPECIES, SPECIES_DODUO)
  play(tag, ROUTE17, "the bike", function() return (avatar() & AV_ACRO) ~= 0 and flag(FLAG_SYS_ON_CYCLING_ROAD) end)
  -- Let go: the slope takes the bike south again. Columns 13 to 16 slide into the road's pond
  -- (Cycling Road water, which only a surfer enters), so ride east of it first.
  for _ = 1, 8 do local x = F.pos(); if x >= 18 then break end; move("Right") end
  local _, y1 = F.pos()
  hold = {}
  rest(90)
  local _, y2 = F.pos()
  F.check(tag .. ": let go, the slope pulls the bike south again", on(ROUTE17) and y2 > y1,
    string.format("y %d->%d %s", y1, y2, where()))
end

local function foot()
  local tag = "foot"
  hold = {}
  giveItem(ITEM_SKY_CHARM, 1)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_SKY_CHARM)
  setRegion(REGION_KANTO)
  if not F.check(tag .. ": warp to Route 16", warpXY(ROUTE16[1], ROUTE16[2], 29, 13, "route16"), where()) then return end
  clearText()
  F.press("Select", 2); F.idle(150)
  for _ = 1, 10 do sampleText(); if hasControl() then break end; F.press("B", 2); F.idle(40) end
  if not flying() then F.L("  foot takeoff said: " .. table.concat(seen, " | ")) end
  if not F.check(tag .. ": the Sky Charm takes off on Route 16", flying(), where()) then return end
  for _ = 1, 30 do local x = F.pos(); if x <= 13 then break end; if not move("Left") then break end end
  for _ = 1, 40 do local _, y = F.pos(); if on(ROUTE17) and y >= 15 then break end; if not move("Down") then break end end
  F.press("Select", 2); F.idle(150)
  for _ = 1, 10 do if hasControl() then break end; F.press("B", 2); F.idle(40) end
  local x, y = F.pos()
  F.check(tag .. ": the Sky Charm lands on Route 17 on foot, with the road not armed", on(ROUTE17) and not flying()
    and (avatar() & AV_ON_FOOT) ~= 0 and not flag(FLAG_SYS_ON_CYCLING_ROAD) and x == 13 and y >= 15,
    string.format("%s avatar=%02X flying=%s road=%s", where(), avatar(), tostring(flying()), tostring(flag(FLAG_SYS_ON_CYCLING_ROAD))))
  rest(90)
  local x2, y2 = F.pos()
  F.check(tag .. ": on foot the slope does not pull", x2 == x and y2 == y, where())
  setVar(VAR_DEXNAV_SPECIES, SPECIES_DODUO)
  play(tag, ROUTE17, "foot", function() return (avatar() & AV_ON_FOOT) ~= 0 and not flag(FLAG_SYS_ON_CYCLING_ROAD) end)
  F.check(tag .. ": the walker walks on", F.step("Left") or F.step("Up"), where())
end

local function dive(tag, surface, under, x, y)
  hold = {}
  setRegion(REGION_HOENN)
  if not F.check(tag .. ": warp to the deep water", warpXY(surface[1], surface[2], x, y, tag), where()) then return end
  clearText()
  F.press("A", 2)
  for _ = 1, 600 do
    sampleText()
    if on(under) and hasControl() then break end
    if yesNoLive() then F.idle(10); F.press("A", 2) elseif not hasControl() and math.random(8) == 1 then F.press("A", 2) end
    F.idle(1)
  end
  awaitControl(600)
  if not F.check(tag .. ": DIVE takes the player under the sea", on(under) and (avatar() & AV_UNDERWATER) ~= 0,
    string.format("%s avatar=%02X said=%s", where(), avatar(), table.concat(seen, " | "))) then return end
  setVar(VAR_DEXNAV_SPECIES, SPECIES_CLAMPERL | ENV_WATER)
  play(tag, under, "the sea floor", function() return (avatar() & AV_UNDERWATER) ~= 0 end)
end

-- ---- run -------------------------------------------------------------------------------------

local function want(n) return not ONLY or n:find(ONLY, 1, true) end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  awaitControl(600)
  math.randomseed(20)
  setFlagRaw(FLAG_SYS_POKEMON_GET); setFlagRaw(FLAG_SYS_POKEDEX_GET); setFlagRaw(FLAG_SYS_DEXNAV_GET)
  createMon(SPECIES_MEW, 70, { MOVE_SURF, MOVE_DIVE, MOVE_SPLASH })
  for _, b in ipairs(BADGES) do setFlagRaw(b) end
  -- The road's Bikers are beaten (Kanto's trainer bank), so none stops the ride or the walk.
  for i = 0, 79 do F.w8(F.sb3() + S.SaveBlock3.kantoTrainerFlags + i, 0xFF) end
  F.check("setup: a Mew with SURF and DIVE leads", partyCount() == 1, "party=" .. partyCount())
  local function repel()
    setVar(VAR_REPEL_STEP_COUNT, 250)
    F.w8(S.gParties + 0x54, 100) -- the Repel compares the lead's level byte
  end
  -- The walker goes first: once the gate has armed the road, Route 16 puts every arrival on the bike.
  for _, place in ipairs({ "foot", "bike", "dive124", "dive126" }) do
    if want(place) then
      F.L("== " .. place)
      repel()
      if place == "bike" then bike()
      elseif place == "foot" then foot()
      elseif place == "dive124" then dive("dive124", ROUTE124, UNDER124, 14, 33)
      else dive("dive126", ROUTE126, UNDER126, 61, 24) end
      joypad.set({})
    end
  end
  F.L("frames used: " .. tostring(emu.framecount()))
  F.check("no crash", not F.crashScreen())
  F.finish()
end)
