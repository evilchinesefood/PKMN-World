-- Stress pass 14: the four moves that pay HP to help somebody else, played from both sides.
--
--   * Healing Wish and Lunar Dance: the user empties its own bar in one step and faints, and the
--     replacement that comes in must be handed back full HP, a cleared status, the right box, and
--     for Lunar Dance its PP. The replacement is damaged, poisoned and down a PP by real play
--     before the sacrifice, so a wish that does nothing cannot pass.
--   * The same two moves with nobody to heal: the user's last Pokemon, a bench that has already
--     fainted, and a wild foe with no party behind it. The move must fail and the user must live.
--   * Curse used by a Ghost type and Pain Split, landing on exactly 1 HP and on exactly 0 HP.
--   * Every turn is read frame by frame: the user's bar, the player's HP numbers and the opposing
--     HP percentage, which pass 13 left stale after Memento, Explosion and Final Gambit
--     (Refs #1055, Refs #1060). No frame may show the old HP once the HP is gone.
--
-- BattleHpSyncStress (part 6 of BattleUiStress) already plays the player's Healing Wish and Lunar
-- Dance, and Pain Split and Curse from both sides, as single wild turns. Nothing it does looks at
-- the replacement, at a missing replacement, at the foe's side of a wish, at a trainer double, or
-- at the HP values where these moves land on 1 or 0.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/BattleHealSacrificeStress.lua <rom.gba>
-- Knobs: PW_HSS_SEED=<n> seed, PW_HSS_ONLY=<scenario> filter (wishplayer, wishfoe, nowish,
-- hpedge, dblwish, dbledge).
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BattleHealSacrificeStress")

local seed = tonumber(os.getenv("PW_HSS_SEED") or "1")
local only = os.getenv("PW_HSS_ONLY")
local rng = seed
local function rand(n) rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF; return (rng >> 16) % n end

local BP = S.BattlePokemon
local ITEM_OFF = 48
local FLAG_QOL_FOE_HP_PERCENT = 0x2F

-- Ids from include/constants (moves.h, species.h).
local MV = { SPLASH = 150, TACKLE = 33, SWIFT = 129, PROTECT = 182, TOXIC = 92, CURSE = 174,
  SUBSTITUTE = 164, PAIN_SPLIT = 220, HEALING_WISH = 361, LUNAR_DANCE = 461, RECOVER = 105 }
local SPC = { BLISSEY = 242, CHANSEY = 113, SNORLAX = 143, GENGAR = 94, MEW = 151 }
-- GRUNT_AQUA_HIDEOUT_2 (include/constants/opponents.h): a Zubat and a Carvanha, both level 31,
-- no held items and no bag, so the bench Pokemon this suite damages stays damaged.
local TRAINER_TWO_MONS = 3

-- ---------------------------------------------------------------- reading
local function decode(addr, max)
  local t = {}
  for i = 0, (max or 300) - 1 do
    local b = F.r8(addr + i)
    if b == 255 then break end
    if b >= 161 and b <= 170 then t[#t + 1] = string.char(48 + b - 161)
    elseif b >= 187 and b <= 212 then t[#t + 1] = string.char(65 + b - 187)
    elseif b >= 213 and b <= 238 then t[#t + 1] = string.char(97 + b - 213)
    elseif b == 0xAB then t[#t + 1] = "!" elseif b == 0xAC then t[#t + 1] = "?"
    elseif b == 0xAD then t[#t + 1] = "." elseif b == 0xB4 then t[#t + 1] = "'"
    elseif b == 0x5B then t[#t + 1] = "%"
    elseif b == 0 or b == 254 or b == 250 or b == 251 then t[#t + 1] = " " end
  end
  return table.concat(t)
end
local function battleText() return decode(S.gDisplayedStringBattle, 400) end
local function mon(b) return S.gBattleMons + b * BP.size end
local function hp(b) return F.r16(mon(b) + BP.hp) end
local function maxHp(b) return F.r16(mon(b) + BP.maxHP) end
local function status1(b) return F.r32(mon(b) + BP.status1) end
local function pp(b, s) return F.r8(mon(b) + BP.pp + s) end
local function ppAll(b) return { pp(b, 0), pp(b, 1), pp(b, 2), pp(b, 3) } end
local function ppStr(t) return table.concat(t, "/") end
local function battlers() return F.r8(S.gBattlersCount) end

local function actionReady(b)
  local fn = F.r32(S.gBattlerControllerFuncs + 4 * (b or 0)) & ~1
  for _, p in ipairs(S.ActionInputFunctions) do if fn == p then return true end end
  return false
end
local function anyActionReady()
  for b = 0, 3 do if actionReady(b) then return b end end
  return nil
end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function inInfo() return F.cb2() == (S.BattleInfoMainCB & ~1) end
local function infoInput() return inInfo() and F.taskLive(S.Task_BattleMenuStatus_HandleInput) end
local function fading() return (F.r32(S.gPaletteFade + S.PaletteFade.activeWord) & 0x80000000) ~= 0 end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= 0
end
local function waitControl(maxFrames)
  local calm = 0
  for i = 1, maxFrames or 6000 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 30 then return true end
    if F.reportCrash("waitControl") then return false end
    if calm == 0 and i % 14 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return false
end

-- ---------------------------------------------------------------- the health box, as drawn
-- Lifted from BattleHpSyncStress: the bar's own sprite tiles, the player's HP numbers across the
-- box's two halves, and the tiles the opposing percentage is printed into.
local SPRITE_DATA = 0x2E
local function sprData(id, n) return F.r16(S.gSprites + id * S.Sprite.stride + SPRITE_DATA + 2 * n) end
local function sprTile(id) return F.r16(S.gSprites + id * S.Sprite.stride + 4) & 0x3FF end
local function tileSum(tn, first, count)
  local sum = 0
  for t = first, first + count - 1 do
    for w = 0, 7 do sum = (sum * 31 + F.r32(0x06010000 + (tn + t) * 32 + w * 4)) & 0x7FFFFFFF end
  end
  return sum
end
local function hbox(b) return F.r8(S.gHealthboxSpriteIds + b) end
local function boxUp(b)
  local f = F.r8(S.gSprites + hbox(b) * S.Sprite.stride + S.Sprite.inUse)
  return f & 1 ~= 0 and f & 4 == 0
end
local function barSum(b) return tileSum(sprTile(sprData(hbox(b), 5)), 2, 6) end
local function numSum(b)
  local hb = hbox(b)
  return (tileSum(sprTile(hb), 0, 32) * 7 + tileSum(sprTile(F.r16(S.gSprites + hb * S.Sprite.stride + 6)), 0, 32)) & 0x7FFFFFFF
end
local function pctSum(b)
  local hb = hbox(b)
  local s2 = F.r16(S.gSprites + hb * S.Sprite.stride + 6)
  local tn = sprTile(s2)
  local sum = 0
  for _, t in ipairs({ 5, 6, 7, 13, 14, 15 }) do
    for w = 0, 7 do sum = (sum * 31 + F.r32(0x06010000 + (tn + t) * 32 + w * 4)) & 0x7FFFFFFF end
  end
  return sum
end
-- In a double neither the player's HP numbers nor the opposing percentage is drawn until the HP
-- display toggle is on (src/bw_battle_ui.c), and the tiles they would occupy hold the box's own
-- graphics meanwhile, which do not move with the HP. Reading them then would be reading nothing,
-- so the scenes record whether they turned the toggle on and an undrawn channel reads as absent.
local hpTextOn = false
local function hudLive(b) return battlers() <= 2 or hpTextOn end
-- What the box says about this battler's HP: the player's numbers, the foe's percentage. Zero
-- means the channel is not on the screen at all.
local function hudSum(b)
  if not hudLive(b) then return 0 end
  if b % 2 == 1 then return pctSum(b) end
  return numSum(b)
end
local function boxStr(b)
  return string.format("hp=%d/%d bar=%08X hud=%08X", hp(b), maxHp(b), barSum(b), hudSum(b))
end

-- ---------------------------------------------------------------- scene setup
local function runFieldScript(bytes)
  local addr = S.gStringVar4 + 960
  for i, b in ipairs(bytes) do F.w8(addr + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, addr)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function le16(v) return v & 255, (v >> 8) & 255 end
local function createMon(species, level, moves, heldItem)
  local fn = S.ScrCmd_createmon | 1
  local b = { 0x23, fn & 255, (fn >> 8) & 255, (fn >> 16) & 255, fn >> 24, 0, 6 }
  local s1, s2 = le16(species); b[#b + 1] = s1; b[#b + 1] = s2
  b[#b + 1] = level; b[#b + 1] = 0
  local flags = 0x001E0000
  if heldItem and heldItem ~= 0 then flags = flags | 1 end
  for i = 0, 3 do b[#b + 1] = (flags >> (8 * i)) & 255 end
  if heldItem and heldItem ~= 0 then local i1, i2 = le16(heldItem); b[#b + 1] = i1; b[#b + 1] = i2 end
  for i = 1, 4 do local m1, m2 = le16(moves[i]); b[#b + 1] = m1; b[#b + 1] = m2 end
  b[#b + 1] = 0x02
  runFieldScript(b); F.idle(45)
end
local function clearParty()
  for off = 0, 6 * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function flag(n, on)
  local a = F.sb1() + S.SaveBlock1.flags + n // 8
  if on then F.w8(a, F.r8(a) | (1 << (n % 8))) else F.w8(a, F.r8(a) & ~(1 << (n % 8))) end
end
local function setOptions(textSpeed, style)
  local o = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(o, (F.r16(o) & ~(0x207)) | ((style or 1) << 9) | (textSpeed or 3))
end

-- gParties is one flat array of MAX_BATTLE_TRAINERS parties of PARTY_SIZE. A side with two
-- trainers gives each battler its own party (GetBattlerTrainer, src/battle_controllers.c).
local BATTLE_TYPE_TRAINER, TWO_OPPONENTS = 0x8, 0x8000
local function trainerOf(b)
  if b % 2 == 1 and (F.battleFlags() & TWO_OPPONENTS) ~= 0 then return b end
  return b % 2
end
local function partySlot(trainer, slot) return S.gParties + (trainer * 6 + slot) * S.Pokemon.size end
local function monSlot(b) return partySlot(trainerOf(b), F.r16(S.gBattlerPartyIndexes + 2 * b)) end
-- Sets a battler's HP in the battle and in its party slot, so a switch or a redraw agrees.
local function setHp(b, value)
  F.w16(mon(b) + BP.hp, value)
  F.w16(monSlot(b) + S.Pokemon.hp, value)
end
local function setItem(b, id) F.w16(mon(b) + ITEM_OFF, id) end

-- A scenario that starts while the last battle is still up would rebuild the party underneath it
-- and poison every reading after, so refuse to pretend a battle started.
local function waitStart(want, tag)
  if inBattle() then F.L("  " .. tag .. ": the previous battle is still up"); return false end
  hpTextOn = false
  for i = 1, 4000 do
    if inBattle() and battlers() >= want and anyActionReady() then F.idle(30); return true end
    if F.reportCrash(tag) then return false end
    if i % 20 == 0 then F.press("A", 2) end
    F.idle(1)
  end
  F.shot(tag .. "_failed")
  return false
end
local function startWild(species, level, species2, level2)
  if inBattle() then F.L("  the previous battle is still up, no wild battle started"); return false end
  local s1, s2 = le16(species)
  if species2 then
    local t1, t2 = le16(species2)
    runFieldScript({ 0xB6, s1, s2, level, 0, 0, t1, t2, level2 or level, 0, 0, 0xB7, 0x02 })
  else
    runFieldScript({ 0xB6, s1, s2, level, 0, 0, 0, 0, 0, 0, 0, 0xB7, 0x02 })
  end
  return waitStart(species2 and 4 or 2, "start_wild")
end
-- Debug menu, Trainers: 0 choose from map, 1 Trainer 1, 2 Trainer 2, 3 Partner, 4 Double Battle,
-- 5 Try Battle, 6 Recharge VS Seeker. Each fresh open starts at Trainer 1 = 0, no Trainer 2,
-- singles, and the id spinner's step is 1.
local ROW_TRAINERS = 6
local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end
local function startTrainer(id1, id2)
  if inBattle() then F.L("  the previous battle is still up, no trainer battle started"); return false end
  F.dbg(); F.idle(80)
  tapDown(ROW_TRAINERS); F.press("A", 3); F.idle(80)
  tapDown(1); F.press("A", 3); F.idle(50)
  for _ = 1, id1 do F.press("Up", 3); F.idle(16) end
  F.press("A", 3); F.idle(80)
  if id2 then
    tapDown(2); F.press("A", 3); F.idle(50)
    for _ = 1, id2 do F.press("Up", 3); F.idle(16) end
    F.press("A", 3); F.idle(80)
    tapDown(4); F.press("A", 3); F.idle(30)
    F.press("Down", 3); F.idle(16)
  else
    tapDown(5)
  end
  F.press("A", 3)
  if not waitStart(id2 and 4 or 2, "start_trainer") then return false end
  return (F.battleFlags() & BATTLE_TYPE_TRAINER) ~= 0
end

-- The foes only ever use one move, and keep the PP for it.
local function pacifyFoes(moveId)
  for b = 1, battlers() - 1, 2 do
    for s = 0, 3 do F.w16(mon(b) + BP.moves + 2 * s, moveId or MV.SPLASH); F.w8(mon(b) + BP.pp + s, 30) end
  end
end
local function setMove(b, moveId)
  F.w16(mon(b) + BP.moves, moveId); F.w8(mon(b) + BP.pp, 30)
end
-- Every slot, so a foe the AI chooses for has only the one move to choose.
local function setAllMoves(b, moveId)
  for s = 0, 3 do F.w16(mon(b) + BP.moves + 2 * s, moveId); F.w8(mon(b) + BP.pp + s, 30) end
end

local textLog, partyKey
local function turnText() return table.concat(textLog or {}, " | ") end
-- Fight, first move, and A again for a target prompt.
local function pickFirstMove(b)
  F.press("Up", 2); F.idle(8); F.press("Left", 2); F.idle(8); F.press("A", 2)
  for _ = 1, 200 do
    if (F.r32(S.gBattlerControllerFuncs + 4 * b) & ~1) == (S.HandleInputChooseMove & ~1) then break end
    F.idle(1)
  end
  F.idle(10); F.press("Up", 2); F.idle(8); F.press("Left", 2); F.idle(8); F.press("A", 2); F.idle(20)
  local fn = F.r32(S.gBattlerControllerFuncs + 4 * b) & ~1
  if fn == (S.HandleInputChooseTarget & ~1) or fn == ((S.HandleInputShowTargets or 0) & ~1)
    or fn == ((S.HandleInputShowEntireFieldTargets or 0) & ~1) then
    F.press("A", 2); F.idle(20)
  end
end
-- Runs the turn out after every battler has chosen. watch(frame) runs each frame; a forced switch
-- sends out the first live bench Pokemon.
local function settleTurn(watch, maxFrames)
  textLog = {}
  for i = 1, maxFrames or 4000 do
    local t = battleText()
    if t ~= (textLog.last or "") then textLog.last = t; textLog[#textLog + 1] = t end
    if watch then watch(i) end
    if F.reportCrash("turn") then return false end
    local cb = F.cb2()
    if cb == (S.CB2_Overworld & ~1) then return false end
    if cb == (S.CB2_UpdatePartyMenu & ~1) then
      if not partyKey then partyKey = F.forcedSwitchKeys(); F.idle(40) end
      if not fading() then F.press(partyKey(), 2) end
      F.idle(24)
    else
      partyKey = nil
      if inBattle() and anyActionReady() and i > 30 and not fading() then F.idle(10); return true end
      -- A wild faint asks "Use next POKeMON?" first, and B there is NO, which runs from the
      -- battle. Every other message is paged with B so nothing else can be answered by accident.
      if t:find("Use next", 1, true) then
        if i % 10 == 0 then F.press("A", 2) else F.idle(1) end
      elseif i % 16 == 0 then F.press("B", 2) else F.idle(1) end
    end
  end
  return false
end
local function playTurn(watch, maxFrames)
  for _ = 1, 2 do
    local b = anyActionReady()
    if not b then break end
    pickFirstMove(b)
    for _ = 1, 60 do if anyActionReady() or not actionReady(b) then break end F.idle(1) end
    if not anyActionReady() then break end
  end
  return settleTurn(watch, maxFrames)
end
-- A real voluntary switch: the command menu's POKeMON row, then the party screen.
local function switchOut(tag)
  local b = anyActionReady()
  if not b then return false end
  F.press("Up", 2); F.idle(8); F.press("Left", 2); F.idle(8)
  F.press("Down", 2); F.idle(10); F.press("A", 2)
  local opened = false
  for _ = 1, 400 do
    if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then opened = true; break end
    F.idle(1)
  end
  if not opened then F.L("  " .. tag .. ": the party screen never opened"); return false end
  F.idle(40)
  local key = F.forcedSwitchKeys()
  for _ = 1, 150 do
    if F.cb2() ~= (S.CB2_UpdatePartyMenu & ~1) then break end
    if not fading() then F.press(key(), 2) end
    F.idle(20)
  end
  return settleTurn()
end
-- Ends the battle. A wild one is run from through the RUN command, because Swift is Normal and
-- this suite's wild Pokemon are Ghosts. A trainer's foes are held on 1 HP and swept with Swift.
local function runFromWild()
  for _ = 1, 6 do
    if not inBattle() then break end
    if anyActionReady() then
      -- The command menu is FIGHT, BAG, POKeMON, RUN; Right then Down lands on RUN.
      F.press("Up", 2); F.idle(8); F.press("Left", 2); F.idle(8)
      F.press("Right", 2); F.idle(8); F.press("Down", 2); F.idle(10); F.press("A", 2)
      -- The menu stays live for a few frames after the A, so wait for the choice to be taken
      -- before the next attempt, then let the turn play out.
      for _ = 1, 150 do if not actionReady(0) then break end F.idle(1) end
      settleTurn()
    else
      F.press("B", 2); F.idle(10)
    end
  end
end
local function endBattle()
  if not inBattle() then return F.ow() or waitControl(4000) end
  if (F.battleFlags() & BATTLE_TYPE_TRAINER) == 0 then
    runFromWild()
  else
    for _ = 1, 12 do
      if not inBattle() then break end
      if anyActionReady() then
        for b = 1, battlers() - 1, 2 do if hp(b) > 1 then setHp(b, 1) end end
        pacifyFoes(MV.SPLASH)
        for b = 0, battlers() - 1, 2 do if hp(b) > 0 then setMove(b, MV.SWIFT) end end
        playTurn()
      else F.press("B", 2); F.idle(10) end
    end
  end
  for _ = 1, 2000 do
    if F.ow() then break end
    F.press("B", 2); F.idle(8)
  end
  F.idle(60)
  if not F.ow() then
    F.shot("run_away_stuck")
    F.L(string.format("  stuck: cb2=%08X text=%s", F.cb2(), battleText():sub(1, 80)))
  end
  return F.ow()
end

-- ---------------------------------------------------------------- Battle Status
-- Opening and closing it rebuilds both boxes from the real HP, so what showed before the trip and
-- after it must agree.
local function openInfo(tag)
  if not anyActionReady() then return false end
  F.press("L", 2)
  for _ = 1, 300 do
    if infoInput() and not fading() then F.idle(4); return true end
    if F.reportCrash("open " .. tag) then return false end
    F.idle(1)
  end
  return false
end
local function closeInfo(tag)
  for _ = 1, 6 do
    if not inInfo() then break end
    if infoInput() and not fading() then F.press("B", 2) end
    F.idle(20)
  end
  for _ = 1, 400 do
    if inBattle() and anyActionReady() and not fading() then F.idle(20); return true end
    if F.reportCrash("close " .. tag) then return false end
    F.idle(1)
  end
  return false
end
-- ---------------------------------------------------------------- the doubles HP display toggle
-- In a double the BW healthbox draws neither the player's HP numbers nor the opposing percentage
-- until the player turns them on with Start at the command menu (BattleUI_UpdateHpBarText and
-- BattleUI_UpdateHealthboxHPText, src/bw_battle_ui.c, both return early while hpNumbersNoBars is
-- clear). Without this press every doubles reading of the numbers would be the same blank box, so
-- a stale number could not be told from a correct one. The press is the real UI control.
local function showHpText(tag)
  if not anyActionReady() then F.check(tag .. ": Start reaches the command menu", false); return false end
  local before = { numSum(0), numSum(2), pctSum(1), pctSum(3) }
  F.press("Start", 2); F.idle(90)
  hpTextOn = true
  local after = { numSum(0), numSum(2), pctSum(1), pctSum(3) }
  local changed = false
  for i = 1, 4 do if before[i] ~= after[i] then changed = true end end
  F.check(tag .. ": Start draws the HP numbers and the opposing percentage", changed,
    string.format("player %08X->%08X %08X->%08X, foes %08X->%08X %08X->%08X",
      before[1], after[1], before[2], after[2], before[3], after[3], before[4], after[4]))
  return changed
end

-- The box as drawn, against the box redrawn from the real HP.
local function boxMatchesHp(tag, b)
  local bar, hud = barSum(b), hudSum(b)
  if not (openInfo(tag) and closeInfo(tag)) then
    F.check(tag .. ": Battle Status round trip", false)
    return
  end
  F.check(tag .. ": battler " .. b .. "'s bar matches its HP", bar == barSum(b),
    string.format("%08X vs %08X", bar, barSum(b)))
  if hudLive(b) then
    F.check(tag .. ": battler " .. b .. "'s " .. (b % 2 == 1 and "percentage" or "HP numbers") .. " match its HP",
      hud == hudSum(b), string.format("%08X vs %08X", hud, hudSum(b)))
  end
end

-- Watches one battler's box for every frame of a turn. A faint blanks the box's tiles before it
-- hides it, and in a double the HP display toggle blanks whichever of the bar and the numbers it
-- is not showing, so a blank channel is not a reading. A frame counts while at least one of the
-- two is drawn, and each channel is judged only on the frames it was actually drawn in.
local function boxWatcher(b, full)
  local w = { zeroFrames = 0, barFrames = 0, hudFrames = 0, fullBar = 0, fullHud = 0, seen = false }
  w.watch = function()
    if not (inBattle() and boxUp(b)) then return end
    local bar, hud = barSum(b), hudSum(b)
    if bar == 0 and hud == 0 then return end
    w.seen, w.hp, w.bar, w.hud = true, hp(b), bar, hud
    if hp(b) ~= 0 then return end
    w.zeroFrames = w.zeroFrames + 1
    if bar ~= 0 then
      w.barFrames = w.barFrames + 1
      if full and bar == full.bar then w.fullBar = w.fullBar + 1 end
    end
    if hud ~= 0 then
      w.hudFrames = w.hudFrames + 1
      if full and hud == full.hud then w.fullHud = w.fullHud + 1 end
    end
  end
  return w
end
local function logWatcher(tag, b, w)
  F.L(string.format("  %s: battler %d last seen hp=%s bar=%s hud=%s, frames at 0 HP %d (bar drawn %d, full %d; hud drawn %d, full %d)",
    tag, b, tostring(w.hp), w.bar and string.format("%08X", w.bar) or "-",
    w.hud and string.format("%08X", w.hud) or "-", w.zeroFrames, w.barFrames, w.fullBar, w.hudFrames, w.fullHud))
  F.L("  " .. tag .. " text: " .. turnText():sub(1, 260))
end
local function checkDrained(tag, b, w)
  -- The watcher keeps reading after the replacement arrives, so the last reading is that
  -- Pokemon's. What matters is that the box was seen empty while the user was down.
  F.check(tag .. ": the user's box showed 0 HP before the faint", w.seen and w.zeroFrames > 0,
    string.format("seen=%s last=%s zero=%d", tostring(w.seen), tostring(w.hp), w.zeroFrames))
  F.check(tag .. ": the box was read while the user was down", w.barFrames + w.hudFrames > 0,
    string.format("bar %d, hud %d", w.barFrames, w.hudFrames))
  if w.barFrames > 0 then
    F.check(tag .. ": no frame shows the full bar at 0 HP", w.fullBar == 0,
      string.format("%d of %d drawn frames", w.fullBar, w.barFrames))
  end
  if w.hudFrames > 0 then
    F.check(tag .. ": no frame shows the full-HP " .. (b % 2 == 1 and "percentage" or "numbers") .. " at 0 HP",
      w.fullHud == 0, string.format("%d of %d drawn frames", w.fullHud, w.hudFrames))
  end
end

-- ---------------------------------------------------------------- the wish, player's side
-- The replacement is damaged, badly poisoned and one PP down by real play, then the Pokemon beside
-- it throws itself away. Healing Wish owes the replacement its HP and its status; Lunar Dance owes
-- it the PP as well and must not be the only one that pays it.
local WISHES = {
  { name = "healing_wish", move = MV.HEALING_WISH, pp = false, line = "healing wish came true" },
  { name = "lunar_dance", move = MV.LUNAR_DANCE, pp = true, line = "mystical moonlight" },
}
local function poisonLead(tag)
  -- A wild Gengar is Poison type, so its Toxic cannot miss (B_TOXIC_NEVER_MISS).
  pacifyFoes(MV.TOXIC)
  for i = 1, 3 do
    if status1(0) ~= 0 then break end
    if not playTurn() then break end
    F.L(string.format("  %s: poison attempt %d, status=%08X hp=%d/%d", tag, i, status1(0), hp(0), maxHp(0)))
  end
  return status1(0) ~= 0
end
local function sceneWish()
  flag(FLAG_QOL_FOE_HP_PERCENT, true)
  for _, c in ipairs(WISHES) do
    local tag = "wish " .. c.name
    clearParty()
    createMon(SPC.CHANSEY, 100, { MV.TACKLE, MV.SPLASH, MV.SWIFT, MV.PROTECT }, 0)
    createMon(SPC.BLISSEY, 100, { c.move, MV.SPLASH, MV.TACKLE, MV.SWIFT }, 0)
    if F.check(tag .. ": the wild battle starts", startWild(SPC.GENGAR, 50)) then
      setItem(1, 0)
      local full = { bar = barSum(0), hud = hudSum(0), pp = ppAll(0), hp = hp(0), max = maxHp(0) }
      F.L(string.format("  %s: the replacement starts on %s pp=%s", tag, boxStr(0), ppStr(full.pp)))
      -- Real play puts the replacement in the state the wish has to undo.
      F.check(tag .. ": the foe's Toxic poisons the lead", poisonLead(tag), string.format("%08X", status1(0)))
      F.check(tag .. ": the lead spent a PP on its own move", pp(0, 0) < full.pp[1],
        pp(0, 0) .. " of " .. full.pp[1])
      local hurt, status, ppLeft = hp(0), status1(0), pp(0, 0)
      pacifyFoes(MV.SPLASH)
      F.check(tag .. ": the lead switches out for the user", switchOut(tag))
      F.check(tag .. ": the replacement is below full HP before the wish", hurt < full.max,
        hurt .. "/" .. full.max)
      if F.check(tag .. ": the user is out and the replacement is hurt and poisoned",
        hp(0) == maxHp(0) and F.r16(S.gBattlerPartyIndexes) == 1, string.format("slot=%d %s", F.r16(S.gBattlerPartyIndexes), boxStr(0))) then
        -- The sacrifice itself, read frame by frame on both sides.
        local w = boxWatcher(0, { bar = barSum(0), hud = hudSum(0) })
        local foe = boxWatcher(1, { bar = barSum(1), hud = hudSum(1) })
        local wish = function(i) w.watch(i); foe.watch(i) end
        setMove(0, c.move)
        local ok = playTurn(wish, 8000)
        logWatcher(tag, 0, w)
        F.check(tag .. ": the turn finished with control back on the player", ok, "cb2=" .. string.format("%08X", F.cb2()))
        checkDrained(tag, 0, w)
        F.check(tag .. ": the foe's percentage was never left at the user's HP", foe.fullHud == 0 or hp(1) == maxHp(1))
        F.shot(tag:gsub(" ", "_") .. "_after")
        -- The replacement is back on the field, and the wish owed it everything.
        if F.check(tag .. ": the battle is still going with the replacement out",
          inBattle() and F.r16(S.gBattlerPartyIndexes) == 0,
          string.format("cb2=%08X slot=%d", F.cb2(), F.r16(S.gBattlerPartyIndexes))) then
          F.L(string.format("  %s: the replacement is now %s pp=%s (was hp=%d status=%08X pp0=%d)", tag,
            boxStr(0), ppStr(ppAll(0)), hurt, status, ppLeft))
          F.check(tag .. ": the wish line was printed", turnText():lower():find(c.line, 1, true) ~= nil,
            turnText():sub(1, 200))
          F.check(tag .. ": the replacement is back on full HP", hp(0) == maxHp(0), hp(0) .. "/" .. maxHp(0))
          F.check(tag .. ": the replacement's status is cleared", status1(0) == 0, string.format("%08X", status1(0)))
          F.check(tag .. ": the replacement's box shows full HP",
            barSum(0) == full.bar and numSum(0) == full.hud,
            string.format("bar %08X vs %08X, numbers %08X vs %08X", barSum(0), full.bar, numSum(0), full.hud))
          if c.pp then
            F.check(tag .. ": Lunar Dance gave the PP back", ppStr(ppAll(0)) == ppStr(full.pp),
              ppStr(ppAll(0)) .. " vs " .. ppStr(full.pp))
          else
            F.check(tag .. ": Healing Wish left the PP alone", pp(0, 0) == ppLeft, pp(0, 0) .. " vs " .. ppLeft)
          end
          boxMatchesHp(tag, 0)
        end
      end
      F.check(tag .. ": the field comes back", endBattle())
      F.check(tag .. ": control returns", waitControl(8000) and not F.reportCrash(tag))
    end
  end
  flag(FLAG_QOL_FOE_HP_PERCENT, false)
end

-- ---------------------------------------------------------------- the wish, the foe's side
-- A trainer with a bench, whose bench Pokemon is hurt and poisoned, so the wish has work to do and
-- the opposing box has to show it. Pass 13 taught the instant bar drop to redraw the foe's HP text
-- (Refs #1055); a wish is the other move that empties a bar in one step.
local function sceneWishFoe()
  flag(FLAG_QOL_FOE_HP_PERCENT, true)
  for _, c in ipairs(WISHES) do
    local tag = "wishfoe " .. c.name
    clearParty(); createMon(SPC.BLISSEY, 100, { MV.SPLASH, MV.SWIFT, MV.TACKLE, MV.PROTECT }, 0)
    if F.check(tag .. ": the trainer battle starts", startTrainer(TRAINER_TWO_MONS)) then
      local fullPct = pctSum(1)
      F.L(string.format("  %s: the foe starts on %s", tag, boxStr(1)))
      -- The bench Pokemon of the opposing trainer, hurt and poisoned in its party slot.
      local bench = partySlot(1, 1)
      local benchMax = F.r16(bench + S.Pokemon.maxHP)
      F.check(tag .. ": the trainer has a bench Pokemon", benchMax > 0 and F.r16(bench + S.Pokemon.hp) > 0,
        F.r16(bench + S.Pokemon.hp) .. "/" .. benchMax)
      F.w16(bench + S.Pokemon.hp, benchMax // 3)
      F.w32(bench + S.Pokemon.status, 8) -- STATUS1_POISON
      pacifyFoes(c.move)
      local w = boxWatcher(1, { bar = barSum(1), hud = pctSum(1) })
      setMove(0, MV.SPLASH)
      local ok = playTurn(w.watch, 9000)
      logWatcher(tag, 1, w)
      F.check(tag .. ": the turn finished", ok, "cb2=" .. string.format("%08X", F.cb2()))
      checkDrained(tag, 1, w)
      F.shot(tag:gsub(" ", "_") .. "_after")
      F.check(tag .. ": the trainer sent the bench Pokemon out", F.r16(S.gBattlerPartyIndexes + 2) == 1,
        "slot=" .. F.r16(S.gBattlerPartyIndexes + 2))
      F.L(string.format("  %s: the replacement is now %s", tag, boxStr(1)))
      F.check(tag .. ": the wish line was printed", turnText():lower():find(c.line, 1, true) ~= nil,
        turnText():sub(1, 200))
      F.check(tag .. ": the foe's replacement is on full HP", hp(1) == maxHp(1), hp(1) .. "/" .. maxHp(1))
      F.check(tag .. ": the foe's replacement has no status", status1(1) == 0, string.format("%08X", status1(1)))
      F.check(tag .. ": the foe's box reads a full percentage again", pctSum(1) == fullPct,
        string.format("%08X vs %08X", pctSum(1), fullPct))
      boxMatchesHp(tag, 1)
      F.check(tag .. ": the field comes back", endBattle())
      F.check(tag .. ": the battle was won", F.outcome() == 1, "outcome=" .. F.outcome())
      F.check(tag .. ": control returns", waitControl(8000) and not F.reportCrash(tag))
    end
  end
  flag(FLAG_QOL_FOE_HP_PERCENT, false)
end

-- ---------------------------------------------------------------- nobody to heal
-- The move must fail and leave its user standing. Three ways to have nobody: one Pokemon in the
-- party, a bench that has already fainted, and a wild foe with no party behind it.
local NOWISH = {
  { name = "last_healing_wish", move = MV.HEALING_WISH, bench = nil },
  { name = "last_lunar_dance", move = MV.LUNAR_DANCE, bench = nil },
  { name = "fainted_bench", move = MV.HEALING_WISH, bench = "fainted" },
  { name = "foe_has_no_party", move = MV.HEALING_WISH, side = 1 },
}
local function sceneNoWish()
  flag(FLAG_QOL_FOE_HP_PERCENT, true)
  for _, c in ipairs(NOWISH) do
    local tag = "nowish " .. c.name
    clearParty()
    -- createmon asserts on a repeated move, so the player's own slot 0 is never Splash here.
    createMon(SPC.BLISSEY, 100, { c.side == 1 and MV.RECOVER or c.move, MV.SPLASH, MV.TACKLE, MV.SWIFT }, 0)
    if c.bench == "fainted" then
      createMon(SPC.CHANSEY, 100, { MV.TACKLE, MV.SPLASH, MV.SWIFT, MV.PROTECT }, 0)
      F.w16(partySlot(0, 1) + S.Pokemon.hp, 0)
    end
    if F.check(tag .. ": the wild battle starts", startWild(SPC.SNORLAX, 30)) then
      setItem(1, 0)
      local b = c.side or 0
      pacifyFoes(c.side == 1 and c.move or MV.SPLASH)
      local before = { hp = hp(b), bar = barSum(b), hud = hudSum(b), count = F.r8(S.gPartiesCount) }
      local w = boxWatcher(b, { bar = before.bar, hud = before.hud })
      setMove(0, c.side == 1 and MV.SPLASH or c.move)
      local ok = playTurn(w.watch, 6000)
      logWatcher(tag, b, w)
      F.check(tag .. ": the turn finished with the menu back", ok, "cb2=" .. string.format("%08X", F.cb2()))
      F.shot(tag:gsub(" ", "_") .. "_after")
      F.check(tag .. ": the move failed", turnText():find("But it failed", 1, true) ~= nil, turnText():sub(1, 200))
      F.check(tag .. ": the user kept its HP", hp(b) == before.hp, hp(b) .. " vs " .. before.hp)
      F.check(tag .. ": no frame showed the user at 0 HP", w.zeroFrames == 0, w.zeroFrames .. " frames")
      F.check(tag .. ": the user's box did not change", barSum(b) == before.bar and hudSum(b) == before.hud,
        string.format("bar %08X vs %08X hud %08X vs %08X", barSum(b), before.bar, hudSum(b), before.hud))
      F.check(tag .. ": the party is untouched", F.r8(S.gPartiesCount) == before.count,
        F.r8(S.gPartiesCount) .. " vs " .. before.count)
      boxMatchesHp(tag, b)
      F.check(tag .. ": the field comes back", endBattle())
      F.check(tag .. ": control returns", waitControl(8000) and not F.reportCrash(tag))
    end
  end
  flag(FLAG_QOL_FOE_HP_PERCENT, false)
end

-- ---------------------------------------------------------------- 1 HP and 0 HP
-- Curse costs a Ghost half its maximum HP and Pain Split averages two Pokemon's HP, both through
-- the passive HP update. Set up so the arithmetic lands exactly on 1 and on 0.
-- hp and foeHp are the HP the user and its target start the turn on: a number, or "half" and
-- "half+1" of the user's own maximum, or "max".
local EDGES = {
  { name = "curse_player_to_one", move = MV.CURSE, side = 0, ghost = true, hp = "half+1" },
  { name = "curse_player_to_zero", move = MV.CURSE, side = 0, ghost = true, hp = "half" },
  { name = "curse_player_from_one", move = MV.CURSE, side = 0, ghost = true, hp = 1 },
  { name = "curse_foe_to_one", move = MV.CURSE, side = 1, ghost = true, hp = "half+1" },
  { name = "curse_foe_to_zero", move = MV.CURSE, side = 1, ghost = true, hp = "half" },
  { name = "split_player_down_to_one", move = MV.PAIN_SPLIT, side = 0, hp = 2, foeHp = 1 },
  { name = "split_no_change", move = MV.PAIN_SPLIT, side = 0, hp = 1, foeHp = 1 },
  { name = "split_player_up_from_one", move = MV.PAIN_SPLIT, side = 0, hp = 1, foeHp = "max" },
  { name = "split_foe_down_to_two", move = MV.PAIN_SPLIT, side = 1, hp = 3, foeHp = 1 },
}
local function wanted(spec, b)
  if spec == "half" then return maxHp(b) // 2 end
  if spec == "half+1" then return maxHp(b) // 2 + 1 end
  if spec == "max" then return maxHp(b) end
  return spec
end
local function sceneEdges()
  flag(FLAG_QOL_FOE_HP_PERCENT, true)
  for _, c in ipairs(EDGES) do
    local tag = "edge " .. c.name
    clearParty()
    createMon(c.ghost and SPC.GENGAR or SPC.BLISSEY, 100, { c.move, MV.SPLASH, MV.TACKLE, MV.SWIFT }, 0)
    createMon(SPC.CHANSEY, 100, { MV.TACKLE, MV.SPLASH, MV.SWIFT, MV.PROTECT }, 0)
    if F.check(tag .. ": the wild battle starts", startWild(c.ghost and SPC.GENGAR or SPC.SNORLAX, 50)) then
      setItem(1, 0)
      local user, target = c.side, c.side == 0 and 1 or 0
      setHp(user, wanted(c.hp, user))
      if c.foeHp then setHp(target, wanted(c.foeHp, target)) end
      -- The HUD has to be redrawn from the HP this suite just set before anything is compared.
      if not (openInfo(tag) and closeInfo(tag)) then F.check(tag .. ": the HUD redraw", false) end
      local hp0, foe0 = hp(user), hp(target)
      -- What the move owes each side: Curse takes half the user's maximum, Pain Split averages.
      local want, foeWant
      if c.move == MV.CURSE then
        want = (hp0 > maxHp(user) // 2) and (hp0 - maxHp(user) // 2) or 0
      else
        want = math.min((hp0 + foe0) // 2, maxHp(user))
        foeWant = math.min((hp0 + foe0) // 2, maxHp(target))
      end
      F.L(string.format("  %s: user %s, target %s, owed %d and %s", tag, boxStr(user), boxStr(target),
        want, tostring(foeWant)))
      pacifyFoes(c.side == 1 and c.move or MV.SPLASH)
      setMove(0, c.side == 1 and MV.SPLASH or c.move)
      local w = boxWatcher(user, { bar = barSum(user), hud = hudSum(user) })
      local t = boxWatcher(target, { bar = barSum(target), hud = hudSum(target) })
      local both = function(i) w.watch(i); t.watch(i) end
      local ok = playTurn(both, 8000)
      logWatcher(tag, user, w)
      F.shot(tag:gsub(" ", "_") .. "_after")
      if want == 0 then
        -- The user pays everything it has. The wild battle ends when it was the wild Pokemon.
        F.check(tag .. ": the user's box showed 0 HP before the faint", w.seen and w.zeroFrames > 0,
          string.format("seen=%s last=%s zero=%d", tostring(w.seen), tostring(w.hp), w.zeroFrames))
        F.check(tag .. ": no frame shows the full bar at 0 HP", w.fullBar == 0, w.fullBar .. " frames")
        F.check(tag .. ": no frame shows the full-HP reading at 0 HP", w.fullHud == 0, w.fullHud .. " frames")
      else
        F.check(tag .. ": the turn finished with the menu back", ok, "cb2=" .. string.format("%08X", F.cb2()))
        F.check(tag .. ": the user is on exactly " .. want .. " HP", hp(user) == want,
          hp(user) .. " of " .. maxHp(user) .. " (was " .. hp0 .. ")")
        F.check(tag .. ": the user did not faint", w.zeroFrames == 0, w.zeroFrames .. " frames at 0 HP")
        boxMatchesHp(tag, user)
      end
      if c.move == MV.CURSE then
        F.check(tag .. ": the curse was laid even though the user paid everything",
          turnText():find("put a curse on", 1, true) ~= nil, turnText():sub(1, 200))
      else
        F.check(tag .. ": the shared pain line was printed", turnText():find("shared their pain", 1, true) ~= nil,
          turnText():sub(1, 200))
        F.check(tag .. ": the other side is on exactly " .. foeWant .. " HP", hp(target) == foeWant,
          hp(target) .. " of " .. maxHp(target) .. " (was " .. foe0 .. ")")
        if hp(target) > 0 and inBattle() and anyActionReady() then boxMatchesHp(tag, target) end
      end
      F.check(tag .. ": the field comes back", endBattle())
      F.check(tag .. ": control returns", waitControl(8000) and not F.reportCrash(tag))
    end
  end
  flag(FLAG_QOL_FOE_HP_PERCENT, false)
end

-- ---------------------------------------------------------------- a seeded Pain Split sweep
-- Every round sets both Pokemon to a fresh HP and plays Pain Split from one side or the other.
-- The move has to land both of them on the exact average, stopping at the healed side's own
-- maximum, and both boxes have to agree with what a Battle Status round trip redraws.
local function sceneSplitMash()
  flag(FLAG_QOL_FOE_HP_PERCENT, true)
  local tag = "splitmash"
  clearParty()
  createMon(SPC.GENGAR, 100, { MV.PAIN_SPLIT, MV.SPLASH, MV.TACKLE, MV.PROTECT }, 0)
  if F.check(tag .. ": the wild battle starts", startWild(SPC.SNORLAX, 60)) then
    -- A wild Snorlax carries Leftovers, which would heal it a sixteenth after the split.
    setItem(1, 0)
    for round = 1, 8 do
      if not (inBattle() and anyActionReady()) then
        F.check(tag .. ": the battle lasted the sweep", false, "round " .. round)
        break
      end
      local mine, theirs = 1 + rand(maxHp(0)), 1 + rand(maxHp(1))
      local fromFoe = round % 2 == 0
      setHp(0, mine); setHp(1, theirs)
      if not (openInfo(tag) and closeInfo(tag)) then F.check(tag .. ": the HUD redraw", false); break end
      if fromFoe then
        pacifyFoes(MV.PAIN_SPLIT); setMove(0, MV.SPLASH)
      else
        pacifyFoes(MV.SPLASH); setMove(0, MV.PAIN_SPLIT)
      end
      local label = string.format("%s round %d (%s, %d and %d)", tag, round,
        fromFoe and "the foe's" or "the player's", mine, theirs)
      local ok = playTurn(nil, 9000)
      local avg = (mine + theirs) // 2
      F.check(label .. ": the turn finished", ok, "cb2=" .. string.format("%08X", F.cb2()))
      F.check(label .. ": both land on the average " .. avg,
        hp(0) == math.min(avg, maxHp(0)) and hp(1) == math.min(avg, maxHp(1)),
        string.format("%d/%d and %d/%d", hp(0), maxHp(0), hp(1), maxHp(1)))
      boxMatchesHp(label, 0)
      boxMatchesHp(label, 1)
    end
    F.check(tag .. ": the field comes back", endBattle())
    F.check(tag .. ": control returns", waitControl(8000) and not F.reportCrash(tag))
  end
  flag(FLAG_QOL_FOE_HP_PERCENT, false)
end

-- ---------------------------------------------------------------- a trainer double
-- Two trainers, two Pokemon out on each side. The wish must heal the Pokemon that replaces its
-- user and nothing else, and the partner's box must come through untouched.
-- The toggle swaps the player's bar for its HP numbers, so the two wishes are played in the two
-- display modes: Healing Wish on the bar, Lunar Dance on the numbers and the foe's percentage.
local function sceneDouble()
  flag(FLAG_QOL_FOE_HP_PERCENT, true)
  for index, c in ipairs(WISHES) do
    local tag = "double " .. c.name
    clearParty()
    createMon(SPC.BLISSEY, 100, { c.move, MV.SPLASH, MV.TACKLE, MV.SWIFT }, 0)
    createMon(SPC.CHANSEY, 100, { MV.SPLASH, MV.TACKLE, MV.SWIFT, MV.PROTECT }, 0)
    createMon(SPC.CHANSEY, 100, { MV.TACKLE, MV.SPLASH, MV.SWIFT, MV.PROTECT }, 0)
    createMon(SPC.BLISSEY, 100, { MV.SPLASH, MV.TACKLE, MV.SWIFT, MV.PROTECT }, 0)
    -- The bench Pokemon that will come in, hurt and poisoned in its party slot.
    local bench = partySlot(0, 2)
    local benchMax = F.r16(bench + S.Pokemon.maxHP)
    F.w16(bench + S.Pokemon.hp, benchMax // 4)
    F.w32(bench + S.Pokemon.status, 8) -- STATUS1_POISON
    if F.check(tag .. ": the trainer double starts", startTrainer(TRAINER_TWO_MONS, TRAINER_TWO_MONS)) then
      F.check(tag .. ": it is a double against two trainers",
        battlers() == 4 and (F.battleFlags() & 0x400000) == 0 and (F.battleFlags() & TWO_OPPONENTS) ~= 0,
        string.format("flags=%08X battlers=%d", F.battleFlags(), battlers()))
      pacifyFoes(MV.SPLASH)
      for b = 1, 3, 2 do setItem(b, 0) end
      if index == 2 then showHpText(tag) end
      F.shot(tag:gsub(" ", "_") .. "_start")
      local partner = { bar = barSum(2), hud = hudSum(2), hp = hp(2) }
      local w = boxWatcher(0, { bar = barSum(0), hud = hudSum(0) })
      local p = boxWatcher(2, { bar = partner.bar, hud = partner.hud })
      local both = function(i) w.watch(i); p.watch(i) end
      setMove(0, c.move); setMove(2, MV.SPLASH)
      local ok = playTurn(both, 12000)
      logWatcher(tag, 0, w)
      F.check(tag .. ": the turn finished", ok, "cb2=" .. string.format("%08X", F.cb2()))
      checkDrained(tag, 0, w)
      F.shot(tag:gsub(" ", "_") .. "_after")
      F.check(tag .. ": the bench Pokemon took the user's place", F.r16(S.gBattlerPartyIndexes) == 2,
        "slot=" .. F.r16(S.gBattlerPartyIndexes))
      F.L(string.format("  %s: position 0 is now %s, partner %s", tag, boxStr(0), boxStr(2)))
      F.check(tag .. ": the wish line was printed", turnText():lower():find(c.line, 1, true) ~= nil,
        turnText():sub(1, 200))
      F.check(tag .. ": the replacement is on full HP", hp(0) == maxHp(0), hp(0) .. "/" .. maxHp(0))
      F.check(tag .. ": the replacement's status is cleared", status1(0) == 0, string.format("%08X", status1(0)))
      F.check(tag .. ": the partner kept its HP", hp(2) == partner.hp, hp(2) .. " vs " .. partner.hp)
      F.check(tag .. ": the partner's box is untouched", barSum(2) == partner.bar and hudSum(2) == partner.hud,
        string.format("bar %08X vs %08X hud %08X vs %08X", barSum(2), partner.bar, hudSum(2), partner.hud))
      boxMatchesHp(tag, 0)
      boxMatchesHp(tag, 2)
      F.check(tag .. ": the field comes back", endBattle())
      F.check(tag .. ": control returns", waitControl(12000) and not F.reportCrash(tag))
    end
  end
  flag(FLAG_QOL_FOE_HP_PERCENT, false)
end

-- Curse and Pain Split in a double, from both sides, each landing on a boundary. A Curse leaves
-- its target losing a quarter of its maximum HP at the end of every later turn, which would move
-- a foe out from under a Pain Split played in the same battle, so the two moves get a battle each.
local function doubleTeam(lead0, lead2)
  clearParty()
  createMon(SPC.GENGAR, 100, lead0, 0)
  createMon(SPC.GENGAR, 100, lead2, 0)
  createMon(SPC.CHANSEY, 100, { MV.SPLASH, MV.TACKLE, MV.SWIFT, MV.PROTECT }, 0)
  createMon(SPC.BLISSEY, 100, { MV.SPLASH, MV.TACKLE, MV.SWIFT, MV.PROTECT }, 0)
end

-- Both Ghosts pay for a Curse, one left on exactly 1 HP and one on exactly 0 HP, so a box has to
-- be emptied and replaced while the box beside it keeps its own HP. A Pokemon already under a
-- curse cannot be cursed again and the failed move costs its user nothing, so the first target is
-- knocked out in between and the second Curse lands on the trainer's replacement. The HP display
-- toggle stays off here, so the bar is the drawn value.
local function doubleCurse()
  local tag = "dcurse"
  doubleTeam({ MV.CURSE, MV.SPLASH, MV.TACKLE, MV.PROTECT }, { MV.CURSE, MV.TACKLE, MV.SPLASH, MV.PROTECT })
  if not F.check(tag .. ": the trainer double starts", startTrainer(TRAINER_TWO_MONS, TRAINER_TWO_MONS)) then
    return
  end
  for b = 1, 3, 2 do setItem(b, 0) end
  pacifyFoes(MV.SPLASH)
  setHp(0, maxHp(0) // 2 + 1)
  if not (openInfo(tag) and closeInfo(tag)) then F.check(tag .. ": the HUD redraw", false) end
  setMove(0, MV.CURSE); setMove(2, MV.SPLASH)
  local w = boxWatcher(0, { bar = barSum(0), hud = hudSum(0) })
  local ok = playTurn(w.watch, 9000)
  logWatcher(tag .. " survivor", 0, w)
  F.shot(tag .. "_one_hp")
  F.check(tag .. ": the turn finished", ok, "cb2=" .. string.format("%08X", F.cb2()))
  F.check(tag .. ": the Ghost that paid half plus one is on exactly 1 HP", hp(0) == 1,
    hp(0) .. "/" .. maxHp(0))
  F.check(tag .. ": that Ghost's box was never empty", w.zeroFrames == 0, w.zeroFrames .. " frames")
  F.check(tag .. ": a curse was laid", turnText():find("put a curse on", 1, true) ~= nil,
    turnText():sub(1, 200))
  boxMatchesHp(tag .. " one hp", 0)

  -- The cursed foe is knocked out, so the trainer's second Pokemon comes in with no curse on it.
  if inBattle() and anyActionReady() then
    setHp(0, maxHp(0)); setHp(1, 1)
    setMove(0, MV.SPLASH); setMove(2, MV.TACKLE)
    F.check(tag .. ": the knockout turn finished", playTurn(nil, 9000),
      "cb2=" .. string.format("%08X", F.cb2()))
    F.check(tag .. ": the cursed foe was replaced", F.r16(S.gBattlerPartyIndexes + 2) == 1,
      "slot=" .. F.r16(S.gBattlerPartyIndexes + 2))
  end

  -- The partner pays exactly its own half and faints beside a partner that is on full HP.
  if inBattle() and anyActionReady() then
    pacifyFoes(MV.SPLASH)
    setHp(0, maxHp(0)); setHp(2, maxHp(2) // 2)
    if not (openInfo(tag) and closeInfo(tag)) then F.check(tag .. ": the second HUD redraw", false) end
    local keeper = { bar = barSum(0), hud = hudSum(0), hp = hp(0) }
    setMove(0, MV.SPLASH); setMove(2, MV.CURSE)
    local p = boxWatcher(2, { bar = barSum(2), hud = hudSum(2) })
    local ok3 = playTurn(p.watch, 12000)
    logWatcher(tag .. " faint", 2, p)
    F.shot(tag .. "_zero_hp")
    F.check(tag .. ": the fainting turn finished", ok3, "cb2=" .. string.format("%08X", F.cb2()))
    checkDrained(tag, 2, p)
    F.check(tag .. ": the bench Pokemon took the fainted Ghost's place",
      F.r16(S.gBattlerPartyIndexes + 4) == 2, "slot=" .. F.r16(S.gBattlerPartyIndexes + 4))
    F.check(tag .. ": the replacement is on its own full HP", hp(2) == maxHp(2),
      hp(2) .. "/" .. maxHp(2))
    F.check(tag .. ": the Ghost beside it kept its HP and its box",
      hp(0) == keeper.hp and barSum(0) == keeper.bar and hudSum(0) == keeper.hud,
      string.format("%d vs %d, bar %08X vs %08X", hp(0), keeper.hp, barSum(0), keeper.bar))
    F.L(string.format("  %s: position 0 is %s, position 2 is %s", tag, boxStr(0), boxStr(2)))
    boxMatchesHp(tag .. " zero hp", 0)
    boxMatchesHp(tag .. " zero hp", 2)
  end
  F.check(tag .. ": the field comes back", endBattle())
  F.check(tag .. ": control returns", waitControl(12000) and not F.reportCrash(tag))
end

-- Pain Split with nothing else on the field that can move HP: first the partner's, against two
-- foes held on the same HP so whichever one it picks gives the same answer, then a foe's, which
-- may join either Ghost, so the pair it actually joined is read back. The HP display toggle is on
-- here, so the player's HP numbers and the opposing percentage are the drawn values.
local function doubleSplit()
  local tag = "dsplit"
  doubleTeam({ MV.SPLASH, MV.TACKLE, MV.PROTECT, MV.SWIFT }, { MV.PAIN_SPLIT, MV.SPLASH, MV.TACKLE, MV.PROTECT })
  if not F.check(tag .. ": the trainer double starts", startTrainer(TRAINER_TWO_MONS, TRAINER_TWO_MONS)) then
    return
  end
  for b = 1, 3, 2 do setItem(b, 0) end
  showHpText(tag)
  pacifyFoes(MV.SPLASH)
  local foeHp = 41
  setHp(0, maxHp(0)); setHp(2, 3); setHp(1, foeHp); setHp(3, foeHp)
  if not (openInfo(tag) and closeInfo(tag)) then F.check(tag .. ": the HUD redraw", false) end
  setMove(0, MV.SPLASH); setMove(2, MV.PAIN_SPLIT)
  local avg = (3 + foeHp) // 2
  local w = boxWatcher(2, { bar = barSum(2), hud = hudSum(2) })
  local ok = playTurn(w.watch, 9000)
  logWatcher(tag .. " player split", 2, w)
  F.shot(tag .. "_player_split")
  F.check(tag .. ": the turn finished", ok, "cb2=" .. string.format("%08X", F.cb2()))
  F.L(string.format("  %s: the partner is %s, the foes are on %d and %d", tag, boxStr(2), hp(1), hp(3)))
  F.check(tag .. ": the partner landed on the average", hp(2) == avg, hp(2) .. " vs " .. avg)
  F.check(tag .. ": the foe it joined landed on the same number", hp(1) == avg or hp(3) == avg,
    string.format("foes %d and %d, average %d", hp(1), hp(3), avg))
  F.check(tag .. ": the other foe was left alone", hp(1) == foeHp or hp(3) == foeHp,
    string.format("foes %d and %d", hp(1), hp(3)))
  F.check(tag .. ": neither Ghost fainted", hp(0) > 0 and hp(2) > 0 and w.zeroFrames == 0,
    string.format("%d and %d, %d empty frames", hp(0), hp(2), w.zeroFrames))
  F.check(tag .. ": the shared pain line was printed", turnText():find("shared their pain", 1, true) ~= nil,
    turnText():sub(1, 200))
  boxMatchesHp(tag, 2)
  -- The foe's side of the move: only the far foe knows Pain Split, and it is on 1 HP, so the Ghost
  -- it joins is dragged most of the way down and the foe's own heal stops at its maximum.
  if inBattle() and anyActionReady() then
    setHp(0, maxHp(0)); setHp(2, maxHp(2)); setHp(1, foeHp); setHp(3, 1)
    if not (openInfo(tag) and closeInfo(tag)) then F.check(tag .. ": the second HUD redraw", false) end
    pacifyFoes(MV.SPLASH); setAllMoves(3, MV.PAIN_SPLIT)
    setMove(0, MV.SPLASH); setMove(2, MV.SPLASH)
    local pre = { [0] = hp(0), [2] = hp(2) }
    local f = boxWatcher(3, { bar = barSum(3), hud = hudSum(3) })
    local ok2 = playTurn(f.watch, 9000)
    logWatcher(tag .. " foe split", 3, f)
    F.shot(tag .. "_foe_split")
    F.check(tag .. ": the foe's turn finished", ok2, "cb2=" .. string.format("%08X", F.cb2()))
    local joined = hp(0) ~= pre[0] and 0 or 2
    local other = 2 - joined
    local want = (pre[joined] + 1) // 2
    F.L(string.format("  %s foe split: it joined position %d, now on %d with the foe on %d, average %d",
      tag, joined, hp(joined), hp(3), want))
    F.check(tag .. ": the foe's split averaged the pair it joined",
      hp(joined) == want and hp(3) == math.min(want, maxHp(3)),
      string.format("%d and %d, wanted %d and %d", hp(joined), hp(3), want, math.min(want, maxHp(3))))
    F.check(tag .. ": the Ghost it left alone kept its HP", hp(other) == pre[other],
      hp(other) .. " vs " .. pre[other])
    F.check(tag .. ": the shared pain line was printed again",
      turnText():find("shared their pain", 1, true) ~= nil, turnText():sub(1, 200))
    for _, b in ipairs({ 0, 2, 3 }) do
      if hp(b) > 0 and inBattle() and anyActionReady() then boxMatchesHp(tag .. " foe", b) end
    end
  end
  F.check(tag .. ": the field comes back", endBattle())
  F.check(tag .. ": control returns", waitControl(12000) and not F.reportCrash(tag))
end

local function sceneDoubleEdges()
  flag(FLAG_QOL_FOE_HP_PERCENT, true)
  doubleCurse()
  doubleSplit()
  flag(FLAG_QOL_FOE_HP_PERCENT, false)
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  setOptions(3, 1)
  -- All eight badges of the active region, so a level 100 Pokemon obeys.
  for id = 0x94F, 0x956 do flag(id, true) end
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, 3); F.w32(S.gCurrentRegion, 3)
  F.L("seed " .. seed)
  local function want(name)
    if only then return name:find(only, 1, true) ~= nil end
    return true
  end
  local function mark(name) F.L(string.format("  frames after %s: %d", name, emu.framecount())) end
  if want("wishplayer") then sceneWish(); mark("wishplayer") end
  if want("wishfoe") then sceneWishFoe(); mark("wishfoe") end
  if want("nowish") then sceneNoWish(); mark("nowish") end
  if want("hpedge") then sceneEdges(); mark("hpedge") end
  if want("splitmash") then sceneSplitMash(); mark("splitmash") end
  if want("dblwish") then sceneDouble(); mark("dblwish") end
  if want("dbledge") then sceneDoubleEdges(); mark("dbledge") end
  F.finish()
end)
