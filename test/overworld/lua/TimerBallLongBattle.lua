-- The Timer Ball in a long wild battle (#1036).
--
-- The Ball's multiplier is 1 + 0.3 per completed turn, capped at 4x. It was built in a 16-bit
-- field before the cap was applied, so at 50 completed turns 4096 + 50 * 1229 = 65546 wrapped to
-- 10/4096 and the Ball became far worse than a Poke Ball; 51 and 52 turns gave 0.3x and 0.6x.
--
-- Each case is a real wild battle against a level 14 Caterpie (catch rate 255, 95 PP between Tackle,
-- String Shot and Bug Bite, too high a level for the low-level bonus). The player's Snorlax (no
-- Pressure, so the Caterpie's PP lasts) uses Celebrate from the move menu until the game's own turn counter reads the wanted number, then the one Timer Ball
-- is thrown from the Bag. At full HP a 4x Ball on catch rate 255 gives odds of 340, a certain catch,
-- so every case must end caught. With the wrap the 50-turn throw has odds of 0 and fails.
--
-- The 255 case plays one real turn and then writes the counter: it saturates at 255, and no wild
-- Pokemon has the PP for 255 real turns without Struggle knocking it out.
--
-- PW_TB_ONLY=<n> runs the case for that turn count. PW_TB_TRACE=<n> logs the driver every n frames.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "TimerBallLongBattle")

local ONLY = tonumber(os.getenv("PW_TB_ONLY") or "")
local TRACE = tonumber(os.getenv("PW_TB_TRACE") or "")

local PARTY_SIZE = 6
local POCKET_BALLS = 1
local ITEM_TIMER_BALL = 11
local SP = { SNORLAX = 143, CATERPIE = 10 }
local MV = { CELEBRATE = 606 }
local OUT_CAUGHT = 7
-- struct BattleResults.battleTurnCounter: after six bytes of counters and flags, a 16-bit species and a
-- 13-byte name. Every case checks it against the number of turns the suite itself played.
local TURN_COUNTER = S.gBattleResults + 0x15
local SCENE_OFF_BIT = 1 << 10                               -- SaveBlock2 optionsBattleSceneOff

-- ---- setup helpers (the same EWRAM script runner VictoryCatchStress.lua uses) ---------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function giveMon(species, lv, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, lv)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
end
local function addItem(id, qty)
  local b = { 0x44 }; le16(b, id); le16(b, qty); b[#b + 1] = 0x02
  runScript(b); F.idle(10)
end
local function clearParty()
  for off = 0, PARTY_SIZE * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function encKey() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function ballSlots()
  return F.r32(S.gBagPockets + POCKET_BALLS * S.BagPocket.stride), F.pocketCap(POCKET_BALLS)
end
local function clearBalls()
  local ptr, cap = ballSlots()
  for slot = 0, cap - 1 do F.w16(ptr + slot * 4, 0); F.w16(ptr + slot * 4 + 2, encKey()) end
end
local function ballCount()
  local ptr, cap = ballSlots()
  local n = 0
  for slot = 0, cap - 1 do
    if F.r16(ptr + slot * 4) ~= 0 then n = n + (F.r16(ptr + slot * 4 + 2) ~ encKey()) end
  end
  return n
end

-- ---- battle reading -------------------------------------------------------------------------------
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function ctl(b) return F.r32(S.gBattlerControllerFuncs + 4 * (b or 0)) & ~1 end
local function actionReady()
  local fn = ctl(0)
  for _, p in ipairs(S.ActionInputFunctions) do if fn == (p & ~1) then return true end end
  return false
end
local function moveMenu() return ctl(0) == (S.HandleInputChooseMove & ~1) end
local function inBag() local c = F.cb2(); return c == (S.CB2_Bag & ~1) or c == (S.CB2_BagMenuRun & ~1) end
local function turnCounter() return F.r8(TURN_COUNTER) end
local function foeHp()
  local a = S.gBattleMons + S.BattlePokemon.size
  return F.r16(a + S.BattlePokemon.hp), F.r16(a + S.BattlePokemon.maxHP)
end
local function vblank() return F.r32(S.gMain + 0x20) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= 0
end
local function actionKey(want)
  local cur = F.r8(S.gActionSelectionCursor)
  if cur == want then return "A" end
  if ((cur ~ want) & 1) ~= 0 then return (want & 1) ~= 0 and "Right" or "Left" end
  return (want & 2) ~= 0 and "Down" or "Up"
end

-- Celebrate until the counter reads `turns`, then the Bag and the Ball, then Run if it broke free.
local function play(tag, turns, writeCounter)
  local r = { thrown = false, crash = false, frozen = false, field = false, prompts = 0, counted = true }
  local lastVb, stall, pending, wasBag, bagNext, bagKeys = vblank(), 0, nil, false, 0, {}
  local wasAction = false
  for i = 1, 400000 do
    if i % 30 == 0 then
      if F.reportCrash(tag) then r.crash = true; break end
      local vb = vblank()
      if vb == lastVb then stall = stall + 1 else stall = 0 end
      lastVb = vb
      if stall > 6 then r.frozen = true; break end
    end
    local battle = inBattle()
    if battle then
      r.sawBattle = true
      if F.outcome() ~= 0 then r.outcome = F.outcome() end
    end
    if r.sawBattle and hasControl() then r.field = true; break end
    local bag = inBag()
    if bag and not wasBag then bagKeys = { "A", "A" }; bagNext = i + 90 end
    wasBag = bag
    if TRACE and i % TRACE == 0 then
      F.L(string.format("  t%d cb2=%08X turn=%d act=%s mm=%s bag=%s key=%s", i, F.cb2(), turnCounter(),
        tostring(actionReady()), tostring(moveMenu()), tostring(bag), tostring(pending)))
    end
    if i % 10 == 0 then
      local key
      if bag then
        if i >= bagNext then
          -- The Bag opens on the pocket it was last left on: go to the Balls first.
          if #bagKeys == 2 and F.r8(S.gBagPosition + 5) ~= POCKET_BALLS then key = "Right"
          else key = table.remove(bagKeys, 1) or "B" end
          bagNext = i + 40
        end
      elseif not battle then
        key = "A"
      elseif actionReady() then
        if not wasAction and not r.written and not r.thrown then
          -- A new prompt: the game's counter must equal the turns played so far.
          if turnCounter() ~= r.prompts then r.counted = false; r.miscount = turnCounter() .. " at prompt " .. r.prompts end
          r.prompts = r.prompts + 1
        end
        if writeCounter and not r.thrown and turnCounter() >= 1 and not r.written then
          r.written = true
          F.w8(TURN_COUNTER, writeCounter)
        end
        if r.thrown then
          key = actionKey(3)                                   -- it broke free: leave
        elseif turnCounter() >= turns then
          if not r.atThrow then
            r.atThrow = turnCounter()
            r.foeHp, r.foeMax = foeHp()
            F.shot(tag .. "_before_throw")
          end
          key = actionKey(1)
        else
          key = actionKey(0)
        end
      elseif moveMenu() then
        key = "A"                                              -- Celebrate is the only move
      else
        key = "B"
      end
      if bag and key == "A" and #bagKeys == 0 then r.thrown = true end
      wasAction = battle and actionReady()
      pending = key
    end
    if pending and i % 10 < 2 then joypad.set({ [pending] = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return r
end

local function case(turns, writeCounter)
  if ONLY and ONLY ~= turns then return end
  local tag = "turn" .. turns
  F.L("== " .. tag .. (writeCounter and " (counter written after one real turn)" or ""))
  clearParty()
  giveMon(SP.SNORLAX, 100, { MV.CELEBRATE })
  clearBalls()
  addItem(ITEM_TIMER_BALL, 1)
  F.check(tag .. ": one Timer Ball in the Bag", ballCount() == 1, "balls=" .. ballCount())
  runScript({ 0xB6, SP.CATERPIE & 255, SP.CATERPIE >> 8, 14, 0, 0, 0, 0, 0, 0, 0, 0xB7, 0x02 })
  local r = play(tag, writeCounter and 255 or turns, writeCounter)
  F.L(string.format("  thrown at turn=%s foe hp=%s/%s outcome=%s field=%s crash=%s frozen=%s", tostring(r.atThrow),
    tostring(r.foeHp), tostring(r.foeMax), tostring(r.outcome), tostring(r.field), tostring(r.crash), tostring(r.frozen)))
  F.check(tag .. ": no crash or freeze, control returns", not r.crash and not r.frozen and r.field)
  F.check(tag .. ": the counter rose by one each turn played", r.counted and r.prompts >= 2, tostring(r.miscount))
  F.check(tag .. ": the Ball was thrown with the counter at " .. turns, r.thrown and r.atThrow == turns,
    "counter=" .. tostring(r.atThrow))
  F.check(tag .. ": the Caterpie was at full HP", r.foeHp ~= nil and r.foeHp == r.foeMax,
    string.format("%s/%s", tostring(r.foeHp), tostring(r.foeMax)))
  F.check(tag .. ": the Timer Ball was spent", ballCount() == 0, "balls=" .. ballCount())
  F.check(tag .. ": a 4x Timer Ball catches it for certain", r.outcome == OUT_CAUGHT, "outcome=" .. tostring(r.outcome))
  F.idle(30)
end

F.run(function()
  if not F.boot(100) then F.check("boot to overworld", false); F.finish(); return end
  local fb = F.sb1() + S.SaveBlock1.flags + 0x948 // 8
  F.w8(fb, F.r8(fb) | 3)                                    -- Pokemon and Pokedex menus
  local o = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(o, (F.r16(o) & ~7) | 2 | SCENE_OFF_BIT)             -- fast text, battle scene off: 50 turns each
  local rates = F.sb2() + S.SaveBlock2.ratesU16
  F.w16(rates, F.r16(rates) | (1 << 5))                     -- no nickname prompt

  case(10)       -- the cap is first reached here (1 + 0.3 * 10 = 4)
  case(49)       -- the last count before the 16-bit wrap
  case(50)       -- 65546 wrapped to 10/4096
  case(51)       -- wrapped to 0.3x
  case(52)       -- wrapped to 0.6x
  case(255, 255) -- the counter's ceiling
  F.finish()
end)
