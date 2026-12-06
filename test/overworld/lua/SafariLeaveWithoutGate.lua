-- Leaving a live Safari game without the gate, in the Kanto, Johto and Hoenn Safari Zones.
--
-- SafariStress plays every way out through the attendants. This suite plays the ways a player can
-- try to leave without them. Each zone is entered through its real counter (pay 500, 30 balls).
--
-- Refused inside the zone (allow_escaping is false on every Safari map, and the hack's own items
-- refuse a live Safari game): the Escape Rope from the Bag, Dig from the party menu, the Sky Charm
-- and the HUB PASS on SELECT, and a poisoned party walking (this build has no overworld poison
-- damage, so no poison whiteout). Each must leave the player in the zone with the game, the balls,
-- the item and the field intact, and say why in words that are true.
--
-- Allowed, as in pokeemerald, pokefirered and pokemonHnS (MAP_TYPE_ROUTE allows both): Teleport and
-- Fly from the party menu, and a soft reset then Continue from a save made at the counter. Each must
-- end the game: Safari mode, the Johto zone flag, VAR_SAFARI_ZONE_STATE and the Kanto exit scene
-- cleared, no RETIRE on the Start menu, a wild battle outside that is not a Safari battle, and the
-- counter's next talk is the entry offer, not the exit prompt.
--
-- Setup only builds the party (a Mew with Teleport, Fly, Dig and Splash), the bag, the badges, the
-- visited towns, the last heal location and the wallet, and warps to the entrances and to outside
-- grass. The counters, menus, items, field moves, the Fly map, the battle and the reset are real
-- input.
--
-- PW_CASE_NAME (or --case-name) SafariLeaveWithoutGateKanto / ...Johto / ...Hoenn runs one zone;
-- the suite's own name runs all three. PW_SLWG_ONLY=<text> runs matching scenarios
-- (`refused`, `teleport`, `fly`, `continue`).
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/SafariLeaveWithoutGate.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "SafariLeaveWithoutGate"
local F = require("lib").new(S, CASE)
local ONLY = os.getenv("PW_SLWG_ONLY")

local REGION_KANTO, REGION_JOHTO, REGION_HOENN = 1, 2, 3
local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_SYS_SAFARI_MODE = 0x974
local FLAG_IN_JOHTO_SAFARI_ZONE = 0x61DA
local VAR_SAFARI_ZONE_STATE = 0x40A4
local VAR_KANTO_SCENE = 0xA047
local ITEM_ESCAPE_ROPE, ITEM_POKEBLOCK_CASE, ITEM_SKY_CHARM, ITEM_HUB_PASS = 120, 722, 891, 893
local SPECIES_MEW = 151
local MOVE_TELEPORT, MOVE_FLY, MOVE_DIG, MOVE_SPLASH = 100, 19, 91, 150
local ROW_TELEPORT, ROW_FLY, ROW_DIG = 1, 2, 3
local USM_ICO_PARTY, USM_ICO_BAG, USM_ICO_SAVE, USM_ICO_RETIRE = 1, 2, 7, 10
local POCKET_ITEMS = 0
local STATUS_POISON = 1 << 3
local BATTLE_TYPE_SAFARI = 1 << 7
local MAPSECTYPE_CITY_CANFLY = 2
local ACTION_RUN = 3
local B_OUTCOME_RAN = 4
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local SENTINEL = 0xFFFF

local ZONES = {
  {
    name = "kanto", region = REGION_KANTO, steps = 600,
    entG = 45, entM = 0, zoneG = 35, zoneM = 63,
    warp = { 0, 4, 5, 0, 0, 0, 0, 0, 2 }, approach = { { 4, 4 } }, trigger = "Up",
    heal = { 37, 7, 25, 32 }, flyFlag = 0xD47, flyLand = { 37, 7 }, flyCursor = { 13, 14 }, badge = 0xA4D,
    grass = { 37, 33, { 21, 10 }, { 22, 10 } },
    offer = "Would you like to play", exitPrompt = "leave the SAFARI ZONE early",
  },
  {
    name = "johto", region = REGION_JOHTO, steps = 500,
    entG = 96, entM = 2, zoneG = 96, zoneM = 4,
    warp = { 0, 9, 6, 0, 0, 2, 0, 0, 1 }, approach = { { 9, 3 } }, trigger = "Up",
    heal = { 96, 0, 11, 16 }, flyFlag = 0x615A, flyLand = { 89, 0 }, flyCursor = { 5, 13 }, badge = 0x63FC,
    grass = { 89, 2, { 38, 10 }, { 39, 10 } },
    offer = "Would you like to play", exitPrompt = "exit the SAFARI",
  },
  {
    name = "hoenn", region = REGION_HOENN, steps = 500,
    entG = 23, entM = 0, zoneG = 26, zoneM = 3,
    warp = { 0, 2, 3, 0, 0, 0, 0, 0, 2 }, approach = { { 14, 4 }, { 9, 4 } }, trigger = "Left",
    heal = { 0, 5, 24, 15 }, flyFlag = 0x963, flyLand = { 0, 5 }, flyCursor = { 19, 5 }, badge = 0x954,
    grass = { 0, 36, { 38, 12 }, { 39, 12 } },
    offer = "Would you like to play", exitPrompt = "exit the SAFARI",
  },
}

-- ---- memory -----------------------------------------------------------------------------------

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function on(g, m) return F.grp() == g and F.mapn() == m end
local function key() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function money() return F.r32(F.sb1() + S.SaveBlock1.money) ~ key() end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key()) end
local function balls() return F.r8(S.gNumSafariBalls) end
local function steps() return F.r16(S.gSafariZoneStepCounter) end
local function flagAddr(n)
  if n >= 0x6000 then return F.sb3() + S.SaveBlock3.johtoFlags + (n - 0x6000) // 8 end
  return F.sb1() + S.SaveBlock1.flags + n // 8
end
local function flag(n) return (F.r8(flagAddr(n)) & (1 << (n % 8))) ~= 0 end
local function safari() return flag(FLAG_SYS_SAFARI_MODE) end
local function var(id)
  if id >= 0xA000 then return F.r16(F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2) end
  return F.r16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2)
end
local function setRegion(r)
  F.w32(S.gCurrentRegion, r)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, r)
end
local function qtyKey() return key() & 0xFFFF end
local function bagCount(pocket, id)
  local n, ptr = 0, F.r32(S.gBagPockets + pocket * S.BagPocket.stride)
  for s = 0, F.pocketCap(pocket) - 1 do
    if F.r16(ptr + s * 4) == id then n = n + (F.r16(ptr + s * 4 + 2) ~ qtyKey()) end
  end
  return n
end
local function lead() return S.gParties end
local function leadHp() return F.r16(lead() + S.Pokemon.hp) end
local function leadStatus() return F.r32(lead() + S.Pokemon.status) end

local function scriptLive() return F.r8(S.sGlobalScriptContextStatus) == CONTEXT_RUNNING end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function awaitControl(budget, btn)
  local calm = 0
  for i = 1, budget or 1200 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 20 then return true end
    if calm == 0 and i % 24 == 0 then F.press(btn or "B", 2) else F.idle(1) end
  end
  return hasControl()
end

-- What the message box says: every field message is expanded into gStringVar4 first.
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
    elseif b == 0xBA then c = "/"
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
local function clearText() F.w8(S.gStringVar4, 0xFF); seen = {} end
local function sampleText()
  if F.r8(S.gStringVar4) == 0xFF then return end
  local s = decodeStr(S.gStringVar4)
  if #s > 0 and seen[#seen] ~= s then seen[#seen + 1] = s end
end
local function saw(p)
  for _, s in ipairs(seen) do if s:find(p, 1, true) then return s end end
  return nil
end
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
local function setFlag(id) local b = { 0x29 }; le16(b, id); b[#b + 1] = 0x02; runScript(b) end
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
local function setHeal(h)
  local a = F.sb1() + S.SaveBlock1.lastHealLocation
  F.w8(a, h[1]); F.w8(a + 1, h[2]); F.w8(a + 2, 0xFF); F.w16(a + 4, h[3]); F.w16(a + 6, h[4])
end

-- ---- real input --------------------------------------------------------------------------------

local function settle(btn, maxPresses)
  local calm = 0
  for _ = 1, maxPresses or 200 do
    if F.reportCrash("settle") then return false end
    sampleText()
    if hasControl() then
      calm = calm + 1
      if calm >= 4 then return true end
      F.idle(20)
    else
      calm = 0
      F.press(btn, 2); F.idle(18)
    end
  end
  return false
end

local function enter(z, tag)
  if not F.warpTo(z.warp[1], z.warp[2], z.warp[3], z.warp[4], z.warp[5], z.warp[6],
      z.warp[7], z.warp[8], z.warp[9], z.entG, z.entM, z.name .. "_" .. tag .. "_entrance") then
    return F.check(z.name .. " " .. tag .. ": warp to the entrance", false, where())
  end
  setRegion(z.region)
  settle("B", 30)
  for _, p in ipairs(z.approach) do F.leg(p[1], p[2]) end
  local paid = money()
  F.step(z.trigger)
  for _ = 1, 400 do
    F.press("A", 2); F.idle(18)
    if on(z.zoneG, z.zoneM) and F.ow() then break end
  end
  settle("B", 60)
  return F.check(z.name .. " " .. tag .. ": the counter lets the player in for 500",
    on(z.zoneG, z.zoneM) and safari() and balls() == 30 and money() == paid - 500,
    string.format("%s safari=%s balls=%d money %d->%d", where(), tostring(safari()), balls(), paid, money()))
end

local function inPartyMenu()
  local c = F.cb2()
  return c == (S.CB2_UpdatePartyMenu & ~1) or c == (S.CB2_InitPartyMenu & ~1)
    or c == (S.CB2_PartyMenuFromStartMenu & ~1)
end
local function inFlyMap()
  local c = F.cb2()
  return c == (S.CB2_FlyMap & ~1) or c == (S.CB2_OpenFlyMap & ~1)
end

local function openStartIcon(icon)
  for _ = 1, 4 do
    awaitControl(300)
    F.press("Start", 2); F.idle(60)
    if F.selectStartIcon(icon) then return true end
    for _ = 1, 6 do F.press("B", 3); F.idle(20) end
  end
  return false
end
local function startMenuHas(icon)
  awaitControl(300)
  F.press("Start", 2); F.idle(60)
  local p, found = F.r32(S.sUsmState), false
  if p >= 0x02000000 and p < 0x02040000 then
    local count = F.r8(p + 23)
    for i = 0, math.min(count, 12) - 1 do if F.r8(p + 11 + i) == icon then found = true end end
  end
  for _ = 1, 20 do
    if F.r32(S.sUsmMemory) == 0 and hasControl() then break end
    F.press("B", 3); F.idle(20)
  end
  return found
end

-- The lead's action list, Down `row` times, A.
local function partyAction(row, tag)
  if not openStartIcon(USM_ICO_PARTY) then return F.check(tag .. ": PARTY is on the Start menu", false, where()) end
  F.press("A", 3)
  for _ = 1, 240 do F.idle(4); if inPartyMenu() then break end end
  if not F.check(tag .. ": the party menu opened", inPartyMenu(), string.format("cb2=%08X", F.cb2())) then return false end
  F.idle(40)
  F.press("A", 3); F.idle(50)
  for _ = 1, row do F.press("Down", 2); F.idle(12) end
  F.shot(tag .. "_actions")
  clearText()
  F.press("A", 3); F.idle(40)
  return true
end

-- Leave the party menu, a refused field move's message first.
local function leaveParty(tag)
  for _ = 1, 80 do
    sampleText()
    if F.ow() and not inPartyMenu() then break end
    F.press("B", 2); F.idle(20)
  end
  return awaitControl(900)
end

-- Open the Bag on ITEMS with the cursor on slot 0 and USE what is there.
local function useFirstItem(tag)
  F.w8(S.gBagPosition + 5, POCKET_ITEMS)
  F.w16(S.gBagPosition + 8 + POCKET_ITEMS * 2, 0)
  F.w16(S.gBagPosition + 18 + POCKET_ITEMS * 2, 0)
  if not openStartIcon(USM_ICO_BAG) then return F.check(tag .. ": BAG is on the Start menu", false, where()) end
  F.press("A", 2)
  local opened = false
  for _ = 1, 200 do
    if F.cb2() == (S.CB2_BagMenuRun & ~1) then opened = true; break end
    F.idle(2)
  end
  if not F.check(tag .. ": the Bag opened", opened, string.format("cb2=%08X", F.cb2())) then return false end
  F.idle(40)
  F.press("A", 2); F.idle(40)
  F.shot(tag .. "_item_actions")
  clearText()
  F.press("A", 2); F.idle(90)
  sampleText()
  F.shot(tag .. "_after_use")
  for _ = 1, 120 do
    sampleText()
    if F.ow() then break end
    F.press("B", 2); F.idle(20)
  end
  return awaitControl(900)
end

local function select(item, tag)
  awaitControl(1200)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, item)
  clearText()
  F.press("Select", 2)
  for _ = 1, 90 do F.idle(2); sampleText() end
  F.shot(tag .. "_select")
  for _ = 1, 120 do
    sampleText()
    if hasControl() then break end
    -- B answers NO to a confirm and pages a message; it never says yes.
    F.press("B", 2); F.idle(20)
  end
  return awaitControl(900)
end

local function softReset()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
end

local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  if not openStartIcon(USM_ICO_SAVE) then return "noicon" end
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

local function waitMap(g, m, frames)
  for t = 1, frames or 1800 do
    F.idle(2)
    if t % 8 == 0 then F.press("A", 1) end
    if t % 40 == 0 and F.reportCrash("land") then return false end
    if F.ow() and on(g, m) then F.idle(30); if F.ow() and on(g, m) then return true end end
  end
  return false
end

-- Battle action menu (FIGHT/BAG/POKEMON/RUN) and its cursor.
local function actionMenu()
  local fn = F.r32(S.gBattlerControllerFuncs) & ~1
  for _, p in ipairs(S.ActionInputFunctions) do if fn == (p & ~1) then return true end end
  return false
end
local function steer(want)
  for _ = 1, 8 do
    local cur = F.r8(S.gActionSelectionCursor)
    if cur == want then return true end
    local key
    if (cur & 1) ~= (want & 1) then key = (cur & 1) < (want & 1) and "Right" or "Left"
    else key = (cur & 2) < (want & 2) and "Down" or "Up" end
    F.press(key, 2); F.idle(10)
  end
  return F.r8(S.gActionSelectionCursor) == want
end

-- Walk two grass cells back and forth until a wild battle starts; flee by RUN.
local function wildBattleOutside(z, tag)
  local gr = z.grass
  if not F.check(tag .. ": warped to outside grass", warpXY(gr[1], gr[2], gr[3][1], gr[3][2], tag), where()) then return end
  local fought = false
  for i = 1, 400 do
    local c = (i % 2 == 0) and gr[3] or gr[4]
    F.leg(c[1], c[2])
    if not F.ow() then fought = true; break end
    if F.reportCrash(tag .. "_grass") then return end
  end
  if not F.check(tag .. ": a wild battle starts in the grass outside", fought, where()) then return end
  for _ = 1, 600 do if F.battlers() > 0 then break end; F.idle(1) end
  F.idle(60)
  local flags = F.battleFlags()
  F.shot(tag .. "_wild")
  F.check(tag .. ": the wild battle outside is not a Safari battle", (flags & BATTLE_TYPE_SAFARI) == 0,
    string.format("gBattleTypeFlags=0x%08X", flags))
  -- Gen 8+ Teleport is a switch in a wild battle, not an escape, so leave by RUN.
  for _ = 1, 12 do
    if F.ow() then break end
    if actionMenu() and steer(ACTION_RUN) then F.press("A", 2) end
    for i = 1, 400 do
      if F.ow() or (i > 60 and actionMenu()) then break end
      F.idle(1)
      if i % 30 == 0 then F.press("B", 2) end
    end
  end
  F.check(tag .. ": the player runs from the wild battle", F.outcome() == B_OUTCOME_RAN, "outcome=" .. F.outcome())
  F.check(tag .. ": control returns after the wild battle", awaitControl(1200), where())
end

-- The counter's next talk must be the entry offer. B pages the text and answers NO.
local function counterTalk(z, tag)
  if not F.warpTo(z.warp[1], z.warp[2], z.warp[3], z.warp[4], z.warp[5], z.warp[6],
      z.warp[7], z.warp[8], z.warp[9], z.entG, z.entM, tag .. "_entrance") then
    return F.check(tag .. ": warp to the entrance", false, where())
  end
  setRegion(z.region)
  clearText()
  settle("B", 30)
  for _, p in ipairs(z.approach) do F.leg(p[1], p[2]) end
  local before = money()
  clearText()
  F.step(z.trigger)
  for _ = 1, 200 do
    sampleText()
    if F.taskLive(S.Task_HandleYesNoInput) then F.shot(tag .. "_counter_prompt") end
    if not scriptLive() and F.r8(S.sLockFieldControls) == 0 and F.ow() then break end
    F.press("B", 2); F.idle(14)
  end
  awaitControl(600)
  F.L("  " .. tag .. " counter said: " .. seenText())
  F.check(tag .. ": the counter's next talk is the entry offer", saw(z.offer) ~= nil and saw(z.exitPrompt) == nil,
    seenText())
  F.check(tag .. ": declining keeps the wallet and the player out of the zone",
    money() == before and on(z.entG, z.entM) and not safari(), string.format("%s money %d->%d", where(), before, money()))
end

-- ---- assertions ------------------------------------------------------------------------------

local function assertInside(z, tag, snap)
  F.check(tag .. ": the player is still in the zone", on(z.zoneG, z.zoneM), where())
  F.check(tag .. ": the Safari game goes on", safari() and balls() == snap.balls and steps() <= snap.steps
    and steps() >= snap.steps - 20, string.format("safari=%s balls %d->%d steps %d->%d", tostring(safari()),
    snap.balls, balls(), snap.steps, steps()))
  F.check(tag .. ": no crash", not F.crashScreen())
end
local function snapshot() return { balls = balls(), steps = steps() } end

local function assertEnded(z, tag)
  F.L(string.format("  %s ended at %s: balls=%d steps=%d", tag, where(), balls(), steps()))
  F.check(tag .. ": Safari mode is off", not safari())
  F.check(tag .. ": the Johto zone flag is clear", not flag(FLAG_IN_JOHTO_SAFARI_ZONE))
  F.check(tag .. ": VAR_SAFARI_ZONE_STATE is 0", var(VAR_SAFARI_ZONE_STATE) == 0, "state=" .. var(VAR_SAFARI_ZONE_STATE))
  F.check(tag .. ": the Kanto exit scene is 0", var(VAR_KANTO_SCENE) == 0, "scene=" .. var(VAR_KANTO_SCENE))
  F.check(tag .. ": the Start menu offers no RETIRE", not startMenuHas(USM_ICO_RETIRE), where())
  F.check(tag .. ": no crash", not F.crashScreen())
  wildBattleOutside(z, tag)
  counterTalk(z, tag)
end

-- ---- scenarios -------------------------------------------------------------------------------

-- RETIRE from the Start menu, which ends the game at the entrance.
local function retire(z)
  for _ = 1, 60 do
    if hasControl() then break end
    F.press("B", 2); F.idle(20)
  end
  if openStartIcon(USM_ICO_RETIRE) then
    F.press("A", 3); F.idle(60)
    settle("A", 200)
  end
  return on(z.entG, z.entM) and not safari()
end

local function refused(z)
  local tag = z.name .. " refused"
  if not enter(z, "refused") then return end

  -- Escape Rope from the Bag.
  local ropes = bagCount(POCKET_ITEMS, ITEM_ESCAPE_ROPE)
  local snap = snapshot()
  local back = useFirstItem(tag .. "_rope")
  F.L("  " .. tag .. " rope said: " .. seenText())
  F.check(tag .. " rope: control returns", back, where())
  assertInside(z, tag .. " rope", snap)
  F.check(tag .. " rope: the Escape Rope is still in the bag", bagCount(POCKET_ITEMS, ITEM_ESCAPE_ROPE) == ropes,
    string.format("%d -> %d", ropes, bagCount(POCKET_ITEMS, ITEM_ESCAPE_ROPE)))

  -- Dig from the party menu.
  snap = snapshot()
  if partyAction(ROW_DIG, tag .. "_dig") then
    F.shot(tag .. "_dig_after")
    local ok = leaveParty(tag .. "_dig")
    F.L("  " .. tag .. " dig said: " .. seenText())
    F.check(tag .. " dig: control returns", ok, where())
  end
  assertInside(z, tag .. " dig", snap)

  -- The Sky Charm on SELECT. The badge that commands the skies is held (setup), so a refusal that
  -- blames a missing badge is false.
  snap = snapshot()
  local ok = select(ITEM_SKY_CHARM, tag .. "_skycharm")
  local said = seenText()
  F.L("  " .. tag .. " sky charm said: " .. said)
  F.check(tag .. " sky charm: control returns", ok, where())
  assertInside(z, tag .. " sky charm", snap)
  F.check(tag .. " sky charm: the player is not flying", F.r8(S.sFlightActive) == 0)
  F.check(tag .. " sky charm: a refusal is shown", #seen > 0, said)
  F.check(tag .. " sky charm: the refusal does not blame a badge the player holds",
    flag(z.badge) and saw("BADGE") == nil, said)

  -- The HUB PASS on SELECT.
  snap = snapshot()
  ok = select(ITEM_HUB_PASS, tag .. "_hubpass")
  said = seenText()
  F.L("  " .. tag .. " hub pass said: " .. said)
  F.check(tag .. " hub pass: control returns", ok, where())
  assertInside(z, tag .. " hub pass", snap)
  F.check(tag .. " hub pass: the HUB PASS refuses here", saw("HUB PASS won't respond") ~= nil, said)

  -- A poisoned party walking: Gen 5+ overworld poison does no damage, so it never whites out.
  snap = snapshot()
  local hp = leadHp()
  F.w32(lead() + S.Pokemon.status, STATUS_POISON)
  local walked = 0
  for i = 1, 12 do
    local d = (i % 2 == 0) and "Left" or "Right"
    if F.step(d) or F.step(d == "Left" and "Up" or "Down") then walked = walked + 1 end
    if not F.ow() then F.L("  " .. tag .. " poison walk left the field at step " .. i); break end
  end
  awaitControl(600)
  F.check(tag .. " poison: the poisoned lead takes no damage on foot", leadHp() == hp and walked >= 8,
    string.format("hp %d->%d walked=%d status=%d", hp, leadHp(), walked, leadStatus()))
  assertInside(z, tag .. " poison", { balls = snap.balls, steps = snap.steps })
  F.w32(lead() + S.Pokemon.status, 0)

  F.check(tag .. ": RETIRE still ends the game afterwards", retire(z), where())
end

local function teleport(z)
  local tag = z.name .. " teleport"
  setHeal(z.heal)
  if not enter(z, "teleport") then return end
  if partyAction(ROW_TELEPORT, tag) then
    for _ = 1, 60 do
      F.press("Up", 2); F.idle(6)
      F.press("A", 2); F.idle(16)
      if not inPartyMenu() then break end
    end
  end
  local landed = waitMap(z.heal[1], z.heal[2], 1800)
  F.shot(tag .. "_landed")
  if not F.check(tag .. ": Teleport lands at the last heal location", landed, where()) then retire(z); return end
  awaitControl(900)
  F.shot(tag .. "_standing")
  assertEnded(z, tag)
end

-- Steer the Fly cursor to the town's layout cell (layout tile + (1,2)) and pick it.
local function flyMapPick(z, tag)
  local function info()
    local p = F.r32(S.sRegionMap)
    if p < 0x02000000 or p >= 0x02040000 then return -1, -1, -1, -1 end
    return F.r16(p), F.r8(p + 2), F.r16(p + 0x54), F.r16(p + 0x56)
  end
  local tx, ty = z.flyCursor[1], z.flyCursor[2]
  local sec, typ, cx, cy = info()
  F.L(string.format("  %s fly cursor starts at (%d,%d) sec=%d, target (%d,%d)", tag, cx, cy, sec, tx, ty))
  for _ = 1, 48 do
    if cx == tx and cy == ty then break end
    local d = (cx < tx and "Right") or (cx > tx and "Left") or (cy < ty and "Down") or "Up"
    F.press(d, 2); F.idle(24)
    sec, typ, cx, cy = info()
  end
  if cx == tx and cy == ty and typ ~= MAPSECTYPE_CITY_CANFLY then
    -- The cursor opens on the player's own section (the Kanto Safari Zone shares Fuchsia's
    -- cell); a step off and back reads the cell's town, as a player would do.
    F.press("Up", 2); F.idle(24); F.press("Down", 2); F.idle(24)
    sec, typ, cx, cy = info()
  end
  F.L(string.format("  %s fly cursor at (%d,%d) sec=%d type=%d", tag, cx, cy, sec, typ))
  if typ ~= MAPSECTYPE_CITY_CANFLY then return nil end
  F.press("A", 3)
  return sec
end

local function fly(z)
  local tag = z.name .. " fly"
  if not enter(z, "fly") then return end
  if partyAction(ROW_FLY, tag) then
    local opened = false
    for t = 1, 400 do
      F.idle(4)
      if inFlyMap() then opened = true; break end
      if t % 20 == 0 then F.press("Up", 2); F.idle(4); F.press("A", 2) end
    end
    F.idle(40)
    F.shot(tag .. "_flymap")
    if F.check(tag .. ": the Fly map opens", opened, string.format("cb2=%08X", F.cb2())) then
      local sec = flyMapPick(z, tag)
      F.check(tag .. ": a town on the Fly map takes the player", sec ~= nil, tostring(sec))
    end
  end
  local landed = waitMap(z.flyLand[1], z.flyLand[2], 2400)
  F.shot(tag .. "_landed")
  if not F.check(tag .. ": Fly lands in town", landed, where()) then retire(z); return end
  awaitControl(900)
  F.shot(tag .. "_standing")
  assertEnded(z, tag)
end

local function continueAfterReset(z)
  local tag = z.name .. " continue"
  if not F.warpTo(z.warp[1], z.warp[2], z.warp[3], z.warp[4], z.warp[5], z.warp[6],
      z.warp[7], z.warp[8], z.warp[9], z.entG, z.entM, tag .. "_entrance") then
    return F.check(tag .. ": warp to the entrance", false, where())
  end
  setRegion(z.region)
  settle("B", 30)
  for _, p in ipairs(z.approach) do F.leg(p[1], p[2]) end
  local x0, y0 = F.pos()
  local saved = driveSave()
  F.check(tag .. ": saved at the counter", saved == "done", saved)
  awaitControl(600)
  local wallet = money()
  if not enter(z, "continue") then return end
  for i = 1, 6 do F.step((i % 2 == 0) and "Left" or "Right") end
  softReset()
  F.idle(60)
  local booted = F.boot(nil, true)
  F.check(tag .. ": Continue reaches the field", booted)
  if not booted then return end
  awaitControl(900)
  setRegion(z.region)
  local x, y = F.pos()
  F.shot(tag .. "_continued")
  F.check(tag .. ": Continue puts the player back at the counter", on(z.entG, z.entM) and x == x0 and y == y0, where())
  F.check(tag .. ": the fee comes back with the save", money() == wallet, string.format("%d vs %d", money(), wallet))
  F.check(tag .. ": no Safari Balls survive the reset", balls() == 0 and steps() == 0,
    string.format("balls=%d steps=%d", balls(), steps()))
  assertEnded(z, tag)
end

-- ---- run -------------------------------------------------------------------------------------

local function wantZone(z)
  local suffix = CASE:match("^SafariLeaveWithoutGate(%a+)$")
  return not suffix or suffix:lower() == z.name
end
local function want(z, s) return not ONLY or (z.name .. "_" .. s):find(ONLY, 1, true) end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  awaitControl(600)
  setFlag(FLAG_SYS_POKEMON_GET)
  createMon(SPECIES_MEW, 60, { MOVE_TELEPORT, MOVE_FLY, MOVE_DIG, MOVE_SPLASH })
  F.check("setup: a Mew that knows Teleport, Fly and Dig leads the party", F.r8(S.gPartiesCount) >= 1)
  giveItem(ITEM_POKEBLOCK_CASE, 1)
  giveItem(ITEM_SKY_CHARM, 1)
  giveItem(ITEM_HUB_PASS, 1)
  for _, z in ipairs(ZONES) do setFlag(z.badge); setFlag(z.flyFlag) end
  setMoney(50000)
  -- The Escape Rope goes in the first ITEMS slot, where the Bag's cursor is put.
  local ptr = F.r32(S.gBagPockets + POCKET_ITEMS * S.BagPocket.stride)
  F.w16(ptr, ITEM_ESCAPE_ROPE); F.w16(ptr + 2, 1 ~ qtyKey())
  F.check("setup: one Escape Rope, the Sky Charm and the HUB PASS in the bag",
    bagCount(POCKET_ITEMS, ITEM_ESCAPE_ROPE) == 1 and F.itemCount(ITEM_SKY_CHARM) == 1 and F.itemCount(ITEM_HUB_PASS) == 1)

  for _, z in ipairs(ZONES) do
    if wantZone(z) then
      F.L("== " .. z.name)
      if want(z, "refused") then refused(z) end
      if want(z, "teleport") then teleport(z) end
      if want(z, "fly") then fly(z) end
      if want(z, "continue") then continueAfterReset(z) end
    end
  end
  F.L("frames used: " .. tostring(emu.framecount()))
  F.finish()
end)
