-- Real Battle Frontier rounds fought as a League champion.
--
-- Every facility suite before these entered the Frontier on the fresh game's own campaign, with no
-- badges, no champion flag and VAR_DIFFICULTY at NORMAL. A champion arrives in a different state:
-- eight badges in that region's own flag bank and none in anyone else's, the region's champion
-- flag, a Hall of Fame record, SaveBlock2.currentRegion set to it and VAR_DIFFICULTY at
-- DIFFICULTY_HARD, which the league's own Hall of Fame sets. Nothing had ever fought a facility
-- battle in that state, and the Battle Tower had never had a challenge played at all (no suite
-- reached its attendants; FrontierMidSave only seeds a paused one).
--
-- frontier_champion.lua reaches that state by play, for the campaign PW_REGION names: kanto
-- (default), johto or hoenn. Hoenn is the control that tells a region bug from ordinary facility
-- behaviour, because the Battle Frontier is a Hoenn map section, so a read that follows the map
-- instead of the campaign is right there and wrong everywhere else.
--
-- Each case plays a whole challenge on the shared frontier_facility driver, which already asserts
-- the ending: the lobby with control, the party byte-identical, the streak, the Battle Point award,
-- the frontier status cleared and the follower back. On top of that, every battle of every case
-- checks what a champion's state could break:
--
--   * level scaling: in Lv. 50 mode every battler on the field is level 50, the player's included,
--     whatever their real levels; in Open Level the player's own levels are the ones that entered
--     and the foe is pulled up to the mode's floor of 60.
--   * obedience: the lead is a traded Pokemon (another trainer's id) above every obedience cap,
--     and no disobedience line may be printed in any battle. Know what this does and does not
--     prove: GetAttackerObedienceForAction returns OBEYS for BATTLE_TYPE_FRONTIER before it reads
--     any badge (src/battle_util.c), so inside a facility this cannot fail on an empty badge bank.
--     It is the guard on that bypass, not evidence that the bank is read from the campaign; the
--     reads that can go wrong on a Frontier map (whose section is Hoenn) are the ones outside
--     battle, like the storage PC's owner.
--   * the campaign, the eight badges, the empty other banks, the champion flag, HARD difficulty
--     and the money survive the battles, the between-round menus, the save and the Continue.
--
-- The TowerSingles case also picks BAG out of the FIGHT/BAG/POKeMON/RUN menu with real input and
-- reads the refusal the battle prints, and after the challenge reads the Ranking Hall's Battle
-- Tower records board, the Frontier Pokemon Center's storage PC and the Frontier Pass.
--
-- Shared driver for KantoChampionTowerRounds.lua, KantoChampionTowerModes.lua and
-- KantoChampionFacilityRounds.lua: one suite file per group of rounds, because the eight rounds
-- together are six minutes of wall clock and the runner's default budget is 300 seconds and
-- 300,000 frames. Each file passes the keys it owns; a --case-name ending in one key runs that
-- round alone, which is how a single round is replayed by hand.

return function(SUITE, PICK)

local C = require("frontier_champion")
local R = C.R
local FRONTIER = C.FRONTIER
local DIFFICULTY_HARD = C.DIFFICULTY_HARD
local USM_ICO_TRAINER = 5
local MAP_RANKING_HALL = 40

local decode = C.decode
local campaign, flagGet = C.campaign, C.flagGet
local ownBadges, otherBadges, difficulty = C.ownBadges, C.otherBadges, C.difficulty
local makePartyTraded = C.makePartyTraded
local hasControl, awaitControl, where = C.hasControl, C.awaitControl, C.where
local setup = C.setup

local state = {}


-- -------------------------------------------------------------------- in battle

-- Money is XORed with the save's encryption key, like the game stats.
local function money(F, S)
  return F.r32(F.sb1() + S.SaveBlock1.money) ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey)
end

local function pre(F, S, tag)
  state = { levels = {}, disobeyed = nil, bag = nil, bagCursor = nil, shot = 0,
            entering = {}, held = true, lines = {} }
  state.money = money(F, S)
  for i = 0, F.r8(S.gPartiesCount) - 1 do
    state.entering[i + 1] = F.r8(S.gParties + i * S.Pokemon.size + 0x54)
  end
  F.L(string.format("  %s: entering levels %s", tag, table.concat(state.entering, ",")))
end

-- Called on every battle frame before the driver steers.
local function onTurn(F, S, tag, battles, f)
  local n = F.r8(S.gBattlersCount)
  if n == 0 then return end

  -- Levels on the field. In Lv. 50 mode the facility scales everyone; in Open Level the player's
  -- own levels enter as they are.
  for b = 0, math.min(n, 4) - 1 do
    local lvl = F.r8(S.gBattleMons + b * S.BattlePokemon.size + S.BattlePokemon.level)
    if lvl > 0 then
      state.levels[battles] = state.levels[battles] or {}
      state.levels[battles][b] = lvl
    end
  end

  -- The line the battle is printing right now, read once a frame: the disobedience check and the
  -- BAG attempt below both key on it.
  -- The party slot the battle sent out first, read once the first battle has a live battler 0.
  if battles == 1 and state.firstOut == nil
     and F.r16(S.gBattleMons + S.BattlePokemon.maxHP) > 0 then
    state.firstOut = F.r16(S.gBattlerPartyIndexes)
    state.firstOutHp = F.r16(S.gBattleMons + S.BattlePokemon.hp)
  end
  state.line = decode(F, S.gDisplayedStringBattle, 120)
  if state.line ~= "" and state.line ~= state.lastLine then
    state.lastLine = state.line
    state.lines[#state.lines + 1] = state.line
  end

  -- A disobedience line can only come from the player's own Pokemon, and in a facility battle
  -- there must never be one.
  if not state.disobeyed then
    -- The six disobedience lines, word for word (src/battle_message.c): a looser match caught
    -- "snapped out of its confusion!" on the word "nap".
    local low = state.line:lower()
    if low:find("won't obey") or low:find("is loafing around") or low:find("turned away")
       or low:find("ignored orders") or low:find("pretended not to notice") then
      state.disobeyed = string.format("battle %d: %s", battles, state.line)
      F.L("  " .. tag .. ": DISOBEYED " .. state.disobeyed)
      F.shot(tag .. "_disobeyed")
    end
  end

  -- Pick BAG out of the FIGHT/BAG/POKeMON/RUN menu once, with real input, on a frame the driver
  -- only idles on. The menu is live when the battle is asking what the lead will do and the move
  -- menu has not taken over; HandleInputChooseAction itself is three static copies in the ELF, so
  -- the screen's own question is the signal.
  local asking = state.line and state.line:lower():find("will") and state.line:find("do")
  if state.wantBag and not state.bag and (state.bagTries or 0) < 8 and f % 20 == 7 and asking
     and F.r8(S.gActionSelectionCursor) == 0
     and (F.r32(S.gBattlerControllerFuncs) & ~1) ~= (S.HandleInputChooseMove & ~1) then
    state.bagTries = (state.bagTries or 0) + 1
    F.press("Right", 2)
    for _ = 1, 10 do
      if F.r8(S.gActionSelectionCursor) == 1 then break end
      F.idle(2)
    end
    state.bagCursor = F.r8(S.gActionSelectionCursor)
    if state.bagCursor == 1 then
      F.press("A", 2); F.idle(60)
      state.bag = decode(F, S.gDisplayedStringBattle, 120)
      F.shot(tag .. "_bag_refusal")
      F.L(string.format("  %s: BAG picked in battle %d, the battle printed '%s'", tag, battles, state.bag))
      -- Put the cursor back on FIGHT, or every later A press re-opens the refusal and the
      -- challenge never moves.
      for _ = 1, 10 do
        if F.r8(S.gActionSelectionCursor) == 0 then break end
        F.press("Left", 2); F.idle(4)
      end
    end
  end

  -- One screenshot of a real round, taken while the battle is asking what to do: the intro fade
  -- and the send-out animation are both over by then, so the frame is not a black one.
  if state.shot == 0 and asking then state.shot = 1; F.shot(tag .. "_round") end

  -- The champion's state must hold while the battle runs.
  if state.held and (campaign(F, S) ~= R.id or ownBadges(F, S) ~= 8
                     or not flagGet(F, S, R.champion)) then
    state.held = false
    F.L(string.format("  %s: champion state LOST in battle %d: region=%d badges=%d champion=%s",
      tag, battles, campaign(F, S), ownBadges(F, S), tostring(flagGet(F, S, R.champion))))
  end
end

-- ---------------------------------------------------------------- after a round

local function readRecords(F, S, tag)
  -- The Battle Tower singles records board is the Ranking Hall's bg event at (26,9), read from
  -- (26,10) facing Up, two tiles in from the hall's own entrance.
  if F.check(tag .. ": in the Ranking Hall",
      F.warpTo(0, 2, 6, 0, 4, 0, 0, 0, 0, FRONTIER, MAP_RANKING_HALL, tag .. "_hall")) then
    awaitControl(F, S, tag .. "_hall")
    if F.check(tag .. ": walked to the Battle Tower records board",
        F.route({ { 26, 13 }, { 26, 10 } }, tag .. "_hallwalk")) then
      F.face("Up")
      F.press("A", 2); F.idle(150)
      F.shot(tag .. "_records_lv50")
      F.press("A", 2); F.idle(150)
      F.shot(tag .. "_records_open")
      F.press("A", 2); F.idle(90)
      F.check(tag .. ": the records board hands the field back", awaitControl(F, S, tag .. "_records"))
      F.check(tag .. ": no crash screen at the records board", not F.crashScreen())
    end
  end

  -- The Frontier Pokemon Center's storage PC, which a facility player uses between rounds. Every
  -- Pokemon Center 1F shares one layout, so the PC is where Oldale's is.
  if F.check(tag .. ": at the Frontier Pokemon Center PC",
      F.warpTo(0, 2, 6, 0, 5, 3, 0, 0, 0, FRONTIER, 53, tag .. "_pc")) then
    awaitControl(F, S, tag .. "_pcwalk")
    if F.check(tag .. ": walked to the PC", F.route({ { 10, 4 }, { 10, 2 } }, tag .. "_pcroute")) then
      F.face("Up")
      F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
      local live = false
      for _ = 1, 150 do
        F.idle(10)
        if F.r8(S.sMenu + S.Menu.maxCursorPos) >= 2 and F.mcur() == 0 then live = true; break end
        F.press("A", 2)
      end
      if F.check(tag .. ": the PC menu opened", live, where(F)) then
        F.idle(20)
        F.shot(tag .. "_lobby_pc")
        F.check(tag .. ": the PC lists four rows for a champion",
          F.r8(S.sMenu + S.Menu.maxCursorPos) + 1 == 4,
          "rows=" .. (F.r8(S.sMenu + S.Menu.maxCursorPos) + 1))
        -- Open the storage PC. ScrBufferPcAccessedText names its owner into gStringVar4 before
        -- the box system comes up, and the owner follows the campaign, not the map underfoot
        -- (GetPcCreator, src/field_specials.c): BILL for a Kanto or Johto player who has met him,
        -- LANETTE for Hoenn. The Battle Frontier is a Hoenn map section, so this is the read that
        -- #1089 fixed in the hub, taken at the Frontier.
        F.w8(S.gStringVar4, 0xFF)
        F.press("A", 2)
        local named
        for _ = 1, 120 do
          F.idle(5)
          if F.r8(S.gStringVar4) ~= 0xFF then named = decode(F, S.gStringVar4, 60); break end
        end
        F.L(string.format("  %s: the storage PC says '%s'", tag, tostring(named)))
        F.check(tag .. ": the Frontier storage PC names " .. R.pcOwner,
          named ~= nil and named:upper():find(R.pcOwner) ~= nil, tostring(named))
      end
      for _ = 1, 60 do if hasControl(F, S) then break end; F.press("B", 2); F.idle(30) end
      F.check(tag .. ": the PC hands the field back", awaitControl(F, S, tag .. "_pcback"))
    end
  end

  F.press("Start", 2); F.idle(60)
  if F.check(tag .. ": the TRAINER icon is on the Start menu", F.selectStartIcon(USM_ICO_TRAINER)) then
    F.press("A", 2); F.idle(200)
    F.shot(tag .. "_frontier_pass")
    F.check(tag .. ": the Frontier Pass opened", not F.ow())
    for _ = 1, 30 do if F.ow() then break end; F.press("B", 2); F.idle(40) end
    F.check(tag .. ": the Frontier Pass hands the field back", awaitControl(F, S, tag .. "_pass"))
  end
end

local function after(F, S, tag)
  local lv = state.levels[1] or {}
  local seen = {}
  for b = 0, 3 do if lv[b] then seen[#seen + 1] = b .. ":" .. lv[b] end end
  F.L(string.format("  %s: battle 1 levels %s", tag, table.concat(seen, " ")))

  -- A facility round must move no money. Prize money and the whiteout charge are the only other
  -- battle paths that count the campaign's badges (sWhiteOutBadgeMoney[count] in
  -- Cmd_getmoneyreward, src/battle_script_commands.c), and a champion's eight badges sit in that
  -- table's top bracket, so a frontier script that reached it would be loud here. The lost round
  -- is the case that matters.
  F.check(tag .. ": the round moved no money", money(F, S) == state.money,
    string.format("%d -> %d", state.money, money(F, S)))

  if state.mode == "lv50" then
    local all50 = true
    for _, byBattle in pairs(state.levels) do
      for _, l in pairs(byBattle) do if l ~= 50 then all50 = false end end
    end
    F.check(tag .. ": every battler on the field is level 50", all50, table.concat(seen, " "))
  else
    -- Open Level: the player's own level enters as it is and the foe is pulled up to the mode's
    -- floor of 60, which is what tells Open Level apart from Lv. 50.
    F.check(tag .. ": Open Level sends the player's own level", lv[0] == state.entering[1],
      string.format("field %s, entered %s", tostring(lv[0]), tostring(state.entering[1])))
    F.check(tag .. ": Open Level's floor raises the opponent to 60", lv[1] == 60,
      "foe level " .. tostring(lv[1]))
  end

  F.check(tag .. (state.traded and ": the traded party never disobeyed"
                               or ": nothing disobeyed"), state.disobeyed == nil,
    state.disobeyed or "")
  F.check(tag .. ": the campaign, badges and champion flag held all challenge", state.held)
  F.check(tag .. ": still HARD difficulty after the challenge", difficulty(F, S) == DIFFICULTY_HARD,
    "VAR_DIFFICULTY=" .. difficulty(F, S))
  F.check(tag .. ": the eight " .. R.name .. " badges are still set", ownBadges(F, S) == 8,
    "badges=" .. ownBadges(F, S))
  F.check(tag .. ": no other region's badge was lit", otherBadges(F, S) == 0,
    "others=" .. otherBadges(F, S))

  if state.wantBag then
    F.check(tag .. ": the action menu moved onto BAG", state.bagCursor == 1,
      "cursor=" .. tostring(state.bagCursor))
    F.check(tag .. ": BAG in a facility battle refuses in words",
      state.bag ~= nil and state.bag:lower():find("can") ~= nil and state.bag:lower():find("used") ~= nil,
      state.bag or "nothing printed")
  end
  if state.records then readRecords(F, S, tag) end
  if state.lose then
    -- A facility loss is not a blackout: the battle prints the winner's words and ends, and the
    -- lobby takes over. None of the whiteout lines (src/battle_message.c) may appear.
    local n = #state.lines
    F.L(string.format("  %s: the losing battle's last lines: %s", tag,
      table.concat(state.lines, " // ", math.max(1, n - 5), n)))
    local whiteout
    for _, line in ipairs(state.lines) do
      local low = line:lower()
      if low:find("no more pok") or low:find("panicked") or low:find("to the winner")
         or low:find("overwhelmed") or low:find("whited out") or low:find("blacked out") then
        whiteout = line
      end
    end
    F.check(tag .. ": the lost battle printed no whiteout line", whiteout == nil, whiteout or "")
  end
  if state.faintLead then
    -- The challenge was entered with slot 0 at 0 HP. The Tower heals the party before every
    -- battle (DoTowerBattle's HealPlayerParty, as in pokeemerald), so battle 1 opens with that
    -- lead back at full HP: a fainted lead never reaches a Tower battle.
    F.check(tag .. ": the Tower healed the fainted lead and sent it out first",
      state.firstOut == 0 and (state.firstOutHp or 0) > 0
        and state.firstOutHp == F.r16(S.gParties + S.Pokemon.maxHP),
      string.format("slot=%s hp=%s", tostring(state.firstOut), tostring(state.firstOutHp)))
  end
end

-- ------------------------------------------------------------ switching edges

-- Lane item: switching and fainting inside facility battles. Each edge is set up on the first
-- frame battle 1 has a live lead (setup, not under test: moves and bench HP written into the
-- battle's own state), then played by real input.
local MOVE_BATON_PASS, MOVE_U_TURN = 226, 369   -- include/constants/moves.h

local function setMoves(F, S, b, move)
  local a = S.gBattleMons + b * S.BattlePokemon.size
  for i = 0, 3 do
    F.w16(a + S.BattlePokemon.moves + 2 * i, move)
    F.w8(a + S.BattlePokemon.pp + i, 20)
  end
end
local function benchHp(F, S, slot, hp) F.w16(S.gParties + slot * S.Pokemon.size + S.Pokemon.hp, hp) end
local function saw(pattern)
  for _, line in ipairs(state.lines or {}) do if line:lower():find(pattern) then return true end end
  return false
end

-- Every frame of every battle: no party member may stand in both slots of a double at once, and
-- the party slots battler 0 has held are kept for the edges' checks.
local function watchField(F, S)
  local idx0 = F.r16(S.gBattlerPartyIndexes)
  local a0 = S.gBattleMons
  if F.r16(a0 + S.BattlePokemon.maxHP) > 0 then state.held0[idx0] = true end
  if F.r8(S.gBattlersCount) == 4 then
    local a2 = S.gBattleMons + 2 * S.BattlePokemon.size
    local idx2 = F.r16(S.gBattlerPartyIndexes + 4)
    if F.r16(a2 + S.BattlePokemon.maxHP) > 0 then state.held2[idx2] = true end
    if idx0 == idx2 and F.r16(a0 + S.BattlePokemon.hp) > 0 and F.r16(a2 + S.BattlePokemon.hp) > 0
       and not state.twice then
      state.twice = string.format("slot %d in both battlers 0 and 2", idx0)
      F.shot("field_twice")
    end
  end
end

local EDGES = {}

-- Doubles, one live member left on the bench: the forced switch must refuse B, take that member
-- under a mashed Send Out, and never put it in both slots.
EDGES.lastOneMash = {
  setup = function(F, S, c) benchHp(F, S, 3, 0) end,
  partyMenu = function(F, S, tag, key, c)
    if not state.bTried then
      state.bTried = true
      for _ = 1, 3 do F.press("B", 2); F.idle(20) end
      state.bHeld = (F.cb2() == (S.CB2_UpdatePartyMenu & ~1))
      return
    end
    local k = key()
    if k == "A" and F.taskLive(S.Task_HandleSelectionMenuInput) then
      -- The Send Out press, mashed: 40 presses three frames apart straddle the menu closing, the
      -- switch-in and any second menu that opens.
      state.mashes = (state.mashes or 0) + 1
      for _ = 1, 40 do F.press("A", 1); F.idle(2) end
    else
      F.press(k, 2); F.idle(20)
    end
  end,
  check = function(F, S, tag)
    F.check(tag .. ": the forced switch refused B with one member left", state.bHeld == true,
      "bTried=" .. tostring(state.bTried))
    F.check(tag .. ": the Send Out press was mashed", (state.mashes or 0) >= 1, "mashes=" .. tostring(state.mashes))
    F.check(tag .. ": the last live member came out", state.held0[2] or state.held2[2], "")
    F.check(tag .. ": no Pokemon stood in both slots of the double", state.twice == nil, state.twice or "")
  end,
}

-- U-turn with one fainted and one live member on the bench: the switch it opens must refuse the
-- fainted one ("no energy left") and send out the live one. Both sides are held at full HP until
-- the switch is done, then the round is lost as usual.
EDGES.uturn = {
  setup = function(F, S, c)
    setMoves(F, S, 0, MOVE_U_TURN)
    benchHp(F, S, 1, 0)
    c.hold = true
  end,
  partyMenu = function(F, S, tag, key, c)
    if not state.refused then
      if F.taskLive(S.Task_ReturnToChooseMonAfterText) then
        state.refused = decode(F, S.gStringVar4, 120)
        F.shot(tag .. "_refused")
        F.press("B", 2); F.idle(20)
        return
      end
      -- Steer to the fainted slot 1 and press Send Out on it.
      if F.taskLive(S.Task_HandleSelectionMenuInput) then
        if F.r8(S.gPartyMenu + 9) == 1 then F.press("A", 2); F.idle(30) else F.press("B", 2); F.idle(20) end
        return
      end
      state.menuTries = (state.menuTries or 0) + 1
      if state.menuTries > 40 then state.refused = "never refused" return end
      if F.r8(S.gPartyMenu + 9) == 1 then F.press("A", 2) else F.press("Down", 2) end
      F.idle(20)
      return
    end
    F.press(key(), 2); F.idle(20)
  end,
  turn = function(F, S, tag, c)
    if c.hold and F.r16(S.gBattlerPartyIndexes) == 2 then
      state.uturnDone = true
      c.hold = nil
    end
  end,
  check = function(F, S, tag)
    F.check(tag .. ": the lead used U-turn", saw("u%-turn"), "")
    F.check(tag .. ": U-turn's switch refused the fainted member",
      state.refused ~= nil and state.refused:lower():find("energy") ~= nil, tostring(state.refused))
    F.check(tag .. ": U-turn's switch sent out the live member, never the fainted one",
      state.uturnDone == true and not state.held0[1], "held slot 1=" .. tostring(state.held0[1]))
  end,
}

-- Baton Pass with every bench member fainted: it must fail and open no party menu. Both sides are
-- held at full HP until it has failed, then the round is lost.
EDGES.batonPass = {
  setup = function(F, S, c)
    setMoves(F, S, 0, MOVE_BATON_PASS)
    benchHp(F, S, 1, 0); benchHp(F, S, 2, 0)
    c.hold = true
  end,
  partyMenu = function(F, S, tag, key, c)
    state.batonMenu = true
    F.press(key(), 2); F.idle(20)
  end,
  turn = function(F, S, tag, c)
    if c.hold and saw("baton.pass") and saw("but.it.failed") then
      state.batonFailed = true
      c.hold = nil
    end
  end,
  check = function(F, S, tag)
    F.check(tag .. ": the lead used Baton Pass", saw("baton.pass"), "")
    F.check(tag .. ": Baton Pass with no live bench failed", state.batonFailed == true, "")
    F.check(tag .. ": Baton Pass with no live bench opened no party menu", not state.batonMenu, "")
  end,
}

-- ------------------------------------------------------------------- the cases

local function case(name, fac, extra)
  local c = { name = name, fac = fac, mode = "full", pre = pre, onTurn = onTurn, after = after }
  for k, v in pairs(extra or {}) do c[k] = v end
  local edge = c.edge and EDGES[c.edge]
  if edge then
    c.onTurn = function(F, S, tag, battles, f)
      onTurn(F, S, tag, battles, f)
      watchField(F, S)
      if battles == 1 and not state.edgeSet and F.r16(S.gBattleMons + S.BattlePokemon.maxHP) > 0 then
        state.edgeSet = true
        edge.setup(F, S, c)
      end
      if edge.turn then edge.turn(F, S, tag, c) end
    end
    c.partyMenu = function(F, S, tag, key) edge.partyMenu(F, S, tag, key, c) end
    c.after = function(F, S, tag)
      -- Drop the hold however the edge left it, then the shared checks and the edge's.
      c.hold = nil
      after(F, S, tag)
      edge.check(F, S, tag)
    end
  end
  local inner = c.pre
  c.pre = function(F, S, tag)
    -- Setup, never the thing under test: money a whiteout fee could not clamp away.
    if c.lose then
      F.w32(F.sb1() + S.SaveBlock1.money, 123456 ~ F.r32(F.sb2() + S.SaveBlock2.encryptionKey))
    end
    inner(F, S, tag)
    state.lose = c.lose
    state.faintLead = c.faintLead
    state.held0, state.held2 = {}, {}
    state.mode = c.open and "open" or "lv50"
    state.wantBag = c.wantBag
    state.records = c.records
    -- Not in a case that Continues: a full save with a changed trainer id comes back with no
    -- party, which is both the Rest cases and the reset-without-saving ones.
    state.traded = c.mode ~= "rest" and c.mode ~= "reset"
    if state.traded then makePartyTraded(F, S, tag) end
  end
  return c
end

local ALL = {
  TowerSingles = case("tower_singles", "tower", { wantBag = true, records = true }),
  TowerDoubles = case("tower_doubles", "tower_doubles"),
  TowerOpenRest = case("tower_open_rest", "tower", { mode = "rest", open = true }),
  TowerLoss = case("tower_loss", "tower", { mode = "lose", lose = true }),
  -- Losses in every other facility, a double battle among them, and one with a fainted lead.
  TowerDoublesLoss = case("tower_doubles_loss", "tower_doubles", { mode = "lose", lose = true }),
  TowerFaintedLeadLoss = case("tower_fainted_lead_loss", "tower", { mode = "lose", lose = true, faintLead = true }),
  DomeLoss = case("dome_loss", "dome", { mode = "lose", lose = true }),
  PalaceLoss = case("palace_loss", "palace", { mode = "lose", lose = true }),
  ArenaLoss = case("arena_loss", "arena", { mode = "lose", lose = true }),
  FactoryLoss = case("factory_loss", "factory", { mode = "lose", lose = true }),
  FactoryDoublesLoss = case("factory_doubles_loss", "factory_doubles", { mode = "lose", lose = true }),
  -- Switching and fainting edges inside facility battles.
  TowerDoublesLastOneMash = case("tower_doubles_last_one_mash", "tower_doubles",
    { mode = "lose", lose = true, edge = "lastOneMash" }),
  TowerUturnFaintedSlot = case("tower_uturn_fainted_slot", "tower", { mode = "lose", lose = true, edge = "uturn" }),
  TowerBatonPassNoBench = case("tower_baton_pass_no_bench", "tower", { mode = "lose", lose = true, edge = "batonPass" }),
  Dome = case("dome_round", "dome"),
  Palace = case("palace_round", "palace"),
  Arena = case("arena_round", "arena"),
  Factory = case("factory_round", "factory"),
  -- Mid-challenge exits as a champion. "Rest" is pause, save, the soft reset the save forces and
  -- Continue, which must resume the PAUSED challenge and let it run to its end. "Reset" is the
  -- four-button reset with no save of its own, which must land in the lobby on the "didn't save"
  -- ending: streak 0, no Battle Point, the party back. Nobody had taken either of those in the
  -- Dome, the Palace, the Arena or the Factory as a champion of any region.
  DomeRest = case("dome_rest", "dome", { mode = "rest" }),
  DomeReset = case("dome_reset_on_tree", "dome", { mode = "reset" }),
  PalaceRest = case("palace_rest", "palace", { mode = "rest" }),
  PalaceReset = case("palace_reset_at_board", "palace", { mode = "reset", resetAtMenu = 1 }),
  ArenaRest = case("arena_rest", "arena", { mode = "rest" }),
  ArenaReset = case("arena_reset_at_board", "arena", { mode = "reset", resetAtMenu = 1 }),
  FactoryRest = case("factory_rest", "factory", { mode = "rest" }),
  FactoryReset = case("factory_reset_on_swap", "factory", { mode = "reset" }),
}
local ORDER = { "TowerSingles", "TowerDoubles", "TowerOpenRest", "TowerLoss", "TowerDoublesLoss",
                "TowerFaintedLeadLoss", "DomeLoss", "PalaceLoss", "ArenaLoss", "FactoryLoss",
                "FactoryDoublesLoss", "TowerDoublesLastOneMash", "TowerUturnFaintedSlot",
                "TowerBatonPassNoBench", "Dome", "Palace",
                "Arena", "Factory", "DomeRest", "PalaceRest", "ArenaRest", "FactoryRest",
                "DomeReset", "PalaceReset", "ArenaReset", "FactoryReset" }

-- PICK is the suite file's own slice of ORDER, in that order. A --case-name that ends in one of
-- its keys runs that case alone, which is how a single round is replayed by hand.
local only
for _, k in ipairs(PICK) do
  if ALL[k] == nil then error("no such champion facility case: " .. k) end
  if SUITE:sub(-#k) == k then only = k end
end
local CASES = {}
if only then
  CASES[1] = ALL[only]
else
  for _, k in ipairs(ORDER) do
    for _, want in ipairs(PICK) do if k == want then CASES[#CASES + 1] = ALL[k] end end
  end
end

require("frontier_facility")(SUITE, CASES, { setup = setup })
end
