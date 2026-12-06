-- The edges of a Safari game in the Kanto, Johto and Hoenn Safari Zones.
--
-- Each zone is entered through its real counter, then a session edge is played by real input:
--   entryfull  a full party and full PC boxes at the counter: refused, no fee taken.
--   lastcatch  one free box slot, the last Safari Ball thrown in a real wild battle and the catch
--              filling that slot: the out-of-balls prompt must end the game for want of room
--              instead of selling 30 balls nobody can throw. A miss is paid on (YES at the
--              same prompt, 500) and retried, so that path is played too.
--   warp       the step counter ending on a warp tile: Kanto's north arrow (paid, then the arrow
--              taken), Johto's south arrow to the gate (declined), Hoenn's rest house door (a door
--              warp takes no step, as in every source game, so the clock ends inside).
--   ledge      the step counter ending on a ledge jump (Hoenn South, Johto Top Left; Kanto's
--              zone has no ledges).
--   surf       the step counter ending mid-Surf: declined (the player leaves on foot) and, in
--              Kanto, paid (still surfing, the clock refilled).
--   both       the last ball and the last step at once: the step into the grass runs out the clock
--              before any encounter, and paying refills both.
--   payzero    the pay-to-continue prompt with money 0 (the entry fee spent the last 500).
--
-- Setup only builds the party (a Mew with Surf and five others), fills the PC boxes through the
-- debug menu, frees one box slot when a scenario needs room, sets the badges, the wallet and the
-- region, warps to the entrances and to cells inside each zone, and lowers the Safari clock or ball
-- count in RAM to one left, which is what a long walk or 29 throws leave. The counters, the steps,
-- the jump, Surf, the battle, the throws and every prompt are real input.
--
-- PW_CASE_NAME (or --case-name) SafariSessionEdgesKanto / ...Johto / ...Hoenn runs one zone; the
-- suite's own name runs all three. PW_SSE_ONLY=<text> runs matching scenarios.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/SafariSessionEdges.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "SafariSessionEdges"
local F = require("lib").new(S, CASE)
local ONLY = os.getenv("PW_SSE_ONLY")

local REGION_KANTO, REGION_JOHTO, REGION_HOENN = 1, 2, 3
local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_SYS_SAFARI_MODE = 0x974
local FLAG_IN_JOHTO_SAFARI_ZONE = 0x61DA
local VAR_SAFARI_ZONE_STATE = 0x40A4
local ITEM_POKEBLOCK_CASE = 722
local SPECIES_MEW, SPECIES_RATTATA = 151, 19
local MOVE_SURF, MOVE_SPLASH = 57, 150
local BATTLE_TYPE_SAFARI = 1 << 7
local B_OUTCOME_CAUGHT, B_OUTCOME_NO_SAFARI_BALLS = 7, 8
local AVATAR_SURFING, AVATAR_ON_FOOT = 1 << 3, 1 << 0
local CONTEXT_RUNNING = 0
local BOXES, PER_BOX, BOX_MON = 14, 30, S.BoxPokemon.size
local FREED_BOX, FREED_SLOT = BOXES - 1, PER_BOX - 1
local BADGES = { 0x94F, 0x950, 0x951, 0x952, 0x953, 0x954, 0x955, 0x956,
  0xA4B, 0xA4C, 0xA4D, 0xA4E, 0xA4F, 0xA50, 0xA51, 0xA52,
  0x63F8, 0x63F9, 0x63FA, 0x63FB, 0x63FC, 0x63FD, 0x63FE, 0x63FF }

local ZONES = {
  {
    name = "kanto", region = REGION_KANTO, steps = 600,
    entG = 45, entM = 0, zoneG = 35, zoneM = 63,
    warp = { 0, 4, 5, 0, 0, 0, 0, 0, 2 }, approach = { { 4, 4 } }, trigger = "Up",
    grass = { 35, 63, { 17, 9 }, { 18, 9 } },
    arrow = { g = 35, m = 63, stand = { 25, 6 }, dir = "Up", to = { 35, 65 }, pay = true },
    surf = { g = 35, m = 63, stand = { 24, 12 }, dir = "Down", pay = true },
  },
  {
    name = "johto", region = REGION_JOHTO, steps = 500,
    entG = 96, entM = 2, zoneG = 96, zoneM = 4,
    warp = { 0, 9, 6, 0, 0, 2, 0, 0, 1 }, approach = { { 9, 3 } }, trigger = "Up",
    grass = { 96, 6, { 12, 24 }, { 13, 24 } },
    arrow = { g = 96, m = 4, stand = { 14, 8 }, dir = "Down" },
    ledge = { g = 96, m = 3, stand = { 20, 17 }, dir = "Down" },
    surf = { g = 96, m = 6, stand = { 13, 8 }, dir = "Up" },
  },
  {
    name = "hoenn", region = REGION_HOENN, steps = 500,
    entG = 23, entM = 0, zoneG = 26, zoneM = 3,
    warp = { 0, 2, 3, 0, 0, 0, 0, 0, 2 }, approach = { { 14, 4 }, { 9, 4 } }, trigger = "Left",
    grass = { 26, 3, { 33, 10 }, { 34, 10 } },
    door = { g = 26, m = 2, stand = { 29, 8 }, dir = "Up", to = { 26, 11 } },
    ledge = { g = 26, m = 3, stand = { 30, 5 }, dir = "Down" },
    surf = { g = 26, m = 2, stand = { 15, 13 }, dir = "Down" },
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
local function setFlagRaw(n) F.w8(flagAddr(n), F.r8(flagAddr(n)) | (1 << (n % 8))) end
local function safari() return flag(FLAG_SYS_SAFARI_MODE) end
local function var(id) return F.r16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2) end
local function setRegion(r)
  F.w32(S.gCurrentRegion, r)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, r)
end
local function avatar() return F.r8(S.gPlayerAvatar) end
local function partyCount() return F.r8(S.gPartiesCount) end

local function storage() return F.r32(S.gPokemonStoragePtr) end
local function boxSlot(box, slot) return storage() + 4 + (box * PER_BOX + slot) * BOX_MON end
local function occupied(a) return F.r32(a) ~= 0 or F.r32(a + 4) ~= 0 end
local function boxCount()
  local n = 0
  for box = 0, BOXES - 1 do for slot = 0, PER_BOX - 1 do if occupied(boxSlot(box, slot)) then n = n + 1 end end end
  return n
end
local function clearSlot(a) for o = 0, BOX_MON - 4, 4 do F.w32(a + o, 0) end end

local function scriptLive() return F.r8(S.sGlobalScriptContextStatus) == CONTEXT_RUNNING end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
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

local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end
local function debugAction(path)
  F.dbg(); F.idle(60)
  for i, row in ipairs(path) do
    tapDown(row); F.press("A", 3); F.idle(i == #path and 240 or 60)
  end
  for _ = 1, 40 do
    if F.ensureFree() then return true end
    F.press("B", 3); F.idle(20)
  end
  return F.ensureFree()
end

-- ---- real input --------------------------------------------------------------------------------

-- Page every message and answer every Yes/No with `answer` ("A" yes, "B" no) until the field is free.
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

local function counter(z, tag)
  if not F.warpTo(z.warp[1], z.warp[2], z.warp[3], z.warp[4], z.warp[5], z.warp[6],
      z.warp[7], z.warp[8], z.warp[9], z.entG, z.entM, z.name .. "_" .. tag .. "_entrance") then
    F.check(z.name .. " " .. tag .. ": warp to the entrance", false, where())
    return false
  end
  setRegion(z.region)
  settle("B", 30)
  for _, p in ipairs(z.approach) do F.leg(p[1], p[2]) end
  clearText()
  F.step(z.trigger)
  return true
end

local function enter(z, tag)
  if not counter(z, tag) then return false end
  local paid = money()
  for _ = 1, 400 do
    sampleText()
    F.press("A", 2); F.idle(18)
    if on(z.zoneG, z.zoneM) and F.ow() then break end
  end
  settle("B", 60)
  return F.check(z.name .. " " .. tag .. ": the counter lets the player in for 500",
    on(z.zoneG, z.zoneM) and safari() and balls() == 30 and steps() == z.steps and money() == paid - 500,
    string.format("%s safari=%s balls=%d steps=%d money %d->%d", where(), tostring(safari()), balls(), steps(),
      paid, money()))
end

local function assertOut(z, tag, wallet)
  F.check(tag .. ": the game is over at the entrance", on(z.entG, z.entM) and not safari(),
    string.format("%s safari=%s", where(), tostring(safari())))
  F.check(tag .. ": the Johto zone flag and the Safari state are clear",
    not flag(FLAG_IN_JOHTO_SAFARI_ZONE) and var(VAR_SAFARI_ZONE_STATE) == 0,
    string.format("johto=%s state=%d", tostring(flag(FLAG_IN_JOHTO_SAFARI_ZONE)), var(VAR_SAFARI_ZONE_STATE)))
  if wallet then F.check(tag .. ": the wallet is " .. wallet, money() == wallet, "money=" .. money()) end
  F.check(tag .. ": the player is on foot", (avatar() & AVATAR_ON_FOOT) ~= 0 and (avatar() & AVATAR_SURFING) == 0,
    string.format("avatar=0x%02X", avatar()))
  F.check(tag .. ": the field is free and walkable", awaitControl(600)
    and (F.step("Down") or F.step("Up") or F.step("Left") or F.step("Right")), where())
  F.check(tag .. ": no crash", not F.crashScreen())
end

local function retire(z)
  if not safari() then return end
  awaitControl(600)
  F.press("Start", 2); F.idle(60)
  if F.selectStartIcon(10) then F.press("A", 3); F.idle(60); settle("A", 200) end
  if safari() then F.L("  retire failed at " .. where()) end
end

-- Times-up from one step in `dir`, with the clock at one step left.
-- Returns whether the player moved.
local function lastStep(dir)
  F.w16(S.gSafariZoneStepCounter, 1)
  clearText()
  local moved = F.step(dir)
  for _ = 1, 60 do
    sampleText()
    if scriptLive() or not F.ow() then break end
    F.idle(2)
  end
  return moved
end

-- ---- scenarios -------------------------------------------------------------------------------

local function entryFull(z)
  local tag = z.name .. " entryfull"
  F.check(tag .. ": setup: party and boxes are full", partyCount() == 6 and boxCount() == BOXES * PER_BOX,
    string.format("party=%d boxed=%d", partyCount(), boxCount()))
  setMoney(5000)
  if not counter(z, "entryfull") then return end
  settle("A", 200)
  F.shot(tag .. "_after")
  F.L("  " .. tag .. " said: " .. seenText())
  F.check(tag .. ": the counter says the PC BOX is full", saw("PC BOX is full") ~= nil, seenText())
  F.check(tag .. ": no fee and no game", money() == 5000 and not safari() and on(z.entG, z.entM),
    string.format("%s money=%d safari=%s", where(), money(), tostring(safari())))
  F.check(tag .. ": no crash", not F.crashScreen())
end

local function startBattle(z, tag)
  local gr = z.grass
  if not warpXY(gr[1], gr[2], gr[3][1], gr[3][2], tag) then return nil end
  for i = 1, 400 do
    F.w16(S.gSafariZoneStepCounter, z.steps)
    F.leg((i % 2 == 0) and gr[3][1] or gr[4][1], (i % 2 == 0) and gr[3][2] or gr[4][2])
    if not F.ow() then
      for _ = 1, 600 do if F.battlers() > 0 then break end; F.idle(1) end
      return F.battleFlags()
    end
    if F.reportCrash(tag .. "_grass") then return nil end
  end
  return nil
end

local function lastCatch(z)
  local tag = z.name .. " lastcatch"
  clearSlot(boxSlot(FREED_BOX, FREED_SLOT))
  F.check(tag .. ": setup: one box slot is free", boxCount() == BOXES * PER_BOX - 1, "boxed=" .. boxCount())
  setMoney(50000)
  if not enter(z, "lastcatch") then return end
  local caught, misses = false, 0
  for attempt = 1, 30 do
    F.w8(S.gNumSafariBalls, 1)
    local flags = startBattle(z, tag)
    if not F.check(tag .. ": a wild Safari battle in the grass (try " .. attempt .. ")",
        flags ~= nil and (flags & BATTLE_TYPE_SAFARI) ~= 0, flags and string.format("flags=0x%X", flags) or where()) then
      return retire(z)
    end
    -- BALL is the first action; B pages the battle text and answers NO to a nickname.
    for _ = 1, 400 do
      if balls() == 0 or F.ow() then break end
      F.press("A", 2); F.idle(22)
    end
    for _ = 1, 1500 do
      if F.ow() then break end
      F.press("B", 2); F.idle(10)
    end
    local outcome = F.outcome()
    F.L(string.format("  %s try %d: outcome=%d balls=%d boxed=%d", tag, attempt, outcome, balls(), boxCount()))
    local wallet = money()
    clearText()
    if outcome == B_OUTCOME_CAUGHT then
      settle("A", 300)
      F.shot(tag .. "_after_catch")
      F.L("  " .. tag .. " said: " .. seenText())
      F.check(tag .. ": the catch fills the last box slot", boxCount() == BOXES * PER_BOX and partyCount() == 6,
        string.format("boxed=%d party=%d", boxCount(), partyCount()))
      F.check(tag .. ": the out-of-balls prompt says there is no room", saw("PC BOX is full") ~= nil, seenText())
      F.check(tag .. ": it sells no balls (no continue offer)", saw("continue your") == nil, seenText())
      assertOut(z, tag, wallet)
      caught = true
      break
    elseif outcome == B_OUTCOME_NO_SAFARI_BALLS and balls() == 0 then
      misses = misses + 1
      settle("A", 300)
      F.L("  " .. tag .. " miss said: " .. seenText())
      F.check(tag .. ": a miss with room left offers to continue for 500, and YES pays it",
        saw("continue your") ~= nil and money() == wallet - 500 and safari() and balls() == 30 and steps() == z.steps,
        string.format("money %d->%d safari=%s balls=%d steps=%d", wallet, money(), tostring(safari()), balls(), steps()))
      if not safari() then return end
    else
      -- The Pokemon left before the ball was thrown; the ball is still there.
      settle("B", 300)
      if not safari() then
        return F.check(tag .. ": a fled Pokemon leaves the game running", false, where())
      end
    end
  end
  F.check(tag .. ": the last ball caught within thirty battles", caught, "misses=" .. misses)
  retire(z)
end

local function warpEdge(z)
  local w = z.arrow or z.door
  local tag = z.name .. " warp"
  if not enter(z, "warp") then return end
  if not warpXY(w.g, w.m, w.stand[1], w.stand[2], tag) then retire(z); return F.check(tag .. ": warp to the tile", false, where()) end
  local wallet = money()
  lastStep(w.dir)
  if z.door then
    -- A door warp is a warp event, which runs before the step counter in every source game.
    for _ = 1, 600 do F.idle(2); if on(w.to[1], w.to[2]) and hasControl() then break end end
    awaitControl(600)
    F.check(tag .. ": the door takes the player inside and takes no step", on(w.to[1], w.to[2]) and safari()
      and steps() == 1, string.format("%s steps=%d", where(), steps()))
    lastStep("Up")
    if not scriptLive() then lastStep("Left") end
    if not scriptLive() then lastStep("Right") end
  end
  F.shot(tag .. "_timesup")
  local x, y = F.pos()
  F.check(tag .. ": the clock runs out on the tile", scriptLive() and steps() == 0
    and (z.door ~= nil or (x == w.stand[1] + (w.dir == "Right" and 1 or w.dir == "Left" and -1 or 0)
      and y == w.stand[2] + (w.dir == "Down" and 1 or w.dir == "Up" and -1 or 0))),
    string.format("%s steps=%d script=%s", where(), steps(), tostring(scriptLive())))
  if w.pay then
    settle("A", 300)
    F.check(tag .. ": the clock's message", saw("Time's up") ~= nil, seenText())
    F.check(tag .. ": paying keeps the game going on the arrow", safari() and on(w.g, w.m) and money() == wallet - 500
      and steps() == z.steps and balls() == 30, string.format("%s money=%d steps=%d", where(), money(), steps()))
    for _ = 1, 4 do
      F.press(w.dir, 12)
      for _ = 1, 300 do F.idle(2); if on(w.to[1], w.to[2]) and hasControl() then break end end
      if on(w.to[1], w.to[2]) then break end
    end
    awaitControl(600)
    F.shot(tag .. "_through")
    F.check(tag .. ": the arrow then takes the player through, the game intact", on(w.to[1], w.to[2]) and safari()
      and balls() == 30 and steps() >= z.steps - 2, string.format("%s steps=%d", where(), steps()))
    F.check(tag .. ": no crash", not F.crashScreen())
    retire(z)
  else
    settle("B", 300)
    F.L("  " .. tag .. " said: " .. seenText())
    F.check(tag .. ": the clock's message", saw("Time's up") ~= nil, seenText())
    F.shot(tag .. "_out")
    assertOut(z, tag, wallet)
  end
end

local function ledge(z)
  local l = z.ledge
  local tag = z.name .. " ledge"
  if not enter(z, "ledge") then return end
  if not warpXY(l.g, l.m, l.stand[1], l.stand[2], tag) then retire(z); return F.check(tag .. ": warp to the ledge", false, where()) end
  local wallet = money()
  local x0, y0 = F.pos()
  lastStep(l.dir)
  for _ = 1, 60 do if scriptLive() then break end; F.idle(2) end
  local x, y = F.pos()
  F.shot(tag .. "_timesup")
  F.check(tag .. ": the jump lands two tiles on and the clock runs out there",
    math.abs(x - x0) + math.abs(y - y0) == 2 and steps() == 0 and scriptLive(),
    string.format("(%d,%d)->(%d,%d) steps=%d", x0, y0, x, y, steps()))
  settle("B", 300)
  F.L("  " .. tag .. " said: " .. seenText())
  F.check(tag .. ": the clock's message", saw("Time's up") ~= nil, seenText())
  assertOut(z, tag, wallet)
end

local function surf(z)
  local s = z.surf
  local tag = z.name .. " surf"
  if not enter(z, "surf") then return end
  if not warpXY(s.g, s.m, s.stand[1], s.stand[2], tag) then retire(z); return F.check(tag .. ": warp to the shore", false, where()) end
  F.press(s.dir, 2); F.idle(20)
  for _ = 1, 60 do
    if (avatar() & AVATAR_SURFING) ~= 0 and hasControl() then break end
    F.press("A", 2); F.idle(20)
  end
  awaitControl(600)
  if not F.check(tag .. ": the player surfs out from the shore", (avatar() & AVATAR_SURFING) ~= 0,
      string.format("%s avatar=0x%02X", where(), avatar())) then return retire(z) end
  local wallet = money()
  local moved = lastStep(s.dir)
  F.shot(tag .. "_timesup")
  F.check(tag .. ": the clock runs out on the water", moved and scriptLive() and steps() == 0
    and (avatar() & AVATAR_SURFING) ~= 0, string.format("%s avatar=0x%02X steps=%d", where(), avatar(), steps()))
  if s.pay then
    settle("A", 300)
    F.check(tag .. ": the clock's message", saw("Time's up") ~= nil, seenText())
    F.check(tag .. ": paying keeps the player surfing in the game", safari() and (avatar() & AVATAR_SURFING) ~= 0
      and money() == wallet - 500 and steps() == z.steps, string.format("%s avatar=0x%02X money=%d steps=%d",
      where(), avatar(), money(), steps()))
    local back = { Up = "Down", Down = "Up", Left = "Right", Right = "Left" }
    F.step(back[s.dir]); F.step(back[s.dir])
    awaitControl(600)
    F.check(tag .. ": the player lands back on the shore", (avatar() & AVATAR_ON_FOOT) ~= 0,
      string.format("%s avatar=0x%02X", where(), avatar()))
    F.shot(tag .. "_landed")
    if not lastStep("Left") then lastStep("Right") end
    settle("B", 300)
    assertOut(z, tag .. " landed", wallet - 500)
  else
    settle("B", 300)
    F.L("  " .. tag .. " said: " .. seenText())
    F.check(tag .. ": the clock's message", saw("Time's up") ~= nil, seenText())
    F.shot(tag .. "_out")
    assertOut(z, tag, wallet)
  end
end

-- The last ball and the last step together: the step's clock runs before the grass is checked,
-- so the times-up prompt wins over an encounter (the same order as every source game), and paying
-- refills the ball that was left as well as the clock.
local function lastBallLastStep(z)
  local tag = z.name .. " both"
  setMoney(50000)
  if not enter(z, "both") then return end
  local gr = z.grass
  if not warpXY(gr[1], gr[2], gr[3][1], gr[3][2], tag) then retire(z); return F.check(tag .. ": warp to the grass", false, where()) end
  F.w8(S.gNumSafariBalls, 1)
  local wallet = money()
  lastStep("Right")
  F.shot(tag .. "_timesup")
  local stayed = scriptLive() and steps() == 0 and balls() == 1
  for _ = 1, 120 do stayed = stayed and F.ow(); F.idle(1) end
  F.check(tag .. ": the last step into the grass runs out the clock, not into a battle", stayed,
    string.format("%s script=%s ow=%s steps=%d balls=%d", where(), tostring(scriptLive()), tostring(F.ow()), steps(), balls()))
  settle("A", 300)
  F.check(tag .. ": the clock's message", saw("Time's up") ~= nil and F.ow(), seenText())
  F.check(tag .. ": paying refills the balls and the clock", safari() and balls() == 30 and steps() == z.steps
    and money() == wallet - 500, string.format("balls=%d steps=%d money=%d", balls(), steps(), money()))
  F.check(tag .. ": no crash", not F.crashScreen() and awaitControl(600))
  retire(z)
end

local function payZero(z)
  local tag = z.name .. " payzero"
  setMoney(500)
  if not enter(z, "payzero") then return end
  F.check(tag .. ": the entry fee spends the last 500", money() == 0, "money=" .. money())
  local gr = z.grass
  if not warpXY(gr[1], gr[2], gr[3][1], gr[3][2], tag) then retire(z); return F.check(tag .. ": warp to the grass", false, where()) end
  lastStep("Right")
  settle("A", 300)
  F.L("  " .. tag .. " said: " .. seenText())
  F.shot(tag .. "_out")
  F.check(tag .. ": YES with no money says so", saw("enough money") ~= nil, seenText())
  assertOut(z, tag, 0)
end

-- ---- run -------------------------------------------------------------------------------------

local function wantZone(z)
  local suffix = CASE:match("^SafariSessionEdges(%a+)$")
  return not suffix or suffix:lower() == z.name
end
local function want(z, s) return not ONLY or (z.name .. "_" .. s):find(ONLY, 1, true) end

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  awaitControl(600)
  setFlagRaw(FLAG_SYS_POKEMON_GET)
  createMon(SPECIES_MEW, 60, { MOVE_SURF, MOVE_SPLASH })
  for _ = 1, 6 do if partyCount() < 6 then createMon(SPECIES_RATTATA, 5, { MOVE_SPLASH }) end end
  F.check("setup: a Mew with Surf leads a party of six", partyCount() == 6, "party=" .. partyCount())
  F.check("setup: debug Fill PC Boxes Fast ran", debugAction({ 1, 1, 0 }) and boxCount() == BOXES * PER_BOX,
    "boxed=" .. boxCount())
  giveItem(ITEM_POKEBLOCK_CASE, 1)
  for _, b in ipairs(BADGES) do setFlagRaw(b) end

  for _, z in ipairs(ZONES) do
    if wantZone(z) then
      F.L("== " .. z.name)
      -- Full storage first, then the catch that fills it again.
      if boxCount() < BOXES * PER_BOX then
        F.L("  refilling the freed slot from box 0") -- a previous zone's miss left the slot free
        local src, dst = boxSlot(0, 0), boxSlot(FREED_BOX, FREED_SLOT)
        for o = 0, BOX_MON - 4, 4 do F.w32(dst + o, F.r32(src + o)) end
      end
      if want(z, "entryfull") then entryFull(z) end
      if want(z, "lastcatch") then lastCatch(z) end
      clearSlot(boxSlot(FREED_BOX, FREED_SLOT))
      if want(z, "warp") then warpEdge(z) end
      if z.ledge and want(z, "ledge") then ledge(z) end
      if want(z, "surf") then surf(z) end
      if want(z, "both") then lastBallLastStep(z) end
      if want(z, "payzero") then payZero(z) end
    end
  end
  F.L("frames used: " .. tostring(emu.framecount()))
  F.finish()
end)
