-- Shared setup: a real League champion of a chosen campaign, reached by playing.
--
-- Used by KantoChampionFacilityRounds.lua, KantoChampionPikeRound.lua and
-- KantoChampionPyramidRound.lua, and written to be
-- handed to a facility driver's opts.setup. It crosses into the campaign through the hub
-- attendant with real input (which is what sets SaveBlock2.currentRegion, and which boxes the
-- carried party per the INVARIANT at the head of src/region_switch.c), gives a party on the far
-- side, sets that region's eight badges in its own flag bank, and then plays the whole Hall of
-- Fame induction of that league to its soft reset. The induction is what writes the record, sets
-- the champion flag and FLAG_SYS_GAME_CLEAR, turns VAR_DIFFICULTY to HARD and moves the respawn.
-- Continue resumes there.
--
-- PW_REGION picks the campaign: kanto (default), johto or hoenn. Johto and Hoenn are the controls
-- that tell a region bug from ordinary facility behaviour on the same case.
--
-- The module also exports the reads a caller needs afterwards: the campaign id, the badge counts
-- per bank, the difficulty tier, and a battle-text decoder.

local M = {}

local HUB, FRONTIER = 100, 26
local MAP_RANKING_HALL = 40
local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_SYS_GAME_CLEAR = 0x94C
local FLAG_SYS_FRONTIER_PASS = 0x9BA
local FLAG_KANTO_BADGE_1 = 0xA4B           -- 0xA4B..0xA52, the Kanto bank's head gap
local FLAG_JOHTO_BADGE_1 = 0x63F8          -- the top 8 of the Johto bank, in SaveBlock3
local FLAG_BADGE01_GET = 0x94F             -- Hoenn's native badge flags
local VAR_JOHTO_LEAGUE_STATE = 0xA080 + 0x3B
-- Each region's storage PC keeps its own game's owner and its own unlock (GetPcCreator).
local FLAG_GOT_SS_TICKET = 0xA40 + 0x234
local FLAG_SYS_PC_BILL = 0x6000 + 0xE8
local FLAG_SYS_PC_LANETTE = 0x948 + 0x4B
local VAR_DIFFICULTY = 0x40F8
local DIFFICULTY_HARD = 2

-- The campaign the challenge is fought in. PW_REGION picks it; Johto and Hoenn are the controls
-- that tell a region bug from ordinary facility behaviour on the same case.
-- x is the hub attendant's column on row 3; hof is the league's Hall of Fame room and entry tile.
local REGIONS = {
  kanto = { name = "Kanto", id = 1, x = 11, champion = 0xA48, hof = { 35, 80, 5, 12 },
            badge = FLAG_KANTO_BADGE_1, pcFlag = FLAG_GOT_SS_TICKET, pcOwner = "BILL" },
  johto = { name = "Johto", id = 2, x = 16, champion = 0xA49, hof = { 99, 10, 5, 12 },
            badge = FLAG_JOHTO_BADGE_1, leagueState = 6,
            pcFlag = FLAG_SYS_PC_BILL, pcOwner = "BILL" },
  hoenn = { name = "Hoenn", id = 3, x = 21, champion = 0xA4A, hof = { 16, 11, 7, 16 },
            badge = FLAG_BADGE01_GET, pcFlag = FLAG_SYS_PC_LANETTE, pcOwner = "LANETTE" },
}
-- A suite may set the global PW_DEFAULT_REGION before requiring this file to change its own default.
local R = REGIONS[(os.getenv("PW_REGION") or PW_DEFAULT_REGION or "kanto"):lower()] or REGIONS.kanto
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local USM_ICO_TRAINER = 5
local GAME_STAT_ENTERED_HOF = 10

local TRADED_OT_ID = 0x1234ABCD

-- --------------------------------------------------------------- script helpers

local function mk(F, S)
  local SCRIPT_BUF = S.gStringVar4 + 960
  local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
  local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
  local function run(bytes)
    for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
    F.w8(S.sGlobalScriptContext, 0)
    F.w8(S.sGlobalScriptContext + 1, 1)
    F.w32(S.sGlobalScriptContext + 4, 0)
    F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
    F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  end
  return le16, le32, run
end

local CHARMAP = {}
for i = 0, 9 do CHARMAP[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do CHARMAP[0xBB + i] = string.char(65 + i) end
for i = 0, 25 do CHARMAP[0xD5 + i] = string.char(97 + i) end
CHARMAP[0x00] = " "; CHARMAP[0xAD] = "."; CHARMAP[0xAE] = "-"; CHARMAP[0xB8] = ","
CHARMAP[0xAB] = "!"; CHARMAP[0xAC] = "?"; CHARMAP[0xB0] = "."; CHARMAP[0xB4] = "'"
CHARMAP[0x1B] = "e"; CHARMAP[0xFE] = " "
local function decode(F, addr, n)
  local out = {}
  for i = 0, (n or 200) - 1 do
    local b = F.r8(addr + i)
    if b == 0xFF then break end
    out[#out + 1] = CHARMAP[b] or "."
  end
  return table.concat(out)
end

-- ----------------------------------------------------------------- state reads

local function campaign(F, S) return F.r8(F.sb2() + S.SaveBlock2.currentRegion) end
-- The Johto bank lives in SaveBlock3.johtoFlags; everything else is inline in SaveBlock1.flags.
local function flagGet(F, S, id)
  local a = (id >= 0x6000 and id < 0x6400)
    and (F.sb3() + S.SaveBlock3.johtoFlags + ((id - 0x6000) >> 3))
    or (F.sb1() + S.SaveBlock1.flags + (id >> 3))
  return F.r8(a) & (1 << (id & 7)) ~= 0
end
local function badgesFrom(F, S, base)
  local n = 0
  for i = 0, 7 do if flagGet(F, S, base + i) then n = n + 1 end end
  return n
end
local function ownBadges(F, S) return badgesFrom(F, S, R.badge) end
-- Every bank that is NOT the campaign's: a badge lit there would mean a badge write followed the
-- map rather than the player.
local function otherBadges(F, S)
  local n = 0
  for _, r in pairs(REGIONS) do
    if r ~= R then n = n + badgesFrom(F, S, r.badge) end
  end
  return n
end
local function difficulty(F, S)
  -- VAR_DIFFICULTY lives in the normal 0x4000 var space (SaveBlock1.vars).
  return F.r16(F.sb1() + S.SaveBlock1.vars + 2 * (VAR_DIFFICULTY - 0x4000))
end
-- GAME_STAT_ENTERED_HOF, the counter EnterHallOfFame bumps as it writes the record. The game
-- stats are XORed with the save's encryption key, like money.
local function hofEntries(F, S)
  return F.r32(F.sb1() + S.SaveBlock1.gameStats + 4 * GAME_STAT_ENTERED_HOF)
    ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey)
end

-- Make the party read as another trainer's, so the obedience cap applies at all: a mon's
-- substructures are encrypted with personality ^ otId, so rewriting a mon's otId would shred its
-- moves, while rewriting the SAVE's id leaves four intact Pokemon that now read as traded. The id
-- is found by searching SaveBlock2 for the value createmon stamped into slot 0, so no struct
-- offset is pasted in here. Done per case, in RAM, after the base save: a full save with a changed
-- trainer id does not survive a Continue.
local function makePartyTraded(F, S, tag)
  local own = {}
  for i = 0, 3 do own[i] = F.r8(S.gParties + 4 + i) end
  local at
  for off = 0, 63 do
    local hit = true
    for i = 0, 3 do if F.r8(F.sb2() + off + i) ~= own[i] then hit = false; break end end
    if hit then at = off; break end
  end
  if not F.check(tag .. ": found the player's trainer id in SaveBlock2", at ~= nil) then return end
  for i = 0, 3 do F.w8(F.sb2() + at + i, (TRADED_OT_ID >> (8 * i)) & 0xFF) end
  local saveOt = 0
  for i = 3, 0, -1 do saveOt = (saveOt << 8) | F.r8(F.sb2() + at + i) end
  local monOt = F.r32(S.gParties + 4)
  F.L(string.format("  %s: trainer id at SaveBlock2+0x%02X is now %08X, the party's OT is %08X",
    tag, at, saveOt, monOt))
  F.check(tag .. ": the party reads as another trainer's", saveOt ~= monOt,
    string.format("%08X vs %08X", saveOt, monOt))
end
local function hasControl(F, S)
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function awaitControl(F, S, tag, budget)
  local calm = 0
  for i = 1, budget or 3000 do
    calm = hasControl(F, S) and calm + 1 or 0
    if calm >= 20 then return true end
    if calm == 0 and i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl(F, S)
end
local function where(F) local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end

-- --------------------------------------------------------------- shared setup

function M.setup(F, S, how)
  local le16, le32, run = mk(F, S)
  local function script(bytes, budget)
    run(bytes)
    for _ = 1, budget or 200 do F.idle(4); if hasControl(F, S) then break end end
    F.idle(10)
  end
  local function setFlag(id) local b = { 0x29 }; le16(b, id); b[#b + 1] = 0x02; script(b) end
  local function setVar(id, v)
    local b = { 0x16 }; le16(b, id); le16(b, v); b[#b + 1] = 0x02; script(b)
  end
  local function giveMon(species, moves)
    local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
    b[#b + 1] = 0; b[#b + 1] = 6
    le16(b, species); le16(b, 50)
    le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
    for i = 1, 4 do le16(b, moves[i] or 0) end
    b[#b + 1] = 0x02
    script(b)
  end
  local function warpScript(p, tag)
    local b = { 0x39, p[1], p[2], 0xFF }
    le16(b, p[3]); le16(b, p[4]); b[#b + 1] = 0x27; b[#b + 1] = 0x02
    run(b)
    for _ = 1, 600 do
      F.idle(4)
      if F.reportCrash("warp_" .. (tag or "")) then return false end
      if F.grp() == p[1] and F.mapn() == p[2] and F.ow() then return true end
    end
    F.L(string.format("  warp to %d.%d failed at %s", p[1], p[2], where(F)))
    return false
  end

  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)
  local opt = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(opt, (F.r16(opt) & ~7) | 3)
  setFlag(FLAG_SYS_POKEMON_GET)
  setFlag(FLAG_SYS_FRONTIER_PASS)


  -- Cross into the campaign through the hub attendant with real input: that is what sets it.
  if not F.check("setup: back on the hub crest", warpScript({ HUB, 0, 16, 4 }, "hub")) then return false end
  awaitControl(F, S, "setup_hub")
  if not F.check("setup: walked to the hub's " .. R.name .. " attendant", F.leg(R.x, 3)) then return false end
  F.face("Up")
  F.press("A", 2)
  local asked = false
  for i = 1, 1500 do
    if F.grp() ~= HUB then break end
    if not asked and F.taskLive(S.Task_HandleYesNoInput) then asked = true; F.idle(10); F.press("A", 2)
    elseif i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.check("setup: the hub attendant asked to board", asked)
  for _ = 1, 600 do if F.grp() ~= HUB then break end; F.idle(5) end
  if not F.check("setup: the attendant crossed the player into " .. R.name, F.grp() ~= HUB, where(F)) then return false end
  awaitControl(F, S, "setup_region", 6000)
  if not F.check("setup: the crossing set the " .. R.name .. " campaign", campaign(F, S) == R.id,
      "currentRegion=" .. campaign(F, S)) then return false end

  -- The hub's region gate boxes the carried party on a crossing into a different region (the
  -- INVARIANT at the head of src/region_switch.c), so the four the driver gave are in the PC now.
  -- Give the challenge party on the campaign's own side, after the crossing.
  F.check("setup: the crossing boxed the carried party", F.r8(S.gPartiesCount) == 0,
    "n=" .. F.r8(S.gPartiesCount))
  giveMon(6, { 53, 89, 0, 0 }); giveMon(9, { 57, 58, 0, 0 })
  giveMon(3, { 202, 89, 0, 0 }); giveMon(25, { 85, 0, 0, 0 })
  if not F.check("setup: four Pokemon on the " .. R.name .. " side", F.r8(S.gPartiesCount) == 4,
      "n=" .. F.r8(S.gPartiesCount)) then return false end

  -- Eight real badges, in the campaign's own bank. The other two banks must stay empty, which
  -- is the point of the state: on a Battle Frontier map, whose section reads as Hoenn, a
  -- map-derived badge read sees nothing for a Kanto or Johto champion.
  for i = 0, 7 do setFlag(R.badge + i) end
  setFlag(R.pcFlag) -- the campaign's storage-PC owner is known to this player
  F.check("setup: eight " .. R.name .. " badges", ownBadges(F, S) == 8, "badges=" .. ownBadges(F, S))
  F.check("setup: no other region's badges", otherBadges(F, S) == 0, "others=" .. otherBadges(F, S))

  -- The real Hall of Fame induction of that league, played to its soft reset: that is what
  -- writes the record, sets the champion flag and FLAG_SYS_GAME_CLEAR and turns difficulty HARD.
  if R.leagueState then setVar(VAR_JOHTO_LEAGUE_STATE, R.leagueState) end
  if not F.check("setup: reached the " .. R.name .. " Hall of Fame", warpScript(R.hof, "hof")) then return false end
  local reset = false
  for i = 1, 30000 do
    if i % 10 == 0 and F.reportCrash("setup_hof") then return false end
    local cb = F.cb2()
    if cb == (S.MainCB2_WorldTitleScreen & ~1) or cb == (S.MainCB2_Intro & ~1) then reset = true; break end
    if i % 12 == 0 then F.press("A", 2) else F.idle(1) end
  end
  if not F.check("setup: the induction ended in the soft reset", reset,
      string.format("cb2=%08X at %s", F.cb2(), where(F))) then F.shot("setup_hof_stuck"); return false end
  F.idle(30)
  if not F.check("setup: Continue after the Hall of Fame", F.boot(nil, true)) then return false end
  awaitControl(F, S, "setup_continue", 6000)
  F.w16(opt, (F.r16(opt) & ~7) | 3)
  F.shot("setup_champion")

  F.check("setup: a " .. R.name .. " Hall of Fame record was written", hofEntries(F, S) == 1,
    "GAME_STAT_ENTERED_HOF=" .. hofEntries(F, S))
  F.check("setup: the " .. R.name .. " champion flag", flagGet(F, S, R.champion))
  F.check("setup: FLAG_SYS_GAME_CLEAR", flagGet(F, S, FLAG_SYS_GAME_CLEAR))
  F.check("setup: still the " .. R.name .. " campaign after Continue", campaign(F, S) == R.id,
    "currentRegion=" .. campaign(F, S))
  F.check("setup: the eight badges survived the Hall of Fame save",
    ownBadges(F, S) == 8, "badges=" .. ownBadges(F, S))
  F.check("setup: the " .. R.name .. " champion is on HARD difficulty", difficulty(F, S) == DIFFICULTY_HARD,
    "VAR_DIFFICULTY=" .. difficulty(F, S))
  F.check("setup: the party came back from the Hall of Fame save", F.r8(S.gPartiesCount) == 4,
    "n=" .. F.r8(S.gPartiesCount))
  -- For a driver that hands out its own entrants after this hook: give the champion's four back
  -- through the debug menu's Clear Party so the driver starts from an empty one.
  if how and how.clearParty then
    F.dbg(); F.sel(2); F.sel(8); F.bOut(4)
    F.idle(60)
    if not F.check("setup: the party was cleared for the driver's own entrants",
        F.r8(S.gPartiesCount) == 0, "n=" .. F.r8(S.gPartiesCount)) then return false end
  end
  F.L(string.format("  setup: champion at %s with %d Pokemon, lead level %d", where(F),
    F.r8(S.gPartiesCount), F.r8(S.gParties + 0x54)))
  return true
end

M.R = R
M.REGIONS = REGIONS
M.HUB, M.FRONTIER = HUB, FRONTIER
M.DIFFICULTY_HARD = DIFFICULTY_HARD
M.decode = decode
M.campaign = campaign
M.flagGet = flagGet
M.ownBadges = ownBadges
M.otherBadges = otherBadges
M.difficulty = difficulty
M.makePartyTraded = makePartyTraded
M.hasControl = hasControl
M.awaitControl = awaitControl
M.where = where

return M
