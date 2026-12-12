-- Issue #1316, the overflow only: the Pokemon Today (caught) TV show keeps a caught Pokemon's
-- nickname in an 11-byte field (`VANILLA_POKEMON_NAME_LENGTH + 1`, include/global.tv.h), but nicknames
-- here are 12 letters. TryPutPokemonTodayOnAir copied the whole name after it had set the show's
-- ball, so an 11-letter name wrote its terminator over the ball (0xFF) and a 12-letter one a letter.
-- The copy now stops at 10 letters, as the Name Rater, Bravo Trainer, Cuties and Fan Club shows
-- already do with MON_DATA_NICKNAME10; no field is widened and the save layout is unchanged.
--
-- Played with real input from a new game, three times: a wild Rattata (a coordinate-free
-- `setwildbattle` + `dowildbattle`) against a Lv. 100 Mewtwo, the Bag's Master Ball thrown, Yes to
-- the nickname question, and a nickname of 10, 11 and then 12 letters typed on the naming screen
-- and confirmed with Start and OK. Between catches the save's TV shows are cleared and one Master Ball
-- given (debug writes).
--
-- Oracle, read from the stored show (SaveBlock1.tvShows, kind 21, TVSHOW_POKEMON_TODAY_CAUGHT): its
-- ball is ITEM_MASTER_BALL (4); its nickname is the typed name's first 10 letters and ends at byte
-- 10; its species is Rattata, one ball was used and the player's name is the save's. The typed name
-- itself (gBattleResults.caughtMonNick) must be the full 10, 11 or 12 letters, so the cut is the
-- show's alone. On the frozen master ROM the 11-letter show's ball is 0xFF and the 12-letter one's a
-- letter.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/TvPokemonTodayNickname.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "TvPokemonTodayNickname")

local SPECIES_MEWTWO, SPECIES_RATTATA = 150, 19
local POCKET_BALLS, ITEM_MASTER_BALL = 1, 4
local B_OUTCOME_CAUGHT = 7
local TVSHOW_POKEMON_TODAY_CAUGHT = 21
local TVSHOWS, TVSHOW_SIZE, TV_SHOWS_COUNT = 0x2BCC, 36, 25    -- SaveBlock1.tvShows (include/global.h)
-- struct pokemonToday (include/global.tv.h)
local T_KIND, T_NICK, T_BALL, T_SPECIES, T_BALLS_USED, T_PLAYER = 0x00, 0x04, 0x0F, 0x10, 0x12, 0x13
local SHOW_NICK_LEN = 10                                          -- VANILLA_POKEMON_NAME_LENGTH
-- gBattleResults.caughtMonNick: battle.h's comments give Emerald's 0x2A, but the two 13-byte names
-- before it move it to 0x2E.
local CAUGHT_NICK = 0x2E
local NS_TEXT = 0x1800                                            -- sNamingScreen->textBuffer
local EOS = 0xFF

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == 2
end
local function awaitControl(budget)
  for i = 1, budget or 900 do
    if hasControl() then F.idle(10); if hasControl() then return true end end
    if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end
local SCRIPT_BUF = S.gStringVar4 + 880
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
local function giveMon(species, lv)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, lv); le32(b, 0)
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
end
local function addItem(id, qty)
  local b = { 0x44 }; le16(b, id); le16(b, qty); b[#b + 1] = 0x02
  runScript(b); F.idle(10)
end

local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function ctl() return F.r32(S.gBattlerControllerFuncs) & ~1 end
local function actionReady()
  for _, p in ipairs(S.ActionInputFunctions) do if ctl() == (p & ~1) then return true end end
  return false
end
local function inBag() local c = F.cb2(); return c == (S.CB2_Bag & ~1) or c == (S.CB2_BagMenuRun & ~1) end
local nickOp
local function atNicknameQuestion()
  if not nickOp then
    for op = 0, 255 do
      if (F.r32(S.gBattleScriptingCommandsTable + op * 4) & ~1) == (S.Cmd_trygivecaughtmonnick & ~1) then nickOp = op end
    end
  end
  local instr = F.r32(S.gBattlescriptCurrInstr)
  return instr >= 0x08000000 and instr < 0x0A000000 and F.r8(instr) == nickOp and F.r8(S.gBattleCommunication) == 1
end
local function actionKey(want)
  local cur = F.r8(S.gActionSelectionCursor)
  if cur == want then return "A" end
  if ((cur ~ want) & 1) ~= 0 then return (want & 1) ~= 0 and "Right" or "Left" end
  return (want & 2) ~= 0 and "Down" or "Up"
end

-- The naming screen's name so far, in letters.
local function typedLength()
  local p = F.r32(S.sNamingScreen)
  if p < 0x02000000 or p >= 0x02040000 then return -1 end
  local n = 0
  while n < 16 and F.r8(p + NS_TEXT + n) ~= EOS do n = n + 1 end
  return n
end
-- On the naming screen: B clears whatever is there, then one key is picked (three Down, three Right)
-- and pressed with A until the name has `letters` letters, then Start and OK.
local function typeName(tag, letters)
  F.idle(200)
  for _ = 1, 14 do F.press("B", 3); F.idle(20) end
  for _ = 1, 3 do F.press("Down", 3); F.idle(20) end
  for _ = 1, 3 do F.press("Right", 3); F.idle(20) end
  for _ = 1, letters + 6 do
    if typedLength() >= letters then break end
    F.press("A", 3); F.idle(20)
  end
  F.shot(tag .. "_typed")
  F.press("Start", 3); F.idle(20); F.press("A", 3)
  F.idle(60)
end

-- A wild Rattata, the Master Ball from the Bag, Yes to a nickname and `letters` letters typed.
local function catch(tag, letters)
  local before = F.r8(S.gPartiesCount)
  local b = { 0xB6 }; le16(b, SPECIES_RATTATA); b[#b + 1] = 5; le16(b, 0); le16(b, 0); b[#b + 1] = 0; le16(b, 0)
  b[#b + 1] = 0xB7; b[#b + 1] = 0x02
  runScript(b)
  local r = { asked = false, named = false, field = false }
  local saw, wasBag, bagNext, bagStage, pending = false, false, 0, 0, nil
  for i = 1, 30000 do
    local inB = inBattle()
    if inB then saw = true end
    if saw and not inB and hasControl() then r.field = true; break end
    if r.asked and not r.named and F.cb2() == (S.CB2_NamingScreen & ~1) then
      joypad.set({})
      r.named = true
      typeName(tag, letters)
    end
    local bag = inBag()
    if bag and not wasBag then bagNext = i + 90; bagStage = 0 end
    wasBag = bag
    if i % 10 == 0 then
      local key
      if not saw then
        key = nil
      elseif bag then
        if i >= bagNext then
          if bagStage >= 2 then key = "B"
          elseif F.r8(S.gBagPosition + 5) ~= POCKET_BALLS then key = "Right"
          else key = "A"; bagStage = bagStage + 1 end
          bagNext = i + 40
        end
      elseif not inB then
        key = "A"                                          -- the Pokedex page
      elseif actionReady() then
        key = actionKey(1)                                 -- Bag
      elseif atNicknameQuestion() then
        r.asked = true
        key = "A"                                          -- Yes
      else
        key = "B"
      end
      pending = key
    end
    if pending and i % 10 < 2 then joypad.set({ [pending] = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  joypad.set({})
  awaitControl(600)
  r.caught = F.outcome() == B_OUTCOME_CAUGHT and F.r8(S.gPartiesCount) == before + 1
  return r
end

local function bytesAt(a, n)
  local t = {}
  for i = 0, n - 1 do t[#t + 1] = string.format("%02X", F.r8(a + i)) end
  return table.concat(t, " ")
end
local function clearShows()
  for i = 0, TV_SHOWS_COUNT * TVSHOW_SIZE - 1 do F.w8(F.sb1() + TVSHOWS + i, 0) end
end
local function findShow()
  for i = 0, TV_SHOWS_COUNT - 1 do
    local a = F.sb1() + TVSHOWS + i * TVSHOW_SIZE
    if F.r8(a + T_KIND) == TVSHOW_POKEMON_TODAY_CAUGHT then return a end
  end
end

local function case(letters)
  local tag = letters .. "_letters"
  clearShows()
  addItem(ITEM_MASTER_BALL, 1)
  local r = catch(tag, letters)
  F.check(tag .. ": the Rattata is caught, a nickname asked and the field given back",
    r.caught and r.asked and r.named and r.field,
    string.format("caught=%s asked=%s named=%s field=%s", tostring(r.caught), tostring(r.asked), tostring(r.named), tostring(r.field)))

  local nick = S.gBattleResults + CAUGHT_NICK
  local typed = 0
  while typed < 13 and F.r8(nick + typed) ~= EOS do typed = typed + 1 end
  F.check(tag .. ": the name typed is " .. letters .. " letters", typed == letters, bytesAt(nick, 13))

  local show = findShow()
  if not F.check(tag .. ": a Pokemon Today (caught) show is stored", show ~= nil) then return end
  F.L(string.format("  %s show: %s", tag, bytesAt(show, 0x1C)))
  local ball = F.r8(show + T_BALL)
  F.check(string.format("%s: the show's ball is the Master Ball (0x%02X)", tag, ITEM_MASTER_BALL), ball == ITEM_MASTER_BALL,
    string.format("ball 0x%02X", ball))
  local keep = math.min(letters, SHOW_NICK_LEN)
  local same = true
  for i = 0, keep - 1 do if F.r8(show + T_NICK + i) ~= F.r8(nick + i) then same = false end end
  F.check(string.format("%s: the show's nickname is the first %d letters and ends at byte %d", tag, keep, keep),
    same and F.r8(show + T_NICK + keep) == EOS, bytesAt(show + T_NICK, SHOW_NICK_LEN + 1))
  F.check(tag .. ": the show's species is Rattata and one ball was used",
    F.r16(show + T_SPECIES) == SPECIES_RATTATA and F.r8(show + T_BALLS_USED) == 1,
    string.format("species %d balls %d", F.r16(show + T_SPECIES), F.r8(show + T_BALLS_USED)))
  local pn = F.sb2() + S.SaveBlock2.playerName
  local nameOk = true
  for i = 0, 7 do
    local c = F.r8(pn + i)
    if F.r8(show + T_PLAYER + i) ~= c then nameOk = false end
    if c == EOS then break end
  end
  F.check(tag .. ": the show's player name is the save's", nameOk, bytesAt(show + T_PLAYER, 8))
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  giveMon(SPECIES_MEWTWO, 100)
  case(10)
  case(11)
  case(12)
  F.check("no crash screen", not F.crashScreen())
  F.L("frames used: " .. emu.framecount())
  F.finish()
end)
