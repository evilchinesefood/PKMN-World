-- Southern Island's Lati after a Hall of Fame: knocked out, then brought back by a league title.
--
-- The Eon Ticket is a champion reward (the World Transit harbor desk hands it over once any one
-- region's league is cleared), so the Southern Island Latios/Latias is postgame content. Knocking
-- it out sets FLAG_DEFEATED_LATIAS_OR_LATIOS and the pedestal only prints its sign from then on.
-- Both Hall of Fame scripts mean to undo that for a player who never caught it: Hoenn's
-- EverGrandeCity_HallOfFame_EventScript_ResetDefeatedEventLegendaries clears the flag, and Johto's
-- SetGameClearFlags calls JohtoHoF_RespawnLatis under call_if_unset FLAG_CAUGHT_LATIAS_OR_LATIOS.
--
-- Nothing here is hand-set: a real Lv100 Rayquaza knocks the Lati out through the pedestal's own
-- script, the room's own ON_FRAME scene runs the Hall of Fame, the file is continued from the
-- title with real input, and the pedestal is pressed again to see whether the encounter is live.
--
-- One region per run, Johto by default; a PW_CASE_NAME ending in Hoenn plays the Hoenn round
-- instead. Hoenn is the control: it proves the knockout, the refusal and the respawn all work, so
-- a Johto failure is the Johto script and not the harness. Only Johto is registered in cases.tsv,
-- which allows one row per suite file; run the control by hand when triaging.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/SouthernIslandLatiHofRespawn.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or ""
local F = require("lib").new(S, CASE ~= "" and CASE or "SouthernIslandLatiHofRespawn")

local HUB_GROUP = 100
local ISLAND_GRP, ISLAND_MAP = 26, 10        -- MAP_SOUTHERN_ISLAND_INTERIOR
local ISLAND_EXT_MAP = 9                     -- MAP_SOUTHERN_ISLAND_EXTERIOR
local PEDESTAL_X, PEDESTAL_Y = 13, 12        -- the tile below the sign at (13,11)
local HOENN_HOF_GRP, HOENN_HOF_MAP = 16, 11
local JOHTO_HOF_GRP, JOHTO_HOF_MAP = 99, 10

local REGION_VARS_START = 0xA000
local VAR_LEAGUE_STATE = 0xA080 + 0x3B
local FLAG_ENCOUNTERED_LATIAS_OR_LATIOS = 0xCE
local FLAG_DEFEATED_LATIAS_OR_LATIOS = 0x1C8
local FLAG_CAUGHT_LATIAS_OR_LATIOS = 0x1C9
local FLAG_ENABLE_SHIP_SOUTHERN_ISLAND = 0x948 + 0x53
local FLAG_JOHTO_CHAMPION = 0xA49
local FLAG_BADGE01_GET = 0x948 + 0x7       -- obedience reads the active region's badge bank
local PARTY_SIZE = 6
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local SPECIES_RAYQUAZA, MOVE_SWIFT = 384, 129
local B_OUTCOME_WON = 1

local BUTTONS = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
local rngState = 1968
local function rnd(n)
  rngState = (rngState * 1103515245 + 12345) & 0x7FFFFFFF
  return rngState % n
end

-- ------------------------------------------------------------------ RAM

local function flagAddr(id) return F.sb1() + S.SaveBlock1.flags + id // 8, 1 << (id % 8) end
local function flagGet(id) local a, b = flagAddr(id); return F.r8(a) & b ~= 0 end
local function flagSet(id, on)
  local a, b = flagAddr(id)
  F.w8(a, on and (F.r8(a) | b) or (F.r8(a) & (~b & 255)))
end
local function regionVarSet(id, v) F.w16(F.sb3() + S.SaveBlock3.regionVars + (id - REGION_VARS_START) * 2, v) end

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function warp(g, m, w, tag)
  local gh, gt, go = d(g); local mh, mt, mo = d(m); local wh, wt, wo = d(w or 0)
  return F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, g, m, tag)
end

-- Instant text and Battle Style SET, so a pure-A driver is never asked to switch.
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, F.r16(a) | 0x0007 | 0x0200)
end

-- -------------------------------------------------------- script injection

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
end
local function clearParty()
  for off = 0, PARTY_SIZE * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function giveMon(species, level, move)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for _, m in ipairs({ move, 0, 0, 0 }) do le16(b, m) end
  b[#b + 1] = 0x02
  local before = F.r8(S.gPartiesCount)
  runScript(b); F.idle(30)
  return F.r8(S.gPartiesCount) == before + 1
end

-- ------------------------------------------------------------- driving

local function scriptMenuActive()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    local fn = F.r32(a + S.Task.func) & 0xFFFFFFFE
    if F.r8(a + S.Task.isActive) ~= 0
      and (fn == S.Task_HandleYesNoInput or fn == S.Task_HandleMultichoiceInput) then return true end
  end
  return false
end
local function hasControl()
  return F.ow() and not scriptMenuActive() and F.r8(S.sLockFieldControls) == 0
      and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function awaitControl(tag, frames)
  local calm = 0
  for _ = 1, (frames or 6000) // 4 do
    if F.reportCrash(tag) then return false end
    calm = hasControl() and calm + 1 or 0
    if calm >= 8 then return true end
    if calm == 0 then F.press("B", 2); F.idle(2) else F.idle(4) end
  end
  return hasControl()
end
local function inBattle() return F.cb2() == S.BattleMainCB2 and F.battlers() > 0 end

local CHARMAP = {}
for i = 0, 9 do CHARMAP[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do CHARMAP[0xBB + i] = string.char(65 + i) end
for i = 0, 25 do CHARMAP[0xD5 + i] = string.char(97 + i) end
CHARMAP[0x00] = " "; CHARMAP[0xAD] = "."; CHARMAP[0xAE] = "-"; CHARMAP[0xB8] = ","
CHARMAP[0xAB] = "!"; CHARMAP[0xAC] = "?"
local function battleText()
  local t = {}
  for i = 0, 299 do
    local b = F.r8(S.gDisplayedStringBattle + i)
    if b == 0xFF then break end
    local c = CHARMAP[b]
    if c then t[#t + 1] = c elseif b == 0xFE or b == 0xFA or b == 0xFB then t[#t + 1] = " " end
  end
  return table.concat(t)
end

local TRACE = os.getenv("PW_LATI_TRACE")

-- Press A only; a directional press drifts the battle menu out of FIGHT.
local function pureA(tag, budget, until_)
  local last
  for f = 1, budget do
    if f % 20 == 0 and F.reportCrash(tag) then return false, "crash" end
    if TRACE then
      local t = battleText()
      if t ~= last then last = t; F.L(string.format("    f%d: %s", f, t)) end
    end
    if until_() then return true, "done" end
    if f % 3 == 0 then F.press("A", 2) else F.idle(2) end
  end
  return false, "budget"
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
  local seen = { hof = false }
  local f, nextCrash = 0, 600
  while f < budget do
    local c = F.cb2()
    if isHof(c) then seen.hof = true end
    if isFrontEnd(c) then seen.frontEnd = c; break end
    if f >= nextCrash then
      nextCrash = nextCrash + 600
      if F.noteCrash(tag .. "_mash" .. f) then break end
    end
    local hold = 2 + rnd(5)
    local btn = BUTTONS[rnd(#BUTTONS) + 1]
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
  F.shot(tag .. "_main_menu")
  if F.cb2() ~= S.CB2_MainMenu then return false end
  F.press("A", 2) -- CONTINUE is the first row whenever a save exists
  for _ = 1, 4000 do if F.ow() then break end F.idle(1) end
  return F.ow()
end

-- --------------------------------------------------------- the pedestal

-- Every live object on the map, so a blocked walk names what is standing in the way.
local function dumpObjects(tag)
  local out = {}
  for i = 0, 15 do
    local a = S.gObjectEvents + i * S.ObjectEvent.stride
    if F.r8(a + S.ObjectEvent.flags1) % 2 == 1 then          -- bit 0 is `active`
      out[#out + 1] = string.format("local=%d gfx=%d at(%d,%d)", F.r8(a + S.ObjectEvent.localId),
        F.r16(a + S.ObjectEvent.graphicsId), F.r16(a + S.ObjectEvent.x) - 7,
        F.r16(a + S.ObjectEvent.y) - 7)
    end
  end
  F.L(string.format("  objects[%s] %s", tag, table.concat(out, " | ")))
end

-- Walk to the tile below the Eon pedestal and press A. Returns whether a battle started.
local function pressPedestal(tag, waitFrames)
  local reached = F.leg(PEDESTAL_X, PEDESTAL_Y)
  local px, py = F.pos()
  if not reached then dumpObjects(tag .. "_blocked") end
  if not F.check(tag .. ": walked to the Eon pedestal", reached, string.format("at (%d,%d)", px, py)) then
    return nil
  end
  F.face("Up")
  F.press("A", 3)
  for _ = 1, (waitFrames or 2400) // 4 do
    if F.reportCrash(tag .. "_pedestal") then return nil end
    if inBattle() then F.idle(30); return true end
    F.idle(4)
  end
  return false
end

local function dumpParty(tag)
  local n = F.r8(S.gPartiesCount)
  local out = {}
  for i = 0, n - 1 do
    local a = S.gParties + i * S.Pokemon.size
    out[#out + 1] = string.format("[%d] lv=%d hp=%d/%d", i, F.r8(a + S.Pokemon.level),
      F.r16(a + S.Pokemon.hp), F.r16(a + S.Pokemon.maxHP))
  end
  F.L(string.format("  party[%s] n=%d %s", tag, n, table.concat(out, " ")))
end

local function koTheLati(tag)
  local started = pressPedestal(tag, 3000)
  if not F.check(tag .. ": the Lati flies in and the battle starts", started == true) then return false end
  F.shot(tag .. "_battle")
  for i = 0, 1 do
    local a = S.gBattleMons + i * S.BattlePokemon.size
    F.L(string.format("  battler %d hp=%d/%d moves=%d,%d,%d,%d", i, F.r16(a + S.BattlePokemon.hp),
      F.r16(a + S.BattlePokemon.maxHP), F.r16(a + S.BattlePokemon.moves),
      F.r16(a + S.BattlePokemon.moves + 2), F.r16(a + S.BattlePokemon.moves + 4),
      F.r16(a + S.BattlePokemon.moves + 6)))
  end
  local done = pureA(tag .. "_fight", 40000, function() return not inBattle() end)
  if not F.check(tag .. ": the Lati battle ended", done) then return false end
  F.idle(30)
  local out = F.outcome()
  F.check(tag .. ": the Lati was knocked out (not caught or fled)", out == B_OUTCOME_WON, "outcome=" .. out)
  F.check(tag .. ": control returns after it flew away", awaitControl(tag .. "_afterko", 8000))
  F.shot(tag .. "_after_ko")
  F.check(tag .. ": FLAG_DEFEATED_LATIAS_OR_LATIOS is set", flagGet(FLAG_DEFEATED_LATIAS_OR_LATIOS))
  F.check(tag .. ": the Lati was not caught", not flagGet(FLAG_CAUGHT_LATIAS_OR_LATIOS))
  return out == B_OUTCOME_WON and flagGet(FLAG_DEFEATED_LATIAS_OR_LATIOS)
end

-- Leave and come back so the map (and FLAG_TEMP_2) is reloaded, then press the pedestal again.
local function revisitIsland(tag)
  if not F.check(tag .. ": left the island", warp(ISLAND_GRP, ISLAND_EXT_MAP, 0, tag .. "_out")) then return nil end
  if not F.check(tag .. ": back on Southern Island", warp(ISLAND_GRP, ISLAND_MAP, 0, tag .. "_in")) then return nil end
  F.check(tag .. ": control on the island", awaitControl(tag .. "_island", 6000))
  return pressPedestal(tag, 2400)
end

local function induct(tag, grp, map)
  if not F.check(tag .. ": reached the Hall of Fame", warp(grp, map, 0, tag .. "_hof")) then return false end
  F.shot(tag .. "_hof_room")
  local seen = mashToFrontEnd(tag, 60000)
  F.L(string.format("  %s: hof=%s frontEnd=%08X after %d frames", tag, tostring(seen.hof),
    seen.frontEnd or 0, seen.frames))
  F.check(tag .. ": the Hall of Fame screen ran", seen.hof)
  if not F.check(tag .. ": mashing ends at the front end", seen.frontEnd ~= nil) then return false end
  if not F.check(tag .. ": Continue reaches the field", continueFromFrontEnd(tag)) then return false end
  F.idle(60)
  F.check(tag .. ": control returns after Continue", awaitControl(tag .. "_continued", 12000))
  F.shot(tag .. "_continued")
  return true
end

-- --------------------------------------------------------------- a case

local function runRegion(tag, grp, map, prepare)
  F.L("== " .. tag .. " ==")
  if not F.check(tag .. ": reached Southern Island", warp(ISLAND_GRP, ISLAND_MAP, 0, tag .. "_island")) then return end
  F.check(tag .. ": control on the island", awaitControl(tag .. "_arrive", 6000))
  instantText()
  if not koTheLati(tag) then return end

  local again = revisitIsland(tag .. " after the KO")
  F.check(tag .. ": a knocked-out Lati stays gone until a title", again == false,
    "battle started again = " .. tostring(again))
  F.shot(tag .. "_gone")

  if prepare then prepare() end
  if not induct(tag, grp, map) then return end

  F.check(tag .. ": the Hall of Fame cleared FLAG_DEFEATED_LATIAS_OR_LATIOS",
    not flagGet(FLAG_DEFEATED_LATIAS_OR_LATIOS))
  if not F.check(tag .. ": back on Southern Island", warp(ISLAND_GRP, ISLAND_MAP, 0, tag .. "_return")) then return end
  F.check(tag .. ": control on the island", awaitControl(tag .. "_return", 6000))
  local back = pressPedestal(tag .. " after the title", 3000)
  F.shot(tag .. "_after_title")
  F.check(tag .. ": the Lati can be faced again after the title", back == true,
    "battle started = " .. tostring(back))
  if back == true then
    -- Finish the rematch so the round ends on the field, not mid-battle or mid-cutscene.
    F.check(tag .. ": the rematch ends",
      pureA(tag .. "_second", 40000, function() return not inBattle() end))
    F.idle(30)
    F.check(tag .. ": control returns after the rematch", awaitControl(tag .. "_settle", 12000))
    dumpObjects(tag .. "_round_end")
  end
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.idle(40)

  clearParty()
  F.check("a single Lv100 Rayquaza is the whole party", giveMon(SPECIES_RAYQUAZA, 100, MOVE_SWIFT))
  F.check("party of one", F.r8(S.gPartiesCount) == 1, "n=" .. F.r8(S.gPartiesCount))
  dumpParty("given")
  -- Southern Island is a Hoenn map, so Hoenn's badges decide whether a Lv100 mon obeys.
  for i = 0, 7 do flagSet(FLAG_BADGE01_GET + i, true) end
  -- The ticket itself is the harbor desk's champion reward; the island script reads the flag.
  flagSet(FLAG_ENABLE_SHIP_SOUTHERN_ISLAND, true)
  F.check("the Southern Island ferry is enabled", flagGet(FLAG_ENABLE_SHIP_SOUTHERN_ISLAND))
  F.check("the Lati is unresolved at the start",
    not flagGet(FLAG_DEFEATED_LATIAS_OR_LATIOS) and not flagGet(FLAG_CAUGHT_LATIAS_OR_LATIOS)
    and not flagGet(FLAG_ENCOUNTERED_LATIAS_OR_LATIOS))
  instantText()

  -- One region per run. Two rounds back to back do not work here: the second re-enters the island
  -- straight out of the first round's finished rematch, and its opening walk starts before the
  -- player object is back in gObjectEvents, so the walk goes nowhere. The dump at that failed walk
  -- prints an empty object table, and the master ROM fails it identically, so it is this harness's
  -- warp timing and not the game. The two rounds are separate runs instead.
  if CASE:find("Hoenn", 1, true) then
    runRegion("hoenn", HOENN_HOF_GRP, HOENN_HOF_MAP, nil)
  else
    runRegion("johto", JOHTO_HOF_GRP, JOHTO_HOF_MAP, function()
      -- Reach the Johto rematch ceremony: champion of Johto, league state at the champion's win.
      flagSet(FLAG_JOHTO_CHAMPION, true)
      regionVarSet(VAR_LEAGUE_STATE, 6)
    end)
  end

  F.finish()
end)
