-- A Ball thrown on a region-agnostic map must be measured against the campaign's own badges.
--
-- The Gen 9 missing-badge catch malus (src/battle_script_commands.c, ComputeCaptureOdds) counted
-- the player's badges with HasCurrentRegionBadge, which read the region of the MAP from
-- gMapHeader.regionMapSectionId. Obedience and the EV caps in the same battle used
-- HasActiveRegionBadge, the campaign's own bank, exactly because a battle's badge count is the
-- player's and not the ground's (src/event_data.c). The two disagree wherever a map's section is
-- region-agnostic: MAPSEC_ARTISAN_CAVE is one, and Artisan Cave is two warps off the Battle
-- Frontier, which the hub's Frontier attendant reaches from any campaign.
--
-- Shake tallies are far too noisy to settle that, so the suite is built to answer yes or no with no
-- statistics at all. A NET BALL thrown at a full-health wild MAGIKARP is worth 255 * 350 / 300 = 297
-- odds, and ComputeCaptureOdds hands anything over 254 straight to FinalizeCapture: with the
-- campaign's eight badges counted, every single throw catches it, with no RNG involved. The malus
-- costs a fifth of the odds once per badge tier the wild Pokemon out-levels, and at Lv. 70 that is
-- all eight tiers: 297 down to 48, which catches about one throw in five. So "did every throw
-- catch it" is the whole measurement.
--
-- The Kanto arm (case CatchOddsBadgeBankByMapKanto) is three rows, one Ball, one wild Pokemon:
--   home      Viridian City, a Kanto map section, eight Kanto badges. Both banks agree here, so
--             this row is the control for the odds themselves: it can only pass if the Ball, the
--             species, the CATCH RATE option and the level are all what the suite believes.
--   artisan   Artisan Cave, region-agnostic, same campaign and same eight badges. Must catch every
--             throw too. Anything less is the map's badge bank being asked.
--   nobadge   Viridian City again with the Kanto badges cleared, so the malus is owed on any
--             reading of the rules. This row must NOT catch every throw -- it is what proves the
--             suite can see the malus at all, and that the first two rows are not passing because
--             nothing in this build applies it.
--
-- The Johto arm (case CatchOddsBadgeBankByMapJohto) is the other campaign that reads as Hoenn at
-- the Frontier, which nothing had thrown a Ball on. Its home row is Cherrygrove City, the first
-- Pokemon Center a Johto player ever uses, and its badges live in the Johto bank in SaveBlock3.
-- It adds the mid-campaign reading that the full-badge rows cannot see: a Johto player with FOUR
-- badges meets a Lv. 45 MAGIKARP in Artisan Cave. sBadgeLevel[4] is 45, so four badges owe no
-- malus at all and every throw must catch, while the Hoenn bank's zero owes four tiers, 297 odds
-- down to 120, which catches about half the time. The paired nobadge row with the Johto badges
-- cleared is what proves the row can see the difference, and it throws eighteen Balls rather than
-- ten because half-and-half is the closest call in the suite. So the arm distinguishes "the
-- campaign's own count" from "zero", not merely "some badges" from "none".
--
-- Each region's badges live in its own bank, Kanto's and Johto's in SaveBlock3, which the debug
-- flag editor cannot reach (test/overworld/README.md), and the campaign itself is set by crossing
-- the hub gate with real input. Every throw is real input: BAG on the action menu, Right to the
-- Ball pocket, the Ball, USE.
-- The wild Pokemon's moves are replaced with Splash on the first turn so a long row is safe and its
-- HP never moves. The party is filled before the first throw so every catch takes the same
-- sent-to-the-BOX path. Critical capture cannot change the first two rows: over 254 odds the
-- capture is finalized before the shake loop is ever reached.
--
-- Each row also reads gBattleTypeFlags on the first turn of every battle it starts and asserts that
-- none of BATTLE_TYPE_FIRST_BATTLE, SAFARI, CATCH_TUTORIAL or POKEDUDE is live. Those four gate
-- every other FRLG-flavoured GetCurrentRegion() read in the battle code (the Oak controller, the
-- first-battle background, the Safari action box and the rest), and this lane would otherwise be
-- ruling them out on a region-agnostic map by reading the scripts that set them. Two earlier passes
-- found bugs in callers a reading had cleared.
--
-- PW_CO_THROWS=<n> sets the throws per row (default 10; ten is already one chance in ten million of
-- a malused row catching them all). PW_CASE_NAME (or --case-name) picks the arm; with neither it
-- plays the Kanto arm.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/CatchOddsBadgeBankByMap.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "CatchOddsBadgeBankByMap")

local THROWS = tonumber(os.getenv("PW_CO_THROWS") or "") or 10
-- The mid-campaign zero-badge row is the one comparison whose two sides are closest: four tiers of
-- malus still catch about half the throws, so ten of them would run all-caught once in a thousand
-- runs. Eighteen puts that under one in a hundred thousand.
local MID_THROWS = tonumber(os.getenv("PW_CO_MID_THROWS") or "") or 18

local HUB = 100
local PARTY_SIZE = 6
local POCKET_BALLS = 1
local ITEM_NET_BALL = 7
local MOVE_SPLASH, MOVE_TACKLE = 150, 33
local SPECIES_MAGIKARP, SPECIES_ZIGZAGOON = 129, 288
local MAGIKARP_CATCH_RATE = 255            -- src/data/pokemon/species_info/gen_1_families.h
local NET_BALL_WATER_MULT = 350            -- B_NET_BALL_MODIFIER >= GEN_7, MAGIKARP is Water
local WILD_LEVEL = 70                      -- above every badge tier, so the malus is owed in full
local MID_WILD_LEVEL = 45                  -- sBadgeLevel[4] exactly: four badges owe nothing, zero owes four tiers
local NUM_BADGES = 8
local BADGE_TIER = { [0] = 25, 30, 35, 40, 45, 50, 55, 60 } -- sBadgeLevel, src/battle_script_commands.c
local CASE_SUCCESS = 4
-- The battle types that every FRLG-flavoured GetCurrentRegion() read in the battle code is gated
-- on. Each is set only from a starting town's own scripts or inside a Safari Zone, so none of them
-- can be live on a region-agnostic map -- which the rows below check at runtime rather than
-- leaving it a reading. include/constants/battle.h.
local SCRIPTED_BATTLE_TYPES = { FIRST_BATTLE = 1 << 4, SAFARI = 1 << 7,
                                CATCH_TUTORIAL = 1 << 9, POKEDUDE = 1 << 29 }
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local BP = S.BattlePokemon
local BP_LEVEL = 44

local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_SYS_GAME_CLEAR = 0x94C
local FLAG_BADGE01_GET = 0x94F

local ARTISAN_CAVE = { 24, 100, 10, 16 }   -- MAP_ARTISAN_CAVE_1F, the tile inside its Frontier door
local VIRIDIAN = { 39, 4, 11, 2 }          -- MAP_VIRIDIAN_CITY_POKEMON_CENTER_1F
local CHERRYGROVE = { 77, 0, 7, 6 }        -- MAP_CHERRYGROVE_CITY_POKEMON_CENTER, MAPSEC_CHERRYGROVE_CITY

-- Each campaign: the hub attendant's x on the crest, the region id the crossing writes, the base of
-- its own badge bank (include/constants/region_flags.h) and its champion flag.
local CAMPAIGNS = {
  kanto = { tag = "kanto", name = "Kanto", id = 1, x = 11, badge0 = 0xA4B, champion = 0xA48,
            home = VIRIDIAN, homeName = "Viridian City" },
  johto = { tag = "johto", name = "Johto", id = 2, x = 16, badge0 = 0x63F8, champion = 0xA49,
            home = CHERRYGROVE, homeName = "Cherrygrove City", mid = true },
}
local ORDER = { "kanto", "johto" }
local CASE = os.getenv("PW_CASE_NAME") or "CatchOddsBadgeBankByMap"

local RESULT_TEXT = { [0] = "broke free", [1] = "appeared to be caught", [2] = "Almost had it",
                      [3] = "so close", [4] = "Gotcha" }

-- ------------------------------------------------------------------ helpers

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function campaign() return F.r8(F.sb2() + S.SaveBlock2.currentRegion) end
local function scriptStatus() return F.r8(S.sGlobalScriptContextStatus) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and scriptStatus() == CONTEXT_SHUTDOWN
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
local function runScript(bytes, wait)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  if wait == false then return end
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end

local function setFlag(id)
  local b = { 0x29 }; le16(b, id); b[#b + 1] = 0x02
  runScript(b)
end
local function clearFlag(id)
  local b = { 0x2A }; le16(b, id); b[#b + 1] = 0x02
  runScript(b)
end
-- Each region keeps its badges in its own bank (include/constants/region_flags.h).
local function flagAddr(id)
  if id >= 0x6000 then return F.sb3() + S.SaveBlock3.johtoFlags + ((id - 0x6000) // 8) end
  return F.sb1() + S.SaveBlock1.flags + (id // 8)
end
local function flagGet(id)
  return (F.r8(flagAddr(id)) & (1 << (id % 8))) ~= 0
end
local function badgeCounts(badge0)
  local own, hoenn = 0, 0
  for i = 0, NUM_BADGES - 1 do
    if flagGet(badge0 + i) then own = own + 1 end
    if flagGet(FLAG_BADGE01_GET + i) then hoenn = hoenn + 1 end
  end
  return own, hoenn
end
local function giveMon(species, lv, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, lv)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function addItem(id, qty)
  local b = { 0x44 }; le16(b, id); le16(b, qty); b[#b + 1] = 0x02
  runScript(b)
end
local function warpTo(p, tag)
  local b = { 0x39, p[1], p[2], 0xFF }
  le16(b, p[3]); le16(b, p[4]); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 500 do
    F.idle(4)
    if F.reportCrash("warp_" .. (tag or "")) then return false end
    if F.grp() == p[1] and F.mapn() == p[2] and F.ow() then return true end
  end
  F.L(string.format("  warp to %d.%d failed: at %s cb2=%08X", p[1], p[2], where(), F.cb2()))
  return false
end
-- Instant text and BATTLE SCENE off, both of them real Options settings: a row of throws is
-- otherwise all animation. The engine fills ballThrowCaseId either way.
local function fastBattles()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, ((F.r16(a) & ~7) | 3) | (1 << 10))
end

local function encKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function ballSlots()
  return F.r32(S.gBagPockets + POCKET_BALLS * S.BagPocket.stride), F.pocketCap(POCKET_BALLS)
end
local function ballCount(id)
  local ptr, cap = ballSlots()
  local n = 0
  for slot = 0, cap - 1 do
    if F.r16(ptr + slot * 4) == id then n = n + (F.r16(ptr + slot * 4 + 2) ~ encKey()) end
  end
  return n
end

-- ---- battle reading ----------------------------------------------------------------------------
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local CHARS = { [0x00] = " ", [0x1B] = "e", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-", [0xB0] = "...",
                [0xB1] = '"', [0xB2] = '"', [0xB3] = "'", [0xB4] = "'", [0xB8] = ",", [0xBA] = "/", [0xF0] = ":",
                [0xFE] = " ", [0xFA] = " ", [0xFB] = " " }
local function decode(addr, max)
  local t = {}
  for i = 0, (max or 300) - 1 do
    local b = F.r8(addr + i)
    if b == 255 then break end
    if b >= 161 and b <= 170 then t[#t + 1] = string.char(48 + b - 161)
    elseif b >= 187 and b <= 212 then t[#t + 1] = string.char(65 + b - 187)
    elseif b >= 213 and b <= 238 then t[#t + 1] = string.char(97 + b - 213)
    elseif CHARS[b] then t[#t + 1] = CHARS[b] end
  end
  return (table.concat(t):gsub("%s+", " "))
end
local function battleText() return decode(S.gDisplayedStringBattle, 400) end
local function ctl(b) return F.r32(S.gBattlerControllerFuncs + 4 * (b or 0)) & ~1 end
local function actionReady()
  local fn = ctl(0)
  for _, p in ipairs(S.ActionInputFunctions) do if fn == (p & ~1) then return true end end
  return false
end
local function moveMenu() return ctl(0) == (S.HandleInputChooseMove & ~1) end
local function yesNoUp() return ctl(0) == (S.PlayerHandleYesNoInput & ~1) end
local function inBag() local c = F.cb2(); return c == (S.CB2_Bag & ~1) or c == (S.CB2_BagMenuRun & ~1) end
local function foe() return S.gBattleMons + BP.size end
local function vblank() return F.r32(S.gMain + 0x20) end
-- struct BattleAnimationInfo: byte 8 holds ballThrowCaseId:6, isCriticalCapture:1
local function animByte()
  local data = F.r32(S.gBattleSpritesDataPtr)
  if data < 0x02000000 or data >= 0x02040000 then return nil end
  local anim = F.r32(data + 8)
  if anim < 0x02000000 or anim >= 0x02040000 then return nil end
  return anim + 8
end
local cmdOpcode = {}
local function findOpcodes()
  for op = 0, 255 do
    local fn = F.r32(S.gBattleScriptingCommandsTable + op * 4) & ~1
    if fn == (S.Cmd_trygivecaughtmonnick & ~1) then cmdOpcode.nick = op end
    if fn == (S.Cmd_givecaughtmon & ~1) then cmdOpcode.give = op end
  end
end
local function curCmd()
  local instr = F.r32(S.gBattlescriptCurrInstr)
  if instr < 0x08000000 or instr >= 0x0A000000 then return nil end
  local op = F.r8(instr)
  if op == cmdOpcode.nick then return "nick" end
  if op == cmdOpcode.give then return "give" end
  return nil
end
local function actionKey(want)
  local cur = F.r8(S.gActionSelectionCursor)
  if cur == want then return "A" end
  if ((cur ~ want) & 1) ~= 0 then return (want & 1) ~= 0 and "Right" or "Left" end
  return (want & 2) ~= 0 and "Down" or "Up"
end

-- ---- the expected odds, worked out here ----------------------------------------------------------
local function isqrt(n)
  if n <= 0 then return 0 end
  local x = math.floor(math.sqrt(n))
  while x * x > n do x = x - 1 end
  while (x + 1) * (x + 1) <= n do x = x + 1 end
  return x
end
-- A NET BALL at full health against a Water type above the low-level bonus, the CATCH RATE option
-- at 1x and no status. ApplyBallToOdds, src/battle_script_commands.c.
local function ballOdds(hp, maxHP)
  local hpFactor = maxHP * 3 - hp * 2
  local odds = hpFactor * MAGIKARP_CATCH_RATE // (maxHP * 3)
  odds = odds * NET_BALL_WATER_MULT // 100
  if odds == 0 then odds = 1 end
  return odds
end
-- The Gen 9 malus: a fifth off per badge tier the wild Pokemon out-levels, from the badges held.
local function afterMalus(odds, level, badges)
  for i = badges, NUM_BADGES - 1 do
    if level <= BADGE_TIER[i] then break end
    odds = odds * 4 // 5
  end
  if odds == 0 then odds = 1 end
  return odds
end
-- The chance one throw catches: over 254 odds the capture is finalized outright, otherwise four
-- shake checks must all pass (ComputeBallShakeOdds).
local function catchChance(odds)
  if odds > 254 then return 1 end
  local s = 1048560 // isqrt(isqrt(16711680 // odds))
  if s > 65536 then s = 65536 end
  return (s / 65536) ^ 4
end

-- ---- one battle: throw until the quota is spent or the MAGIKARP is caught, then run -------------
local function battle(o)
  local r = { throws = {}, crash = false, frozen = false, field = false, turns = 0 }
  local b = { 0xB6 }; le16(b, SPECIES_MAGIKARP); b[#b + 1] = o.level; le16(b, 0); le16(b, 0)
  b[#b + 1] = 0; le16(b, 0)
  b[#b + 1] = 0xB7; b[#b + 1] = 0x02
  runScript(b, false)
  local lastVb, stall, pending, lastText = vblank(), 0, nil, ""
  local wasBag, wasAction, bagNext, bagStage, want = false, false, 0, 0, nil
  local cur = nil
  for i = 1, o.maxFrames or 200000 do
    if i % 30 == 0 then
      if F.reportCrash(o.tag) then r.crash = true; break end
      local vb = vblank()
      if vb == lastVb then stall = stall + 1 else stall = 0 end
      lastVb = vb
      if stall > 6 then r.frozen = true; break end
    end
    local inB = inBattle()
    if inB then
      r.sawBattle = true
      if F.outcome() ~= 0 then r.outcome = F.outcome() end
      local t = battleText()
      if t ~= lastText then
        lastText = t
        local said
        for k, needle in pairs(RESULT_TEXT) do if t:find(needle, 1, true) then said = k end end
        if cur and cur.case == nil and said then
          local a = animByte()
          local v = a and F.r8(a) or 0xFF
          cur.said, cur.case, cur.crit = said, v & 0x3F, (v & 0x40) ~= 0
        end
      end
    end
    if r.sawBattle and hasControl() then r.field = true; break end
    local bag = inBag()
    if bag and not wasBag then bagNext = i + 90; bagStage = 0 end
    wasBag = bag
    if i % 10 == 0 then
      local key
      local cmd = inB and curCmd() or nil
      if not r.sawBattle then
        key = nil
      elseif bag then
        if i >= bagNext then
          local pocket = F.r8(S.gBagPosition + 5)
          if bagStage >= 2 then key = "B"
          elseif pocket ~= POCKET_BALLS then key = "Right"
          else key = "A"; bagStage = bagStage + 1 end
          bagNext = i + 40
        end
      elseif F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then
        key = "B"
      elseif not inB then
        key = "A"
      elseif yesNoUp() then
        key = "A"
      elseif actionReady() then
        if not wasAction then
          r.turns = r.turns + 1
          if r.turns == 1 then
            for k = 0, 3 do F.w16(foe() + BP.moves + k * 2, MOVE_SPLASH); F.w8(foe() + BP.pp + k, 40) end
            r.foeLevel, r.foeMaxHP = F.r8(foe() + BP_LEVEL), F.r16(foe() + BP.maxHP)
            r.typeFlags = F.r32(S.gBattleTypeFlags)
          end
          if cur and cur.case == nil then cur.case = -1 end
          cur = nil
          if #r.throws < o.throws and ballCount(ITEM_NET_BALL) > 0 then
            want = "bag"
            cur = { odds = ballOdds(F.r16(foe() + BP.hp), F.r16(foe() + BP.maxHP)),
                    hp = F.r16(foe() + BP.hp), maxHP = F.r16(foe() + BP.maxHP),
                    level = F.r8(foe() + BP_LEVEL) }
            r.throws[#r.throws + 1] = cur
          else
            want = "run"
          end
        end
        key = actionKey(want == "bag" and 1 or 3)
      elseif moveMenu() then
        key = "B"
      elseif cmd == "nick" and F.r8(S.gBattleCommunication) == 1 then
        key = "B"
      elseif cmd == "give" and F.r8(S.gBattleCommunication) == 2 then
        key = (F.r8(S.gBattleCommunication + 1) ~= 1) and "Down" or "A"
      elseif F.r8(S.sLevelUpSummaryState) == 3 then
        key = "A"
      else
        key = "B"
      end
      wasAction = inB and actionReady()
      pending = key
    end
    if pending and i % 10 < 2 then joypad.set({ [pending] = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  if cur and cur.case == nil then cur.case = -1 end
  return r
end

-- ---- one row: a map, a badge count, and whether every throw caught it ----------------------------
local function row(o)
  local c = o.campaign
  o.level = o.level or WILD_LEVEL
  local throws = o.throws or THROWS
  F.L("== " .. o.tag)
  if not F.check(o.tag .. ": at " .. o.place, warpTo(o.at, o.tag), where()) then return end
  awaitControl(o.tag .. "_arrive")
  F.check(o.tag .. ": the campaign is still " .. c.name .. " on " .. o.place, campaign() == c.id,
    "currentRegion=" .. campaign())
  local own, hoenn = badgeCounts(c.badge0)
  F.check(string.format("%s: the campaign holds %d of its badges and Hoenn none", o.tag, o.badges),
    own == o.badges and hoenn == 0, string.format("%s=%d hoenn=%d", c.tag, own, hoenn))
  addItem(ITEM_NET_BALL, throws + 4)
  local have = ballCount(ITEM_NET_BALL)

  local agg = { caught = 0, throws = 0, crits = 0, bad = {}, scripted = {},
                hist = { [0] = 0, 0, 0, 0, 0 } }
  local odds, level, guard = nil, nil, 0
  while agg.throws < throws and guard < throws + 6 do
    guard = guard + 1
    local r = battle({ tag = o.tag, throws = throws - agg.throws, level = o.level })
    if r.crash or r.frozen or not r.field then
      F.check(o.tag .. ": no crash or freeze, back on the field", false,
        string.format("crash=%s frozen=%s field=%s", tostring(r.crash), tostring(r.frozen), tostring(r.field)))
      F.shot(o.tag .. "_stuck")
      return
    end
    awaitControl(o.tag .. "_between", 1200)
    for name, bit in pairs(SCRIPTED_BATTLE_TYPES) do
      if (r.typeFlags or 0) & bit ~= 0 then agg.scripted[name] = true end
    end
    for _, t in ipairs(r.throws) do
      agg.throws = agg.throws + 1
      odds, level = odds or t.odds, level or t.level
      if t.odds ~= odds or t.level ~= level then
        agg.bad[#agg.bad + 1] = string.format("throw %d met odds %s at Lv.%s", agg.throws,
          tostring(t.odds), tostring(t.level))
      end
      if t.case == nil or t.case < 0 or t.case > CASE_SUCCESS then
        agg.bad[#agg.bad + 1] = "throw " .. agg.throws .. " case=" .. tostring(t.case)
      else
        agg.hist[t.case] = agg.hist[t.case] + 1
        if t.crit then agg.crits = agg.crits + 1 end
        if t.case == CASE_SUCCESS then agg.caught = agg.caught + 1 end
      end
    end
  end

  local plain = odds or 1
  local malused = afterMalus(plain, level or o.level, o.badges)
  F.L(string.format("  %s: Lv.%s MAGIKARP, NET BALL odds=%d, %d throws, %d caught, hist %d/%d/%d/%d, "
    .. "crits=%d; %d badges predicts %d odds and %.4f a throw, a Hoenn-bank zero predicts %d and %.4f",
    o.tag, tostring(level), plain, agg.throws, agg.caught,
    agg.hist[0], agg.hist[1], agg.hist[2], agg.hist[3], agg.crits,
    o.badges, malused, catchChance(malused), afterMalus(plain, level or o.level, 0),
    catchChance(afterMalus(plain, level or o.level, 0))))

  F.check(o.tag .. ": every throw reached its animation", #agg.bad == 0 and agg.throws == throws,
    table.concat(agg.bad, "; ") .. " throws=" .. agg.throws)
  F.check(o.tag .. ": one NET BALL left the Bag per throw",
    have - ballCount(ITEM_NET_BALL) == agg.throws,
    string.format("had=%d now=%d throws=%d", have, ballCount(ITEM_NET_BALL), agg.throws))
  if o.everyThrowCatches then
    F.check(string.format("%s: %d odds is over 254, so the badges held predict every throw catches",
      o.tag, plain), catchChance(malused) == 1, string.format("odds=%d malused=%d", plain, malused))
    F.check(string.format("%s: every throw caught it on %s", o.tag, o.place),
      agg.caught == agg.throws and agg.throws == throws,
      string.format("%d of %d caught, hist %d/%d/%d/%d", agg.caught, agg.throws,
        agg.hist[0], agg.hist[1], agg.hist[2], agg.hist[3]))
  else
    F.check(string.format("%s: with no badges the malus is owed, so a throw is not a certainty",
      o.tag), catchChance(malused) < 1, string.format("odds=%d malused=%d", plain, malused))
    F.check(string.format("%s: the malus is visible here -- not every throw caught it", o.tag),
      agg.caught < agg.throws and agg.throws == throws,
      string.format("%d of %d caught, hist %d/%d/%d/%d", agg.caught, agg.throws,
        agg.hist[0], agg.hist[1], agg.hist[2], agg.hist[3]))
  end
  local scripted = {}
  for name in pairs(agg.scripted) do scripted[#scripted + 1] = name end
  table.sort(scripted)
  F.check(string.format("%s: no scripted battle type is live on %s, so the first-battle and Safari "
    .. "region reads cannot fire there", o.tag, o.place), #scripted == 0,
    "saw " .. table.concat(scripted, ", "))
  F.check(o.tag .. ": the field is walkable afterwards", F.ensureFree())
end

-- --------------------------------------------------------------------- run

-- One campaign: cross into it from the hub, then throw its rows. Returns false if the crossing
-- itself did not happen, which is a failure of the lead-in rather than of a reading.
local function playCampaign(C)
  -- Cross into the campaign's region through its hub attendant with real input: that is what sets
  -- the campaign.
  if not F.check("on the hub crest", warpTo({ HUB, 0, 16, 4 }, "crest")) then return false end
  awaitControl("crest")
  if not F.check("walked to the " .. C.name .. " attendant", F.leg(C.x, 3)) then return false end
  F.face("Up")
  F.press("A", 2)
  local asked = false
  for i = 1, 1200 do
    if F.grp() ~= HUB then break end
    if not asked and F.taskLive(S.Task_HandleYesNoInput) then asked = true; F.idle(10); F.press("A", 2)
    elseif i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.check("the attendant asked to board", asked)
  for _ = 1, 600 do if F.grp() ~= HUB then break end; F.idle(5) end
  if not F.check("the attendant sent the player into " .. C.name, F.grp() ~= HUB, where()) then return false end
  awaitControl("arrive", 6000)
  if not F.check("the crossing set the campaign to " .. C.name, campaign() == C.id,
      "currentRegion=" .. campaign()) then return false end

  -- The hub gate boxes the whole party on a region switch, so the party is built after the
  -- crossing, not before. It is filled right up so that every catch in every row takes the same
  -- sent-to-the-BOX path and no row is the odd one out.
  for _ = 1, PARTY_SIZE do giveMon(SPECIES_ZIGZAGOON, 50, { MOVE_TACKLE }) end
  awaitControl("party")
  F.check("a full party to battle with", F.r8(S.gPartiesCount) == PARTY_SIZE,
    "n=" .. F.r8(S.gPartiesCount))

  -- All eight of the campaign's badges, and none of Hoenn's: each region keeps its own bank.
  local function setBadges(n)
    for i = 0, NUM_BADGES - 1 do
      if i < n then setFlag(C.badge0 + i) else clearFlag(C.badge0 + i) end
    end
    awaitControl("badges")
  end
  setBadges(NUM_BADGES)
  setFlag(C.champion)
  setFlag(FLAG_SYS_GAME_CLEAR)
  awaitControl("flags")

  row({ campaign = C, tag = "home", place = C.homeName, at = C.home, badges = NUM_BADGES,
        everyThrowCatches = true })
  row({ campaign = C, tag = "artisan", place = "Artisan Cave", at = ARTISAN_CAVE,
        badges = NUM_BADGES, everyThrowCatches = true })

  -- The malus control. Nothing about the map changes; the campaign simply has no badges now, so
  -- every reading of the rules owes the malus and the row must show it.
  setBadges(0)
  row({ campaign = C, tag = "nobadge", place = C.homeName, at = C.home, badges = 0,
        everyThrowCatches = false })

  -- The mid-campaign reading, Johto only: four badges owe no malus at Lv. 40, the Hoenn bank's
  -- zero owes three tiers. Both rows stand on the same region-agnostic map, so only the badge
  -- count the engine asks for can tell them apart.
  if C.mid then
    setBadges(4)
    row({ campaign = C, tag = "mid_artisan", place = "Artisan Cave", at = ARTISAN_CAVE,
          badges = 4, level = MID_WILD_LEVEL, everyThrowCatches = true })
    setBadges(0)
    row({ campaign = C, tag = "mid_nobadge", place = "Artisan Cave", at = ARTISAN_CAVE,
          badges = 0, level = MID_WILD_LEVEL, everyThrowCatches = false, throws = MID_THROWS })
  end
  return true
end

F.run(function()
  if not F.check("boots to the hub", F.boot(HUB)) then F.finish(); return end
  findOpcodes()
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)
  fastBattles()
  setFlag(FLAG_SYS_POKEMON_GET)
  awaitControl("setup")

  -- CatchOddsBadgeBankByMapKanto / ...Johto narrow a manual run to one arm; any other name, the
  -- sweep's included, plays both in one boot.
  local only = CASE:match("^CatchOddsBadgeBankByMap(%u%l+)$")
  only = only and only:lower()
  if only and not CAMPAIGNS[only] then only = nil end
  for _, k in ipairs(ORDER) do
    if not only or only == k then
      if not playCampaign(CAMPAIGNS[k]) then F.finish(); return end
    end
  end

  F.check("no crash screen", not F.crashScreen())
  F.L("frames " .. emu.framecount())
  F.finish()
end)
