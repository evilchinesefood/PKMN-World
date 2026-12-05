-- A whiteout that sends the player back to the Battle Frontier Pokemon Center must give the
-- campaign's own advice, not Hoenn's.
--
-- Walking into BattleFrontier_PokemonCenter_1F runs its ON_TRANSITION `setrespawn`, so from then
-- on every whiteout lands there, and the heal script that runs is chosen in
-- Task_RushInjuredPokemonToCenter (src/field_screen_effect.c) by GetCurrentRegion(), the region of
-- the map underfoot. Every Battle Frontier map is MAPSEC_BATTLE_FRONTIER, which reads as Hoenn, so
-- a Kanto or a Johto campaign player is asked Hoenn's question: EventScript_AfterWhiteOutHeal keys
-- the beginner "go buy some POTIONS" page on FLAG_DEFEATED_RUSTBORO_GYM, a flag neither campaign
-- can ever set. #1069 established that this advice follows the first gym of the player's own
-- region, and #1088 and #1105 that advice naming a region's people follows the campaign
-- (GetActiveRegion()), not the map.
--
-- Each case crosses into its region through the hub attendant with real input (talk, YES), which
-- is what sets the campaign, sets that region's first-gym flag and clears the other two, rides the
-- hub's Frontier attendant to the reception gate, steps into the Frontier Pokemon Center so its
-- setrespawn is the live one, walks back outside and loses a battle there. The whiteout must land
-- back in the Frontier Pokemon Center, give back control, and NOT print the beginner page: every
-- case has beaten its own region's first gym.
--
-- Hoenn is the control that passes either way. PW_CASE_NAME (or --case-name)
-- FrontierWhiteoutAdviceKanto / ...Johto / ...Hoenn runs one campaign.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/FrontierWhiteoutAdvice.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "FrontierWhiteoutAdvice"
local F = require("lib").new(S, CASE)

local HUB = 100
local FRONTIER = 26
local MAP_OUTSIDE_EAST, MAP_RECEPTION, MAP_POKECENTER = 14, 50, 53
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local B_OUTCOME_LOST = 2
local PARTY_SIZE = 6
local ROW_PARTY_MENU, ROW_BATTLE = 2, 10

local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_HOENN_CHAMPION = 0xA4A
local FLAG_DEFEATED_RUSTBORO_GYM = 0x4F0   -- Hoenn, Roxanne
local FLAG_DEFEATED_BROCK        = 0xEF0   -- Kanto, Brock
local FLAG_DEFEATED_VIOLET_GYM   = 0x602D  -- Johto, Falkner
local ALL_FIRST_GYMS = { FLAG_DEFEATED_RUSTBORO_GYM, FLAG_DEFEATED_BROCK, FLAG_DEFEATED_VIOLET_GYM }

local SPECIES_ZIGZAGOON, MOVE_TACKLE = 288, 33

-- The hub attendant for each region stands on row 3; the campaign id is SaveBlock2.currentRegion.
local REGIONS = {
  kanto = { tag = "kanto", id = 1, x = 11, gym = FLAG_DEFEATED_BROCK },
  johto = { tag = "johto", id = 2, x = 16, gym = FLAG_DEFEATED_VIOLET_GYM },
  hoenn = { tag = "hoenn", id = 3, x = 21, gym = FLAG_DEFEATED_RUSTBORO_GYM },
}
local ORDER = { "kanto", "johto", "hoenn" }

-- ------------------------------------------------------------------ helpers

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function campaign() return F.r8(F.sb2() + S.SaveBlock2.currentRegion) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end

local function awaitControl(tag, budget)
  local calm = 0
  for i = 1, budget or 3000 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 20 then return true end
    if calm == 0 and i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  F.shot(tag .. "_nocontrol")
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
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end

-- setflag / clearflag through the game's own FlagSet, so the Johto bank is reached the way a
-- Johto script reaches it.
local function writeFlags(list)
  local b = {}
  for _, f in ipairs(list) do b[#b + 1] = f.on and 0x29 or 0x2A; le16(b, f.id) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, MOVE_TACKLE); le16(b, 0); le16(b, 0); le16(b, 0)
  b[#b + 1] = 0x02
  runScript(b)
end
local function warpScript(g, n, x, y, tag)
  local b = { 0x39, g, n, 0xFF }
  le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 500 do
    F.idle(4)
    if F.reportCrash("warp_" .. (tag or "")) then return false end
    if F.grp() == g and F.mapn() == n and F.ow() then return true end
  end
  F.L(string.format("  warp to %d.%d failed: at %s cb2=%08X", g, n, where(), F.cb2()))
  return false
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end

-- The pokeemerald character map, enough of it to read a field message page.
local CHARMAP = {}
for i = 0, 9 do CHARMAP[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do CHARMAP[0xBB + i] = string.char(65 + i) end
for i = 0, 25 do CHARMAP[0xD5 + i] = string.char(97 + i) end
CHARMAP[0x00] = " "; CHARMAP[0xAD] = "."; CHARMAP[0xAE] = "-"; CHARMAP[0xB8] = ","
CHARMAP[0xAB] = "!"; CHARMAP[0xAC] = "?"; CHARMAP[0xB0] = "."; CHARMAP[0xB4] = "'"
CHARMAP[0x1B] = "e"
local function decode(addr, n)
  local t = {}
  for i = 0, n - 1 do
    local b = F.r8(addr + i)
    if b == 0xFF then break end
    local c = CHARMAP[b]
    if c then t[#t + 1] = c
    elseif b == 0xFE or b == 0xFA or b == 0xFB then t[#t + 1] = " " end
  end
  return table.concat(t)
end
-- ShowFieldMessage expands every field msgbox into gStringVar4 before printing it, so a page can
-- be read whole even at Instant text.
local function page() return decode(S.gStringVar4, 420) end

local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end
local function closeDbg() for _ = 1, 14 do F.press("B", 3); F.idle(18) end end

local function startDebugBattle()
  F.dbg(); F.idle(50)
  tapDown(ROW_PARTY_MENU); F.press("A", 3); F.idle(50)
  tapDown(ROW_BATTLE); F.press("A", 3); F.idle(30)
  for _ = 1, 600 do
    if F.reportCrash("debug_battle") then return false end
    if not F.ow() then return true end
    F.idle(8)
  end
  return false
end

local function zeroPlayerHp()
  for i = 0, PARTY_SIZE - 1 do
    local b = S.gParties + i * S.Pokemon.size
    if F.r16(b + S.Pokemon.maxHP) ~= 0 then F.w16(b + S.Pokemon.hp, 0) end
  end
  local n = math.min(F.battlers(), 4)
  for i = 0, n - 1 do F.w16(S.gBattleMons + i * S.BattlePokemon.size + S.BattlePokemon.hp, 0) end
end

-- Lose a battle here, then ride the whiteout and its nurse heal, collecting every distinct page.
local function whiteoutPages(tag)
  if not F.check(tag .. ": a debug battle started", startDebugBattle(), where()) then return nil end
  for _ = 1, 400 do
    if F.battlers() > 0 then break end
    F.idle(4)
  end
  local pages, seen, last = {}, {}, nil
  local healed = false
  for t = 1, 8000 do
    if not F.ow() then
      F.w8(S.gBattleOutcome, B_OUTCOME_LOST)
      zeroPlayerHp()
    end
    local p = page()
    if p ~= last then
      last = p
      if #p > 0 and not seen[p] then seen[p] = true; pages[#pages + 1] = p end
    end
    if t % 3 == 0 then F.press("A", 2) else F.idle(1) end
    if t % 40 == 0 and F.reportCrash(tag) then return nil end
    if t > 400 and hasControl() then healed = true; break end
  end
  F.check(tag .. ": control returns after the whiteout", healed, where())
  return pages
end

local function scriptMenuActive()
  return F.taskLive(S.Task_HandleYesNoInput) or F.taskLive(S.Task_HandleMultichoiceInput)
end

local function toHub(tag)
  local ok = F.check(tag .. ": back on the hub crest", warpScript(HUB, 0, 16, 4, tag))
  awaitControl(tag .. "_hub")
  return ok
end

-- Talk to the region's hub attendant and board with YES; this is what sets the campaign.
local function cross(r)
  if not toHub(r.tag .. "_go") then return false end
  if not F.check(r.tag .. ": walked to the attendant", F.leg(r.x, 3)) then return false end
  F.face("Up")
  F.press("A", 2)
  local asked = false
  for i = 1, 1200 do
    if F.grp() ~= HUB then break end
    if not asked and F.taskLive(S.Task_HandleYesNoInput) then
      asked = true; F.idle(10); F.press("A", 2)
    elseif i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.check(r.tag .. ": the attendant asked to board", asked)
  for _ = 1, 600 do if F.grp() ~= HUB then break end; F.idle(5) end
  if not F.check(r.tag .. ": the attendant sent the player across", F.grp() ~= HUB, where()) then return false end
  awaitControl(r.tag .. "_arrive", 6000)
  return F.check(r.tag .. ": the crossing set the campaign region", campaign() == r.id, "currentRegion=" .. campaign())
end

-- The hub's Frontier attendant at (4,3): it warps to the reception gate and makes no region claim.
local function toFrontier(tag)
  if not toHub(tag .. "_frontier") then return false end
  if not F.check(tag .. ": walked to the Frontier attendant",
      F.route({ { 16, 4 }, { 4, 4 }, { 4, 3 } }, tag .. "_frontier_walk")) then return false end
  F.face("Up"); F.press("A", 2)
  local asked = false
  for i = 1, 1500 do
    if F.grp() == FRONTIER and F.mapn() == MAP_RECEPTION then break end
    if not asked and scriptMenuActive() then asked = true; F.idle(10); F.press("A", 2)
    elseif i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  if not F.check(tag .. ": the attendant sent the player to the reception gate",
      F.grp() == FRONTIER and F.mapn() == MAP_RECEPTION, where()) then return false end
  awaitControl(tag .. "_gate", 6000)
  return true
end

-- --------------------------------------------------------------------- case

local function play(r)
  local tag = r.tag
  F.L("== " .. tag)
  if not cross(r) then return end

  local flags = {}
  for _, f in ipairs(ALL_FIRST_GYMS) do flags[#flags + 1] = { id = f, on = false } end
  flags[#flags + 1] = { id = r.gym, on = true }
  flags[#flags + 1] = { id = FLAG_HOENN_CHAMPION, on = true }
  writeFlags(flags)
  awaitControl(tag .. "_flags")

  if not toFrontier(tag) then return end
  F.check(tag .. ": the Frontier keeps the campaign region", campaign() == r.id, "currentRegion=" .. campaign())

  -- Step into the Pokemon Center so its ON_TRANSITION setrespawn is the live one, then go back
  -- outside and lose there: this is a whiteout on a Frontier map, not inside the Center.
  if not F.check(tag .. ": in the Frontier Pokemon Center",
      warpScript(FRONTIER, MAP_POKECENTER, 7, 4, tag .. "_pc")) then return end
  awaitControl(tag .. "_pc")
  instantText()
  if not F.check(tag .. ": outside on the Frontier",
      warpScript(FRONTIER, MAP_OUTSIDE_EAST, 3, 52, tag .. "_east")) then return end
  awaitControl(tag .. "_east")
  F.L(string.format("  %s: whiting out at %s, campaign=%d", tag, where(), campaign()))

  local pages = whiteoutPages(tag)
  if not pages then return end
  for i, p in ipairs(pages) do F.L(string.format("  page %d: %s", i, p)) end
  F.shot(tag .. "_whiteout")

  F.check(tag .. ": the whiteout lands back in the Frontier Pokemon Center",
    F.grp() == FRONTIER and F.mapn() == MAP_POKECENTER, where())
  F.check(tag .. ": the campaign survives the whiteout", campaign() == r.id, "currentRegion=" .. campaign())

  local healedPage, beginner = false, false
  for _, p in ipairs(pages) do
    if p:find("healed", 1, true) then healedPage = true end
    if p:find("POTIONS", 1, true) then beginner = true end
  end
  F.check(tag .. ": the nurse healed the party", healedPage, "pages=" .. #pages)
  F.check(tag .. ": no beginner POTIONS advice for a " .. tag .. " campaign past its first gym",
    not beginner, "beginner=" .. tostring(beginner))
  F.check(tag .. ": the field is walkable after the whiteout", F.ensureFree())
end

F.run(function()
  if not F.check("boots to the hub", F.boot(HUB)) then F.finish(); return end
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)
  instantText()
  writeFlags({ { id = FLAG_SYS_POKEMON_GET, on = true } })
  createMon(SPECIES_ZIGZAGOON, 30)
  awaitControl("setup")
  F.check("a party to lose with", F.r8(S.gPartiesCount) > 0, "n=" .. F.r8(S.gPartiesCount))
  F.dbg(); F.idle(30); closeDbg()

  local only = CASE:match("^FrontierWhiteoutAdvice(%u%l+)$")
  only = only and only:lower()
  if only and not REGIONS[only] then only = nil end
  for _, k in ipairs(ORDER) do
    if not only or only == k then play(REGIONS[k]) end
  end

  F.check("no crash screen", not F.crashScreen())
  F.L("frames " .. emu.framecount())
  F.finish()
end)
