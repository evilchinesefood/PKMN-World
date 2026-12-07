-- SWEET SCENT inside the three Safari Zones and the Bug-Catching Contest plays by the mode's rules.
--
-- Sweet Scent starts its battle from the party menu, not from a step in the grass. Each zone is
-- entered through its real counter and the contest through its real gate; the lead uses SWEET
-- SCENT from the field party menu on a grass cell:
--   kanto, johto, hoenn  the battle is a Safari battle (BATTLE_TYPE_SAFARI) and RUN leaves the
--                        game going with all 30 Safari Balls; RETIRE ends it at the entrance.
--   contest              the battle is a contest battle: with one Park Ball left, the catch with
--                        it ends the contest ("The contest is over!"), the catch is judged and
--                        the parked team is back at the gate.
--
-- Setup only builds the party (an Oddish with Sweet Scent leads), sets badges, money and the
-- region, warps to the entrances and to a grass cell, lowers the contest's balls to one and leaves
-- the contest's foe at 1 HP and asleep in RAM.
-- The menus, the battle and every prompt are real input.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/SafariContestSweetScent.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "SafariContestSweetScent")
local ONLY = os.getenv("PW_SCSS_ONLY")

local REGION_KANTO, REGION_JOHTO, REGION_HOENN = 1, 2, 3
local SYS = 0x948
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET = SYS, SYS + 1
local FLAG_SYS_BUG_CONTEST_MODE = SYS + 0x21
local FLAG_SYS_SAFARI_MODE = 0x974
local VAR_BUG_CONTEST_STATE = 0xA080 + 0x0E
local VAR_REPEL_STEP_COUNT = 0x4021
local DAILY_CONTEST_BIT = 0xC1
local ITEM_SAFARI_BALL, ITEM_POKEBLOCK_CASE = 23, 722
local POCKET_POKE_BALLS = 1
local SPECIES_ODDISH, SPECIES_RATTATA = 43, 19
local MOVE_SWEET_SCENT, MOVE_TACKLE, MOVE_SPLASH = 230, 33, 150
local BATTLE_TYPE_SAFARI = 1 << 7
local CONTEXT_RUNNING = 0
local USM_ICO_PARTY = 1
local GATE_G, GATE_M = 83, 7
local CONTEST_G, CONTEST_M = 83, 5
-- From the contest entrance up to the y=29 grass band.
local CORRIDOR = { { 12, 43 }, { 15, 43 }, { 15, 42 }, { 18, 42 }, { 18, 34 },
                   { 15, 34 }, { 15, 32 }, { 11, 32 }, { 11, 30 }, { 9, 30 }, { 9, 29 } }
local BADGES = { 0x94F, 0x950, 0x951, 0x952, 0x953, 0x954, 0x955, 0x956,
  0xA4B, 0xA4C, 0xA4D, 0xA4E, 0xA4F, 0xA50, 0xA51, 0xA52,
  0x63F8, 0x63F9, 0x63FA, 0x63FB, 0x63FC, 0x63FD, 0x63FE, 0x63FF }

local ZONES = {
  { name = "kanto", region = REGION_KANTO, steps = 600, entG = 45, entM = 0, zoneG = 35, zoneM = 63,
    warp = { 0, 4, 5, 0, 0, 0, 0, 0, 2 }, approach = { { 4, 4 } }, trigger = "Up", grass = { 35, 63, 17, 9 } },
  { name = "johto", region = REGION_JOHTO, steps = 500, entG = 96, entM = 2, zoneG = 96, zoneM = 4,
    warp = { 0, 9, 6, 0, 0, 2, 0, 0, 1 }, approach = { { 9, 3 } }, trigger = "Up", grass = { 96, 6, 12, 24 } },
  { name = "hoenn", region = REGION_HOENN, steps = 500, entG = 23, entM = 0, zoneG = 26, zoneM = 3,
    warp = { 0, 2, 3, 0, 0, 0, 0, 0, 2 }, approach = { { 14, 4 }, { 9, 4 } }, trigger = "Left", grass = { 26, 3, 33, 10 } },
}

-- ---- memory -----------------------------------------------------------------------------------

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function on(g, m) return F.grp() == g and F.mapn() == m end
local function key32() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key32()) end
local function balls() return F.r8(S.gNumSafariBalls) end
local function steps() return F.r16(S.gSafariZoneStepCounter) end
local function flagAddr(n)
  if n >= 0x6000 then return F.sb3() + S.SaveBlock3.johtoFlags + (n - 0x6000) // 8 end
  return F.sb1() + S.SaveBlock1.flags + n // 8
end
local function flag(n) return (F.r8(flagAddr(n)) & (1 << (n % 8))) ~= 0 end
local function setFlagRaw(n) F.w8(flagAddr(n), F.r8(flagAddr(n)) | (1 << (n % 8))) end
local function safari() return flag(FLAG_SYS_SAFARI_MODE) end
local function contestMode() return flag(FLAG_SYS_BUG_CONTEST_MODE) end
local function contestState() return F.r16(F.sb3() + S.SaveBlock3.regionVars + (VAR_BUG_CONTEST_STATE - 0xA000) * 2) end
local function setRegion(r)
  F.w32(S.gCurrentRegion, r)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, r)
end
local function clearDaily()
  local a = F.sb3() + S.SaveBlock3.johtoFlags + (DAILY_CONTEST_BIT // 8)
  F.w8(a, F.r8(a) & ~(1 << (DAILY_CONTEST_BIT % 8)) & 0xFF)
end
local function partyCount() return F.r8(S.gPartiesCount) end
local function inBattle() return (F.cb2() & ~1) == (S.BattleMainCB2 & ~1) end
local function parkBallSlot()
  local base = F.r32(S.gBagPockets + POCKET_POKE_BALLS * S.BagPocket.stride)
  for i = 0, F.pocketCap(POCKET_POKE_BALLS) - 1 do
    if F.r16(base + i * 4) == ITEM_SAFARI_BALL then return base + i * 4 end
  end
end
local function parkBalls()
  local a = parkBallSlot()
  return a and (F.r16(a + 2) ~ F.r16(F.sb2() + S.SaveBlock2.encryptionKey)) or 0
end
local function setParkBalls(n)
  local a = parkBallSlot()
  if a then F.w16(a + 2, n ~ F.r16(F.sb2() + S.SaveBlock2.encryptionKey)) end
end

-- ---- control and text -------------------------------------------------------------------------

local function scriptLive() return F.r8(S.sGlobalScriptContextStatus) == CONTEXT_RUNNING end
local function hasControl() return F.ow() and F.r8(S.sLockFieldControls) == 0 and not scriptLive() end
local function awaitControl(budget)
  local calm = 0
  for i = 1, budget or 1200 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 20 then return true end
    if calm == 0 and i % 24 == 0 then F.press("B", 2); joypad.set({}) else F.idle(1) end
  end
  return hasControl()
end
local function yesNoLive() return F.taskLive(S.Task_HandleYesNoInput) end

local CH = { [0x00] = " ", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-", [0xB8] = ",", [0xB4] = "'",
             [0xFE] = " ", [0xFA] = " ", [0xFB] = " " }
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
local function decodeStr(addr)
  local t = {}
  for i = 0, 400 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    t[#t + 1] = CH[c] or "~"
  end
  return (table.concat(t):gsub("%s+", " "))
end
local seen = {}
local function clearText() F.w8(S.gStringVar4, 0xFF); seen = {} end
local function sampleText()
  if F.r8(S.gStringVar4) == 0xFF then return end
  local s = decodeStr(S.gStringVar4)
  if #s > 0 and seen[#seen] ~= s then seen[#seen + 1] = s end
end
local function saw(p) for _, s in ipairs(seen) do if s:find(p, 1, true) then return s end end end
local function seenText() return table.concat(seen, " | ") end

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
    if on(g, m) and F.ow() then awaitControl(600); return true end
  end
  return false
end

-- ---- real input --------------------------------------------------------------------------------

local function settle(answer, maxPresses)
  local calm = 0
  for _ = 1, maxPresses or 300 do
    if F.reportCrash("settle") then return false end
    sampleText()
    if hasControl() then
      calm = calm + 1
      if calm >= 4 then return true end
      F.idle(20)
    else
      calm = 0
      if yesNoLive() then F.press(answer, 2) else F.press("B", 2) end
      F.idle(18)
    end
  end
  return false
end

local function inPartyMenu()
  local c = F.cb2()
  return c == S.CB2_UpdatePartyMenu or c == S.CB2_InitPartyMenu or c == S.CB2_PartyMenuFromStartMenu
end
-- Start, POKEMON, A on the lead, then SWEET SCENT (the row after SUMMARY).
local function sweetScent(tag)
  for _ = 1, 4 do
    awaitControl(300)
    F.press("Start", 2); F.idle(90)
    if F.selectStartIcon(USM_ICO_PARTY) then
      F.press("A", 3)
      for _ = 1, 240 do F.idle(4); if inPartyMenu() then break end end
      if inPartyMenu() then
        F.idle(40)
        F.press("A", 3); F.idle(50)
        F.press("Down", 2); F.idle(16)
        F.shot(tag .. "_fieldmove")
        F.press("A", 3)
        for _ = 1, 2000 do
          if inBattle() then return true end
          F.idle(1)
          if F.reportCrash(tag .. "_scent") then return false end
        end
      end
    end
    for _ = 1, 6 do F.press("B", 3); F.idle(20) end
  end
  F.shot(tag .. "_noscent")
  return inBattle()
end

local function isAction()
  local cb = F.r32(S.gBattlerControllerFuncs) & ~1
  for _, fn in ipairs(S.ActionInputFunctions) do if cb == (fn & ~1) then return true end end
  return false
end
local function choose(action)
  F.press("Up", 2); F.idle(6); F.press("Left", 2); F.idle(6)
  if action == 1 or action == 3 then F.press("Right", 2); F.idle(6) end
  if action >= 2 then F.press("Down", 2); F.idle(6) end
  F.press("A", 2); F.idle(30)
end
-- `act(turn)` returns an action index, or a function to call instead. B pages text (and keys
-- stay held until released, so each press is released).
local function fight(tag, act)
  local flags, turn, shot = nil, 0, false
  for i = 1, 20000 do
    if not inBattle() then break end
    if isAction() then
      F.idle(20)
      turn = turn + 1
      flags = flags or F.battleFlags()
      if not shot then F.shot(tag .. "_action"); shot = true end
      local a = act(turn, flags)
      if type(a) == "function" then a() else choose(a) end
    elseif i % 15 == 0 then
      F.press("B", 2); joypad.set({})
    else
      emu.frameadvance()
    end
    if i % 120 == 0 and F.reportCrash(tag .. "_battle") then break end
  end
  return flags or 0
end

local function retire()
  if not safari() then return end
  awaitControl(600)
  F.press("Start", 2); F.idle(60)
  if F.selectStartIcon(10) then F.press("A", 3); F.idle(60); settle("A", 200) end
  if safari() then F.L("  retire failed at " .. where()) end
end

-- ---- scenarios -------------------------------------------------------------------------------

local function safariZone(z)
  local tag = z.name
  if not F.warpTo(z.warp[1], z.warp[2], z.warp[3], z.warp[4], z.warp[5], z.warp[6],
      z.warp[7], z.warp[8], z.warp[9], z.entG, z.entM, z.name .. "_entrance") then
    return F.check(tag .. ": warp to the entrance", false, where())
  end
  setRegion(z.region)
  settle("B", 30)
  for _, p in ipairs(z.approach) do F.leg(p[1], p[2]) end
  F.step(z.trigger)
  for _ = 1, 400 do
    F.press("A", 2); F.idle(18)
    if on(z.zoneG, z.zoneM) and F.ow() then break end
  end
  settle("B", 60)
  if not F.check(tag .. ": the counter lets the player in", on(z.zoneG, z.zoneM) and safari() and balls() == 30,
      string.format("%s safari=%s balls=%d", where(), tostring(safari()), balls())) then return end
  if not warpXY(z.grass[1], z.grass[2], z.grass[3], z.grass[4], tag) then
    retire(); return F.check(tag .. ": warp to the grass", false, where())
  end
  local s0 = steps()
  if not F.check(tag .. ": SWEET SCENT starts a battle", sweetScent(tag), where()) then return retire() end
  local flags = fight(tag, function() return 3 end)
  F.L(string.format("  %s: flags=0x%X balls=%d steps=%d->%d", tag, flags, balls(), s0, steps()))
  F.check(tag .. ": the SWEET SCENT battle is a Safari battle", (flags & BATTLE_TYPE_SAFARI) ~= 0,
    string.format("flags=0x%X", flags))
  local ok = awaitControl(900)
  F.check(tag .. ": RUN leaves the game going with every ball and no step spent", ok and safari() and balls() == 30
    and steps() == s0 and on(z.grass[1], z.grass[2]), string.format("%s balls=%d steps=%d", where(), balls(), steps()))
  F.shot(tag .. "_after")
  retire()
  F.check(tag .. ": RETIRE ends the game at the entrance", on(z.entG, z.entM) and not safari(), where())
  F.check(tag .. ": no crash", not F.crashScreen())
end

local function contest()
  local tag = "contest"
  local party0 = partyCount()
  local B_OUTCOME_CAUGHT = 7
  if not F.warpTo(0, 8, 3, 0, 0, 7, 0, 0, 0, GATE_G, GATE_M, "gate") then
    return F.check(tag .. ": warp to the National Park gate", false, where())
  end
  setRegion(REGION_JOHTO)
  clearDaily()
  F.leg(4, 2); F.face("Left"); F.press("A", 3); F.idle(40)
  for _ = 1, 400 do
    F.press("A", 2); F.idle(18)
    if on(CONTEST_G, CONTEST_M) and F.ow() and contestState() == 2 then break end
    if F.reportCrash("entry") then break end
  end
  awaitControl(600)
  if not F.check(tag .. ": entered with the lead alone", on(CONTEST_G, CONTEST_M) and contestMode() and partyCount() == 1,
      string.format("%s mode=%s party=%d", where(), tostring(contestMode()), partyCount())) then return end
  setParkBalls(1)
  F.route(CORRIDOR, tag .. "_corridor")
  -- Two steps into the y=29 grass band, with a Repel against a level-100 lead byte so the steps
  -- start nothing (Sweet Scent ignores the Repel).
  F.w16(F.sb1() + S.SaveBlock1.vars + (VAR_REPEL_STEP_COUNT - 0x4000) * 2, 50)
  F.w8(S.gParties + 0x54, 100)
  F.step("Right"); F.step("Right")
  if not F.check(tag .. ": SWEET SCENT starts a battle", sweetScent(tag), where()) then return end
  local threw = false
  local flags = fight(tag, function()
    if not threw and parkBalls() > 0 then
      return function()
        -- A sure catch (1 HP, asleep), so the contest always ends in judging.
        F.w16(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.hp, 1)
        F.w32(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.status1, 3)
        if F.r8(S.gLastUsedBallMenuPresent) ~= 0 then F.press("R", 2); F.idle(30); threw = true end
      end
    end
    return 3
  end)
  F.L(string.format("  %s: flags=0x%X threw=%s outcome=%d balls=%d", tag, flags, tostring(threw), F.outcome(), parkBalls()))
  F.check(tag .. ": the SWEET SCENT battle is no Safari battle and the last Park Ball caught",
    (flags & BATTLE_TYPE_SAFARI) == 0 and threw and F.outcome() == B_OUTCOME_CAUGHT and parkBalls() == 0,
    string.format("flags=0x%X outcome=%d balls=%d", flags, F.outcome(), parkBalls()))
  clearText()
  for _ = 1, 4000 do
    if F.reportCrash(tag .. "_after") then break end
    sampleText()
    if on(GATE_G, GATE_M) and not contestMode() and hasControl() then break end
    if inPartyMenu() then
      -- Keep the catch (slot 1), not the lead: the judge asks again for slot 0 or nothing.
      F.idle(30)
      for _ = 1, 6 do if F.rs8(S.gPartyMenu + 9) == 1 then break end; F.press("Down", 2); F.idle(16) end
      F.press("A", 2); F.idle(40)
      if inPartyMenu() then F.press("A", 2); F.idle(40) end
    elseif hasControl() then
      F.idle(12)
    else
      F.press("B", 2); F.idle(10)
    end
  end
  F.L("  " .. tag .. " said: " .. seenText())
  F.shot(tag .. "_end")
  F.check(tag .. ": the battle that used the last ball ends the contest", saw("The contest is over") ~= nil, seenText())
  F.check(tag .. ": the contest is over back at the gate with the team", on(GATE_G, GATE_M) and not contestMode()
    and contestState() == 0 and partyCount() == party0 and parkBalls() == 0,
    string.format("%s mode=%s state=%d party=%d balls=%d", where(), tostring(contestMode()), contestState(), partyCount(), parkBalls()))
  F.check(tag .. ": no crash", not F.crashScreen())
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  awaitControl(600)
  setFlagRaw(FLAG_SYS_POKEMON_GET); setFlagRaw(FLAG_SYS_POKEDEX_GET)
  createMon(SPECIES_ODDISH, 30, { MOVE_SWEET_SCENT, MOVE_TACKLE })
  createMon(SPECIES_RATTATA, 5, { MOVE_SPLASH })
  giveItem(ITEM_POKEBLOCK_CASE, 1)
  for _, b in ipairs(BADGES) do setFlagRaw(b) end
  setMoney(50000)
  F.check("setup: an Oddish with SWEET SCENT leads a party of two", partyCount() == 2, "party=" .. partyCount())
  for _, z in ipairs(ZONES) do
    if not ONLY or z.name:find(ONLY, 1, true) then F.L("== " .. z.name); safariZone(z) end
  end
  if not ONLY or ("contest"):find(ONLY, 1, true) then F.L("== contest"); contest() end
  F.L("frames used: " .. tostring(emu.framecount()))
  F.check("no crash", not F.crashScreen())
  F.finish()
end)
