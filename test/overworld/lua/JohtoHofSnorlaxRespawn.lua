-- A knocked-out SNORLAX and the JOHTO Hall of Fame's respawn list.
--
-- KANTO's two SNORLAX (ROUTE 12 and ROUTE 16) are the only ones in the game: no wild table lists
-- the species and there is no MUNCHLAX, so a player who knocks one out or runs from it has used
-- that encounter up. Each route's script sets its hide flag BEFORE the battle, so catching it,
-- fainting it and fleeing all record the same way -- which is exactly the "unresolved encounter"
-- the JOHTO Hall of Fame's rematch branch exists to put back, alongside MEWTWO, LAPRAS, the birds
-- and SUDOWOODO.
--
-- The suite plays it: POKe FLUTE in the bag, wake the ROUTE 12 SNORLAX with a real A press and a
-- real YES, win the wild battle, confirm the route is empty across a re-entry, then clear JOHTO's
-- league twice through the room's own ON_FRAME ceremony (the first clear must NOT restore it --
-- that branch has no respawn list) and come back.
--
-- `PW_SNORLAX_SEED=<n>` reseeds the induction mash.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/JohtoHofSnorlaxRespawn.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "JohtoHofSnorlaxRespawn")

local HUB = 100
local ROUTE12, ROUTE11 = { 37, 30 }, { 37, 29 }
local NEW_BARK = { 75, 0 }
local JOHTO_HOF_GRP, JOHTO_HOF_MAP = 99, 10
local SNORLAX_LOCALID, SNORLAX_X, SNORLAX_Y = 5, 14, 70
local STAND_X, STAND_Y = 14, 71
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local ROW_GIVE = 3
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local ITEM_POKE_FLUTE = 724
local FLAG_GOT_POKE_FLUTE = 0xC7D
local FLAG_HIDE_ROUTE_12_SNORLAX, FLAG_HIDE_ROUTE_16_SNORLAX = 0xA94, 0xAC0
local FLAG_JOHTO_CHAMPION = 0xA49
local FLAG_IS_KANTO_CHAMPION = 0x613D   -- the marker that the rematch branch's list ran
local VAR_LEAGUE_STATE = 0xA080 + 0x3B
local REGION_VARS_START = 0xA000
local SEED = tonumber(os.getenv("PW_SNORLAX_SEED") or "") or 1096

local MASH = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
local rngState = SEED
local function rnd(n)
  rngState = (rngState * 1103515245 + 12345) & 0x7FFFFFFF
  return (rngState >> 8) % n
end

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function on(m) return F.grp() == m[1] and F.mapn() == m[2] end
local function flagAddr(id)
  if id >= 0x6000 then return F.sb3() + S.SaveBlock3.johtoFlags + (id - 0x6000) // 8, (id - 0x6000) % 8 end
  return F.sb1() + S.SaveBlock1.flags + id // 8, id % 8
end
local function flag(id) local a, b = flagAddr(id); return (F.r8(a) >> b) & 1 == 1 end
local function regionVarAddr(id) return F.sb3() + S.SaveBlock3.regionVars + (id - REGION_VARS_START) * 2 end
local function regionVar(id) return F.r16(regionVarAddr(id)) end
local function setRegionVar(id, v) F.w16(regionVarAddr(id), v) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function free(n)
  for _ = 1, n or 40 do
    if hasControl() then return true end
    F.press("B", 2); F.idle(20)
  end
  return hasControl()
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function warp(m, x, y)
  free()
  runScript({ 0x39, m[1], m[2], 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 700 do
    F.idle(4)
    local px, py = F.pos()
    if on(m) and px == x and py == y and hasControl() then F.idle(20); return true end
  end
  return false
end
-- Same warp command through a real warp id, for a map whose entry coordinates do not matter.
local function warpWarp(g, m, id)
  free()
  runScript({ 0x39, g, m, id, 0, 0, 0, 0, 0x27, 0x02 })
  for _ = 1, 700 do
    F.idle(4)
    if F.grp() == g and F.mapn() == m and hasControl() then F.idle(20); return true end
  end
  return false
end
-- The Hall of Fame's ON_FRAME ceremony takes the controls as the map loads, so this one waits
-- only for the map.
local function warpToScene(g, m, x, y)
  free()
  runScript({ 0x39, g, m, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 700 do
    F.idle(4)
    if F.grp() == g and F.mapn() == m then return true end
  end
  return false
end

local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
-- The lead must win both SNORLAX battles under any roll. With no badges, Gen 8 obedience makes a
-- level 100 Pokemon obey every turn only if it is the player's own and was met at level 10 or
-- lower. The debug party's lead has a random OT, so it napped or ignored orders on most turns and
-- the battle's result was luck. `createmon` gives the player's own Pokemon, then the met level goes
-- to 1 (substruct 3, encrypted with personality ^ otId, checksum adjusted). SWIFT never misses,
-- and from a level 100 PORYGON-Z its lowest roll is above the most HP a level 30 SNORLAX can have.
local SPECIES_PORYGON_Z, MOVE_SWIFT = 474, 129
local function giveLead()
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, SPECIES_PORYGON_Z); le16(b, 100)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, MOVE_SWIFT); le16(b, 0); le16(b, 0); le16(b, 0)
  b[#b + 1] = 0x02
  runScript(b)
  F.idle(30); free()
  local a = S.gParties
  local pers, otid = F.r32(a), F.r32(a + 4)
  local key = pers ~ otid
  local w = {}
  for k = 0, 11 do w[k] = F.r32(a + 32 + k * 4) ~ key end
  local s3 = F.r8(S.sSubstructOffsets + 72 + pers % 24) * 3
  w[s3] = (w[s3] & ~(0x7F << 16)) | (1 << 16)
  local sum = 0
  for k = 0, 11 do
    sum = sum + (w[k] & 0xFFFF) + ((w[k] >> 16) & 0xFFFF)
    F.w32(a + 32 + k * 4, (w[k] ~ key) & 0xFFFFFFFF)
  end
  F.w16(a + 28, sum & 0xFFFF)
end
-- Debug root row 3 = "Give X…", submenu row 0 = "Give item XYZ…". The id field clamps at min = 1
-- and starts there, so F.spin(h,t,o) yields 1 + 100h + 10t + o: the POKe FLUTE (724) is (7,2,3).
local function giveFlute()
  F.dbg(); F.idle(60)
  tapDown(ROW_GIVE); F.press("A", 3); F.idle(60)
  F.press("A", 3); F.idle(60)
  F.spin(7, 2, 3)
  F.press("A", 2); F.idle(60)
  F.bOut(4); F.idle(60)
  free()
end

local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end

local function isHof(c)
  return c == S.CB2_DoHallOfFameScreen or c == S.CB2_DoHallOfFameScreenFrlg
    or c == S.CB2_HallOfFame or c == S.CB2_HofIdle
end
local function isFrontEnd(c)
  return c == S.MainCB2_Intro or c == S.CB2_InitCopyrightScreenAfterBootup
    or c == S.MainCB2_WorldTitleScreen or c == S.CB2_InitMainMenu or c == S.CB2_MainMenu
    or c == S.CB2_InitTitleScreen
end
local function mashToFrontEnd(tag, budget)
  local seen, f, nextCrash = { hof = false }, 0, 600
  while f < budget do
    local c = F.cb2()
    if isHof(c) then seen.hof = true end
    if isFrontEnd(c) then seen.frontEnd = c; break end
    if f >= nextCrash then
      nextCrash = nextCrash + 600
      if F.noteCrash(tag .. "_mash" .. f) then break end
    end
    local hold, btn = 2 + rnd(5), MASH[rnd(#MASH) + 1]
    for _ = 1, hold do joypad.set({ [btn] = true }); emu.frameadvance() end
    local gap = rnd(6)
    for _ = 1, gap do joypad.set({}); emu.frameadvance() end
    f = f + hold + gap
  end
  joypad.set({})
  seen.frames = f
  return seen
end
local function continueFromFrontEnd(tag)
  for _ = 1, 3000 do
    local c = F.cb2()
    if c == S.MainCB2_WorldTitleScreen or c == S.CB2_MainMenu then break end
    if c == S.MainCB2_Intro then F.press("Start", 2) end
    F.idle(1)
  end
  if F.cb2() == S.MainCB2_WorldTitleScreen then F.idle(120); F.press("Start", 2) end
  for _ = 1, 600 do if F.cb2() == S.CB2_MainMenu then break end F.idle(1) end
  F.idle(90)
  if F.cb2() ~= S.CB2_MainMenu then F.shot(tag .. "_no_menu"); return false end
  F.press("A", 2)
  for _ = 1, 3000 do if F.ow() then break end F.idle(1) end
  return F.ow()
end

-- One real JOHTO induction: arm the league's last state, walk into the room, let its ceremony
-- run, mash out to the title and Continue the file.
local function inductJohto(tag)
  setRegionVar(VAR_LEAGUE_STATE, 6)
  if not F.check(tag .. ": warped into the JOHTO Hall of Fame", warpToScene(JOHTO_HOF_GRP, JOHTO_HOF_MAP, 6, 13), where()) then
    return false
  end
  local seen = mashToFrontEnd(tag, 60000)
  F.L(string.format("  %s: hof=%s frontEnd=%08X after %d frames",
    tag, tostring(seen.hof), seen.frontEnd or 0, seen.frames))
  F.check(tag .. ": the Hall of Fame screen ran", seen.hof)
  if F.reportCrash(tag .. "_after_mash") then F.check(tag .. ": no crash screen", false); return false end
  if not F.check(tag .. ": Continue reaches the field", continueFromFrontEnd(tag), string.format("cb2=%08X", F.cb2())) then
    return false
  end
  F.idle(60); free(200)
  F.shot(tag .. "_continued")
  F.check(tag .. ": Continue lands in NEW BARK TOWN", on(NEW_BARK), where())
  return true
end

-- Press A through whatever the last input started, battle included, until the field is back.
local function playOut(tag)
  local started = false
  for i = 1, 30000 do
    if i % 60 == 0 and F.reportCrash(tag) then return false, started end
    local running = F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN
    if running then started = true end
    if (started or i > 900) and hasControl() then break end
    joypad.set({ A = true }); emu.frameadvance()
    joypad.set({}); emu.frameadvance()
  end
  joypad.set({})
  local back = free(80)
  F.idle(8)
  F.shot(tag)
  return back, started
end

local function snorlaxAt()
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == SNORLAX_LOCALID then
      return F.rs16(b + S.ObjectEvent.x) - 7, F.rs16(b + S.ObjectEvent.y) - 7
    end
  end
  return -1, -1
end
-- Leave the route and come back so the spawn runs from the flag again, not from a stale object.
-- The bounce map is ROUTE 11: its only map script is ON_RETURN_TO_FIELD, so nothing there can
-- take the controls and swallow the warp back (NEW BARK's story scenes did).
local function revisitRoute12(tag)
  for attempt = 1, 3 do
    free(120)
    if warpWarp(ROUTE11[1], ROUTE11[2], 0) and warp(ROUTE12, STAND_X, STAND_Y) then return true end
    F.L(string.format("  %s: revisit attempt %d ended at %s", tag, attempt, where()))
  end
  return false
end

F.run(function()
  if not F.boot(HUB) then F.check("boot to the hub", false); F.finish(); return end
  F.idle(40)
  giveLead()
  F.check("setup: a level 100 lead of the player's own is in the party",
    F.r8(S.gPartiesCount) == 1 and F.r8(S.gParties + S.Pokemon.level) == 100,
    string.format("n=%d level=%d", F.r8(S.gPartiesCount), F.r8(S.gParties + S.Pokemon.level)))
  giveFlute()
  F.check("setup: the POKe FLUTE is in the bag", F.itemCount(ITEM_POKE_FLUTE) == 1,
    "slots=" .. F.itemCount(ITEM_POKE_FLUTE))
  -- The route's own script only checks the flag, not the bag.
  local a, b = flagAddr(FLAG_GOT_POKE_FLUTE); F.w8(a, F.r8(a) | (1 << b))
  F.check("setup: a save exists before the first induction", driveSave() == "done")

  -- knockout: the real encounter, used up
  F.L("-- knockout")
  if not F.check("knockout: below the ROUTE 12 SNORLAX", warp(ROUTE12, STAND_X, STAND_Y), where()) then
    F.finish(); return
  end
  local sx, sy = snorlaxAt()
  F.check("knockout: SNORLAX is on the route to start with", sx == SNORLAX_X and sy == SNORLAX_Y,
    string.format("(%d,%d)", sx, sy))
  F.shot("route12_before")
  F.face("Up")
  F.press("A", 2)
  local back, started = playOut("knockout_battle")
  F.check("knockout: the flute scene and the battle ran and gave control back", back and started, where())
  F.check("knockout: the battle was won, not caught", F.outcome() == 1, "outcome=" .. F.outcome())
  F.check("knockout: the route's hide flag is set", flag(FLAG_HIDE_ROUTE_12_SNORLAX))
  local revisited = revisitRoute12("knockout")
  local gx, gy = snorlaxAt()
  F.check("knockout: SNORLAX is gone across a re-entry", revisited and gx == -1,
    string.format("(%d,%d) at %s", gx, gy, where()))
  F.shot("route12_empty")

  -- first clear: the first Johto title has no respawn list, so nothing may change
  F.L("-- first clear")
  if not inductJohto("first") then F.finish(); return end
  F.check("first clear: the JOHTO title is set", flag(FLAG_JOHTO_CHAMPION))
  local firstBack = revisitRoute12("first")
  local fx, fy = snorlaxAt()
  F.check("first clear: still no SNORLAX on ROUTE 12", firstBack and fx == -1, string.format("(%d,%d)", fx, fy))

  -- second clear: the rematch branch's respawn list
  F.L("-- second clear")
  if not inductJohto("second") then F.finish(); return end
  F.check("second clear: the rematch branch's list ran", flag(FLAG_IS_KANTO_CHAMPION))
  F.check("second clear: the ROUTE 12 hide flag is cleared", not flag(FLAG_HIDE_ROUTE_12_SNORLAX))
  F.check("second clear: the ROUTE 16 hide flag is cleared too", not flag(FLAG_HIDE_ROUTE_16_SNORLAX))
  if F.check("second clear: back on ROUTE 12", revisitRoute12("second"), where()) then
    local rx, ry = snorlaxAt()
    F.shot("route12_respawned")
    F.check("second clear: SNORLAX is back where it slept", rx == SNORLAX_X and ry == SNORLAX_Y,
      string.format("(%d,%d)", rx, ry))
    if rx == SNORLAX_X then
      F.face("Up")
      F.press("A", 2)
      F.idle(80)
      F.shot("respawned_box")
      local again = playOut("second_battle")
      F.check("second clear: the restored SNORLAX can be fought again", again, where())
      F.check("second clear: it was a real encounter", F.outcome() == 1, "outcome=" .. F.outcome())
    end
  end
  F.check("the field is walkable", F.ensureFree(), where())
  F.finish()
end)
