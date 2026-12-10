-- MegaTriggerChoice.lua -- stress pass 22, lane gimmicks: the BW move menu's Mega trigger shows only when
-- Mega Evolution can be chosen, Start toggles it, backing out clears it, and a trainer Mega Evolves once.
--
-- The trigger is the sprite made from `sBWBattleUI_GimmickTriggerTemplate` (`BattleUI_CreateGimmickTriggerSprite`):
-- shown while its data[1] (sGT_Hide) is 0, lit when its animation is 1 (`ChangeGimmickTriggerSprite` with
-- `gimmick.playerSelect`). Whether a Mega Evolution really happened is the battler's species after the turn.
--
-- Setup is a party made by `createmon` (Venusaur with Venusaurite, Charizard with Charizardite X), the Mega Ring,
-- Dynamax Band and Tera Orb given or taken by script, and wild battles started by `setwildbattle` and
-- `dowildbattle` with the foes' moves set to Splash. The move menu, Start, B, the moves and every turn are real
-- input. Cases:
--   singles    the trigger is up and dark when the move menu opens; Start lights it, again darkens it, again
--              lights it; B to the action menu hides it and it comes back dark; a move chosen then is not a
--              Mega Evolution; next turn Start and a move Mega Evolve; the turn after, no trigger and Start
--              lights nothing.
--   no ring    with the Dynamax Band and the Tera Orb in the Bag but no Mega Ring: no trigger, and Start and
--              a move change nothing (Dynamax and Tera are off in this game, so they have no trigger either).
--   doubles    the left Pokemon lights the trigger and picks a move; the right Pokemon gets no trigger and
--              Start lights nothing; only the left one Mega Evolves, and the right one has no trigger after.
--   cancel     the left Pokemon lights the trigger and picks a move; B from the right Pokemon's move menu and
--              action menu takes the choice back; the left Pokemon's trigger comes back dark and it picks a
--              move without it; the right Pokemon now has the trigger, lights it and Mega Evolves alone.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "MegaTriggerChoice")
local BP = S.BattlePokemon

local HUB = 100
local CONTEXT_RUNNING = 0
local ITEM = { MEGA_RING = 703, DYNAMAX_BAND = 705, TERA_ORB = 772, VENUSAURITE = 292, CHARIZARDITE_X = 293 }
local SPECIES = { VENUSAUR = 3, CHARIZARD = 6, PIDGEY = 16, MAGIKARP = 129, VENUSAUR_MEGA = 906, CHARIZARD_MEGA_X = 907 }
local MOVE = { SYNTHESIS = 235, GIGA_DRAIN = 202, SLUDGE_BOMB = 188, DOUBLE_EDGE = 38, SWORDS_DANCE = 14,
               FLAMETHROWER = 53, DRAGON_CLAW = 337, AIR_SLASH = 403, SPLASH = 150, SWIFT = 129 }
local FLAG_BADGE01 = 0x94F

-- ---- script setup --------------------------------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  F.idle(40)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
-- createmon: party, slot 6 (the next free one), species, level, the held item and four moves.
local function createMon(species, level, item, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, 1 | (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, item)
  for i = 1, 4 do le16(b, moves[i]) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function clearParty()
  for off = 0, 6 * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function item(op, id) local b = { op }; le16(b, id); le16(b, 1); b[#b + 1] = 0x02; runScript(b) end
local function addItem(id) item(0x44, id) end
local function removeItem(id) item(0x45, id) end

-- ---- battle reads ----------------------------------------------------------------------------------------
local function mon(b) return S.gBattleMons + b * BP.size end
local function species(b) return F.r16(mon(b)) end
local function ctrl(b) return F.r32(S.gBattlerControllerFuncs + 4 * b) & ~1 end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function fading() return (F.r32(S.gPaletteFade + S.PaletteFade.activeWord) & 0x80000000) ~= 0 end
local function actionReady(b)
  if not inBattle() or fading() then return false end
  local fn = ctrl(b)
  for _, a in ipairs(S.ActionInputFunctions) do if fn == (a & ~1) then return true end end
  return false
end
local function moveMenu(b) return inBattle() and ctrl(b) == (S.HandleInputChooseMove & ~1) end
local function waitFor(pred, n) for _ = 1, n or 600 do if pred() then F.idle(24); return true end; F.idle(1) end; return false end
local function k(btn, gap) F.press(btn, 2); F.idle(gap or 20) end

-- The trigger sprite, if one is in use: shown (sGT_Hide clear) and lit (animation 1).
local function trigger()
  local SP = S.Sprite
  for i = 0, SP.count - 1 do
    local a = S.gSprites + i * SP.stride
    if (F.r16(a + SP.inUse) & 1) ~= 0 and F.r32(a + SP.template) == S.sBWBattleUI_GimmickTriggerTemplate then
      return { shown = F.rs16(a + SP.data + 2) == 0, lit = F.r8(a + SP.animNum) == 1 }
    end
  end
  return nil
end
local function shown() local t = trigger(); return t ~= nil and t.shown end
local function lit() local t = trigger(); return t ~= nil and t.shown and t.lit end
local function state()
  local t = trigger()
  if not t then return "no trigger sprite" end
  return string.format("shown=%s lit=%s", tostring(t.shown), tostring(t.lit))
end

local function decode(addr)
  local t = {}
  for i = 0, 299 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c >= 0xA1 and c <= 0xAA then t[#t + 1] = string.char(48 + c - 0xA1)
    elseif c >= 0xBB and c <= 0xD4 then t[#t + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then t[#t + 1] = string.char(97 + c - 0xD5)
    elseif c == 0xAB then t[#t + 1] = "!"
    elseif c == 0 or c == 0xFE then t[#t + 1] = " " end
  end
  return table.concat(t)
end

-- Plays the turn out to the next action menu (or the field), keeping every battle line.
local function playTurn(tag)
  local texts, last = {}, ""
  for i = 1, 4000 do
    local t = decode(S.gDisplayedStringBattle)
    if t ~= last then last = t; texts[#texts + 1] = t end
    if i > 60 and (actionReady(0) or actionReady(2)) then F.idle(20); return texts end
    if not inBattle() and F.ow() then return texts end
    if F.reportCrash(tag) then return texts end
    F.idle(1)
  end
  F.shot(tag .. "_turn_stuck")
  return texts
end
local function megaLine(texts)
  for _, t in ipairs(texts) do if t:find("Mega Evolved", 1, true) then return t end end
  return nil
end

local function startWild(sp1, sp2)
  local b = { 0xB6 }
  le16(b, sp1); b[#b + 1] = 20; le16(b, 0); le16(b, sp2 or 0); b[#b + 1] = sp2 and 20 or 0; le16(b, 0)
  b[#b + 1] = 0xB7; b[#b + 1] = 0x02
  runScript(b)
  local need = sp2 and 4 or 2
  for i = 1, 3000 do
    if inBattle() and F.r8(S.gBattlersCount) >= need and actionReady(0) then
      for f = 1, need - 1, 2 do
        for s = 0, 3 do F.w16(mon(f) + BP.moves + 2 * s, MOVE.SPLASH); F.w8(mon(f) + BP.pp + s, 30) end
      end
      F.idle(20)
      return true
    end
    if F.reportCrash("battle start") then return false end
    if i % 20 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return false
end
-- Opens battler b's move menu from its action menu (FIGHT is the cursor's home).
local function openMoves(b)
  if not waitFor(function() return actionReady(b) end, 900) then return false end
  for _ = 1, 3 do if F.r8(S.gActionSelectionCursor + b) == 0 then break end; k("Up", 10); k("Left", 10) end
  k("A", 6)
  return waitFor(function() return moveMenu(b) end, 300)
end
-- Picks the first move slot (a self-targeting move in every party here).
local function pickFirst(b)
  k("Up", 10); k("Left", 10)
  F.check(string.format("battler %d: the cursor is on the first move", b), F.r8(S.gMoveSelectionCursor + b) == 0,
    "slot " .. F.r8(S.gMoveSelectionCursor + b))
  k("A", 20)
end
-- Ends the battle: the foes at 1 HP, Swift (both foes, so doubles shows the targets to confirm) from
-- whichever Pokemon is choosing, then the win's lines to the field.
local function leave()
  for b = 1, F.r8(S.gBattlersCount) - 1, 2 do F.w16(mon(b) + BP.hp, 1) end
  for _ = 1, 6 do
    local b
    for _ = 1, 3000 do
      if F.ow() or not inBattle() then break end
      b = actionReady(0) and 0 or (actionReady(2) and 2 or nil)
      if b then break end
      if moveMenu(0) or moveMenu(2) then F.press("B", 2); F.idle(20) else F.idle(1) end
    end
    if not b then break end
    F.w16(mon(b) + BP.moves, MOVE.SWIFT); F.w8(mon(b) + BP.pp, 20)
    if openMoves(b) then
      pickFirst(b)
      local fn = ctrl(b)
      if fn == (S.HandleInputShowTargets & ~1) or fn == (S.HandleInputChooseTarget & ~1) then k("A", 20) end
    end
  end
  for _ = 1, 1500 do if F.ow() then break end; F.press("B", 2); F.idle(8) end
  for _ = 1, 300 do if F.ow() and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING then break end; F.idle(2) end
  F.idle(60)
  return F.ow()
end

local function venusaur() createMon(SPECIES.VENUSAUR, 50, ITEM.VENUSAURITE, { MOVE.SYNTHESIS, MOVE.GIGA_DRAIN, MOVE.SLUDGE_BOMB, MOVE.DOUBLE_EDGE }) end
local function charizard() createMon(SPECIES.CHARIZARD, 50, ITEM.CHARIZARDITE_X, { MOVE.SWORDS_DANCE, MOVE.FLAMETHROWER, MOVE.DRAGON_CLAW, MOVE.AIR_SLASH }) end

-- ---- cases -----------------------------------------------------------------------------------------------
local function singles()
  clearParty(); venusaur()
  if not F.check("singles: a wild battle reaches the action menu", startWild(SPECIES.MAGIKARP)) then return end
  F.check("singles: no trigger at the action menu", not shown(), state())
  if not F.check("singles: FIGHT opens the move menu", openMoves(0)) then return end
  F.check("singles: the trigger is up and dark", shown() and not lit(), state())
  F.shot("singles_moves")
  k("Start"); F.check("singles: Start lights the trigger", lit(), state())
  F.shot("singles_lit")
  k("Start"); F.check("singles: Start again darkens it", shown() and not lit(), state())
  k("Start"); F.check("singles: a third Start lights it", lit(), state())
  k("B", 30)
  F.check("singles: B returns to the action menu", waitFor(function() return actionReady(0) end, 300))
  F.check("singles: the trigger is gone at the action menu", not shown(), state())
  if not F.check("singles: FIGHT opens the move menu again", openMoves(0)) then return end
  F.check("singles: the trigger comes back dark", shown() and not lit(), state())
  pickFirst(0)
  local texts = playTurn("singles_t1")
  F.check("singles: a move picked with the trigger dark is no Mega Evolution", species(0) == SPECIES.VENUSAUR and megaLine(texts) == nil,
    string.format("species %d", species(0)))

  if not F.check("singles turn 2: the move menu opens", openMoves(0)) then return end
  F.check("singles turn 2: the trigger is up and dark", shown() and not lit(), state())
  k("Start"); F.check("singles turn 2: Start lights the trigger", lit(), state())
  pickFirst(0)
  texts = playTurn("singles_t2")
  F.check("singles turn 2: Venusaur Mega Evolves", species(0) == SPECIES.VENUSAUR_MEGA, string.format("species %d", species(0)))
  F.check("singles turn 2: the battle says so", megaLine(texts) ~= nil, tostring(megaLine(texts)))

  if not F.check("singles turn 3: the move menu opens", openMoves(0)) then return end
  F.check("singles turn 3: no trigger after the Mega Evolution", not shown(), state())
  k("Start"); F.check("singles turn 3: Start lights nothing", not lit(), state())
  F.shot("singles_after_mega")
  k("B", 30)
  F.check("singles: the battle ends", leave())
end

local function noRing()
  removeItem(ITEM.MEGA_RING); addItem(ITEM.DYNAMAX_BAND); addItem(ITEM.TERA_ORB)
  clearParty(); venusaur()
  if F.check("no ring: a wild battle reaches the action menu", startWild(SPECIES.MAGIKARP))
      and F.check("no ring: FIGHT opens the move menu", openMoves(0)) then
    F.check("no ring: no trigger", not shown(), state())
    F.shot("no_ring_moves")
    k("Start"); F.check("no ring: Start lights nothing", not lit(), state())
    pickFirst(0)
    local texts = playTurn("no_ring_t1")
    F.check("no ring: no Mega Evolution", species(0) == SPECIES.VENUSAUR and megaLine(texts) == nil, string.format("species %d", species(0)))
    F.check("no ring: the battle ends", leave())
  end
  removeItem(ITEM.DYNAMAX_BAND); removeItem(ITEM.TERA_ORB); addItem(ITEM.MEGA_RING)
end

local function doubles()
  clearParty(); venusaur(); charizard()
  if not F.check("doubles: a wild double reaches the action menu", startWild(SPECIES.MAGIKARP, SPECIES.PIDGEY)) then return end
  if not F.check("doubles: the left Pokemon's move menu opens", openMoves(0)) then return end
  F.check("doubles: the left Pokemon has the trigger, dark", shown() and not lit(), state())
  k("Start"); F.check("doubles: Start lights it", lit(), state())
  pickFirst(0)
  if not F.check("doubles: the right Pokemon's move menu opens", openMoves(2)) then return end
  F.check("doubles: the right Pokemon has no trigger once the left one will Mega Evolve", not shown(), state())
  k("Start"); F.check("doubles: the right Pokemon's Start lights nothing", not lit(), state())
  F.shot("doubles_right_no_trigger")
  pickFirst(2)
  playTurn("doubles_t1")
  F.check("doubles: the left Pokemon Mega Evolves", species(0) == SPECIES.VENUSAUR_MEGA, string.format("species %d", species(0)))
  F.check("doubles: the right Pokemon does not", species(2) == SPECIES.CHARIZARD, string.format("species %d", species(2)))
  if F.check("doubles turn 2: the left Pokemon's move menu opens", openMoves(0)) then
    F.check("doubles turn 2: the left Pokemon has no trigger", not shown(), state())
    pickFirst(0)
    if F.check("doubles turn 2: the right Pokemon's move menu opens", openMoves(2)) then
      F.check("doubles turn 2: the right Pokemon has no trigger", not shown(), state())
      k("B", 30)
    end
  end
  F.check("doubles: the battle ends", leave())
end

local function cancel()
  clearParty(); venusaur(); charizard()
  if not F.check("cancel: a wild double reaches the action menu", startWild(SPECIES.MAGIKARP, SPECIES.PIDGEY)) then return end
  if not F.check("cancel: the left Pokemon's move menu opens", openMoves(0)) then return end
  k("Start"); F.check("cancel: the left Pokemon lights the trigger", lit(), state())
  pickFirst(0)
  if not F.check("cancel: the right Pokemon's move menu opens", openMoves(2)) then return end
  F.check("cancel: the right Pokemon has no trigger", not shown(), state())
  k("B", 30)
  F.check("cancel: B returns to the right Pokemon's action menu", waitFor(function() return actionReady(2) end, 300))
  k("B", 30)
  F.check("cancel: B there takes back the left Pokemon's choice", waitFor(function() return actionReady(0) end, 300))
  if not F.check("cancel: the left Pokemon's move menu opens again", openMoves(0)) then return end
  F.check("cancel: the left Pokemon's trigger comes back dark", shown() and not lit(), state())
  F.shot("cancel_left_again")
  pickFirst(0)
  if not F.check("cancel: the right Pokemon's move menu opens again", openMoves(2)) then return end
  F.check("cancel: the right Pokemon now has the trigger, dark", shown() and not lit(), state())
  k("Start"); F.check("cancel: the right Pokemon lights it", lit(), state())
  F.shot("cancel_right_lit")
  pickFirst(2)
  playTurn("cancel_t1")
  F.check("cancel: the right Pokemon Mega Evolves", species(2) == SPECIES.CHARIZARD_MEGA_X, string.format("species %d", species(2)))
  F.check("cancel: the left Pokemon does not", species(0) == SPECIES.VENUSAUR, string.format("species %d", species(0)))
  F.check("cancel: the battle ends", leave())
end

F.run(function()
  if not F.check("the BW battle UI's trigger template is in this build", S.sBWBattleUI_GimmickTriggerTemplate ~= 0) then
    F.finish(); return
  end
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  F.idle(40)
  local o = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(o, (F.r16(o) & ~0x207) | (1 << 9) | 3)          -- fastest text, Set style
  for i = 0, 7 do local a = F.sb1() + S.SaveBlock1.flags + (FLAG_BADGE01 + i) // 8; F.w8(a, F.r8(a) | (1 << ((FLAG_BADGE01 + i) % 8))) end
  addItem(ITEM.MEGA_RING)
  singles()
  noRing()
  doubles()
  cancel()
  F.check("control returns on the field", F.ow())
  F.check("no crash screen", not F.reportCrash("end"))
  F.L(string.format("  %d frames", emu.framecount()))
  F.finish()
end)
