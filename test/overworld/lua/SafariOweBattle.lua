-- A visible wild Pokemon walked into inside a Safari Zone or the Bug-Catching Contest plays by the
-- mode's rules.
--
-- Visible wild Pokemon (overworld wild encounters) start their battle from a script
-- (InteractWithOverworldWildEncounter), not from a step in the grass. Each zone is entered through
-- its real counter and the contest through its real gate, and the player walks into a visible wild
-- Pokemon by real input:
--   kanto, johto, hoenn
--     run       the battle is a Safari battle (every button mashed through the encounter script);
--               RUN keeps all 30 balls and spends no step, the Pokemon is gone, the field is free.
--     catch     Safari Balls are thrown, not the Bag's Poke Balls; the party keeps its members.
--     lastball  one ball left, thrown at a visible wild Pokemon: the out-of-balls prompt follows,
--               NO ends the game at the entrance with no visible wild Pokemon left standing.
--     laststep  one step left: A on a visible wild Pokemon next to the player starts the battle
--               without a step, the battle leaves the step, and the next step brings "Time's up!".
--   hoenn feeder  a spicy block in the Safari Zone South feeder from the Pokeblock case: visible
--               wild Pokemon met within five tiles take a nature that likes it (pokeemerald
--               PickWildMonNature: four in five).
--   contest     the battle is a contest battle: no Safari battle, a Park Ball is thrown, the catch
--               joins the contest party; with one Park Ball left the next catch ends the contest
--               ("The contest is over!"), judging runs and the team is back at the gate.
-- A grass battle met on the way is run from and does not count.
--
-- Setup only builds the party (a Rattata leads, so no Synchronize lead picks natures), sets badges,
-- money, the region and the case's blocks, warps to the entrances and to a grass cell, zeroes the
-- spawn countdown so visible wild Pokemon appear, lowers the ball or step count to one in RAM and
-- leaves the contest's foe at 1 HP and asleep. The walk, the battle, the throws and every prompt are
-- real input.
--
-- PW_SOB_ONLY=<text> runs matching zone_scenario names (for example "kanto_run", "hoenn_feeder").
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/SafariOweBattle.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "SafariOweBattle"
local F = require("lib").new(S, CASE)
local ONLY = os.getenv("PW_SOB_ONLY")

local REGION_KANTO, REGION_JOHTO, REGION_HOENN = 1, 2, 3
local SYS = 0x948
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET = SYS, SYS + 1
local FLAG_SYS_BUG_CONTEST_MODE = SYS + 0x21
local FLAG_SYS_SAFARI_MODE = 0x974
local VAR_BUG_CONTEST_STATE = 0xA080 + 0x0E
local DAILY_CONTEST_BIT = 0xC1
local ITEM_POKE_BALL, ITEM_SAFARI_BALL, ITEM_POKEBLOCK_CASE = 1, 23, 722
local POCKET_POKE_BALLS = 1
local SPECIES_MEW, SPECIES_RATTATA = 151, 19
local MOVE_SURF, MOVE_SPLASH = 57, 150
local BATTLE_TYPE_SAFARI = 1 << 7
local B_OUTCOME_RAN, B_OUTCOME_MON_FLED, B_OUTCOME_CAUGHT, B_OUTCOME_NO_SAFARI_BALLS = 4, 6, 7, 8
local ACT_BALL, ACT_RUN = 0, 3
local CONTEXT_RUNNING, CONTEXT_WAITING, CONTEXT_SHUTDOWN = 0, 1, 2
local TRAINER_TYPE_OWE = 0xFF
local MON_SIZE = S.Pokemon.size
local GATE_G, GATE_M = 83, 7
local CONTEST_G, CONTEST_M = 83, 5
-- From the contest entrance up to the y=29 grass band.
local CORRIDOR = { { 12, 43 }, { 15, 43 }, { 15, 42 }, { 18, 42 }, { 18, 34 },
                   { 15, 34 }, { 15, 32 }, { 11, 32 }, { 11, 30 }, { 9, 30 }, { 9, 29 } }
local BADGES = { 0x94F, 0x950, 0x951, 0x952, 0x953, 0x954, 0x955, 0x956,
  0xA4B, 0xA4C, 0xA4D, 0xA4E, 0xA4F, 0xA50, 0xA51, 0xA52,
  0x63F8, 0x63F9, 0x63FA, 0x63FB, 0x63FC, 0x63FD, 0x63FE, 0x63FF }
local DIRS = { "Up", "Down", "Left", "Right" }

local ZONES = {
  { name = "kanto", region = REGION_KANTO, steps = 600, entG = 45, entM = 0, zoneG = 35, zoneM = 63,
    warp = { 0, 4, 5, 0, 0, 0, 0, 0, 2 }, approach = { { 4, 4 } }, trigger = "Up", grass = { 35, 63, 17, 9 } },
  { name = "johto", region = REGION_JOHTO, steps = 500, entG = 96, entM = 2, zoneG = 96, zoneM = 4,
    warp = { 0, 9, 6, 0, 0, 2, 0, 0, 1 }, approach = { { 9, 3 } }, trigger = "Up", grass = { 96, 6, 12, 24 } },
  { name = "hoenn", region = REGION_HOENN, steps = 500, entG = 23, entM = 0, zoneG = 26, zoneM = 3,
    warp = { 0, 2, 3, 0, 0, 0, 0, 0, 2 }, approach = { { 14, 4 }, { 9, 4 } }, trigger = "Left", grass = { 26, 3, 33, 10 } },
}

local seed = tonumber(os.getenv("PW_SOB_SEED") or "") or 0x5AFA0E
local function rand(n)
  seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF
  return (seed >> 8) % n
end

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
local function bagCount(item)
  local k = F.r16(F.sb2() + S.SaveBlock2.encryptionKey)
  local base = F.r32(S.gBagPockets + POCKET_POKE_BALLS * S.BagPocket.stride)
  for i = 0, F.pocketCap(POCKET_POKE_BALLS) - 1 do
    if F.r16(base + i * 4) == item then return F.r16(base + i * 4 + 2) ~ k end
  end
  return 0
end
local function setBagCount(item, n)
  local base = F.r32(S.gBagPockets + POCKET_POKE_BALLS * S.BagPocket.stride)
  for i = 0, F.pocketCap(POCKET_POKE_BALLS) - 1 do
    if F.r16(base + i * 4) == item then F.w16(base + i * 4 + 2, n ~ F.r16(F.sb2() + S.SaveBlock2.encryptionKey)) end
  end
end
-- Party members by personality, in order. (Not the checksum: walking raises friendship.)
local function partySig()
  local t = {}
  for i = 0, partyCount() - 1 do t[#t + 1] = string.format("%08X", F.r32(S.gParties + i * MON_SIZE)) end
  return table.concat(t, ",")
end

-- Active visible wild Pokemon: localId and tile.
local function owes()
  local t = {}
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) == 1 and F.r8(o + 7) == TRAINER_TYPE_OWE then
      t[#t + 1] = { id = F.r8(o + S.ObjectEvent.localId), x = F.rs16(o + S.ObjectEvent.x) - 7,
        y = F.rs16(o + S.ObjectEvent.y) - 7, gfx = F.r16(o + 4) }
    end
  end
  return t
end
local function oweText(list)
  local t = {}
  for _, o in ipairs(list or owes()) do t[#t + 1] = string.format("#%d@(%d,%d)", o.id, o.x, o.y) end
  return #t > 0 and table.concat(t, " ") or "none"
end

-- ---- control and text -------------------------------------------------------------------------

local function ctxStatus() return F.r8(S.sGlobalScriptContextStatus) end
local function scriptLive() return ctxStatus() == CONTEXT_RUNNING end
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
local function clearText() F.w8(S.gStringVar4, 0xFF); F.w8(S.gDisplayedStringBattle, 0xFF); seen = {} end
local function sampleText()
  for _, a in ipairs({ S.gStringVar4, S.gDisplayedStringBattle }) do
    if F.r8(a) ~= 0xFF then
      local s = decodeStr(a)
      if #s > 0 and seen[#seen] ~= s then seen[#seen + 1] = s end
    end
  end
end
local function saw(p) for _, s in ipairs(seen) do if s:find(p, 1, true) then return s end end end
local function seenText() return table.concat(seen, " | "):sub(1, 600) end

-- ---- the contact watch (every frame) -----------------------------------------------------------

-- The encounter script holds the field lock from its first command to its battle; after the battle
-- the context is left at the script's closing `end`.
local SCRIPT_END = S.InteractWithOverworldWildEncounter_NoParty - S.InteractWithOverworldWildEncounter - 1
local function inEncounterScript()
  local off = F.r32(S.sGlobalScriptContext + 8) - S.InteractWithOverworldWildEncounter
  return F.ow() and F.r8(S.sLockFieldControls) ~= 0 and ctxStatus() ~= CONTEXT_SHUTDOWN and off >= 0 and off < SCRIPT_END
end
local contact, battleFrom, wasInBattle = nil, nil, false
local function watch()
  local b = inBattle()
  if b and not wasInBattle then battleFrom = contact or { grass = true }; contact = nil end
  wasInBattle = b
  if not b and not contact and inEncounterScript() then
    local x, y = F.pos()
    contact = { id = F.r16(S.gSpecialVar_LastTalked), steps = steps(), balls = balls(), x = x, y = y,
      list = owes() }
  end
end
local rawAdvance = emu.frameadvance
emu.frameadvance = function() rawAdvance(); watch() end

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
      joypad.set({})
      F.idle(18)
    end
  end
  return false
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
-- `act(turn, flags)` returns an action index, or a function to call instead. B pages text.
local function fight(tag, act)
  local outcome, flags, turn, shot = 0, nil, 0, false
  for i = 1, 20000 do
    if F.outcome() ~= 0 then outcome = F.outcome() end
    if not inBattle() then break end
    sampleText()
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
  return outcome, flags or 0
end

-- Seeded presses of every button while the encounter script runs, up to its battle.
local MASH = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
local function mashContact()
  local n = 0
  for _ = 1, 900 do
    if inBattle() or not contact then break end
    joypad.set({ [MASH[rand(#MASH) + 1]] = true }); emu.frameadvance(); emu.frameadvance()
    joypad.set({}); emu.frameadvance()
    n = n + 1
  end
  joypad.set({})
  return n
end

-- Walk at the nearest visible wild Pokemon until one starts a battle. A grass battle on the way is
-- run from. Returns the contact record of the visible wild Pokemon's battle (the battle is live).
-- `opts.mash` mashes buttons through the encounter script; `opts.near = {x, y, r}` only chases
-- Pokemon within r tiles of (x, y) and walks back there when the player strays.
local function hunt(tag, keepGoing, opts)
  opts = opts or {}
  for k = 1, 400 do
    if contact and opts.mash and not inBattle() then
      F.L(string.format("  %s: mashed %d presses through the contact", tag, mashContact()))
    end
    if inBattle() then
      local from = battleFrom
      if from and not from.grass then return from end
      F.L(string.format("  %s: grass battle on the way at %s", tag, where()))
      if opts.onGrass then opts.onGrass() end
      fight(tag .. "_grass", function() return ACT_RUN end)
      awaitControl(900)
      if keepGoing and not keepGoing() then return nil end
    elseif not hasControl() then
      F.idle(4)
      if k % 6 == 0 then F.press("B", 2); joypad.set({}) end
    else
      F.w8(S.sOWESpawnCountdown, 0)
      local list = owes()
      if opts.near then
        local kept = {}
        for _, o in ipairs(list) do
          if math.abs(o.x - opts.near[1]) + math.abs(o.y - opts.near[2]) <= opts.near[3] then kept[#kept + 1] = o end
        end
        list = kept
        local px, py = F.pos()
        if math.abs(px - opts.near[1]) + math.abs(py - opts.near[2]) > opts.near[3] - 1 then
          list = { { x = opts.near[1], y = opts.near[2] + 1 } }
        end
      end
      if #list == 0 then
        F.idle(20)
        if k % 10 == 0 and not opts.near then F.step(DIRS[rand(4) + 1]) end
      else
        local px, py = F.pos()
        local best, bx, by
        for _, o in ipairs(list) do
          local d = math.abs(o.x - px) + math.abs(o.y - py)
          if not best or d < best then best, bx, by = d, o.x, o.y end
        end
        local dx, dy = bx - px, by - py
        local dir
        if dx ~= 0 and (dy == 0 or rand(2) == 0) then dir = dx < 0 and "Left" or "Right"
        else dir = dy < 0 and "Up" or "Down" end
        if not F.step(dir) and not inBattle() and not contact then F.step(DIRS[rand(4) + 1]) end
      end
    end
    if k % 50 == 0 and F.reportCrash(tag .. "_hunt") then return nil end
  end
  F.L(string.format("  %s: no visible wild Pokemon battle after 400 actions at %s, owes %s", tag, where(), oweText()))
  return nil
end

local function retire()
  if not safari() then return end
  awaitControl(600)
  F.press("Start", 2); F.idle(60)
  if F.selectStartIcon(10) then F.press("A", 3); F.idle(60); settle("A", 200) end
  if safari() then F.L("  retire failed at " .. where()) end
end

-- ---- Safari scenarios ----------------------------------------------------------------------------

local function enter(z, tag)
  if not F.warpTo(z.warp[1], z.warp[2], z.warp[3], z.warp[4], z.warp[5], z.warp[6],
      z.warp[7], z.warp[8], z.warp[9], z.entG, z.entM, z.name .. "_" .. tag .. "_entrance") then
    return F.check(z.name .. " " .. tag .. ": warp to the entrance", false, where())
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
  if not F.check(z.name .. " " .. tag .. ": the counter lets the player in", on(z.zoneG, z.zoneM) and safari()
      and balls() == 30, string.format("%s safari=%s balls=%d", where(), tostring(safari()), balls())) then
    return false
  end
  return warpXY(z.grass[1], z.grass[2], z.grass[3], z.grass[4], z.name .. tag)
    or F.check(z.name .. " " .. tag .. ": warp to the grass", false, where())
end

local function freeAndWalkable()
  return awaitControl(900) and (F.step("Down") or F.step("Up") or F.step("Left") or F.step("Right"))
end

-- The Pokemon that started the battle is not standing where it was.
local function goneAfter(c)
  for _, o in ipairs(owes()) do
    for _, p in ipairs(c.list) do
      if o.id == c.id and p.id == c.id and o.x == p.x and o.y == p.y then return false end
    end
  end
  return true
end

local function scRun(z, bag)
  local tag = z.name .. " run"
  local sig = partySig()
  local c = hunt(tag, function() return safari() end, { mash = true })
  if not F.check(tag .. ": a visible wild Pokemon starts a battle", c ~= nil, where()) then return end
  local s0 = c.steps
  local outcome, flags = fight(tag, function() return ACT_RUN end)
  F.L(string.format("  %s: #%d at %d,%d flags=0x%X outcome=%d balls=%d steps %d->%d owes before %s", tag, c.id,
    c.x, c.y, flags, outcome, balls(), s0, steps(), oweText(c.list)))
  F.check(tag .. ": the battle is a Safari battle", (flags & BATTLE_TYPE_SAFARI) ~= 0, string.format("flags=0x%X", flags))
  local ok = awaitControl(900)
  F.shot(tag .. "_after")
  F.L("  " .. tag .. ": after the battle owes " .. oweText())
  F.check(tag .. ": RUN leaves the game going with every ball and no step spent", ok and safari() and balls() == 30
    and steps() == s0 and on(z.grass[1], z.grass[2]), string.format("%s balls=%d steps=%d (%d)", where(), balls(), steps(), s0))
  F.check(tag .. ": the Pokemon that met the player is gone", goneAfter(c), oweText())
  F.check(tag .. ": the party is the same and the Bag's balls untouched", partySig() == sig and bagCount(ITEM_POKE_BALL) == bag,
    partySig() .. " vs " .. sig)
  F.check(tag .. ": the field is free and walkable", freeAndWalkable(), where())
end

local function scCatch(z, bag)
  local tag = z.name .. " catch"
  local sig = partySig()
  for attempt = 1, 5 do
    local before = balls()
    local c = hunt(tag, function() return safari() end)
    if not F.check(tag .. ": a visible wild Pokemon starts a battle", c ~= nil, where()) then return end
    local outcome, flags = fight(tag, function(_, fl) return (fl & BATTLE_TYPE_SAFARI) == 0 and ACT_RUN or ACT_BALL end)
    F.L(string.format("  %s try %d: flags=0x%X outcome=%d balls %d->%d party=%d", tag, attempt, flags, outcome, before,
      balls(), partyCount()))
    if not F.check(tag .. ": the battle is a Safari battle", (flags & BATTLE_TYPE_SAFARI) ~= 0,
        string.format("flags=0x%X", flags)) then return end
    settle("B", 200)
    if outcome == B_OUTCOME_CAUGHT then
      F.check(tag .. ": Safari Balls were spent, not the Bag's", balls() < before and bagCount(ITEM_POKE_BALL) == bag,
        string.format("safari %d->%d bag=%d", before, balls(), bagCount(ITEM_POKE_BALL)))
      F.check(tag .. ": the party kept its members", partySig():sub(1, #sig) == sig, partySig() .. " vs " .. sig)
      F.check(tag .. ": the game goes on and the field is free", safari() and freeAndWalkable(), where())
      return
    end
  end
  F.check(tag .. ": a Safari Ball caught one within five battles", false, "balls=" .. balls())
end

local function scLastBall(z, bag)
  local tag = z.name .. " lastball"
  for attempt = 1, 5 do
    F.w8(S.gNumSafariBalls, 1)
    local c = hunt(tag, function() return safari() end)
    if not F.check(tag .. ": a visible wild Pokemon starts a battle", c ~= nil, where()) then return end
    clearText()
    local outcome, flags = fight(tag, function(_, fl) return (fl & BATTLE_TYPE_SAFARI) == 0 and ACT_RUN or ACT_BALL end)
    F.L(string.format("  %s try %d: flags=0x%X outcome=%d balls=%d", tag, attempt, flags, outcome, balls()))
    if not F.check(tag .. ": the battle is a Safari battle", (flags & BATTLE_TYPE_SAFARI) ~= 0,
        string.format("flags=0x%X", flags)) then return end
    if outcome == B_OUTCOME_CAUGHT or outcome == B_OUTCOME_NO_SAFARI_BALLS then
      local sig = partySig()
      settle("B", 300)
      F.L("  " .. tag .. " said: " .. seenText())
      F.shot(tag .. "_out")
      F.check(tag .. ": the out-of-balls prompt follows the battle", saw("run out of SAFARI BALLS") ~= nil, seenText())
      F.check(tag .. ": NO ends the game at the entrance", on(z.entG, z.entM) and not safari() and balls() == 0
        and steps() == 0, string.format("%s safari=%s balls=%d steps=%d", where(), tostring(safari()), balls(), steps()))
      F.check(tag .. ": no visible wild Pokemon is left standing", #owes() == 0, oweText())
      F.check(tag .. ": the party is as it was and the Bag's balls untouched", partySig() == sig
        and bagCount(ITEM_POKE_BALL) == bag, partySig() .. " vs " .. sig)
      F.check(tag .. ": the field is free and walkable", freeAndWalkable(), where())
      F.check(tag .. ": no crash", not F.crashScreen())
      return
    end
    settle("B", 100)
    if not safari() then return F.check(tag .. ": a flight leaves the game running", false, where()) end
  end
  F.check(tag .. ": the last ball was thrown within five battles", false, where())
  retire()
end

-- One step left on the clock: A on a visible wild Pokemon next to the player starts its battle
-- without a step, the battle leaves that last step, and the next step ends the game.
local DIR_OF = { [1] = "Down", [2] = "Up", [3] = "Left", [4] = "Right" }
local function facing()
  return DIR_OF[F.r8(S.gObjectEvents + F.r8(S.gPlayerAvatar + 5) * S.ObjectEvent.stride + S.ObjectEvent.facing) & 0xF]
end
local function scLastStep(z, bag)
  local tag = z.name .. " laststep"
  F.w16(S.gSafariZoneStepCounter, 1)
  for k = 1, 4000 do
    if inBattle() or not safari() then break end
    if not hasControl() and not contact and k % 10 == 0 then
      F.press("B", 2); joypad.set({}) -- a message from something else faced (the follower)
    elseif hasControl() then
      F.w8(S.sOWESpawnCountdown, 0)
      local px, py = F.pos()
      for _, o in ipairs(owes()) do
        local dx, dy = o.x - px, o.y - py
        if math.abs(dx) + math.abs(dy) == 1 then
          local dir = (dx == 1 and "Right") or (dx == -1 and "Left") or (dy == 1 and "Down") or "Up"
          if facing() ~= dir then F.press(dir, 1); F.idle(12) end
          if facing() == dir then F.press("A", 2) end
          break
        end
      end
    end
    F.idle(2)
  end
  for _ = 1, 1500 do if inBattle() or not contact then break end; F.idle(1) end
  local c = battleFrom
  if not inBattle() then
    F.shot(tag .. "_nobattle")
    F.L(string.format("  %s: no battle: cb2=%08X lock=%d ctx=%d pc=%08X owes %s", tag, F.cb2(), F.r8(S.sLockFieldControls),
      ctxStatus(), F.r32(S.sGlobalScriptContext + 8), oweText()))
  end
  if not F.check(tag .. ": A on a visible wild Pokemon starts a battle with the last step left", inBattle()
      and c and not c.grass and steps() == 1, string.format("%s battle=%s steps=%d", where(), tostring(inBattle()), steps())) then
    return retire()
  end
  local outcome, flags = fight(tag, function() return ACT_RUN end)
  F.check(tag .. ": the battle is a Safari battle", (flags & BATTLE_TYPE_SAFARI) ~= 0, string.format("flags=0x%X", flags))
  local ok = awaitControl(900)
  F.check(tag .. ": the game goes on with the last step", ok and safari() and steps() == 1 and balls() == 30,
    string.format("%s safari=%s steps=%d balls=%d", where(), tostring(safari()), steps(), balls()))
  clearText()
  if not (F.step("Down") or F.step("Up") or F.step("Left") or F.step("Right")) then
    F.check(tag .. ": the last step is taken", false, where()); return retire()
  end
  settle("B", 300)
  F.L("  " .. tag .. " said: " .. seenText():sub(1, 300))
  F.check(tag .. ": the last step ends the game", saw("Time's up") ~= nil and on(z.entG, z.entM) and not safari(),
    string.format("%s safari=%s", where(), tostring(safari())))
  F.check(tag .. ": no visible wild Pokemon is left standing", #owes() == 0, oweText())
  F.check(tag .. ": the field is free and walkable", freeAndWalkable(), where())
end

-- Hoenn's Pokeblock feeders: a wild Pokemon met within five tiles of a loaded feeder takes a nature
-- that likes the block's flavour four times in five (pokeemerald PickWildMonNature). The block is
-- spicy only, so the liked natures are Lonely, Brave, Adamant and Naughty (4 of 25 by chance).
local FEEDER = { x = 24, y = 30 }
local LIKES_SPICY = { [1] = true, [2] = true, [3] = true, [4] = true }
local function setBlocks()
  for i = 0, 3 do
    local a = F.sb1() + S.SaveBlock1.pokeblocks + i * 8
    local b = { 1, 40, 0, 0, 0, 0, 20 }
    for k = 0, 6 do F.w8(a + k, b[k + 1]) end
  end
end
local function placeBlock()
  if not warpXY(26, 3, FEEDER.x, FEEDER.y + 1, "feeder") then return false end
  F.face("Up")
  local inCase = false
  for _ = 1, 40 do
    F.press("A", 2)
    for _ = 1, 10 do F.idle(2); if not F.ow() then inCase = true; break end end
    if inCase then break end
  end
  F.idle(120)
  F.press("A", 2); F.idle(40)
  F.press("A", 2)
  for _ = 1, 400 do F.idle(2); if F.ow() then break end end
  F.idle(90)
  settle("A", 40)
  return inCase
end
local function foeNature() return F.r32(S.gParties + 6 * MON_SIZE) % 25 end
local function scFeeder(z, bag)
  local tag = "hoenn feeder"
  setBlocks()
  if not F.check(tag .. ": a spicy block goes into the feeder from the case", placeBlock(), where()) then return end
  F.shot(tag .. "_placed")
  local placedAt = steps()
  local owe, oweLiked, grass, grassLiked = 0, 0, 0, 0
  local natures = {}
  for _ = 1, 10 do
    if placedAt - steps() > 80 then placeBlock(); placedAt = steps() end
    local c = hunt(tag, function() return safari() end, { near = { FEEDER.x, FEEDER.y, 5 }, onGrass = function()
      grass = grass + 1
      if LIKES_SPICY[foeNature()] then grassLiked = grassLiked + 1 end
    end })
    if not c then break end
    local n = foeNature()
    local px, py = F.pos()
    if math.abs(px - FEEDER.x) + math.abs(py - FEEDER.y) <= 5 then
      owe = owe + 1
      if LIKES_SPICY[n] then oweLiked = oweLiked + 1 end
    end
    natures[#natures + 1] = string.format("%d@(%d,%d)", n, px, py)
    fight(tag, function() return ACT_RUN end)
    awaitControl(900)
    if not safari() then break end
  end
  F.L(string.format("  %s: visible %d/%d liked [%s], grass %d/%d liked", tag, oweLiked, owe, table.concat(natures, " "),
    grassLiked, grass))
  F.check(tag .. ": eight visible wild Pokemon met beside the feeder", owe >= 8, "met " .. owe)
  F.check(tag .. ": visible wild Pokemon beside a loaded feeder take a nature that likes its block", oweLiked * 2 > owe,
    string.format("%d of %d liked (by chance about 1 in 6)", oweLiked, owe))
end

-- ---- the contest -----------------------------------------------------------------------------------

local function inPartyMenu()
  local c = F.cb2()
  return c == S.CB2_UpdatePartyMenu or c == S.CB2_InitPartyMenu or c == S.CB2_PartyMenuFromStartMenu
end

local function contest()
  local tag = "contest"
  local party0, sig0 = partyCount(), partySig()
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
  local park0 = bagCount(ITEM_SAFARI_BALL)
  F.L(string.format("  %s: %d Park Balls", tag, park0))
  F.route(CORRIDOR, tag .. "_corridor")
  -- First catch: a Park Ball, a contest battle, the catch joins the party.
  local caught = false
  for attempt = 1, 6 do
    local c = hunt(tag, function() return contestMode() end)
    if not F.check(tag .. ": a visible wild Pokemon starts a battle", c ~= nil, where()) then return end
    local before = bagCount(ITEM_SAFARI_BALL)
    local outcome, flags = fight(tag, function(turn)
      if turn > 6 then return ACT_RUN end
      return function()
        F.w16(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.hp, 1)
        F.w32(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.status1, 3)
        if F.r8(S.gLastUsedBallMenuPresent) ~= 0 then F.press("R", 2); F.idle(30) else choose(ACT_RUN) end
      end
    end)
    F.L(string.format("  %s try %d: #%d flags=0x%X outcome=%d park %d->%d party=%d", tag, attempt, c.id, flags,
      outcome, before, bagCount(ITEM_SAFARI_BALL), partyCount()))
    F.check(tag .. ": the battle is no Safari battle", (flags & BATTLE_TYPE_SAFARI) == 0, string.format("flags=0x%X", flags))
    settle("B", 200)
    if outcome == B_OUTCOME_CAUGHT then
      F.check(tag .. ": a Park Ball caught it and it joined the contest party", bagCount(ITEM_SAFARI_BALL) == before - 1
        and partyCount() == 2 and contestMode() and on(CONTEST_G, CONTEST_M),
        string.format("park=%d party=%d mode=%s %s", bagCount(ITEM_SAFARI_BALL), partyCount(), tostring(contestMode()), where()))
      F.check(tag .. ": the field is free after the catch", freeAndWalkable(), where())
      caught = true
      break
    end
  end
  if not F.check(tag .. ": a Park Ball caught one within six battles", caught, where()) then return end
  -- The last ball: the catch with it ends the contest.
  setBagCount(ITEM_SAFARI_BALL, 1)
  local ended = false
  for attempt = 1, 6 do
    local c = hunt(tag .. "2", function() return contestMode() end)
    if not F.check(tag .. ": a second visible wild Pokemon starts a battle", c ~= nil, where()) then return end
    local outcome, flags = fight(tag .. "2", function(turn)
      if turn > 6 then return ACT_RUN end
      return function()
        F.w16(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.hp, 1)
        F.w32(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.status1, 3)
        if F.r8(S.gLastUsedBallMenuPresent) ~= 0 then F.press("R", 2); F.idle(30) else choose(ACT_RUN) end
      end
    end)
    F.L(string.format("  %s last try %d: #%d flags=0x%X outcome=%d park=%d", tag, attempt, c.id, flags, outcome,
      bagCount(ITEM_SAFARI_BALL)))
    if outcome == B_OUTCOME_CAUGHT then ended = true; break end
    settle("B", 100)
  end
  if not F.check(tag .. ": the last Park Ball caught one within six battles", ended, where()) then return end
  clearText()
  for _ = 1, 4000 do
    if F.reportCrash(tag .. "_after") then break end
    sampleText()
    if on(GATE_G, GATE_M) and not contestMode() and hasControl() then break end
    if inPartyMenu() then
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
  F.check(tag .. ": the catch with the last ball ends the contest", saw("The contest is over") ~= nil, seenText())
  F.check(tag .. ": the contest is over back at the gate with the team", on(GATE_G, GATE_M) and not contestMode()
    and contestState() == 0 and partyCount() == party0 and partySig() == sig0,
    string.format("%s mode=%s state=%d party=%d", where(), tostring(contestMode()), contestState(), partyCount()))
  F.check(tag .. ": no visible wild Pokemon is left standing at the gate", #owes() == 0, oweText())
  F.check(tag .. ": the field is free and walkable", freeAndWalkable(), where())
  F.check(tag .. ": no crash", not F.crashScreen())
end

-- ---- run -------------------------------------------------------------------------------------

local function want(n) return not ONLY or n:find(ONLY, 1, true) end

local function zone(z, bag)
  F.L("== " .. z.name)
  setMoney(50000)
  if want(z.name .. "_run") or want(z.name .. "_catch") then
    if enter(z, "a") then
      if want(z.name .. "_run") then scRun(z, bag) end
      if want(z.name .. "_catch") then scCatch(z, bag) end
    end
    retire()
    F.check(z.name .. ": RETIRE ends the game with no visible wild Pokemon left", on(z.entG, z.entM) and not safari()
      and #owes() == 0, where() .. " owes " .. oweText())
  end
  if want(z.name .. "_lastball") then
    if enter(z, "b") then scLastBall(z, bag) end
    retire()
  end
  if want(z.name .. "_laststep") then
    if enter(z, "c") then scLastStep(z, bag) end
    retire()
  end
  if z.name == "hoenn" and want("hoenn_feeder") then
    if enter(z, "d") then scFeeder(z, bag) end
    retire()
  end
end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  awaitControl(600)
  setFlagRaw(FLAG_SYS_POKEMON_GET); setFlagRaw(FLAG_SYS_POKEDEX_GET)
  -- A Rattata leads: a Synchronize lead (Mew) would pick wild natures itself.
  createMon(SPECIES_RATTATA, 30, { MOVE_SPLASH })
  createMon(SPECIES_MEW, 30, { MOVE_SURF, MOVE_SPLASH })
  giveItem(ITEM_POKEBLOCK_CASE, 1)
  giveItem(ITEM_POKE_BALL, 10)
  for _, b in ipairs(BADGES) do setFlagRaw(b) end
  F.check("setup: a Rattata leads a party of two, ten Poke Balls in the Bag", partyCount() == 2
    and bagCount(ITEM_POKE_BALL) == 10, string.format("party=%d balls=%d", partyCount(), bagCount(ITEM_POKE_BALL)))
  for _, z in ipairs(ZONES) do zone(z, bagCount(ITEM_POKE_BALL)) end
  if want("contest") then F.L("== contest"); contest() end
  F.L("frames used: " .. tostring(emu.framecount()))
  F.check("no crash", not F.crashScreen())
  F.finish()
end)
