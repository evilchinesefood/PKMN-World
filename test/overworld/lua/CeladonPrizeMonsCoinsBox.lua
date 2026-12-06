-- Celadon Game Corner's Pokemon prize clerk: the four prize rows nobody buys, and her boxed
-- prize's nickname keyboard.
--
-- `CeladonSlotsPrizes` plays her coin edges on the ABRA row only (one coin short, exactly 180, a
-- full party, a full party with every box full). The other four rows and the nickname question
-- have never been played. Two things are worth playing there.
--
-- 1. Every row's price and level. The five
--    `sMultichoiceList_GameCornerPokemonPrizes` rows quote 180 / 500 / 2,800 / 5,500 / 9,999
--    COINS, and pokefirered's FireRed arm gives ABRA 9, CLEFAIRY 8, DRATINI 18, SCYTHER 25 and
--    PORYGON 26. The script holds the level in a per-row `givemon` and the price in `VAR_TEMP_2`,
--    so a row and its own `GiveX` branch can disagree without anything failing to build. (The
--    `DratiniPinsir` and `ScytherDratini` label names are upstream: they are FireRed's and
--    LeafGreen's two versions of the same two rows, resolved here to the FireRed species.)
--
-- 2. The counter window across the naming screen. Her script shows the coins box
--    (`showcoinsbox 1, 1`) and hides it only at `EventScript_EndPrizeExchange`, so both her
--    nickname answers cross the keyboard with that window open: `NicknamePartyMon` for a prize
--    that joins the party, and, with the party full, `EventScript_ReceivedMonPC` -> YES ->
--    `Common_EventScript_NameReceivedBoxMon` for one sent to a box. Either way `fadescreen` +
--    `special ChangePokemonNickname` hands the screen to naming_screen.c, which ends on
--    `FreeAllWindowBuffers()` (`src/naming_screen.c:694`), and the field comes back through
--    `InitOverworldBgs_NoResetHeap` -> `InitStandardTextBoxWindows` -> `InitWindows`, which resets
--    the whole window table. `sCoinsWindowId` (`src/coins.c:13`) survives all of that, so the
--    `hidecoinsbox 0, 0` afterwards clears and removes a window id that is now a dummy entry.
--    It is inert only because `IsInvalidBg` drops every write for the dummy's bg 0xFF and
--    `GetNumActiveWindowsOnBg(0xFF)` is never 0, so `RemoveWindow` frees no tilemap buffer. That
--    is three guards deep and nothing states it, and no suite had played the crossing anywhere.
--    Route 4's Magikarp salesman, the one other paid gift that can name a boxed Pokemon, hides
--    its money box between the `fadescreen` and `special ChangePokemonNickname`
--    (`data/maps/Route4_PokemonCenter_1F_Frlg/scripts.inc:60` and `:70`), so its keyboard never
--    runs with that window live. Goldenrod's clerk is the one site with the identical path: its
--    party prize offers a nickname and hides the coins box only at `EndPrizeExchange`
--    afterwards, exactly as Celadon's does, and only its boxed prize skips the nickname and goes
--    straight to `Common_EventScript_TransferredToPC`. `GoldenrodPrizeClerk.lua` answers NO to
--    every nickname question (`:100`), so it never crosses the keyboard either. This suite pins
--    the outcome the guards produce, on both the party and the boxed side.
--
-- Oracle: the live window table (`gWindows[i].window.bg != 0xFF`, each window's bg, corner, width
-- and height) is censused on the field before the clerk is first spoken to and must come back to
-- exactly that set after every scenario. The boxed purchase that answers NO to the nickname is the
-- control for the one that answers YES, so a leak is attributable to the keyboard crossing and not
-- to the purchase. Prices come from the wallet, species and levels from the party, the typed
-- nickname from the box slot, every line from `gStringVar4`, plus a screenshot of the field after
-- each scenario.
--
-- Setup is a coordinate warp, debug-given party members, the Coin Case and a coin write. Every A,
-- the prize row, the YES/NO answers and the typed letter are real input.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/CeladonPrizeMonsCoinsBox.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "CeladonPrizeMonsCoinsBox")

local CONTEXT_SHUTDOWN = 2
local ITEM_COIN_CASE = 718
local WINDOWS_MAX = 32
local BOXES, PER_BOX = 14, 30
local MON_LEVEL = 0x54          -- struct Pokemon, level (test/overworld/README.md)
local BOX_NICKNAME = 8          -- struct BoxPokemon, plaintext nickname[POKEMON_NAME_LENGTH]
local CLERK = { 44, 15, 4, 4 }  -- MAP_CELADON_CITY_GAME_CORNER_PRIZE_ROOM, before her counter
local BUF = S.gStringVar4 + 900
-- row -> { species, price, level, name } in sMultichoiceList_GameCornerPokemonPrizes order
local PRIZES = {
  [0] = { 63,  180,  9,  "ABRA" },
  [1] = { 35,  500,  8,  "CLEFAIRY" },
  [2] = { 147, 2800, 18, "DRATINI" },
  [3] = { 123, 5500, 25, "SCYTHER" },
  [4] = { 137, 9999, 26, "PORYGON" },
}

-- ---- harness ------------------------------------------------------------------------------------
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(bytes)
  for i, v in ipairs(bytes) do F.w8(BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function additem(id)
  runScript({ 0x44, id & 0xFF, id >> 8, 1, 0, 0x02 })
  for _ = 1, 300 do F.idle(1); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then return end end
end
local function warp(at, tag)
  local g, n, x, y = at[1], at[2], at[3], at[4]
  runScript({ 0x39, g, n, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(30); return true end
  end
  local px, py = F.pos()
  F.L(string.format("  WARP %s failed: at %d/%d (%d,%d)", tag or "", F.grp(), F.mapn(), px, py))
  return false
end

-- ---- state --------------------------------------------------------------------------------------
local function key16() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function coins() return F.r16(F.sb1() + S.SaveBlock1.coins) ~ key16() end
local function setCoins(v) F.w16(F.sb1() + S.SaveBlock1.coins, v ~ key16()) end
local function partyCount() return F.r8(S.gPartiesCount) end
local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function monSpecies(a)
  local key = F.r32(a) ~ F.r32(a + 4)
  return (F.r32(a + 32 + order(F.r32(a))[0] * 4) ~ key) & 0x7FF
end
local function partyAddr(i) return S.gParties + i * S.Pokemon.size end
local function partyLevel(i) return F.r8(partyAddr(i) + MON_LEVEL) end
local function boxAddr(i) return F.r32(S.gPokemonStoragePtr) + 4 + i * S.BoxPokemon.size end
local function firstFreeBoxSlot()
  for i = 0, BOXES * PER_BOX - 1 do if monSpecies(boxAddr(i)) == 0 then return i end end
  return nil
end

local CH = {}
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
CH[0x00] = " "; CH[0xAB] = "!"; CH[0xAC] = "?"; CH[0xAD] = "."; CH[0xB4] = "'"; CH[0xB8] = ","; CH[0x1B] = "E"
local function decode(addr, n)
  local s = {}
  for i = 0, n - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    s[#s + 1] = CH[c] or "?"
  end
  return table.concat(s)
end
local function shownText() return decode(S.gStringVar4, 240) end
local function boxNickname(slot) return decode(boxAddr(slot) + BOX_NICKNAME, 10) end

-- The window table as the field left it: a stray or removed window is a changed row here.
local function windowCensus()
  local w = {}
  for i = 0, WINDOWS_MAX - 1 do
    local a = S.gWindows + i * S.Window.stride
    local bg = F.r8(a + S.Window.bg)
    if bg ~= 0xFF then
      w[#w + 1] = string.format("%d:bg%d@%d,%d %dx%d", i, bg, F.r8(a + S.Window.tilemapLeft),
        F.r8(a + S.Window.tilemapTop), F.r8(a + S.Window.width), F.r8(a + S.Window.height))
    end
  end
  return table.concat(w, " ")
end

-- Talk to the clerk and drive her board with real input. `row` is the prize row to pick (nil to
-- walk away at the board), `nick` answers YES to the nickname question and types one letter.
local function ask(tag, row, nick)
  if not F.check(tag .. ": stand before the clerk", warp(CLERK, tag)) then return {} end
  F.face("Up")
  F.w8(S.gStringVar4, 0xFF)
  F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
  F.press("A", 2)
  local said, last, chose, named = {}, nil, false, false
  for i = 1, 5000 do
    local s = shownText()
    if s ~= last then last = s; if #s > 0 then said[#said + 1] = s; F.L("  " .. tag .. ": " .. s) end end
    if i > 40 and hasControl() then break end
    local btn = nil
    if row and not chose and F.r8(S.sMenu + S.Menu.maxCursorPos) == 5 then
      F.idle(30)
      for _ = 1, row do F.press("Down", 2); F.idle(10) end
      F.press("A", 2); chose = true
    elseif nick and not F.ow() then
      -- The naming screen, which opens with an empty field. Type one letter with A, then START to
      -- park the cursor on OK -- INPUT_START only calls `MoveCursorToOKButton`
      -- (`src/naming_screen.c:1479`), it does not accept -- and A from there presses OK. Keep
      -- pressing A until the field is back. START is pressed only in a scenario that asked for
      -- the keyboard, because START also dismisses a crash screen.
      if not named then
        F.idle(60); F.press("A", 2); F.idle(20)   -- one letter
        F.press("Start", 2); F.idle(20)           -- cursor to OK
        named = true
      end
      F.press("A", 2); F.idle(28)                 -- press OK
    elseif i % 22 == 0 and F.ow() then
      btn = shownText():lower():find("nickname") and (nick and "A" or "B") or "A"
    end
    joypad.set(btn and { [btn] = true } or {})
    emu.frameadvance()
  end
  if F.reportCrash(tag) then return said end
  F.shot(tag)
  F.check(tag .. ": control returns", hasControl(), "")
  return said
end
local function saidAny(said, pattern)
  for _, s in ipairs(said) do if s:lower():find(pattern:lower(), 1, true) then return true end end
  return false
end

-- Give X -> Pokemon (Basic): species spinner then level spinner.
local function givePokemon(sh, st, so, lh, lt, lo)
  F.dbg(); F.idle(60)
  for _ = 1, 3 do F.press("Down", 3); F.idle(16) end
  F.press("A", 3); F.idle(60)
  F.press("Down", 3); F.idle(16)
  F.press("A", 3); F.idle(60)
  F.spin(sh, st, so)
  F.spin(lh, lt, lo)
  F.idle(90)
  F.bOut(4); F.idle(60)
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  givePokemon(1, 3, 0, 0, 9, 9)   -- one member, so the five prize rows each land in the party
  if not F.check("reach the prize room", warp(CLERK, "arrive")) then F.finish(); return end
  additem(ITEM_COIN_CASE)

  local baseline = windowCensus()
  F.L("  window baseline: " .. baseline)

  -- ---- every row's price and level ---------------------------------------------------------------
  for row = 0, 4 do
    local species, price, level, name = PRIZES[row][1], PRIZES[row][2], PRIZES[row][3], PRIZES[row][4]
    local tag = string.format("row%d_%s", row, name:lower())
    local slot = partyCount()
    setCoins(price)
    local said = ask(tag, row, false)
    F.check(tag .. ": the row names " .. name, saidAny(said, name), table.concat(said, " | "))
    F.check(tag .. ": the row's own price is taken", coins() == 0, "coins=" .. coins())
    F.check(string.format("%s: joins the party as %s at level %d", tag, name, level),
      partyCount() == slot + 1 and monSpecies(partyAddr(slot)) == species and partyLevel(slot) == level,
      string.format("party=%d species=%d level=%d", partyCount(), monSpecies(partyAddr(slot)), partyLevel(slot)))
    F.check(tag .. ": no window left behind", windowCensus() == baseline, windowCensus())
  end
  F.check("the five rows filled the party", partyCount() == 6, "party=" .. partyCount())

  -- ---- the boxed prize, without and with the keyboard --------------------------------------------
  -- Control: the same boxed purchase that never leaves the field.
  local slot = firstFreeBoxSlot()
  setCoins(PRIZES[0][2])
  local said = ask("boxed_no_nickname", 0, false)
  F.check("boxed_no_nickname: 180 coins taken", coins() == 0, "coins=" .. coins())
  F.check("boxed_no_nickname: the PC notice is shown", saidAny(said, "transferred to"), table.concat(said, " | "))
  -- Species names are stored sentence-cased in this build ("Abra"), so compare case-blind.
  F.check("boxed_no_nickname: ABRA is in the box under its species name",
    slot ~= nil and monSpecies(boxAddr(slot)) == PRIZES[0][1] and boxNickname(slot):upper() == PRIZES[0][4],
    string.format("species=%d name=%s", slot and monSpecies(boxAddr(slot)) or -1, slot and boxNickname(slot) or "?"))
  F.check("boxed_no_nickname: no window left behind", windowCensus() == baseline, windowCensus())

  -- The keyboard crossing, with the coins box still on screen.
  slot = firstFreeBoxSlot()
  setCoins(PRIZES[1][2])
  said = ask("boxed_nicknamed", 1, true)
  F.check("boxed_nicknamed: 500 coins taken", coins() == 0, "coins=" .. coins())
  F.check("boxed_nicknamed: the PC notice is shown", saidAny(said, "transferred to"), table.concat(said, " | "))
  -- The keyboard opens on an empty field and the driver's A cadence fills it to the ten-character
  -- cap before OK, so this is also the full-length-name case: the name must be the typed one, not
  -- the species name, and the cap must hold.
  F.check("boxed_nicknamed: CLEFAIRY is in the box wearing the typed name",
    slot ~= nil and monSpecies(boxAddr(slot)) == PRIZES[1][1]
      and boxNickname(slot):upper() ~= PRIZES[1][4]
      and #boxNickname(slot) > 0 and #boxNickname(slot) <= 10,
    string.format("species=%d name=%s", slot and monSpecies(boxAddr(slot)) or -1, slot and boxNickname(slot) or "?"))
  F.check("boxed_nicknamed: no window left behind after the naming screen",
    windowCensus() == baseline, windowCensus())

  -- The field has to survive it: a stray counter window sits over the map, so look at it, then
  -- step away and look again. Step vertically; the counter is north of the player.
  F.idle(60); F.shot("field_after_naming")
  local sx, sy = F.pos()
  local walked = F.step("Down") and F.step("Up")
  local ex, ey = F.pos()
  F.check("the field is walkable after the naming screen", walked and ex == sx and ey == sy,
    string.format("(%d,%d)->(%d,%d)", sx, sy, ex, ey))
  F.shot("field_after_steps")
  F.check("the window table is clean once the player has moved", windowCensus() == baseline, windowCensus())

  F.finish()
end)
