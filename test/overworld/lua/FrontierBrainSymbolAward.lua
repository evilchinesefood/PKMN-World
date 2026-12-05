-- Frontier Brains fought, beaten and paid for, at two facilities.
--
-- No suite had ever fought a Frontier Brain outside the Battle Pike (PikeChallengeStress reaches
-- Lucy). sFrontierBrainsMons, GetFrontierBrainMonSpecies, the Brain's slot in the Dome bracket, the
-- symbol-award scripts and GiveBattlePoints' Brain bonus had no runtime coverage at all.
--
-- Both cases seed the win streak the facility's own code looks for, with its winStreakActiveFlags
-- bit (without the bit the challenge's init zeroes the streak), plus FLAG_SYS_FRONTIER_PASS: the
-- state a player arrives with, reached faster. Each then plays a whole Lv. 50 singles challenge
-- with real input on the shared frontier_facility driver, and the Brain is met the way the game
-- schedules it.
--
--   dome_brain:   gFrontierBrainInfo[DOME].streakAppearances[0] is 4 and a Dome tourney adds 1 to
--                 the streak, so a streak of 4 puts TUCKER in the bracket. A Dome round is 2 on 2,
--                 so he fields two of Swampert, Salamence and Charizard. Win: the Tactics Symbol,
--                 13 Battle Points (the tier-5 Dome award of 3 plus the Brain's 10), streak 5.
--   palace_brain: the Palace's is 21 with a +1 adjustment for the battle not yet counted, so a
--                 streak of 14 plus the challenge's first six wins puts SPENSER in battle 7, with
--                 all three of Crobat, Slaking and Lapras. Win: the Spirits Symbol, 15 Battle
--                 Points (the tier-3 Palace award of 5 plus 10), streak 21.
--
-- Every case also asserts the gold symbol is NOT given, and the driver's own ending: the party
-- byte-identical to the one that entered, the frontier status cleared and the follower back.
--
-- After the Dome win, with that real streak on the books, the player is walked to the Ranking
-- Hall's Dome records board and reads both of its pages, and the Frontier Pass is opened from the
-- Start menu so the awarded symbol and the Battle Points are on screen. Both must hand the field
-- back.
--
-- `--env PW_CASE=<text>` runs the matching cases.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/FrontierBrainSymbolAward.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path

local FRONTIER = 26
local MAP_RANKING_HALL = 40
local WIN_STREAK_ACTIVE = 0xCDC        -- SaveBlock2.frontier.winStreakActiveFlags
local FLAG_SYS_TOWER_SILVER = 0x9AC    -- each facility has a silver then a gold flag
local FLAG_SYS_FRONTIER_PASS = 0x9BA
local TRAINER_FRONTIER_BRAIN = 326     -- TRAINER_EREADER + 1
local OPPONENT_A = 2                   -- gTrainerBattleParameter.params.opponentA
local USM_ICO_TRAINER = 5
local CONTEXT_SHUTDOWN = 2

-- facility index (for the symbol flags), the win streak's SaveBlock2 offset and its active bit,
-- the streak to seed, the battle the Brain must be, and the Brain's own Pokemon.
local BRAINS = {
  dome_brain = { facility = 1, streak = 0xD0C, bit = 1 << 2, seed = 4, battle = 4, fielded = 2,
                 mons = { 260, 373, 6 }, symbol = "Tactics" },
  palace_brain = { facility = 2, streak = 0xDC8, bit = 1 << 4, seed = 14, battle = 7, fielded = 3,
                   mons = { 169, 289, 131 }, symbol = "Spirits" },
}

local state = {}

local function flag(F, S, id, on)
  local a = F.sb1() + S.SaveBlock1.flags + (id >> 3)
  local b = F.r8(a)
  F.w8(a, on and (b | (1 << (id & 7))) or (b & ~(1 << (id & 7))))
end
local function flagGet(F, S, id)
  return F.r8(F.sb1() + S.SaveBlock1.flags + (id >> 3)) & (1 << (id & 7)) ~= 0
end
local function silverFlag(b) return FLAG_SYS_TOWER_SILVER + b.facility * 2 end

local function pre(F, S, tag)
  local b = BRAINS[tag]
  state = { battle = nil, seen = {}, order = {}, frames = nil }
  flag(F, S, FLAG_SYS_FRONTIER_PASS, true)
  flag(F, S, silverFlag(b), false)
  flag(F, S, silverFlag(b) + 1, false)
  F.w16(F.sb2() + b.streak, b.seed)
  F.w32(F.sb2() + WIN_STREAK_ACTIVE, F.r32(F.sb2() + WIN_STREAK_ACTIVE) | b.bit)
end

-- Called on every battle frame. The opponent is set before the battle starts, so the Brain's first
-- frame already names them. struct BattlePokemon starts with the species, so battler 1 names
-- whichever of the Brain's Pokemon is on the field right now; the set builds up as they are sent
-- out. The screenshot waits out the intro fade.
local function onTurn(F, S, tag, battles)
  if F.r16(S.gTrainerBattleParameter + OPPONENT_A) ~= TRAINER_FRONTIER_BRAIN then return end
  if not state.battle then
    state.battle, state.frames = battles, 0
    F.L(string.format("  %s: battle %d is the Frontier Brain", tag, battles))
  end
  if state.frames then
    state.frames = state.frames + 1
    if state.frames == 400 then F.shot(tag .. "_brain_battle"); state.frames = nil end
  end
  local species = F.r16(S.gBattleMons + S.BattlePokemon.size)
  if species ~= 0 and not state.seen[species] then
    state.seen[species] = true
    state.order[#state.order + 1] = species
    F.L(string.format("  %s: the Brain sent out species %d", tag, species))
  end
end

local function hasControl(F, S)
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function awaitControl(F, S, tag, budget)
  local calm = 0
  for i = 1, budget or 2000 do
    calm = hasControl(F, S) and calm + 1 or 0
    if calm >= 20 then return true end
    if calm == 0 and i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl(F, S)
end

-- The Ranking Hall's Dome records board is the bg event at (8,7), read from (8,8) facing Up; it
-- shows the Lv. 50 page, then the Open Level page. Then the Frontier Pass, with the symbol just
-- won and the Battle Points just paid.
local function readRecords(F, S, tag)
  if F.check(tag .. ": in the Ranking Hall",
      F.warpTo(0, 2, 6, 0, 4, 0, 0, 0, 0, FRONTIER, MAP_RANKING_HALL, tag .. "_hall")) then
    awaitControl(F, S, tag .. "_hall")
    if F.check(tag .. ": walked to the Dome records board",
        F.route({ { 26, 13 }, { 26, 10 }, { 8, 10 }, { 8, 8 } }, tag .. "_hallwalk")) then
      F.face("Up")
      F.press("A", 2); F.idle(120)
      F.shot(tag .. "_records_lv50")
      F.press("A", 2); F.idle(120)
      F.shot(tag .. "_records_open")
      F.press("A", 2); F.idle(90)
      F.check(tag .. ": the records board hands the field back", awaitControl(F, S, tag .. "_records"))
      F.check(tag .. ": no crash screen at the records board", not F.crashScreen())
    end
  end

  F.press("Start", 2); F.idle(60)
  if F.check(tag .. ": the TRAINER icon is on the Start menu", F.selectStartIcon(USM_ICO_TRAINER)) then
    F.press("A", 2); F.idle(180)
    F.shot(tag .. "_frontier_pass")
    F.check(tag .. ": the Frontier Pass opened", not F.ow())
    for _ = 1, 30 do if F.ow() then break end; F.press("B", 2); F.idle(40) end
    F.check(tag .. ": the Frontier Pass hands the field back", awaitControl(F, S, tag .. "_pass"))
  end
end

local function after(F, S, tag)
  local b = BRAINS[tag]
  F.check(tag .. ": the Brain was battle " .. b.battle, state.battle == b.battle,
    "brain in battle " .. tostring(state.battle))
  -- Every Pokemon the Brain sent out must be one of its own, which is what proves
  -- sFrontierBrainsMons reached the field intact.
  local known = {}
  for _, s in ipairs(b.mons) do known[s] = true end
  local ok = #state.order == b.fielded
  for _, s in ipairs(state.order) do ok = ok and known[s] == true end
  F.check(string.format("%s: the Brain fought with %d of its own Pokemon", tag, b.fielded), ok,
    #state.order > 0 and table.concat(state.order, ",") or "no brain battle")
  F.check(tag .. ": the " .. b.symbol .. " Symbol was awarded", flagGet(F, S, silverFlag(b)))
  F.check(tag .. ": the gold symbol was NOT awarded", not flagGet(F, S, silverFlag(b) + 1))
  F.L(string.format("  %s: Battle Points now %d", tag, F.r16(F.sb2() + S.SaveBlock2.bp)))
  if tag == "dome_brain" then readRecords(F, S, tag) end
end

require("frontier_facility")("FrontierBrainSymbolAward", {
  { name = "dome_brain", fac = "dome", mode = "full", pre = pre, onTurn = onTurn, after = after,
    streakAfter = 5, bp = 13 },
  { name = "palace_brain", fac = "palace", mode = "full", pre = pre, onTurn = onTurn, after = after,
    streakAfter = 21, bp = 15 },
})
