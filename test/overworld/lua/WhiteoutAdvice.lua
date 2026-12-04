-- The nurse's advice after a whiteout must follow the region the player is in.
--
-- Emerald's whiteout heal ends with one of two messages: the beginner version, which tells the
-- player to go buy POTIONS at the POKeMON MART, and the short version, which does not. Which one
-- plays is keyed on the region's FIRST gym: pokeemerald uses FLAG_DEFEATED_RUSTBORO_GYM and
-- pokefirered uses FLAG_DEFEATED_BROCK, and this game keeps both -- Kanto whiteouts run
-- EventScript_AfterWhiteOutHeal_Frlg (Brock), everything else runs EventScript_AfterWhiteOutHeal
-- (Rustboro). Johto has no script of its own, so a Johto whiteout asks a Hoenn question.
--
-- Each case puts the player in a region's Pokemon Center so its ON_TRANSITION setrespawn is the
-- live one, sets exactly one region's first-gym flag (or none), loses a battle, and reads the
-- pages the nurse prints out of gStringVar4 while the real whiteout heal script runs. The
-- beginner page must appear only when the player has not beaten the FIRST GYM OF THE REGION THEY
-- ARE IN.
--
-- PW_WA_ONLY=<text> runs only matching cases.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/WhiteoutAdvice.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "WhiteoutAdvice")

local HUB_GROUP = 100
local ONLY = os.getenv("PW_WA_ONLY")
local B_OUTCOME_LOST = 2
local PARTY_SIZE = 6
local ROW_PARTY_MENU, ROW_SET, ROW_BATTLE = 2, 9, 10

local FLAG_DEFEATED_RUSTBORO_GYM = 0x4F0   -- Hoenn, Roxanne
local FLAG_DEFEATED_BROCK        = 0xEF0   -- Kanto, Brock
local FLAG_DEFEATED_VIOLET_GYM   = 0x602D  -- Johto, Falkner (SaveBlock3 bank)
local ALL_FIRST_GYMS = { FLAG_DEFEATED_RUSTBORO_GYM, FLAG_DEFEATED_BROCK, FLAG_DEFEATED_VIOLET_GYM }

local CENTERS = {
  hoenn = { g = 8, m = 4, name = "Petalburg City" },
  kanto = { g = 39, m = 4, name = "Viridian City" },
  johto = { g = 78, m = 4, name = "Violet City" },
}

-- ---------------------------------------------------------------- helpers

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end

local function flagAddr(id)
  if id >= 0x6000 and id < 0x6400 then
    local o = id - 0x6000
    return F.sb3() + S.SaveBlock3.johtoFlags + o // 8, 1 << (o % 8)
  end
  return F.sb1() + S.SaveBlock1.flags + id // 8, 1 << (id % 8)
end
local function flag(id, on)
  local a, b = flagAddr(id)
  F.w8(a, on and (F.r8(a) | b) or (F.r8(a) & (~b & 255)))
end
local function flagGet(id) local a, b = flagAddr(id); return F.r8(a) & b ~= 0 end

local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end

-- The pokeemerald character map, enough of it to recognise the two messages.
local CHARMAP = {}
for i = 0, 9 do CHARMAP[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do CHARMAP[0xBB + i] = string.char(65 + i) end
for i = 0, 25 do CHARMAP[0xD5 + i] = string.char(97 + i) end
CHARMAP[0x00] = " "; CHARMAP[0xAD] = "."; CHARMAP[0xAE] = "-"; CHARMAP[0xB8] = ","
CHARMAP[0xAB] = "!"; CHARMAP[0xAC] = "?"; CHARMAP[0xB0] = "."; CHARMAP[0xB4] = "'"
CHARMAP[0x1B] = "e"                                  -- the accented e of POKeMON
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
-- ShowFieldMessage expands every field msgbox into gStringVar4 before it prints, so the page
-- the nurse is showing can be read whole even at Instant text, where the printer's own
-- currentChar is already at the terminator on the frame after the page opens.
local function page() return decode(S.gStringVar4, 420) end

local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end
local function closeDbg() for _ = 1, 14 do F.press("B", 3); F.idle(18) end end

local function setParty()
  F.dbg(); F.idle(50)
  tapDown(ROW_PARTY_MENU); F.press("A", 3); F.idle(50)
  tapDown(ROW_SET); F.press("A", 3); F.idle(180)
  closeDbg()
  return F.r8(S.gPartiesCount)
end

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

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == 2
end

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function warp(g, m, tag)
  local gh, gt, go = d(g); local mh, mt, mo = d(m)
  return F.warpTo(gh, gt, go, mh, mt, mo, 0, 0, 0, g, m, tag)
end

-- --------------------------------------------------------------- one case

-- Lose a battle here, then ride the whiteout and its nurse heal, collecting every distinct page
-- the field message box shows.
local function whiteoutPages(tag)
  if not F.check(tag .. ": a debug battle started", startDebugBattle(), where()) then return nil end
  for _ = 1, 400 do
    if F.battlers() > 0 then break end
    F.idle(4)
  end
  local pages, seen, last = {}, {}, nil
  local healed = false
  for t = 1, 6000 do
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

local function run(case)
  local tag = case.tag
  if ONLY and not tag:find(ONLY, 1, true) then return end
  F.L("== " .. tag)
  local c = CENTERS[case.region]
  -- Back to the hub first: warpTo refuses a warp to the map it is already on.
  if not F.check(tag .. ": hub", warp(HUB_GROUP, 0, tag .. "_hub"), where()) then return end
  if not F.check(tag .. ": " .. c.name .. " Pokemon Center", warp(c.g, c.m, tag .. "_center"), where()) then return end
  instantText()
  if F.r8(S.gPartiesCount) == 0 then
    F.check(tag .. ": a party was set", setParty() > 0, "n=" .. F.r8(S.gPartiesCount))
  end
  for _, f in ipairs(ALL_FIRST_GYMS) do flag(f, false) end
  if case.gym then flag(case.gym, true) end
  F.L(string.format("  first-gym flags: rustboro=%s brock=%s violet=%s region=%d",
    tostring(flagGet(FLAG_DEFEATED_RUSTBORO_GYM)), tostring(flagGet(FLAG_DEFEATED_BROCK)),
    tostring(flagGet(FLAG_DEFEATED_VIOLET_GYM)), F.r32(S.gCurrentRegion)))

  local pages = whiteoutPages(tag)
  if not pages then return end
  for i, p in ipairs(pages) do F.L(string.format("  page %d: %s", i, p)) end
  F.shot(tag:gsub("%W", "_"))
  local healedPage, beginner = false, false
  for _, p in ipairs(pages) do
    if p:find("healed", 1, true) then healedPage = true end
    if p:find("POTIONS", 1, true) then beginner = true end
  end
  F.check(tag .. ": the nurse healed the party", healedPage, "pages=" .. #pages)
  F.check(tag .. ": " .. (case.wantBeginner and "the beginner POTIONS advice is given"
                                             or "no beginner POTIONS advice"),
    beginner == case.wantBeginner,
    string.format("beginner=%s want=%s", tostring(beginner), tostring(case.wantBeginner)))
end

-- The seven cases. Hoenn and Kanto are the controls: each already asks about its own first gym.
local CASES = {
  { tag = "hoenn before Roxanne", region = "hoenn", gym = nil, wantBeginner = true },
  { tag = "hoenn after Roxanne", region = "hoenn", gym = FLAG_DEFEATED_RUSTBORO_GYM, wantBeginner = false },
  { tag = "kanto before Brock", region = "kanto", gym = nil, wantBeginner = true },
  { tag = "kanto after Brock", region = "kanto", gym = FLAG_DEFEATED_BROCK, wantBeginner = false },
  { tag = "johto before Falkner", region = "johto", gym = nil, wantBeginner = true },
  { tag = "johto after Falkner", region = "johto", gym = FLAG_DEFEATED_VIOLET_GYM, wantBeginner = false },
  -- A Hoenn veteran starting Johto is a beginner in Johto, the same way a Hoenn veteran
  -- starting Kanto is a beginner in Kanto.
  { tag = "johto after Roxanne only", region = "johto", gym = FLAG_DEFEATED_RUSTBORO_GYM, wantBeginner = true },
}

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)
  instantText()
  F.dbg(); F.idle(30); closeDbg()
  for _, case in ipairs(CASES) do run(case) end
  F.finish()
end)
